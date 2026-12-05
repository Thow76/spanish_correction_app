// Offline tests for what the games' start screen shows (slice L, build
// step L.1) and for the one-off import run from Learn. The practice
// database is held in memory with a fixed clock; nothing is written to disk
// and nothing is sent anywhere.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/features/practice/application/guided_practice.dart';
import 'package:spanish_correction_app/features/practice/application/learn_start.dart';
import 'package:spanish_correction_app/features/practice/application/test_review_first_import.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/data/practice_question_store.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';

final _now = DateTime(2026, 12, 5, 10);

const _csv =
    'Item ID,Original Phrase,Corrected Phrase,Stage\n'
    'FB-0001,Estoy pensando de cambiar de trabajo.,'
    'Estoy pensando en cambiar de trabajo.,2\n'
    'FB-0002,Soy cansado hoy.,Estoy cansado hoy.,\n'
    'FB-0003,,Tengo que irme.,1\n';

void main() {
  late PracticeDatabase database;
  late GuidedPractice practice;
  var written = 0;

  setUp(() {
    written = 0;
    database = PracticeDatabase(NativeDatabase.memory(), clock: () => _now);
    practice = GuidedPractice(database);
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() => database.close());

  Future<void> addMistakes(
    String prefix,
    int count, {
    String language = 'spanish',
  }) async {
    for (var i = 1; i <= count; i++) {
      await database
          .into(database.practiceItems)
          .insert(
            PracticeItemsCompanion.insert(
              id: Value('$prefix$i'),
              createdAt: Value(
                DateTime(2026, 11, 1).add(Duration(minutes: written++)),
              ),
              language: language,
              originalSentence: 'Frase $prefix$i con de.',
              correctedSentence: 'Frase $prefix$i con en.',
              originalPhrase: 'de $prefix$i',
              correctedPhrase: 'en $prefix$i',
              category: PracticeCategory.grammar,
              subcategory: const Value(PracticeSubcategory.prepositions),
              inputMode: PracticeInputMode.typed,
            ),
          );
    }
  }

  Future<PracticeGroup> makeGroup() async =>
      (await practice.makeSuggestedGroups(
        language: 'spanish',
        stage: 1,
        count: 5,
        oneKind: true,
        category: PracticeCategory.grammar,
      )).single;

  Future<void> setUnlock(String groupId, DateTime? at) =>
      (database.update(database.practiceGroups)
            ..where((t) => t.id.equals(groupId)))
          .write(PracticeGroupsCompanion(unlocksAt: Value(at)));

  Future<void> addRevision(int stage, int count) async {
    await database
        .into(database.practiceGroups)
        .insert(
          PracticeGroupsCompanion.insert(
            id: Value('rev$stage'),
            language: 'spanish',
            kind: PracticeGroupKind.mixed,
            isRevision: const Value(true),
            stage: Value(stage),
          ),
        );
    await addMistakes('r$stage-', count);
    for (var i = 1; i <= count; i++) {
      await database
          .into(database.practiceGroupItems)
          .insert(
            PracticeGroupItemsCompanion.insert(
              groupId: 'rev$stage',
              itemId: 'r$stage-$i',
              position: Value(i),
            ),
          );
    }
  }

  group('loadLearnStart', () {
    test(
      'with nothing saved, there are no mistakes and nothing to show',
      () async {
        final start = await loadLearnStart(practice, language: 'spanish');
        expect(start.hasMistakes, isFalse);
        expect(start.openGroups, isEmpty);
        expect(start.revisionGroups, isEmpty);
        expect(start.anythingOpen, isFalse);
        expect(start.nextUnlockTime, isNull);
      },
    );

    test('counts only the mistakes of the language asked for', () async {
      await addMistakes('pt', 3, language: 'portuguese');
      expect(
        (await loadLearnStart(practice, language: 'spanish')).hasMistakes,
        isFalse,
      );
      await addMistakes('es', 2);
      final start = await loadLearnStart(practice, language: 'spanish');
      expect(start.mistakeCount, 2);
      expect(start.hasMistakes, isTrue);
    });

    test('an open group is listed and no unlock time is given', () async {
      await addMistakes('a', 5);
      final group = await makeGroup();
      final start = await loadLearnStart(practice, language: 'spanish');
      expect(start.openGroups.map((s) => s.group.id), [group.id]);
      expect(start.openGroups.single.size, 5);
      expect(start.anythingOpen, isTrue);
      expect(start.nextUnlockTime, isNull);
    });

    test('with nothing open, the soonest unlock time is given', () async {
      await addMistakes('a', 10);
      final first = await makeGroup();
      final second = await makeGroup();
      await setUnlock(first.id, DateTime(2026, 12, 8, 9));
      await setUnlock(second.id, DateTime(2026, 12, 6, 9));
      final start = await loadLearnStart(practice, language: 'spanish');
      expect(start.openGroups, isEmpty);
      expect(start.waitingGroups, hasLength(2));
      expect(start.anythingOpen, isFalse);
      expect(start.nextUnlockTime, DateTime(2026, 12, 6, 9));
    });

    test('a playable revision group counts as open, so no unlock time is '
        'given', () async {
      await addMistakes('a', 5);
      final group = await makeGroup();
      await setUnlock(group.id, DateTime(2026, 12, 8, 9));
      await addRevision(2, 5);
      final start = await loadLearnStart(practice, language: 'spanish');
      expect(start.revisionGroups.single.isPlayable, isTrue);
      expect(start.anythingOpen, isTrue);
      expect(start.nextUnlockTime, isNull);
    });

    test(
      'a revision group under 5 is listed with its count, not playable',
      () async {
        await addRevision(3, 2);
        final start = await loadLearnStart(practice, language: 'spanish');
        final revision = start.revisionGroups.single;
        expect(revision.stage, 3);
        expect(revision.count, 2);
        expect(revision.isPlayable, isFalse);
        expect(start.anythingOpen, isFalse);
      },
    );
  });

  group('names', () {
    test('stages are "Stage n", and consolidation is "Final round"', () {
      expect(practiceStageName(1), 'Stage 1');
      expect(practiceStageName(6), 'Stage 6');
      expect(practiceStageName(7), 'Final round');
    });

    test('a group of one kind names its category and subcategory', () async {
      await addMistakes('a', 5);
      final group = await makeGroup();
      expect(practiceGroupKindName(group), 'Grammar');
    });
  });

  group('TestReviewFirstImport', () {
    TestReviewFirstImport importer({String? csv, String? feedback}) =>
        TestReviewFirstImport(
          database,
          loadTestReview: () async => csv,
          loadFeedback: () async => feedback,
        );

    test('without the file, nothing runs and nothing is remembered', () async {
      expect(await importer().runIfDue(), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(TestReviewFirstImport.keyDone), isNull);
    });

    test('with the file, the mistakes come across with a note, the run is '
        'remembered and their questions are built', () async {
      final note = await importer(csv: _csv).runIfDue();
      expect(note, contains('2 mistakes imported from Test Review.'));
      expect(note, contains('1 row could not be read:'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(TestReviewFirstImport.keyDone), isTrue);
      final store = PracticeQuestionStore(database);
      expect(await store.hasQuestions('FB-0001'), isTrue);
      expect(await store.hasQuestions('FB-0002'), isTrue);
    });

    test('it runs once only', () async {
      expect(await importer(csv: _csv).runIfDue(), isNotNull);
      expect(await importer(csv: _csv).runIfDue(), isNull);
      final items = await database.select(database.practiceItems).get();
      expect(items, hasLength(2));
    });

    test(
      'a file that cannot be used says why and is tried again next time',
      () async {
        const bad = 'Item ID,Stage\nFB-0001,2';
        final note = await importer(csv: bad).runIfDue();
        expect(note, startsWith('Nothing was imported.'));
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(TestReviewFirstImport.keyDone), isNull);
        expect(await importer(csv: _csv).runIfDue(), isNotNull);
      },
    );
  });
}
