// Shared helpers for the offline game screen tests (slice L, build step
// L.3). Questions are built by step P.7's and P.10's rules from made-up
// mistakes; nothing is stored and nothing is sent anywhere.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/domain/game_play.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_builder.dart';
import 'package:spanish_correction_app/features/practice/domain/translation_question.dart';

/// "Tengo ir al médico mañana." corrected to "Tengo que ir al médico
/// mañana.", a Prepositions mistake under Grammar.
const tengoQue = QuestionSource(
  id: 'A',
  originalSentence: 'Tengo ir al médico mañana.',
  correctedSentence: 'Tengo que ir al médico mañana.',
  explanation: 'tener que + infinitive',
  category: 'Prepositions',
);

/// "Voy en la playa." corrected to "Voy a la playa.".
const voyA = QuestionSource(
  id: 'B',
  originalSentence: 'Voy en la playa.',
  correctedSentence: 'Voy a la playa.',
  explanation: 'ir a + place',
  category: 'Prepositions',
);

/// The question of [game] built from [source] by step P.7's rules.
Question built(QuestionSource source, GameType game) => buildQuestions(
  source,
  random: Random(1),
).questions.firstWhere((q) => q.game == game);

/// The translation question for "I am thinking of changing jobs." with
/// "of changing" highlighted; the answer is "en cambiar".
Question translationQuestion() => buildTranslationQuestion(
  const TranslationSource(
    id: 'C',
    englishSentence: 'I am thinking of changing jobs.',
    highlightStart: 13,
    highlightEnd: 24,
    correctedPhrase: 'en cambiar',
    explanation: 'pensar en + infinitive',
    category: 'Prepositions',
  ),
).question!;

/// A Matching round of four made-up mistakes.
Question matchQuestion() => buildMatchRound(const [
  QuestionSource(
    id: 'M1',
    originalSentence: 'Pienso de ti.',
    correctedSentence: 'Pienso en ti.',
    category: 'Prepositions',
  ),
  QuestionSource(
    id: 'M2',
    originalSentence: 'Soy cansado hoy.',
    correctedSentence: 'Estoy cansado hoy.',
    category: 'Prepositions',
  ),
  QuestionSource(
    id: 'M3',
    originalSentence: 'Voy en la playa.',
    correctedSentence: 'Voy a la playa.',
    category: 'Prepositions',
  ),
  QuestionSource(
    id: 'M4',
    originalSentence: 'Mi hermano esta aquí.',
    correctedSentence: 'Mi hermano está aquí.',
    category: 'Prepositions',
  ),
], id: 'round-1')!.question;

/// Records what a game screen reports.
class GameLog {
  final List<GameOutcome> outcomes = [];
  int nexts = 0;
}

/// Pumps [screen] on a tall phone-width view.
Future<void> pumpGame(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(390, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump();
}

/// Taps the main button (Check, then Next).
Future<void> tapButton(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('game-button')));
  await tester.pump();
}

/// The label on the main button.
String buttonLabel(WidgetTester tester) {
  final button = find.descendant(
    of: find.byKey(const ValueKey('game-button')),
    matching: find.byType(Text),
  );
  return tester.widget<Text>(button.first).data!;
}

/// Whether the main button can be pressed.
bool buttonEnabled(WidgetTester tester) {
  final button = tester.widget<FilledButton>(
    find.descendant(
      of: find.byKey(const ValueKey('game-button')),
      matching: find.byType(FilledButton),
    ),
  );
  return button.onPressed != null;
}

/// The text of the shown right answer, or null when none is shown.
String? shownRightAnswer(WidgetTester tester) {
  final finder = find.byKey(const ValueKey('game-right-answer'));
  if (finder.evaluate().isEmpty) return null;
  return tester.widget<Text>(finder).data;
}

/// Every piece of text on screen, joined, including rich text.
String allText(WidgetTester tester) => [
  for (final element in find.byType(RichText).evaluate())
    (element.widget as RichText).text.toPlainText(),
  for (final element in find.byType(EditableText).evaluate())
    (element.widget as EditableText).controller.text,
].join('\n');

/// The checks every game screen shares: the round count and the category
/// chip are shown.
void expectFrame(WidgetTester tester, {required String count}) {
  expect(find.text(count), findsOneWidget);
  expect(find.byKey(const ValueKey('game-category-chip')), findsOneWidget);
  expect(find.text('Grammar error · Prepositions'), findsOneWidget);
  expect(find.byType(LinearProgressIndicator), findsNothing);
}
