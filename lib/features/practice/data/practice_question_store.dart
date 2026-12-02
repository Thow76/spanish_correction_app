/// Builds a mistake's questions by the fixed rules and keeps them in the
/// practice database (practice track, step P.8; decision G5 as revised on
/// 26 Nov 2026).
///
/// There is no AI call here, nothing to pay for and nothing to retry: the
/// rules of step P.7 (`domain/question_builder.dart`) and step P.10
/// (`domain/translation_question.dart`) build every question from the
/// games' copy of the mistake, on the phone, with or without a connection.
///
/// A Matching round pairs several mistakes, so it is not a question of one
/// mistake and is not stored here; it is put together when a round is
/// played.
library;

import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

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
  PracticeQuestionStore(this._database, {Random? random})
    : _random = random ?? Random();

  final PracticeDatabase _database;
  final Random _random;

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
  Future<int> buildMissing() async {
    final withQuestions = {
      for (final row in await (_database.selectOnly(
        _database.practiceQuestions,
        distinct: true,
      )..addColumns([_database.practiceQuestions.itemId])).get())
        row.read(_database.practiceQuestions.itemId),
    };
    final items = await _database.select(_database.practiceItems).get();
    var filled = 0;
    for (final item in items) {
      if (withQuestions.contains(item.id)) continue;
      if (await _store(item) > 0) filled++;
    }
    return filled;
  }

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
    return [
      for (final row in rows)
        questionFromJson(jsonDecode(row.body) as Map<String, dynamic>),
    ];
  }

  Future<int> _store(PracticeItem item) async {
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
}
