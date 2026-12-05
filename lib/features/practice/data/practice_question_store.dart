/// Builds a mistake's questions and keeps them in the practice database
/// (practice track, step P.8; corrected by step L.8b, decision G14).
///
/// With an [AiQuestionWriter], one AI call writes the questions of stages
/// 1 to 5 (step L.8b); Sentence ordering and the translation question are
/// still built by the rules of steps P.7 and P.10. A mistake whose call
/// fails, or which is offline, keeps whatever it had and is tried again
/// the next time the app starts ([buildMissing]). Questions the old fixed
/// rules built are written again by the AI the same way, keeping the
/// mistake's stage, locks, groups and attempts.
///
/// Without a writer (the tests of the older steps), every question is built
/// by the fixed rules, on the phone, with no AI call.
///
/// A Matching round pairs several mistakes, so it is not a question of one
/// mistake and is not stored here; it is put together when a round is
/// played.
library;

import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../application/ai_question_writer.dart';
import '../domain/ai_questions.dart';
import '../domain/question.dart';
import '../domain/question_builder.dart';
import '../domain/question_parser.dart';
import '../domain/stage_ladder.dart';
import '../domain/translation_question.dart';
import 'practice_database.dart';
import 'practice_item_question_source.dart';

/// The questions the rules allow for [item], in ladder order: Choose a
/// correction, Repair, Fill the gap, Spot the error, the translation
/// question and Sentence ordering, each only when it can be built.
///
/// [random] decides the order of the options of Choose a correction.
List<Question> questionsFor(PracticeItem item, {required Random random}) {
  final built = buildQuestions(item.toQuestionSource(), random: random);
  final translation = buildTranslationQuestion(item.toTranslationSource());
  final questions = [
    ...built.questions,
    if (translation.question != null) translation.question!,
  ];
  // Sorting keeps questions of the same stage in the order they were built.
  final order = {for (var i = 0; i < questions.length; i++) questions[i].id: i};
  questions.sort((a, b) {
    final byStage = stageRank(a.stage).compareTo(stageRank(b.stage));
    return byStage != 0 ? byStage : order[a.id]!.compareTo(order[b.id]!);
  });
  return questions;
}

/// Keeps each mistake's questions in the practice database.
class PracticeQuestionStore {
  PracticeQuestionStore(
    this._database, {
    Random? random,
    AiQuestionWriter? writer,
  }) : _random = random ?? Random(),
       _writer = writer {
    // The store that writes with the AI is the one every screen uses for
    // this database, so one mistake is never written twice at once.
    if (writer != null) _forDatabase[_database] = this;
  }

  static final Expando<PracticeQuestionStore> _forDatabase = Expando();

  /// The store the app made for [database] (the one that writes with the
  /// AI), or a plain one when there is none, as in the older tests.
  static PracticeQuestionStore of(PracticeDatabase database) =>
      _forDatabase[database] ?? PracticeQuestionStore(database);

  /// Whether the AI writes stages 1 to 5 (step L.8b). When it does, a
  /// question built by the old fixed rules is never played.
  bool get writesWithAi => _writer != null;

  /// The writing under way, by mistake.
  final Map<String, Future<int>> _writing = {};

  final PracticeDatabase _database;
  final Random _random;

  /// Writes stages 1 to 5 with the AI (step L.8b), or null for the fixed
  /// rules only.
  final AiQuestionWriter? _writer;

  /// How many mistakes are written at once when catching up.
  static const int writingAtOnce = 3;

  /// Builds the questions of the practice item with this id and stores
  /// them, replacing any it already had. Returns how many were stored.
  ///
  /// Does nothing, and returns 0, when there is no such item.
  Future<int> buildFor(String itemId) async {
    final item = await (_database.select(
      _database.practiceItems,
    )..where((row) => row.id.equals(itemId))).getSingleOrNull();
    if (item == null) return 0;
    return _store(item);
  }

  /// Builds the questions of every practice item that has none yet, and
  /// returns how many items were given questions.
  ///
  /// This is for mistakes that reached the practice database without
  /// passing through a save: the points saved before this step was built,
  /// and the mistakes brought across by the one-off import (step P.11). An
  /// item the rules can build nothing for stays without questions and is
  /// simply looked at again next time, which costs nothing.
  ///
  /// With a writer, a mistake whose questions were built by the old fixed
  /// rules is written again by the AI too (step L.8b), a few at a time. A
  /// failed call leaves that mistake as it was, for next time.
  Future<int> buildMissing() async {
    final done = await _itemIdsWith(aiWritten: _writer != null);
    final items = [
      for (final item in await _database.select(_database.practiceItems).get())
        if (!done.contains(item.id)) item,
    ];
    var filled = 0;
    for (var i = 0; i < items.length; i += writingAtOnce) {
      final batch = items.skip(i).take(writingAtOnce);
      final stored = await Future.wait([
        for (final item in batch)
          _store(item).then((n) => n, onError: (Object _) => 0),
      ]);
      filled += stored.where((n) => n > 0).length;
    }
    return filled;
  }

  /// The ids of the mistakes with stored questions; with [aiWritten], only
  /// those whose questions the AI wrote.
  Future<Set<String>> _itemIdsWith({required bool aiWritten}) async {
    final query = _database.selectOnly(
      _database.practiceQuestions,
      distinct: true,
    )..addColumns([_database.practiceQuestions.itemId]);
    if (aiWritten) {
      query.where(
        _database.practiceQuestions.body.like(
          '%"$writtenByKey":"$writtenByAi"%',
        ),
      );
    }
    return {
      for (final row in await query.get())
        row.read(_database.practiceQuestions.itemId)!,
    };
  }

