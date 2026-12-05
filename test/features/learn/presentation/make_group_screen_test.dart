// Offline tests for the Make a group screen (slice L, build step L.2). The
// practice database is held in memory and its clock is fixed: nothing is
// written to disk and nothing is sent anywhere.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/learn/presentation/make_group_screen.dart';
import 'package:spanish_correction_app/features/practice/application/guided_practice.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';

void main() {
  late PracticeDatabase database;
  late GuidedPractice practice;
  var written = 0;

  setUp(() {
    written = 0;
    database = PracticeDatabase(
      NativeDatabase.memory(),
      clock: () => DateTime(2026, 12, 3, 18),
    );
    practice = GuidedPractice(database);
  });

  tearDown(() => database.close());

  Future<void> addMistakes(
    String prefix,
    int count, {
    String category = PracticeCategory.grammar,
    PracticeSubcategory? subcategory = PracticeSubcategory.prepositions,
    int ladderStage = 0,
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
              category: category,
              subcategory: Value(subcategory),
              inputMode: PracticeInputMode.typed,
              ladderStage: Value(ladderStage),
            ),
          );
    }
  }

  Future<void> open(WidgetTester tester) async {
    // A tall screen, so that everything is built and can be tapped.
    tester.view.physicalSize = const Size(390, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MakeGroupScreen(database: database, language: Language.spanish),
      ),
    );
    await settle(tester);
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  Future<List<GuidedGroupSummary>> groups(WidgetTester tester) async =>
      (await tester.runAsync(() => practice.guidedGroups()))!;

  testWidgets('with nothing saved, the screen says how to save mistakes', (
    tester,
  ) async {
    await open(tester);

    expect(
      find.byKey(const ValueKey('make-group-nothing-waiting')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('make-group-store')), findsNothing);
  });

  testWidgets('a group of 5 by subcategory is stored and listed', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await addMistakes('p', 6);
      await addMistakes('a', 3, subcategory: PracticeSubcategory.agreement);
    });
    await open(tester);

    await tapKey(tester, 'make-group-by-subcategory');
    expect(find.text('Grammar: Prepositions (6)'), findsOneWidget);
    expect(find.text('Grammar: Agreement (3)'), findsOneWidget);

    await tapKey(tester, 'make-group-subcategory-prepositions');
    // Six are waiting: 5, 10 and 15 are always offered (G6, changed 5
    // December 2026: each is the most a group holds).
    expect(find.byKey(const ValueKey('make-group-count-5')), findsOneWidget);
    expect(find.byKey(const ValueKey('make-group-count-10')), findsOneWidget);
    expect(find.byKey(const ValueKey('make-group-count-15')), findsOneWidget);

    await tapKey(tester, 'make-group-count-5');
    await tapKey(tester, 'make-group-store');

    final stored = await groups(tester);
    expect(stored, hasLength(1));
    expect(stored.single.size, 5);
    expect(stored.single.group.kind, PracticeGroupKind.oneKind);
    expect(stored.single.group.subcategory, PracticeSubcategory.prepositions);
    expect(
      find.text('Stage 1 · 5 mistakes · Grammar: Prepositions'),
      findsOneWidget,
    );
    expect(find.text('Open'), findsOneWidget);
    expect(find.byKey(const ValueKey('make-group-notice')), findsOneWidget);
    // Four mistakes are left waiting.
    expect(find.textContaining('4 mistakes are waiting'), findsOneWidget);
  });

  testWidgets('3 waiting with 5 chosen: the screen says so and stores a '
      'group of 3', (tester) async {
    await tester.runAsync(() => addMistakes('p', 3));
    await open(tester);

    await tapKey(tester, 'make-group-by-subcategory');
    await tapKey(tester, 'make-group-subcategory-prepositions');
    for (final size in [5, 10, 15]) {
      expect(
        find.byKey(ValueKey('make-group-count-$size')),
        findsOneWidget,
        reason: '$size is always offered',
      );
    }

    await tapKey(tester, 'make-group-count-5');
    expect(
      find.text('3 mistakes are waiting, so this group will hold 3.'),
      findsOneWidget,
    );
    await tapKey(tester, 'make-group-store');

    final stored = await groups(tester);
    expect(stored.single.size, 3);
    expect(
      find.text('Stage 1 · 3 mistakes · Grammar: Prepositions'),
      findsOneWidget,
    );
  });

  testWidgets('7 waiting with 10 chosen make a group of 7', (tester) async {
    await tester.runAsync(() => addMistakes('g', 7));
    await open(tester);

    await tapKey(tester, 'make-group-category-Grammar');
    await tapKey(tester, 'make-group-count-10');
    expect(
      find.text('7 mistakes are waiting, so this group will hold 7.'),
      findsOneWidget,
    );
    await tapKey(tester, 'make-group-store');

    expect((await groups(tester)).single.size, 7);
  });

  testWidgets('12 waiting with 15 chosen make a group of 12', (tester) async {
    await tester.runAsync(() => addMistakes('g', 12));
    await open(tester);

    await tapKey(tester, 'make-group-category-Grammar');
    await tapKey(tester, 'make-group-count-15');
    expect(
      find.text('12 mistakes are waiting, so this group will hold 12.'),
      findsOneWidget,
    );
    await tapKey(tester, 'make-group-store');

    expect((await groups(tester)).single.size, 12);
  });

  testWidgets('12 waiting with 5 chosen make a group of 5; 7 stay waiting', (
    tester,
  ) async {
    await tester.runAsync(() => addMistakes('g', 12));
    await open(tester);

    await tapKey(tester, 'make-group-category-Grammar');
    await tapKey(tester, 'make-group-count-5');
    expect(find.byKey(const ValueKey('make-group-holds')), findsNothing);
    await tapKey(tester, 'make-group-store');

    expect((await groups(tester)).single.size, 5);
    expect(find.textContaining('7 mistakes are waiting'), findsOneWidget);
  });

  testWidgets('1 waiting with 5 chosen makes a group of 1', (tester) async {
    await tester.runAsync(() => addMistakes('g', 1));
    await open(tester);

    await tapKey(tester, 'make-group-category-Grammar');
    await tapKey(tester, 'make-group-count-5');
    expect(
      find.text('1 mistake is waiting, so this group will hold 1.'),
      findsOneWidget,
    );
    await tapKey(tester, 'make-group-store');

    expect((await groups(tester)).single.size, 1);
  });

  testWidgets('stage 1 starts as one kind; the learner can change it to '
      'mixed', (tester) async {
    await tester.runAsync(() async {
      await addMistakes('g', 4);
      await addMistakes(
        's',
        4,
        category: PracticeCategory.spelling,
        subcategory: PracticeSubcategory.letters,
      );
    });
    await open(tester);

    // One kind: a category has to be chosen. Grammar holds four, so a
    // group of 5 would hold all four.
    expect(find.byKey(const ValueKey('make-group-category-all')), findsNothing);
    await tapKey(tester, 'make-group-category-Grammar');
    await tapKey(tester, 'make-group-count-5');
    expect(find.textContaining('so this group will hold 4'), findsOneWidget);

    await tapKey(tester, 'make-group-mixed');
    await tapKey(tester, 'make-group-category-all');
    await tapKey(tester, 'make-group-count-5');
    await tapKey(tester, 'make-group-store');

    final stored = await groups(tester);
    expect(stored.single.group.kind, PracticeGroupKind.mixed);
    expect(stored.single.size, 5);
    expect(find.text('Stage 1 · 5 mistakes · Mixed'), findsOneWidget);
  });

  testWidgets('at stage 4 the choice still starts as one kind; mixed is '
      'chosen only by the learner', (tester) async {
    await tester.runAsync(() => addMistakes('g', 5, ladderStage: 4));
    await open(tester);

    // No stage-based switch to mixed: a category has to be chosen.
    expect(find.byKey(const ValueKey('make-group-category-all')), findsNothing);
    await tapKey(tester, 'make-group-category-Grammar');
    await tapKey(tester, 'make-group-count-5');
    await tapKey(tester, 'make-group-store');

    final stored = await groups(tester);
    expect(stored.single.group.kind, PracticeGroupKind.oneKind);
    expect(stored.single.group.stage, 4);
  });

  testWidgets('more than 15 in a category: the even split is offered and '
      'stored', (tester) async {
    await tester.runAsync(() => addMistakes('g', 22));
    await open(tester);

    await tapKey(tester, 'make-group-category-Grammar');
    await tapKey(tester, 'make-group-count-22');

    expect(find.text('All 22'), findsOneWidget);
    expect(
      find.textContaining('22 make 2 groups, of 11 and 11'),
      findsOneWidget,
    );
    expect(find.text('Make 2 groups'), findsOneWidget);

    await tapKey(tester, 'make-group-store');

    final stored = await groups(tester);
    expect([for (final group in stored) group.size], [11, 11]);
  });

  testWidgets('picked by hand: none chosen stores nothing; any number from '
      '1 to 15 makes one group, in the order picked', (tester) async {
    await tester.runAsync(() => addMistakes('m', 7));
    await open(tester);

    await tapKey(tester, 'make-group-by-hand');
    expect(find.textContaining('None chosen yet'), findsOneWidget);
    await tapKey(tester, 'make-group-store');
    expect(await groups(tester), isEmpty);

    for (final id in ['m7', 'm2', 'm5', 'm1', 'm3']) {
      await tapKey(tester, 'make-group-mistake-$id');
    }
    expect(find.textContaining('5 chosen. This makes one group'), findsOne);
    await tapKey(tester, 'make-group-store');

    final stored = await groups(tester);
    expect(stored.single.group.kind, PracticeGroupKind.handPicked);
    final round = (await tester.runAsync(
      () => practice.roundItems(stored.single.group.id),
    ))!;
    expect([for (final item in round) item.id], ['m7', 'm2', 'm5', 'm1', 'm3']);
    expect(find.text('Stage 1 · 5 mistakes · Picked by hand'), findsOneWidget);
    // The two left over can still be picked; the five stored cannot.
    expect(find.byKey(const ValueKey('make-group-mistake-m4')), findsOneWidget);
    expect(find.byKey(const ValueKey('make-group-mistake-m7')), findsNothing);
  });

  testWidgets('picked by hand, 1 mistake makes a group of 1', (tester) async {
    await tester.runAsync(() => addMistakes('m', 3));
    await open(tester);

    await tapKey(tester, 'make-group-by-hand');
    await tapKey(tester, 'make-group-mistake-m2');
    expect(find.textContaining('1 chosen. This makes one group'), findsOne);
    await tapKey(tester, 'make-group-store');

    final stored = await groups(tester);
    expect(stored.single.size, 1);
    expect(stored.single.group.kind, PracticeGroupKind.handPicked);
  });

  testWidgets('picked by hand, more than 15: the split is offered', (
    tester,
  ) async {
    await tester.runAsync(() => addMistakes('m', 16));
    await open(tester);

    await tapKey(tester, 'make-group-by-hand');
    for (var i = 1; i <= 16; i++) {
      await tapKey(tester, 'make-group-mistake-m$i');
    }
    expect(find.textContaining('16 make 2 groups, of 8 and 8'), findsOneWidget);
    await tapKey(tester, 'make-group-store');

    expect([for (final group in await groups(tester)) group.size], [8, 8]);
  });

  testWidgets('mistakes at two stages: the stage is chosen first', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await addMistakes('one', 5);
      await addMistakes('three', 5, ladderStage: 3);
    });
    await open(tester);

    expect(find.text('Stage 1'), findsOneWidget);
    expect(find.text('Stage 3'), findsOneWidget);

    await tapKey(tester, 'make-group-stage-3');
    await tapKey(tester, 'make-group-category-Grammar');
    await tapKey(tester, 'make-group-count-5');
    await tapKey(tester, 'make-group-store');

    final stored = await groups(tester);
    expect(stored.single.group.stage, 3);
    final round = (await tester.runAsync(
      () => practice.roundItems(stored.single.group.id),
    ))!;
    expect(round.every((item) => item.id.startsWith('three')), isTrue);
  });

  testWidgets('mistakes in another language are not offered', (tester) async {
    await tester.runAsync(() => addMistakes('pt', 6, language: 'portuguese'));
    await open(tester);

    expect(
      find.byKey(const ValueKey('make-group-nothing-waiting')),
      findsOneWidget,
    );
  });
}

/// Lets the screen's reads and writes of the in-memory database finish,
/// then draws the result.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
}
