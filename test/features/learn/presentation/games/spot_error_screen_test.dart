// Offline tests for the Spot the error screen (slice L, step L.3).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/spot_error_screen.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_parser.dart';

import 'games_test_support.dart';

void main() {
  final question = built(voyA, GameType.spotError);
  const right = 'Voy a la playa.';
  final field = find.byKey(const ValueKey('game-answer-field'));

  Future<GameLog> open(WidgetTester tester) async {
    final log = GameLog();
    await pumpGame(
      tester,
      SpotErrorScreen(
        question: question,
        current: 4,
        total: 6,
        onNext: () => log.nexts++,
        onChecked: log.outcomes.add,
      ),
    );
    return log;
  }

  testWidgets('shows the round count, the chip and the sentence', (
    tester,
  ) async {
    await open(tester);
    expectFrame(tester, count: 'Question 4 of 6');
    expect(find.text('Spot the error'), findsOneWidget);
    expect(find.text('Is this sentence correct?'), findsOneWidget);
    expect(find.text('Voy en la playa.'), findsOneWidget);
  });

  testWidgets('the answer is not shown before Check', (tester) async {
    await open(tester);
    expect(allText(tester), isNot(contains(right)));
    expect(buttonEnabled(tester), isFalse);
    await tester.tap(find.byKey(const ValueKey('game-spot-needs-fixing')));
    await tester.pump();
    // The sentence becomes the field, still as written.
    expect(
      tester.widget<TextField>(field).controller!.text,
      'Voy en la playa.',
    );
    expect(shownRightAnswer(tester), isNull);
    expect(buttonEnabled(tester), isFalse);
  });

  testWidgets('needs fixing, fixed right: Correct', (tester) async {
    final log = await open(tester);
    await tester.tap(find.byKey(const ValueKey('game-spot-needs-fixing')));
    await tester.pump();
    await tester.enterText(field, 'Voy a la playa');
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Correct'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isTrue);
  });

  testWidgets('saying it is correct is wrong here', (tester) async {
    final log = await open(tester);
    await tester.tap(find.byKey(const ValueKey('game-spot-correct')));
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Not quite'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isFalse);
    await tapButton(tester);
    expect(log.nexts, 1);
  });

  testWidgets('no hint offered when the question has none', (tester) async {
    final noHint = questionFromJson({...question.toJson()}..remove('hint'));
    await pumpGame(
      tester,
      SpotErrorScreen(question: noHint, current: 4, total: 6, onNext: () {}),
    );
    expect(find.byKey(const ValueKey('game-spot-show-hint')), findsNothing);
  });

  testWidgets('the learner can ask for the hint; a right answer after it '
      'is flagged as hinted', (tester) async {
    final hinted = questionFromJson({
      ...question.toJson(),
      'hint': 'Which little word goes after ir?',
    });
    final log = GameLog();
    await pumpGame(
      tester,
      SpotErrorScreen(
        question: hinted,
        current: 4,
        total: 6,
        onNext: () => log.nexts++,
        onChecked: log.outcomes.add,
      ),
    );
    expect(find.byKey(const ValueKey('game-spot-hint')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('game-spot-show-hint')));
    await tester.pump();
    expect(find.text('Hint: Which little word goes after ir?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-spot-needs-fixing')));
    await tester.pump();
    await tester.enterText(field, 'Voy a la playa.');
    await tester.pump();
    await tapButton(tester);
    expect(log.outcomes.single.correct, isTrue);
    expect(log.outcomes.single.hinted, isTrue);
  });
}
