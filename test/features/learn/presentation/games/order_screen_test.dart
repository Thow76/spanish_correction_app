// Offline tests for the Sentence ordering screen (slice L, step L.3).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/order_screen.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_builder.dart';

import 'games_test_support.dart';

void main() {
  final question = built(voyA, GameType.order);
  const right = 'Voy a la playa.';

  Future<GameLog> open(WidgetTester tester) async {
    final log = GameLog();
    await pumpGame(
      tester,
      OrderScreen(
        question: question,
        current: 5,
        total: 7,
        onNext: () => log.nexts++,
        onChecked: log.outcomes.add,
        random: Random(3),
      ),
    );
    return log;
  }

  /// The words in the order the screen shows them (the same seed).
  List<String> shown() => shuffledOrderWords(question, Random(3));

  /// Taps the words so that they read [sentence].
  Future<void> place(WidgetTester tester, List<String> sentence) async {
    final words = shown();
    final used = <int>{};
    for (final word in sentence) {
      final i = [
        for (var k = 0; k < words.length; k++)
          if (words[k] == word && !used.contains(k)) k,
      ].first;
      used.add(i);
      await tester.tap(find.byKey(ValueKey('game-word-$i')));
      await tester.pump();
    }
  }

  testWidgets('shows the round count, the chip and the shuffled words', (
    tester,
  ) async {
    await open(tester);
    expectFrame(tester, count: 'Question 5 of 7');
    expect(find.text('Sentence ordering'), findsOneWidget);
    for (final word in ['Voy', 'a', 'la', 'playa.']) {
      expect(find.text(word), findsOneWidget);
    }
  });

  testWidgets('the answer is not shown before Check', (tester) async {
    await open(tester);
    expect(shown().join(' '), isNot(right));
    expect(allText(tester), isNot(contains(right)));
    expect(shownRightAnswer(tester), isNull);
    // Check waits until every word is placed.
    await place(tester, ['Voy', 'a']);
    expect(buttonEnabled(tester), isFalse);
  });

  testWidgets('the right order says Correct', (tester) async {
    final log = await open(tester);
    await place(tester, ['Voy', 'a', 'la', 'playa.']);
    expect(buttonEnabled(tester), isTrue);
    await tapButton(tester);

    expect(find.text('Correct'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isTrue);
    expect(log.outcomes.single.answer, right);
  });

  testWidgets('a wrong order says Not quite and gives the answer', (
    tester,
  ) async {
    final log = await open(tester);
    await place(tester, ['la', 'playa.', 'Voy', 'a']);
    await tapButton(tester);

    expect(find.text('Not quite'), findsOneWidget);
    expect(shownRightAnswer(tester), right);
    expect(log.outcomes.single.correct, isFalse);
  });

  testWidgets('tapping a placed word takes it out again', (tester) async {
    await open(tester);
    await place(tester, ['Voy', 'a', 'la', 'playa.']);
    expect(buttonEnabled(tester), isTrue);
    await tester.tap(find.byKey(const ValueKey('game-word-0')));
    await tester.pump();
    expect(buttonEnabled(tester), isFalse);
  });

  testWidgets('each word tile is as wide as its word, and the tiles sit '
      'side by side (Andrew, 5 Dec 2026)', (tester) async {
    await open(tester);
    final tiles = [
      for (var i = 0; i < 4; i++) find.byKey(ValueKey('game-word-$i')),
    ];
    final screenWidth =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    for (final tile in tiles) {
      expect(tester.getSize(tile).width, lessThan(screenWidth / 3));
    }
    // All four short words fit on one line.
    final tops = {for (final tile in tiles) tester.getTopLeft(tile).dy};
    expect(tops, hasLength(1));
  });
}