  /// Makes sure the AI has written the questions of each of [itemIds],
  /// writing those still to do a few at a time. [onProgress] is told how
  /// many are ready after each one. Returns why each mistake that could
  /// not be written failed, by id; empty when all are ready.
  Future<Map<String, String>> ensureWritten(
    List<String> itemIds, {
    void Function(int ready, int total)? onProgress,
  }) async {
    final done = await _itemIdsWith(aiWritten: true);
    final todo = [
      for (final id in itemIds)
        if (!done.contains(id)) id,
    ];
    var ready = itemIds.length - todo.length;
    onProgress?.call(ready, itemIds.length);
    final failures = <String, String>{};
    for (var i = 0; i < todo.length; i += writingAtOnce) {
      await Future.wait([
        for (final id in todo.skip(i).take(writingAtOnce))
          () async {
            try {
              final item = await (_database.select(
                _database.practiceItems,
              )..where((row) => row.id.equals(id))).getSingleOrNull();
              if (item == null) return;
              if (await _store(item) > 0) {
                ready++;
                onProgress?.call(ready, itemIds.length);
              } else {
                failures[id] = 'no questions could be written for it';
              }
            } catch (e) {
              failures[id] = '$e';
            }
          }(),
      ]);
    }
    return failures;
  }

  /// The Matching pair the AI gave for the practice item with this id, or
  /// null when it gave none.
  Future<MatchPair?> matchPairOf(String itemId) async {
    final rows = await (_database.select(
      _database.practiceQuestions,
    )..where((row) => row.itemId.equals(itemId))).get();
    for (final row in rows) {
      final pair = (jsonDecode(row.body) as Map<String, dynamic>)[matchPairKey];
      if (pair is List && pair.length == 2) {
        return MatchPair('${pair[0]}', '${pair[1]}');
      }
    }
    return null;
  }

  /// Whether the AI wrote the stored questions of the practice item with
  /// this id (step L.8b).
  Future<bool> hasAiQuestions(String itemId) async =>
      (await _itemIdsWith(aiWritten: true)).contains(itemId);

  /// Whether the practice item with this id has any stored question.
  Future<bool> hasQuestions(String itemId) async {
    final row =
        await (_database.select(_database.practiceQuestions)
              ..where((row) => row.itemId.equals(itemId))
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }

  /// The stored questions of the practice item with this id, in ladder
  /// order, read back through step P.1's parser.
  Future<List<Question>> questionsOf(String itemId) async {
    final rows =
        await (_database.select(_database.practiceQuestions)
              ..where((row) => row.itemId.equals(itemId))
              ..orderBy([
                (row) => OrderingTerm(expression: row.stage),
                (row) => OrderingTerm(expression: row.id),
              ]))
            .get();
    // A question's stage follows from its game, so the stored one is left
    // out: questions stored before Sentence ordering moved before
    // Translation (5 Dec 2026) are read at their new stage.
    // The message the mistake came from, for the result after each answer
    // (Andrew, 5 Dec 2026). Added here rather than stored, so questions
    // written before have it too.
    final item = await (_database.select(
      _database.practiceItems,
    )..where((row) => row.id.equals(itemId))).getSingleOrNull();
    final context = item?.contextText.trim() ?? '';
    final questions = [
      for (final row in rows)
        questionFromJson(
          {
            ...jsonDecode(row.body) as Map<String, dynamic>,
            if (context.isNotEmpty) 'context': context,
          }..remove('stage'),
        ),
    ];
    final order = {for (var i = 0; i < questions.length; i++) questions[i]: i};
    return questions..sort((a, b) {
      final byStage = stageRank(a.stage).compareTo(stageRank(b.stage));
      return byStage != 0 ? byStage : order[a]!.compareTo(order[b]!);
    });
  }

  Future<int> _store(PracticeItem item) async {
    final writer = _writer;
    if (writer != null) {
      // One writing per mistake at a time: a second ask waits for the
      // first.
      return _writing[item.id] ??= _storeWritten(item, writer).whenComplete(() {
        _writing.remove(item.id);
      });
    }
    final questions = questionsFor(item, random: _random);
    await _database.transaction(() async {
      await (_database.delete(
        _database.practiceQuestions,
      )..where((row) => row.itemId.equals(item.id))).go();
      for (final question in questions) {
        await _database
            .into(_database.practiceQuestions)
            .insert(
              PracticeQuestionsCompanion.insert(
                id: Value(question.id),
                itemId: item.id,
                game: question.game.jsonValue,
                stage: stageRank(question.stage),
                body: jsonEncode(question.toJson()),
                createdAt: Value(_database.now()),
                changedAt: Value(_database.now()),
              ),
            );
      }
    });
    return questions.length;
  }

  /// Stages 1 to 5 written by the AI, with Sentence ordering and the
  /// translation question from the rules. Nothing changes when nothing
  /// could be written.
  Future<int> _storeWritten(PracticeItem item, AiQuestionWriter writer) async {
    final written = await writer.write(item);
    if (written == null) return 0;
    final byRules = [
      for (final q in questionsFor(item, random: _random))
        if (q.game == GameType.order || q.game == GameType.translate)
          q.toJson(),
    ];
    final bodies = [...written, ...byRules];
    await _database.transaction(() async {
      await (_database.delete(
        _database.practiceQuestions,
      )..where((row) => row.itemId.equals(item.id))).go();
      for (final body in bodies) {
        final question = questionFromJson(body);
        await _database
            .into(_database.practiceQuestions)
            .insert(
              PracticeQuestionsCompanion.insert(
                id: Value(question.id),
                itemId: item.id,
                game: question.game.jsonValue,
                stage: stageRank(question.stage),
                body: jsonEncode(body),
                createdAt: Value(_database.now()),
                changedAt: Value(_database.now()),
              ),
            );
      }
    });
    return bodies.length;
  }
}
