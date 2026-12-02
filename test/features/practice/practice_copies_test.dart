// Offline tests for the games' copy of a saved point (practice track, step
// P.6), on a practice database held in memory and a pretend check: nothing
// is written to disk and nothing is sent anywhere.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_repository_controller.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_service.dart';
import 'package:spanish_correction_app/features/corrections/application/prompt_phrase_translation.dart';
import 'package:spanish_correction_app/features/corrections/application/retranslation_grade_response.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_input_mode.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_item.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_response.dart';
import 'package:spanish_correction_app/features/corrections/domain/error_category.dart';
import 'package:spanish_correction_app/features/practice/application/practice_copies.dart';
import 'package:spanish_correction_app/features/practice/data/database_practice_copies.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';
import 'package:spanish_correction_app/features/saved/application/save_correction_use_case.dart';
import 'package:spanish_correction_app/features/saved/domain/saved_correction.dart';
import 'package:spanish_correction_app/features/saved/domain/saved_explanation.dart';

import '../navigation/in_memory_correction_repository.dart';

const _checkedText = 'Hola. Estoy pensando de cambiar de trabajo.';
const _suggestedText = 'Hola. Estoy pensando en cambiar de trabajo.';

const _point = CorrectionItem(
  originalPhrase: 'de',
  correctedPhrase: 'en',
  category: ErrorCategory.grammar,
  shortExplanation: 'pensar en + infinitive',
  startIndex: 21,
  endIndex: 23,
  correctedStartIndex: 21,
  correctedEndIndex: 23,
);

/// A pretend check: it writes the explanation and the English version a
/// save asks for, without calling anything.
class _PretendCheck implements CorrectionService {
  @override
  Future<SavedExplanation> generateStructuredExplanation(
    CorrectionItem correction,
    Language language,
  ) async => const SavedExplanation(
    whyItsWrong: 'why',
    inContext: 'context',
    alternatives: [],
  );

  @override
  Future<PromptPhraseTranslation> generatePromptPhrase({
    required String correctedSentence,
    required String correctedPhrase,
    required Language language,
  }) async => const PromptPhraseTranslation(
    text: "Hello. I'm thinking of changing jobs.",
    highlightStartIndex: 20,
    highlightEndIndex: 22,
  );

  @override
  Future<CorrectionResponse> correctText(
    String text,
    Language language, {
    CorrectionInputMode inputMode = CorrectionInputMode.typed,
  }) async => throw UnimplementedError();

  @override
  Future<String> generateLongExplanation(
    CorrectionItem correction,
    Language language,
  ) async => throw UnimplementedError();

  @override
  Future<RetranslationGradeResponse> gradeRetranslation({
    required String attempt,
    required String expectedAnswer,
    required ErrorCategory targetCategory,
    required Language language,
  }) async => throw UnimplementedError();
}

/// Copies that cannot be written, as when the practice database fails.
class _BrokenCopies implements PracticeCopies {
  @override
  Future<void> copySaved(
    SavedCorrection saved, {
    required String contextText,
    String? chatId,
    CorrectionInputMode inputMode = CorrectionInputMode.typed,
    PracticeSubcategory? subcategory,
  }) async => throw StateError('The practice database could not be written.');

  @override
  Future<void> removeCopyOf(String savedCorrectionId) async =>
      throw StateError('The practice database could not be written.');
}

