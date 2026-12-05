// Offline tests for the Choose a correction screen (slice L, step L.3).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/choose_correction_screen.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';

import 'games_test_support.dart';

void main() {
  final question = built(voyA, GameType.chooseCorrection);
  const right = 'Voy a la playa.';

  Future<GameLog> open(WidgetTester tester, {int current = 2}) async {
    final log = GameLog();
    await pumpGame(
      tester,
      ChooseCorrectionScreen(
        question: question,
        current: current,
        total: 5,
        onNext: () => log.nexts++,
        onChecked: log.outcomes.add,
      ),
    );
    return log;
  }

  testWidgets('shows the round count, the category chip and the prompt', (
    tester,
  ) async {
    await open(tester);
    expectFrame(tester, count: 'Question 2 of 5');
    expect(find.text('Choose a correction'), findsOneWidget);
    expect(find.byKey(const ValueKey('game-prompt-card')), findsOneWidget);
    expect(allText(tester), contains('Voy'));
    expect(allText(tester), contains('la playa.'));
  });

  testWidgets('the answer is not shown before Check', (tester) async {
    await open(tester);
    expect(shownRightAnswer(tester), isNull);
    expect(allText(tester), isNot(contains(right)));
    expect(buttonLabel(tester), 'Check');
    expect(buttonEnabled(tester), isFalse);

    await tester.tap(find.byKey(const ValueKey('game-option-a')));
    await tester.pump();
    expect(shownRightAnswer(tester), isNull);
    expect(find.byKey(const ValueKey('game-result')), findsNothing);
    expect(buttonEnabled(tester), isTrue);
  });

  testWidgets('a right choice says Correct and gives the answer', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.tap(find.byKey(const ValueKey('game-option-a')));
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Correct'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isTrue);
    expect(log.outcomes.single.answer, 'a');
    expect(buttonLabel(tester), 'Next question');

    await tapButton(tester);
    expect(log.nexts, 1);
  });

  testWidgets('a wrong choice says Not quite and gives the answer', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.tap(find.byKey(const ValueKey('game-option-en')));
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Not quite'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isFalse);
  });

  testWidgets('the last question offers Finish', (tester) async {
    await open(tester, current: 5);
    await tester.tap(find.byKey(const ValueKey('game-option-a')));
    await tester.pump();
    await tapButton(tester);
    expect(buttonLabel(tester), 'Finish');
  });
}
