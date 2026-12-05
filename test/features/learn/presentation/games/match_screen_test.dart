// Offline tests for the Matching screen (slice L, step L.3).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/match_screen.dart';
import 'package:spanish_correction_app/features/practice/domain/game_play.dart';

import 'games_test_support.dart';

void main() {
  final question = matchQuestion();

  Future<GameLog> open(WidgetTester tester) async {
    final log = GameLog();
    await pumpGame(
      tester,
      MatchScreen(
        question: question,
        current: 7,
        total: 7,
        onNext: () => log.nexts++,
        onChecked: log.outcomes.add,
        random: Random(2),
      ),
    );
    return log;
  }

  final rights = shuffledMatchRights(question, Random(2));

  Future<void> pair(WidgetTester tester, int left, String right) async {
    await tester.tap(find.byKey(ValueKey('game-match-left-$left')));
    await tester.pump();
    await tester.tap(
      find.byKey(ValueKey('game-match-right-${rights.indexOf(right)}')),
    );
    await tester.pump();
  }

  Future<void> matchAll(WidgetTester tester) async {
    for (var i = 0; i < question.pairs.length; i++) {
      await pair(tester, i, question.pairs[i].right);
    }
  }

  testWidgets('shows the round count, the chip and both columns', (
    tester,
  ) async {
    await open(tester);
    expectFrame(tester, count: 'Question 7 of 7');
    expect(find.text('Matching'), findsOneWidget);
    for (final p in question.pairs) {
      // "en" is a right-hand word of one pair and a left of another.
      expect(find.text(p.left), findsWidgets);
      expect(find.text(p.right), findsWidgets);
    }
  });

  testWidgets('no answer is shown before every pair is matched', (
    tester,
  ) async {
    final log = await open(tester);
    expect(shownRightAnswer(tester), isNull);
    expect(buttonEnabled(tester), isFalse);
    await pair(tester, 0, question.pairs[0].right);
    expect(shownRightAnswer(tester), isNull);
    expect(log.outcomes, isEmpty);
    expect(buttonEnabled(tester), isFalse);
  });

  testWidgets('every pair right first time: Correct', (tester) async {
    final log = await open(tester);
    await matchAll(tester);

    expect(find.text('Correct'), findsOneWidget);
    expect(shownRightAnswer(tester), correctAnswerText(question));
    expect(log.outcomes.single.correct, isTrue);
    expect(buttonLabel(tester), 'Finish');
    await tapButton(tester);
    expect(log.nexts, 1);
  });

  testWidgets('one wrong pairing on the way: Not quite', (tester) async {
    final log = await open(tester);
    await pair(tester, 0, question.pairs[1].right);
    expect(log.outcomes, isEmpty);
    await matchAll(tester);

    expect(find.text('Not quite'), findsOneWidget);
    expect(shownRightAnswer(tester), correctAnswerText(question));
    expect(log.outcomes.single.correct, isFalse);
  });
}
