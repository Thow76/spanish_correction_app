// Offline tests for the Fill the gap screen (slice L, step L.3).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/fill_gap_screen.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';

import 'games_test_support.dart';

void main() {
  final question = built(tengoQue, GameType.fillGap);
  const right = 'Tengo que ir al médico mañana.';

  Future<GameLog> open(WidgetTester tester) async {
    final log = GameLog();
    await pumpGame(
      tester,
      FillGapScreen(
        question: question,
        current: 1,
        total: 3,
        onNext: () => log.nexts++,
        onChecked: log.outcomes.add,
      ),
    );
    return log;
  }

  testWidgets('shows the round count, the category chip and the gap', (
    tester,
  ) async {
    await open(tester);
    expectFrame(tester, count: 'Question 1 of 3');
    expect(find.text('Type the missing word'), findsOneWidget);
    expect(allText(tester), contains('Tengo '));
    expect(allText(tester), contains(' ir al médico mañana.'));
  });

  testWidgets('the answer is not shown before Check', (tester) async {
    await open(tester);
    expect(allText(tester), isNot(contains(right)));
    expect(shownRightAnswer(tester), isNull);
    expect(buttonEnabled(tester), isFalse);
  });

  testWidgets('a right answer says Correct and fills the gap', (tester) async {
    final log = await open(tester);
    await tester.enterText(
      find.byKey(const ValueKey('game-answer-field')),
      'Que',
    );
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Correct'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isTrue);
    await tapButton(tester);
    expect(log.nexts, 1);
  });

  testWidgets('a wrong answer says Not quite and gives the answer', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.enterText(
      find.byKey(const ValueKey('game-answer-field')),
      'de',
    );
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Not quite'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isFalse);
    expect(log.outcomes.single.answer, 'de');
  });

  testWidgets('the empty gap is a slot that can be seen, and a new example '
      'is labelled on the card, not in the sentence', (tester) async {
    final q = Question(
      id: 'N-s2',
      game: GameType.fillGap,
      category: 'Subjunctive',
      type: QuestionType.grammar,
      prompt: '(new example) Mi médico me recomienda que ___ más.',
      answers: const ['duerma'],
      options: const ['duerma', 'duermo', 'dormir'],
    );
    await pumpGame(
      tester,
      FillGapScreen(question: q, current: 1, total: 1, onNext: () {}),
    );

    final slot = find.byKey(const ValueKey('game-gap-slot'));
    expect(slot, findsOneWidget);
    expect(tester.getSize(slot).width, greaterThanOrEqualTo(56));
    expect(find.text('New example'), findsOneWidget);
    expect(allText(tester), isNot(contains('(new example)')));
    expect(allText(tester), contains('Mi médico me recomienda que '));

    // The picked option shows in the gap.
    await tester.tap(find.byKey(const ValueKey('game-option-duermo')));
    await tester.pump();
    expect(
      find.descendant(of: slot, matching: find.text('duermo')),
      findsOneWidget,
    );
    await tapButton(tester);
    expect(shownRightAnswer(tester), 'Mi médico me recomienda que duerma más.');
  });
}
