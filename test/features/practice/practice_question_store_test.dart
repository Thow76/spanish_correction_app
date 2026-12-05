// Offline tests for building a mistake's questions when it is saved
// (practice track, step P.8), on a practice database held in memory:
// nothing is written to disk, nothing is sent anywhere and no AI is called.
import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_repository_controller.dart';
import 'package:spanish_correction_app/features/corrections/domain/error_category.dart';
import 'package:spanish_correction_app/features/practice/data/database_practice_copies.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/data/practice_question_store.dart';
import 'package:spanish_correction_app/features/practice/domain/answer_check.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/stage_ladder.dart';
import 'package:spanish_correction_app/features/saved/domain/saved_correction.dart';
import 'package:spanish_correction_app/features/saved/domain/saved_explanation.dart';

import '../navigation/in_memory_correction_repository.dart';

final _savedAt = DateTime(2026, 12, 2, 9);

/// A saved point with one word changed: "de" becomes "en".
SavedCorrection _changedWord({String id = 'saved-1'}) => SavedCorrection(
  id: id,
  category: ErrorCategory.grammar,
  shortExplanation: 'pensar en + infinitive',
  originalSentence: 'Hola. Estoy pensando de cambiar de trabajo.',
  correctedSentence: 'Hola. Estoy pensando en cambiar de trabajo.',
  explanation: const SavedExplanation(
    whyItsWrong: 'why',
    inContext: 'context',
    alternatives: [],
  ),
  savedAt: _savedAt,
  originalPhrase: 'de',
  correctedPhrase: 'en',
  promptPhrase: "Hello. I'm thinking of changing jobs.",
  language: Language.spanish,
  startIndex: 21,
  endIndex: 23,
  correctedStartIndex: 21,
  correctedEndIndex: 23,
  promptHighlightStartIndex: 20,
  promptHighlightEndIndex: 22,
);

/// A saved point whose fix only takes a word away: "para" goes, and
/// nothing is put in its place. There is no English version.
SavedCorrection _removedWord({String id = 'saved-2'}) => SavedCorrection(
  id: id,
  category: ErrorCategory.grammar,
  shortExplanation: 'buscar takes no preposition',
  originalSentence: 'Busco para mis llaves.',
  correctedSentence: 'Busco mis llaves.',
  explanation: const SavedExplanation(
    whyItsWrong: 'why',
    inContext: 'context',
    alternatives: [],
  ),
  savedAt: _savedAt,
  originalPhrase: 'para',
  correctedPhrase: '',
  promptPhrase: '',
  language: Language.spanish,
  startIndex: 6,
  endIndex: 10,
  correctedStartIndex: 6,
  correctedEndIndex: 6,
);

/// A question store whose building never finishes, as if it were very slow.
class _NeverFinishes extends PracticeQuestionStore {
  _NeverFinishes(super.database);

  @override
  Future<int> buildFor(String itemId) => Completer<int>().future;
}

/// A question store whose building fails.
class _Fails extends PracticeQuestionStore {
  _Fails(super.database);

  @override
  Future<int> buildFor(String itemId) async =>
      throw StateError('The questions could not be stored.');
}

