// Offline tests for the Fill the gap screen (slice L, step L.3).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/fill_gap_screen.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_parser.dart';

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
      'que',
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

  testWidgets('typed: one slot per word of the answer, each as wide as '
      'its word; typing fills them word by word', (tester) async {
    final phrase = questionFromJson(
      {
        ...question.toJson(),
        'prompt': 'Al final, ___ en la fiesta.',
        'answers': ['nos lo pasamos genial'],
      }..remove('options'),
    );
    await pumpGame(
      tester,
      FillGapScreen(question: phrase, current: 1, total: 1, onNext: () {}),
    );
    final slots = [
      find.byKey(const ValueKey('game-gap-slot')),
      for (var i = 1; i < 4; i++) find.byKey(ValueKey('game-gap-slot-$i')),
    ];
    for (final slot in slots) {
      expect(slot, findsOneWidget);
    }
    expect(find.byKey(const ValueKey('game-gap-slot-4')), findsNothing);
    final widths = [for (final slot in slots) tester.getSize(slot).width];
    // "lo" is shorter than "pasamos".
    expect(widths[1], lessThan(widths[2]));
    expect(allText(tester), isNot(contains('genial')));

    await tester.enterText(
      find.byKey(const ValueKey('game-answer-field')),
      'nos la',
    );
    await tester.pump();
    expect(
      find.descendant(of: slots[1], matching: find.text('la')),
      findsOneWidget,
    );
  });

  testWidgets('typed: a wrong first try shows the hint and gives a second '
      'try; right then is flagged as hinted', (tester) async {
    final hinted = questionFromJson(
      {
        ...question.toJson(),
        'prompt': 'Al final, ___ en la fiesta.',
        'answers': ['nos lo pasamos genial'],
        'hint': 'In English: we had a great time',
      }..remove('options'),
    );
    final log = GameLog();
    await pumpGame(
      tester,
      FillGapScreen(
        question: hinted,
        current: 1,
        total: 1,
        onNext: () => log.nexts++,
        onChecked: log.outcomes.add,
      ),
    );
    final answerField = find.byKey(const ValueKey('game-answer-field'));
    expect(find.byKey(const ValueKey('game-gap-hint')), findsNothing);
    await tester.enterText(answerField, 'nos la pasamos bien');
    await tester.pump();
    await tapButton(tester);
    expect(
      find.text('Not quite. Hint: In English: we had a great time'),
      findsOneWidget,
    );
    expect(log.outcomes, isEmpty);
    expect(allText(tester), isNot(contains('genial')));
    // The same answer again cannot be checked.
    expect(buttonEnabled(tester), isFalse);
    await tester.enterText(answerField, 'nos lo pasamos genial');
    await tester.pump();
    await tapButton(tester);
    expect(log.outcomes.single.correct, isTrue);
    expect(log.outcomes.single.hinted, isTrue);
  });
}
