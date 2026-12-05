// Offline tests for what the games show around a question (Andrew,
// 5 Dec 2026): the explanation and the message after each answer, the
// buttons for more context in the typed games, and Translation showing
// only the sentence that holds the highlighted part.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/game_frame.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/repair_screen.dart';
import 'package:spanish_correction_app/features/learn/presentation/games/translation_screen.dart';
import 'package:spanish_correction_app/features/practice/domain/answer_check.dart';
import 'package:spanish_correction_app/features/practice/domain/game_play.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_parser.dart';

import 'games_test_support.dart';

const longMessage =
    'Hola Marta, te escribo para contarte cómo fue la semana. El lunes '
    'empecé el curso nuevo y conocí a mucha gente simpática del barrio.\n\n'
    'El martes fui al médico porque me dolía la espalda. Voy en la playa '
    'mañana con mis primos si hace buen tiempo. Después pensamos comer '
    'en un restaurante cerca del puerto que nos recomendó tu hermano.\n\n'
    'El fin de semana quiero descansar, leer un libro y ver alguna '
    'película en casa con la familia, porque estoy muy cansado de todo.';

Question repairWith({String? context}) => questionFromJson({
  'id': 'R1-s3',
  'game': 'repair',
  'type': 'grammar',
  'category': 'Prepositions',
  'prompt': 'Voy **en** la playa mañana con mis primos si hace buen tiempo.',
  'answers': ['Voy a la playa mañana con mis primos si hace buen tiempo.'],
  'explanation': 'Ir takes a before a place.',
  'rule': 'ir a + place',
  'meaning': 'to go to a place',
  'context': ?context,
});

void main() {
  testWidgets('after an answer: the right answer, why, and where it came '
      'from, with the whole message on tap', (tester) async {
    await pumpGame(
      tester,
      RepairScreen(
        question: repairWith(context: longMessage),
        current: 1,
        total: 1,
        onNext: () {},
      ),
    );
    final field = find.byKey(const ValueKey('game-answer-field'));
    await tester.enterText(
      field,
      'Voy a la playa mañana con mis primos si hace buen tiempo.',
    );
    await tester.pump();
    await tapButton(tester);

    expect(find.text('Why'), findsOneWidget);
    expect(find.text('ir a + place: to go to a place'), findsOneWidget);
    expect(find.text('Ir takes a before a place.'), findsOneWidget);
    expect(find.text('From your message'), findsOneWidget);
    final context = tester.widget<Text>(
      find.byKey(const ValueKey('game-result-context')),
    );
    expect(context.data, contains('Voy en la playa mañana'));
    expect(context.data, isNot(contains('Hola Marta')));
    await tester.ensureVisible(
      find.byKey(const ValueKey('game-result-whole-message')),
    );
    await tester.tap(find.byKey(const ValueKey('game-result-whole-message')));
    await tester.pump();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('game-result-context')))
          .data,
      longMessage,
    );
  });

  testWidgets('a typed game offers the paragraph and the whole message '
      'before answering', (tester) async {
    await pumpGame(
      tester,
      RepairScreen(
        question: repairWith(context: longMessage),
        current: 1,
        total: 1,
        onNext: () {},
      ),
    );
    expect(find.byKey(const ValueKey('game-more-context')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('game-more-paragraph')));
    await tester.pump();
    final shown = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('game-more-context')),
        matching: find.byType(Text),
      ),
    );
    expect(shown.data, startsWith('El martes fui al médico'));
    expect(shown.data, isNot(contains('Hola Marta')));

    await tester.tap(find.byKey(const ValueKey('game-more-message')));
    await tester.pump();
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('game-more-context')),
              matching: find.byType(Text),
            ),
          )
          .data,
      longMessage,
    );
  });

  testWidgets('no context buttons when there is no message', (tester) async {
    await pumpGame(
      tester,
      RepairScreen(question: repairWith(), current: 1, total: 1, onNext: () {}),
    );
    expect(find.byKey(const ValueKey('game-more-paragraph')), findsNothing);
    expect(find.byKey(const ValueKey('game-more-message')), findsNothing);
  });

  group('Translation', () {
    final english = questionFromJson({
      'id': 'T1-s6',
      'game': 'translate',
      'type': 'grammar',
      'category': 'Prepositions',
      'prompt':
          'Hi Marta, I am writing to tell you about the week. On Tuesday I '
          'went to the doctor. I am going **to** the beach tomorrow with my '
          'cousins. Then we plan to eat out.',
      'answers': ['a'],
    });

    test('only the sentence that holds the highlighted part', () {
      final runs = sentenceAroundMarks(english.promptRuns);
      expect(
        runs.map((r) => r.text).join(),
        'I am going to the beach tomorrow with my cousins.',
      );
      expect(
        [
          for (final r in runs)
            if (r.marked) r.text,
        ],
        ['to'],
      );
    });

    testWidgets('the screen shows the sentence, and the whole message on '
        'tap', (tester) async {
      await pumpGame(
        tester,
        TranslationScreen(
          question: english,
          current: 1,
          total: 1,
          onNext: () {},
        ),
      );
      final card = tester.widget<MarkedSentence>(
        find.byType(MarkedSentence).first,
      );
      expect(
        card.runs.map((r) => r.text).join(),
        'I am going to the beach tomorrow with my cousins.',
      );
      await tester.tap(find.byKey(const ValueKey('game-more-message')));
      await tester.pump();
      expect(find.byKey(const ValueKey('game-more-context')), findsOneWidget);
    });

    test('he may translate the phrase or the whole sentence', () {
      final q = questionFromJson({
        ...english.toJson(),
        'answers': ['voy a la playa'],
      });
      expect(checkTranslation(q, 'voy a la playa'), isTrue);
      expect(
        checkTranslation(q, 'Mañana voy a la playa con mis primos.'),
        isTrue,
      );
      expect(
        checkTranslation(q, 'Mañana voy en la playa con mis primos.'),
        isFalse,
      );
      // A one-letter answer must be typed on its own.
      expect(checkTranslation(english, 'Voy a la playa.'), isFalse);
      expect(checkTranslation(english, 'a'), isTrue);
    });
  });
}