void main() {
  late PracticeDatabase database;
  late PracticeQuestionStore questions;
  late DatabasePracticeCopies copies;

  setUp(() {
    database = PracticeDatabase(NativeDatabase.memory(), clock: () => _savedAt);
    questions = PracticeQuestionStore(database, random: Random(1));
    copies = DatabasePracticeCopies(database, questions: questions);
  });

  tearDown(() => database.close());

  Future<PracticeItem> onlyItem() =>
      database.select(database.practiceItems).getSingle();

  Future<List<PracticeQuestionRow>> questionRows() =>
      database.select(database.practiceQuestions).get();

  Future<PracticeItem> copy(SavedCorrection saved) async {
    await copies.copySaved(saved, contextText: saved.originalSentence);
    await copies.questionsBuilt();
    return (await (database.select(
      database.practiceItems,
    )..where((row) => row.savedCorrectionId.equals(saved.id))).getSingle());
  }

  group('saving a point', () {
    test('builds and stores a question for every game the rules allow, '
        'with no AI call', () async {
      final item = await copy(_changedWord());

      final stored = await questions.questionsOf(item.id);
      expect(
        [for (final q in stored) q.game],
        [
          GameType.chooseCorrection,
          GameType.repair,
          GameType.fillGap,
          GameType.spotError,
          GameType.order,
          GameType.translate,
        ],
      );
      for (final question in stored) {
        expect(question.item, item.id);
      }
    });

    test('each stored row names its mistake, its game and its stage, and '
        'holds the whole question', () async {
      final item = await copy(_changedWord());

      final rows = await questionRows();
      expect(rows, hasLength(6));
      final stored = await questions.questionsOf(item.id);
      for (final question in stored) {
        final row = rows.singleWhere((row) => row.id == question.id);
        expect(row.itemId, item.id);
        expect(row.game, question.game.jsonValue);
        expect(row.stage, stageRank(question.stage));
        expect(row.createdAt, _savedAt);
        expect(row.changedAt, _savedAt);
      }
    });

    test('the stored questions hide only the changed word and are answered '
        'by the correction', () async {
      final item = await copy(_changedWord());
      final stored = await questions.questionsOf(item.id);

      final gap = stored.firstWhere(
        (q) => q.game == GameType.fillGap && (q.options ?? const []).isEmpty,
      );
      // Only the sentence that holds the change, in full.
      expect(gap.prompt, 'Estoy pensando ___ cambiar de trabajo.');
      expect(isAcceptedAnswer('en', gap.answers), isTrue);
      expect(isAcceptedAnswer('de', gap.answers), isFalse);

      final translation = stored.firstWhere(
        (q) => q.game == GameType.translate,
      );
      expect(isAcceptedAnswer('en', translation.answers), isTrue);
    });

    test('a mistake whose fix only removes words gets only Spot the error '
        'and Repair', () async {
      final item = await copy(_removedWord());

      final stored = await questions.questionsOf(item.id);
      expect(
        {for (final q in stored) q.game},
        {GameType.repair, GameType.spotError},
      );
    });

    test('each mistake gets its own questions', () async {
      final first = await copy(_changedWord());
      final second = await copy(_removedWord());

      expect(await questions.questionsOf(first.id), hasLength(6));
      expect(await questions.questionsOf(second.id), hasLength(2));
      expect(await questionRows(), hasLength(8));
    });

    test('saving the same point a second time leaves its questions as they '
        'are', () async {
      await copy(_changedWord());
      final before = await questionRows();

      await copy(_changedWord());

      final after = await questionRows();
      expect(
        [for (final row in after) row.id],
        [for (final row in before) row.id],
      );
    });

    test('does not wait for the questions', () async {
      copies = DatabasePracticeCopies(
        database,
        questions: _NeverFinishes(database),
      );

      // This completes although the questions never do.
      await copies
          .copySaved(
            _changedWord(),
            contextText: _changedWord().originalSentence,
          )
          .timeout(const Duration(seconds: 5));

      expect((await onlyItem()).savedCorrectionId, 'saved-1');
      expect(await questionRows(), isEmpty);
    });

    test('keeps the copy when the questions cannot be built, and builds '
        'them later', () async {
      copies = DatabasePracticeCopies(database, questions: _Fails(database));

      await copies.copySaved(
        _changedWord(),
        contextText: _changedWord().originalSentence,
      );
      await copies.questionsBuilt();

      final item = await onlyItem();
      expect(await questionRows(), isEmpty);

      expect(await questions.buildMissing(), 1);
      expect(await questions.questionsOf(item.id), hasLength(6));
    });
  });

  group('removing a point from Saved', () {
    test('deletes its questions, and leaves those of other points', () async {
      final saved = CorrectionRepositoryController(
        InMemoryCorrectionRepository(),
        practiceCopies: copies,
      );
      await saved.setActiveLanguage(Language.spanish);
      await saved.addSavedCorrection(_changedWord());
      await saved.addSavedCorrection(_removedWord());
      await copy(_changedWord());
      final kept = await copy(_removedWord());
      expect(await questionRows(), hasLength(8));

      await saved.removeSavedCorrection('saved-1');

      expect(saved.savedCorrections.single.id, 'saved-2');
      final rows = await questionRows();
      expect(rows, hasLength(2));
      expect({for (final row in rows) row.itemId}, {kept.id});
    });
  });

  group('mistakes that have no questions yet', () {
    Future<void> insertWithoutQuestions(SavedCorrection saved) => database
        .into(database.practiceItems)
        .insert(
          PracticeItemsCompanion.insert(
            language: 'spanish',
            originalSentence: saved.originalSentence,
            correctedSentence: saved.correctedSentence,
            originalPhrase: saved.originalPhrase,
            correctedPhrase: saved.correctedPhrase,
            originalStart: Value(saved.startIndex),
            originalEnd: Value(saved.endIndex),
            correctedStart: Value(saved.correctedStartIndex),
            correctedEnd: Value(saved.correctedEndIndex),
            category: saved.category.label,
            inputMode: PracticeInputMode.typed,
            savedCorrectionId: Value(saved.id),
          ),
        );

    test('are given them, each once', () async {
      await insertWithoutQuestions(_changedWord());
      await insertWithoutQuestions(_removedWord());

      expect(await questions.buildMissing(), 2);
      final rows = await questionRows();
      // No English version was stored, so there is no translation question.
      expect(rows, hasLength(5 + 2));

      expect(await questions.buildMissing(), 0);
      expect(await questionRows(), hasLength(rows.length));
    });

    test('a mistake that already has questions is left alone', () async {
      final item = await copy(_changedWord());
      final before = await questionRows();
      await insertWithoutQuestions(_removedWord());

      expect(await questions.buildMissing(), 1);

      final ofFirst = [
        for (final row in await questionRows())
          if (row.itemId == item.id) row.id,
      ];
      expect(ofFirst, [for (final row in before) row.id]);
    });

    test(
      'a mistake with nothing changed gets none, and nothing fails',
      () async {
        await database
            .into(database.practiceItems)
            .insert(
              PracticeItemsCompanion.insert(
                language: 'spanish',
                originalSentence: 'Todo bien.',
                correctedSentence: 'Todo bien.',
                originalPhrase: '',
                correctedPhrase: '',
                category: 'Grammar',
                inputMode: PracticeInputMode.typed,
              ),
            );

        expect(await questions.buildMissing(), 0);
        expect(await questionRows(), isEmpty);
      },
    );

    test('building for a mistake that is not there does nothing', () async {
      expect(await questions.buildFor('no-such-item'), 0);
      expect(await questionRows(), isEmpty);
    });
  });
}
