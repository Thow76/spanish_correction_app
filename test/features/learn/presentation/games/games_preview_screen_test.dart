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
import 'package:spanish_correction_app/features/corrections/data/openai_chat_completions_client.dart';
import 'package:spanish_correction_app/features/practice/application/ai_question_writer.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/data/practice_question_store.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';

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

  testWidgets('the preview says it changes nothing, then plays only the '
      'questions of the group\'s stage, with the round count', (tester) async {
    tallView(tester);
    final groupId = await group(tester);
    final all = (await tester.runAsync(
      () => previewQuestionsForGroup(database, groupId),
    ))!;
    final total = questionsAtStage(all, LadderStage.one).length;
    expect(total, lessThan(all.length));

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
    expect(find.textContaining('This group is at Stage 1'), findsOneWidget);
    expect(
      find.text('$total questions: Stage 1 · Choose a correction.'),
      findsOneWidget,
    );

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

  testWidgets('another stage can be picked and played on its own', (
    tester,
  ) async {
    tallView(tester);
    final groupId = await group(tester);
    final all = (await tester.runAsync(
      () => previewQuestionsForGroup(database, groupId),
    ))!;
    final repairs = questionsAtStage(all, LadderStage.three).length;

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
    await tester.tap(find.byKey(const ValueKey('preview-stage-3')));
    await tester.pump();
    expect(
      find.text('$repairs questions: Stage 3 · Repair the sentence.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('preview-start')));
    await tester.pump();
    expect(find.text('Question 1 of $repairs'), findsOneWidget);
    expect(find.text('Repair the sentence'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-close')));
    await settle(tester);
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

    // The five Stage 1 questions are done: the end offers another stage.
    expect(find.byKey(const ValueKey('preview-finished')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('preview-another-stage')));
    await tester.pump();
    expect(find.byKey(const ValueKey('preview-start')), findsOneWidget);

    expect((await tester.runAsync(() => previewSnapshot(database)))!, before);
  });

  testWidgets('with the AI writing the questions, a failed call is shown '
      'with its reason and no old question is played', (tester) async {
    tallView(tester);
    final groupId = await group(tester);
    PracticeQuestionStore(
      database,
      writer: AiQuestionWriter(
        model: 'gpt-5.5',
        call:
            ({
              required model,
              required systemPrompt,
              required messages,
              stageLabel = '',
              responseFormat,
              responseTimeout = Duration.zero,
            }) async => throw const ChatCompletionsException('no connection'),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: GamesPreviewScreen(database: database, groupId: groupId),
      ),
    );
    await settle(tester);
    await settle(tester);
    expect(
      find.byKey(const ValueKey('preview-writing-problem')),
      findsOneWidget,
    );
    expect(find.textContaining('no connection'), findsOneWidget);
    expect(find.byKey(const ValueKey('preview-writing-retry')), findsOneWidget);
    expect(find.byKey(const ValueKey('preview-none')), findsOneWidget);
    expect(find.byKey(const ValueKey('preview-start')), findsNothing);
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
