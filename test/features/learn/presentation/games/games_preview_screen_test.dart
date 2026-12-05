// Offline tests for the games preview and its way in from the Make a group
// screen (slice L, step L.3). The practice database is held in memory.
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/game_frame.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/games_preview_screen.dart';
import 'package:spanish_correction_app/features/learn/presentation/make_group_screen.dart';
import 'package:spanish_correction_app/features/practice/application/games_preview.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';

import '../../../practice/games_preview_test_support.dart';

void main() {
  late PracticeDatabase database;

  setUp(() => database = previewDatabase());
  tearDown(() => database.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
  }

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<String> group(WidgetTester tester) async =>
      (await tester.runAsync(() => addPreviewGroup(database)))!;

  testWidgets('the preview says it changes nothing, then plays every '
      'question with the round count', (tester) async {
    tallView(tester);
    final groupId = await group(tester);
    final total = (await tester.runAsync(
      () => previewQuestionsForGroup(database, groupId),
    ))!.length;

    await tester.pumpWidget(
      MaterialApp(
        home: GamesPreviewScreen(
          database: database,
          groupId: groupId,
          random: Random(1),
        ),
      ),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('preview-note')), findsOneWidget);
    expect(find.text(GamesPreviewScreen.previewNote), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('preview-start')));
    await tester.pump();
    expect(find.text('Choose a correction'), findsOneWidget);
    expect(find.text('Question 1 of $total'), findsOneWidget);

    // Answer the first question and move on.
    await tester.tap(find.byType(OptionTile).first);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('game-button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('game-result')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-button')));
    await tester.pump();
    expect(find.text('Question 2 of $total'), findsOneWidget);
    expect(find.byKey(const ValueKey('game-result')), findsNothing);
  });

  testWidgets('answering in the preview stores nothing and moves nothing', (
    tester,
  ) async {
    tallView(tester);
    final groupId = await group(tester);
    final before = (await tester.runAsync(() => previewSnapshot(database)))!;

    await tester.pumpWidget(
      MaterialApp(
        home: GamesPreviewScreen(
          database: database,
          groupId: groupId,
          random: Random(1),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('preview-start')));
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byType(OptionTile).first);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('game-button')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('game-button')));
      await tester.pump();
    }
    await settle(tester);

    expect((await tester.runAsync(() => previewSnapshot(database)))!, before);
  });

  testWidgets('a group with no questions says so', (tester) async {
    tallView(tester);
    final groupId = await group(tester);
    await tester.runAsync(
      () => database.delete(database.practiceQuestions).go(),
    );
    // With the stored questions gone a Matching round could still be made;
    // make the sentences equal so that not even that can be built.
    await tester.runAsync(
      () => database
          .update(database.practiceItems)
          .write(
            const PracticeItemsCompanion(
              correctedSentence: Value('Igual.'),
              originalSentence: Value('Igual.'),
            ),
          ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GamesPreviewScreen(database: database, groupId: groupId),
      ),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('preview-none')), findsOneWidget);
  });

  testWidgets('each group on Make a group has a Try the games button that '
      'opens the preview', (tester) async {
    tallView(tester);
    final groupId = await group(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: MakeGroupScreen(database: database, language: Language.spanish),
      ),
    );
    await settle(tester);

    final button = find.byKey(ValueKey('make-group-try-$groupId'));
    expect(button, findsOneWidget);
    expect(find.textContaining('preview, changes nothing'), findsOneWidget);
    await tester.tap(button);
    await settle(tester);
    await tester.pumpAndSettle();
    expect(find.byType(GamesPreviewScreen), findsOneWidget);
    expect(find.text('Try the games'), findsOneWidget);
  });
}
