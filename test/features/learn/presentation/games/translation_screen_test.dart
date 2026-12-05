// Offline tests for the translation screen (slice L, step L.3).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/translation_screen.dart';

import 'games_test_support.dart';

void main() {
  final question = translationQuestion();
  final field = find.byKey(const ValueKey('game-answer-field'));

  Future<GameLog> open(WidgetTester tester) async {
    final log = GameLog();
    await pumpGame(
      tester,
      TranslationScreen(
        question: question,
        current: 6,
        total: 7,
        onNext: () => log.nexts++,
        onChecked: log.outcomes.add,
      ),
    );
    return log;
  }

  testWidgets('shows the round count, the chip and the English sentence', (
    tester,
  ) async {
    await open(tester);
    expectFrame(tester, count: 'Question 6 of 7');
    expect(find.text('Translation'), findsOneWidget);
    expect(
      find.text('Write the Spanish for the highlighted words'),
      findsOneWidget,
    );
    expect(allText(tester), contains('I am thinking of changing jobs.'));
  });

  testWidgets('the answer is not shown before Check', (tester) async {
    await open(tester);
    expect(allText(tester), isNot(contains('en cambiar')));
    expect(shownRightAnswer(tester), isNull);
    expect(buttonEnabled(tester), isFalse);
  });

  testWidgets('the saved Spanish says Correct', (tester) async {
    final log = await open(tester);
    await tester.enterText(field, 'En cambiar.');
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Correct'), findsOneWidget);
    expect(shownRightAnswer(tester), 'en cambiar');
    expect(log.outcomes.single.correct, isTrue);
  });

  testWidgets('other wording says Not quite and gives the saved Spanish', (
    tester,
  ) async {
    final log = await open(tester);
    await tester.enterText(field, 'de cambiar');
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Not quite'), findsOneWidget);
    expect(shownRightAnswer(tester), 'en cambiar');
    expect(log.outcomes.single.correct, isFalse);
    await tapButton(tester);
    expect(log.nexts, 1);
  });
}
