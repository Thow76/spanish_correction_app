// Offline tests for the games' start screen in Learn (slice L, build step
// L.1). The practice database is held in memory with a fixed clock, the
// Test Review file is handed in as text, and the reminder uses a pretend
// phone: nothing is written to disk and nothing is sent anywhere.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/games_preview_screen.dart';
import 'package:spanish_correction_app/features/learn/presentation/learn_screen.dart';
import 'package:spanish_correction_app/features/learn/presentation/make_group_screen.dart';
import 'package:spanish_correction_app/features/practice/application/guided_practice.dart';
import 'package:spanish_correction_app/features/practice/application/practice_reminders.dart';
import 'package:spanish_correction_app/features/practice/application/test_review_first_import.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_reminder_plan.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';

import '../../practice/practice_reminder_test_support.dart';

const _csv =
    'Item ID,Original Phrase,Corrected Phrase,Stage\n'
    'FB-0001,Estoy pensando de cambiar de trabajo.,'
    'Estoy pensando en cambiar de trabajo.,2\n'
    'FB-0002,,Tengo que irme.,1\n';

void main() {
  late PracticeDatabase database;
  late GuidedPractice practice;
  var written = 0;

  setUp(() {
    written = 0;
    database = PracticeDatabase(
      NativeDatabase.memory(),
      clock: () => DateTime(2026, 12, 5, 10),
    );
    practice = GuidedPractice(database);
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() => database.close());

  Future<void> addMistakes(String prefix, int count) async {
    for (var i = 1; i <= count; i++) {
      await database
          .into(database.practiceItems)
          .insert(
            PracticeItemsCompanion.insert(
              id: Value('$prefix$i'),
              createdAt: Value(
                DateTime(2026, 11, 1).add(Duration(minutes: written++)),
              ),
              language: 'spanish',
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

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
  }

  TestReviewFirstImport noFile() => TestReviewFirstImport(
    database,
    loadTestReview: () async => null,
    loadFeedback: () async => null,
  );

  Future<void> open(
    WidgetTester tester, {
    TestReviewFirstImport? firstImport,
    PracticeReminders? reminders,
  }) async {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LearnScreen(
            database: database,
            language: Language.spanish,
            firstImport: firstImport ?? noFile(),
            practiceReminders: reminders,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('with no saved mistakes, Learn says how to save some', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Aprender'), findsOneWidget);
    expect(find.byKey(const ValueKey('learn-no-mistakes')), findsOneWidget);
    expect(find.textContaining('History'), findsOneWidget);
    expect(find.textContaining('Check a phrase'), findsOneWidget);
    expect(find.byKey(const ValueKey('learn-free-play')), findsNothing);
  });

  testWidgets('Traducir frases is gone', (tester) async {
    await tester.runAsync(() => addMistakes('a', 5));
    await open(tester);
    expect(find.text('Traducir frases'), findsNothing);
    expect(find.byKey(const ValueKey('learn-make-group')), findsOneWidget);
    expect(find.byKey(const ValueKey('learn-free-play')), findsOneWidget);
  });

  testWidgets('an open group shows its stage, size and kind', (tester) async {
    late PracticeGroup group;
    await tester.runAsync(() async {
      await addMistakes('a', 5);
      group = await makeGroup();
    });
    await open(tester);
    expect(find.byKey(ValueKey('learn-group-${group.id}')), findsOneWidget);
    expect(find.text('Stage 1 · 5 mistakes'), findsOneWidget);
    expect(find.text('Grammar'), findsOneWidget);
    expect(find.byKey(const ValueKey('learn-nothing-open')), findsNothing);
  });

  testWidgets('with no group, Learn says to make one', (tester) async {
    await tester.runAsync(() => addMistakes('a', 3));
    await open(tester);
    expect(
      find.text('No group is open. Make a group to start practising.'),
      findsOneWidget,
    );
  });

  testWidgets('with nothing open, Learn says when the next group opens', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await addMistakes('a', 5);
      final group = await makeGroup();
      await (database.update(
        database.practiceGroups,
      )..where((t) => t.id.equals(group.id))).write(
        PracticeGroupsCompanion(unlocksAt: Value(DateTime(2026, 12, 7, 9, 30))),
      );
    });
    await open(tester);
    final line = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('learn-nothing-open')),
        matching: find.byType(Text),
      ),
    );
    expect(line.data, startsWith('Nothing is open just now.'));
    expect(line.data, contains('Dec 7'));
    expect(line.data, contains('9:30'));
    expect(find.text('Stage 1 · 5 mistakes'), findsNothing);
  });

  testWidgets('a revision group shows its count and whether it can be '
      'played', (tester) async {
    await tester.runAsync(() async {
      await addMistakes('r', 3);
      await database
          .into(database.practiceGroups)
          .insert(
            PracticeGroupsCompanion.insert(
              id: const Value('rev2'),
              language: 'spanish',
              kind: PracticeGroupKind.mixed,
              isRevision: const Value(true),
              stage: const Value(2),
            ),
          );
      for (var i = 1; i <= 3; i++) {
        await database
            .into(database.practiceGroupItems)
            .insert(
              PracticeGroupItemsCompanion.insert(
                groupId: 'rev2',
                itemId: 'r$i',
              ),
            );
      }
    });
    await open(tester);
    expect(find.byKey(const ValueKey('learn-revision-2')), findsOneWidget);
    expect(find.text('Revision · Stage 2'), findsOneWidget);
    expect(find.text('3 of 5 · not ready yet'), findsOneWidget);
  });

  testWidgets('tapping a group opens the games preview on it; Free play '
      'says it comes later', (tester) async {
    late PracticeGroup group;
    await tester.runAsync(() async {
      await addMistakes('a', 5);
      group = await makeGroup();
    });
    await open(tester);

    await tester.tap(find.byKey(const ValueKey('learn-free-play')));
    await tester.pump();
    expect(find.text(playingComesLaterMessage), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('learn-group-${group.id}')));
    await settle(tester);
    expect(find.byType(GamesPreviewScreen), findsOneWidget);
    final preview = tester.widget<GamesPreviewScreen>(
      find.byType(GamesPreviewScreen),
    );
    expect(preview.groupId, group.id);
  });

  testWidgets('a group made from Make a group appears on return, and the '
      'reminder is set again', (tester) async {
    var reads = 0;
    final reminders = PracticeReminders(
      notifier: PretendPracticeReminderNotifier(),
      readGroups: () async {
        reads++;
        return const PracticeGroupTimes();
      },
      now: () => DateTime(2026, 12, 5, 10),
    );
    await tester.runAsync(() => addMistakes('a', 5));
    await open(tester, reminders: reminders);

    await tester.tap(find.byKey(const ValueKey('learn-make-group')));
    await settle(tester);
    expect(find.byType(MakeGroupScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('make-group-category-Grammar')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('make-group-count-5')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('make-group-store')));
    await settle(tester);
    expect(reads, 1);

    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(find.byType(MakeGroupScreen), findsNothing);
    expect(find.text('Stage 1 · 5 mistakes'), findsOneWidget);
  });

  testWidgets('the first time Learn opens, the import runs once with a note', (
    tester,
  ) async {
    TestReviewFirstImport withFile() => TestReviewFirstImport(
      database,
      loadTestReview: () async => _csv,
      loadFeedback: () async => null,
    );
    await open(tester, firstImport: withFile());

    expect(find.byKey(const ValueKey('learn-import-note')), findsOneWidget);
    expect(
      find.textContaining('1 mistake imported from Test Review.'),
      findsOneWidget,
    );
    expect(find.textContaining('1 row could not be read:'), findsOneWidget);
    // The imported mistake counts as saved.
    expect(find.byKey(const ValueKey('learn-no-mistakes')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('learn-import-note-close')));
    await tester.pump();
    expect(find.byKey(const ValueKey('learn-import-note')), findsNothing);

    // Opening Learn again does not run it again.
    await tester.pumpWidget(const SizedBox());
    await open(tester, firstImport: withFile());
    expect(find.byKey(const ValueKey('learn-import-note')), findsNothing);
  });
}