void main() {
  late PracticeDatabase database;
  late PracticeCopies copies;
  late CorrectionRepositoryController saved;
  late SaveCorrectionUseCase save;
  final savedAt = DateTime(2026, 11, 29, 9);

  setUpAll(() {
    // One test opens a second, closed database; each is separate and held
    // in memory.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() async {
    database = PracticeDatabase(NativeDatabase.memory(), clock: () => savedAt);
    copies = DatabasePracticeCopies(database);
    saved = CorrectionRepositoryController(
      InMemoryCorrectionRepository(),
      practiceCopies: copies,
    );
    await saved.setActiveLanguage(Language.spanish);
    save = SaveCorrectionUseCase(
      correctionService: _PretendCheck(),
      repositoryController: saved,
      practiceCopies: copies,
    );
  });

  tearDown(() => database.close());

  Future<List<PracticeItem>> practiceItems() =>
      database.select(database.practiceItems).get();

  group('saving a point', () {
    test('writes the games\' copy with everything the games need', () async {
      final point = await save(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );

      final items = await practiceItems();
      expect(items, hasLength(1));
      final item = items.single;
      expect(item.savedCorrectionId, point.id);
      expect(item.language, 'spanish');
      expect(item.originalSentence, _checkedText);
      expect(item.correctedSentence, _suggestedText);
      expect(item.originalPhrase, 'de');
      expect(item.correctedPhrase, 'en');
      expect(item.originalStart, 21);
      expect(item.originalEnd, 23);
      expect(item.correctedStart, 21);
      expect(item.correctedEnd, 23);
      expect(item.explanation, 'pensar en + infinitive');
      expect(item.englishSentence, "Hello. I'm thinking of changing jobs.");
      expect(item.englishHighlightStart, 20);
      expect(item.englishHighlightEnd, 22);
      expect(item.category, 'Grammar');
      expect(item.createdAt, savedAt);
      expect(item.changedAt, savedAt);
    });

    test('the copy carries the subcategory the check named for the point '
        '(step P.12b)', () async {
      await save(
        correction: const CorrectionItem(
          originalPhrase: 'de',
          correctedPhrase: 'en',
          category: ErrorCategory.grammar,
          subcategory: PracticeSubcategory.prepositions,
          shortExplanation: 'pensar en + infinitive',
          startIndex: 21,
          endIndex: 23,
          correctedStartIndex: 21,
          correctedEndIndex: 23,
        ),
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );

      final item = (await practiceItems()).single;
      expect(item.category, 'Grammar');
      expect(item.subcategory, PracticeSubcategory.prepositions);
      // Saved itself is unchanged: the saved point has no subcategory.
      expect(
        saved.savedCorrections.single.toCorrectionItem().subcategory,
        isNull,
      );
    });

    test('the copy starts off the ladder, and has no subcategory when the '
        'point was checked before the check named one', () async {
      await save(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );

      final item = (await practiceItems()).single;
      expect(item.subcategory, isNull);
      expect(item.ladderStage, 0);
      expect(item.lockedStage, 0);
      expect(item.retired, isFalse);
    });

    test('with nothing more said, the context is the whole checked text, '
        'typed, from no chat', () async {
      await save(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );

      final item = (await practiceItems()).single;
      expect(item.contextText, _checkedText);
      expect(item.inputMode, PracticeInputMode.typed);
      expect(item.chatId, isNull);
    });

    test('keeps the whole message, the chat and spoken when they are '
        'given', () async {
      await save(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
        contextText: '¿Qué tal? $_checkedText ¿Y tú?',
        chatId: 'chat-7',
        inputMode: CorrectionInputMode.spoken,
      );

      final item = (await practiceItems()).single;
      expect(item.contextText, '¿Qué tal? $_checkedText ¿Y tú?');
      expect(item.chatId, 'chat-7');
      expect(item.inputMode, PracticeInputMode.spoken);
    });

    test('Saved holds the point exactly as before', () async {
      final point = await save(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
        chatId: 'chat-7',
        inputMode: CorrectionInputMode.spoken,
      );

      expect(saved.savedCorrections.single.id, point.id);
      // Nothing for the games is added to the Saved point itself (G4).
      expect(point.toJson().keys, isNot(contains('chat_id')));
      expect(point.toJson().keys, isNot(contains('input_mode')));
      expect(point.toJson().keys, isNot(contains('context_text')));
    });

    test('without a place for copies, saving works and makes none', () async {
      final plainSave = SaveCorrectionUseCase(
        correctionService: _PretendCheck(),
        repositoryController: saved,
      );

      await plainSave(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );

      expect(saved.savedCorrections, hasLength(1));
      expect(await practiceItems(), isEmpty);
    });
  });

  group('a subcategory handed to the copy', () {
    SavedCorrection savedPoint(ErrorCategory category) => SavedCorrection(
      id: 'saved-1',
      category: category,
      shortExplanation: 'pensar en + infinitive',
      originalSentence: _checkedText,
      explanation: const SavedExplanation(
        whyItsWrong: 'why',
        inContext: 'context',
        alternatives: [],
      ),
      savedAt: savedAt,
      correctedPhrase: 'en',
      originalPhrase: 'de',
      correctedSentence: _suggestedText,
      promptPhrase: '',
      language: Language.spanish,
    );

    test('is kept when it belongs to the point\'s category', () async {
      await copies.copySaved(
        savedPoint(ErrorCategory.grammar),
        contextText: _checkedText,
        subcategory: PracticeSubcategory.prepositions,
      );

      expect(
        (await practiceItems()).single.subcategory,
        PracticeSubcategory.prepositions,
      );
    });

    test('is left out, and the copy still made, when it belongs to another '
        'category', () async {
      await copies.copySaved(
        savedPoint(ErrorCategory.spelling),
        contextText: _checkedText,
        subcategory: PracticeSubcategory.prepositions,
      );

      expect((await practiceItems()).single.subcategory, isNull);
    });

    test('a second copy of the same Saved point is not written', () async {
      await copies.copySaved(
        savedPoint(ErrorCategory.grammar),
        contextText: _checkedText,
      );
      await copies.copySaved(
        savedPoint(ErrorCategory.grammar),
        contextText: 'something else',
      );

      final item = (await practiceItems()).single;
      expect(item.contextText, _checkedText);
    });
  });

  group('removing a point from Saved', () {
    test('removes the games\' copy and everything under it', () async {
      final point = await save(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );
      final item = (await practiceItems()).single;
      await database
          .into(database.practiceQuestions)
          .insert(
            PracticeQuestionsCompanion.insert(
              itemId: item.id,
              game: 'fill_gap',
              stage: 1,
              body: '{}',
            ),
          );
      final group = await database
          .into(database.practiceGroups)
          .insertReturning(
            PracticeGroupsCompanion.insert(
              language: 'spanish',
              kind: PracticeGroupKind.handPicked,
            ),
          );
      await database
          .into(database.practiceGroupItems)
          .insert(
            PracticeGroupItemsCompanion.insert(
              groupId: group.id,
              itemId: item.id,
            ),
          );
      await database
          .into(database.practiceAttempts)
          .insert(
            PracticeAttemptsCompanion.insert(
              itemId: item.id,
              mode: PracticeMode.free,
              game: 'fill_gap',
              stage: 1,
              correct: true,
            ),
          );

      await saved.removeSavedCorrection(point.id);

      expect(saved.savedCorrections, isEmpty);
      expect(await practiceItems(), isEmpty);
      expect(await database.select(database.practiceQuestions).get(), isEmpty);
      expect(await database.select(database.practiceGroupItems).get(), isEmpty);
      expect(await database.select(database.practiceAttempts).get(), isEmpty);
    });

    test('leaves the copies of other points alone', () async {
      final first = await save(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );
      // Saved ids come from the clock, so the second save waits a moment.
      await Future<void>.delayed(const Duration(milliseconds: 2));
      final second = await save(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );

      await saved.removeSavedCorrection(first.id);

      expect((await practiceItems()).single.savedCorrectionId, second.id);
    });

    test('a point saved before the games had copies is removed as '
        'before', () async {
      await saved.addSavedCorrection(
        SavedCorrection(
          id: 'saved-old',
          category: ErrorCategory.grammar,
          shortExplanation: '',
          originalSentence: _checkedText,
          explanation: const SavedExplanation(
            whyItsWrong: '',
            inContext: '',
            alternatives: [],
          ),
          savedAt: savedAt,
          correctedPhrase: 'en',
          originalPhrase: 'de',
          correctedSentence: _suggestedText,
          promptPhrase: '',
          language: Language.spanish,
        ),
      );

      await saved.removeSavedCorrection('saved-old');

      expect(saved.savedCorrections, isEmpty);
    });
  });

  group('when the practice database cannot be written', () {
    test('Saved still saves, and no error reaches the learner', () async {
      final brokenSave = SaveCorrectionUseCase(
        correctionService: _PretendCheck(),
        repositoryController: saved,
        practiceCopies: _BrokenCopies(),
      );

      final point = await brokenSave(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );

      expect(saved.savedCorrections.single.id, point.id);
    });

    test('Saved still saves when the database itself is closed', () async {
      final closed = PracticeDatabase(NativeDatabase.memory());
      await closed.close();
      final closedSave = SaveCorrectionUseCase(
        correctionService: _PretendCheck(),
        repositoryController: saved,
        practiceCopies: DatabasePracticeCopies(closed),
      );

      final point = await closedSave(
        correction: _point,
        originalSentence: _checkedText,
        correctedSentence: _suggestedText,
        language: Language.spanish,
      );

      expect(saved.savedCorrections.single.id, point.id);
    });

    test('a point is still removed from Saved', () async {
      final brokenSaved = CorrectionRepositoryController(
        InMemoryCorrectionRepository(),
        practiceCopies: _BrokenCopies(),
      );
      await brokenSaved.setActiveLanguage(Language.spanish);
      final point =
          await SaveCorrectionUseCase(
            correctionService: _PretendCheck(),
            repositoryController: brokenSaved,
          )(
            correction: _point,
            originalSentence: _checkedText,
            correctedSentence: _suggestedText,
            language: Language.spanish,
          );

      await brokenSaved.removeSavedCorrection(point.id);

      expect(brokenSaved.savedCorrections, isEmpty);
    });
  });
}
