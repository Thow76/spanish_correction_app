// Offline tests for the Repair screen (slice L, step L.3).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/repair_screen.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';

import 'games_test_support.dart';

void main() {
  final question = built(voyA, GameType.repair);
  const right = 'Voy a la playa.';
  final field = find.byKey(const ValueKey('game-answer-field'));

  Future<GameLog> open(WidgetTester tester) async {
    final log = GameLog();
    await pumpGame(
      tester,
      RepairScreen(
        question: question,
        current: 3,
        total: 4,
        onNext: () => log.nexts++,
        onChecked: log.outcomes.add,
      ),
    );
    return log;
  }

  testWidgets('shows the round count, the chip, the prompt and the focus', (
    tester,
  ) async {
    await open(tester);
    expectFrame(tester, count: 'Question 3 of 4');
    expect(find.text('Repair the sentence'), findsOneWidget);
    expect(find.text('Focus: Prepositions'), findsOneWidget);
    // The field starts with the sentence as written.
    expect(
      tester.widget<TextField>(field).controller!.text,
      'Voy en la playa.',
    );
  });

  testWidgets('the answer is not shown before Check', (tester) async {
    await open(tester);
    expect(allText(tester), isNot(contains(right)));
    expect(shownRightAnswer(tester), isNull);
    expect(find.byKey(const ValueKey('game-repair-hint')), findsNothing);
    // Check waits until the sentence has been changed.
    expect(buttonEnabled(tester), isFalse);
  });

  testWidgets('a right repair says Correct; typing only the part is enough', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.enterText(field, 'a');
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Correct'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isTrue);
    expect(log.outcomes.single.hinted, isFalse);
  });

  testWidgets('a wrong first try shows the hint and allows a second try', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.enterText(field, 'Voy de la playa.');
    await tester.pump();
    await tapButton(tester);

    expect(find.byKey(const ValueKey('game-repair-hint')), findsOneWidget);
    expect(find.text('Not quite. Hint: ir a + place'), findsOneWidget);
    expect(shownRightAnswer(tester), isNull);
    expect(log.outcomes, isEmpty);
    // The same try again cannot be checked.
    expect(buttonEnabled(tester), isFalse);

    await tester.enterText(field, 'Voy a la playa.');
    await tester.pump();
    await tapButton(tester);
    expect(find.text('Right with a hint'), findsOneWidget);
    expect(log.outcomes.single.correct, isTrue);
    expect(log.outcomes.single.hinted, isTrue);
  });

  testWidgets('two wrong tries say Not quite and give the answer', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.enterText(field, 'Voy de la playa.');
    await tester.pump();
    await tapButton(tester);
    await tester.enterText(field, 'Voy por la playa.');
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Not quite'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isFalse);
    expect(buttonLabel(tester), 'Next question');
  });
}
