// Offline tests for the helpers the game screens use (slice L, step L.3).
// Every mistake here is made up.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/domain/game_play.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_builder.dart';

const voyA = QuestionSource(
  id: 'B',
  originalSentence: 'Voy en la playa.',
  correctedSentence: 'Voy a la playa.',
  explanation: 'ir a + place',
  category: 'Prepositions',
);

Question built(GameType game, {QuestionSource source = voyA}) => buildQuestions(
  source,
  random: Random(1),
).questions.firstWhere((q) => q.game == game);

Question plain({
  String category = 'Prepositions',
  QuestionType type = QuestionType.grammar,
  String? focus,
  String? hint,
}) => Question(
  id: 'Q',
  game: GameType.repair,
  category: category,
  type: type,
  prompt: 'Voy **en** la playa.',
  answers: const ['Voy a la playa.'],
  focus: focus,
  hint: hint,
);

void main() {
  group('round count and category chip', () {
    test('the round count reads "Question n of m"', () {
      expect(roundCountText(2, 7), 'Question 2 of 7');
    });

    test('the chip gives the kind and the label', () {
      expect(categoryChipText(plain()), 'Grammar error · Prepositions');
      expect(
        categoryChipText(
          plain(category: 'Word Choice', type: QuestionType.note),
        ),
        'Language note · Word Choice',
      );
      expect(categoryChipText(plain(category: '')), 'Grammar error');
    });

    test('a subcategory label belongs to its main category', () {
      expect(mainCategoryOf(plain()), PracticeCategory.grammar);
      expect(
        mainCategoryOf(plain(category: 'Written accents')),
        PracticeCategory.spelling,
      );
      expect(
        mainCategoryOf(plain(category: 'Natural phrasing')),
        PracticeCategory.naturalPhrasing,
      );
      expect(mainCategoryOf(plain(category: '')), isNull);
    });
  });

  group('instructions', () {
    test('each game has its instruction', () {
      expect(
        gameInstruction(built(GameType.chooseCorrection)),
        'Choose the correction for the marked words',
      );
      expect(gameInstruction(built(GameType.fillGap)), 'Type the missing word');
      expect(
        gameInstruction(built(GameType.repair)),
        'Correct the marked words',
      );
      expect(gameInstruction(built(GameType.spotError)), spotErrorQuestion);
      expect(gameInstruction(built(GameType.order)), 'Put the words in order');
    });
  });

  group('Repair', () {
    test('the focus falls back to the category', () {
      expect(repairFocusText(plain()), 'Prepositions');
      expect(repairFocusText(plain(focus: 'ir a')), 'ir a');
    });

    test('the hint falls back to a pointer at the marked words', () {
      expect(repairHintText(plain(hint: 'Think of ir')), 'Think of ir');
      expect(
        repairHintText(plain()),
        'Look again at the marked words: Prepositions',
      );
    });

    test('Check needs a changed sentence, and a new second try', () {
      final q = plain();
      expect(repairCanCheck(q, 'Voy en la playa.'), isFalse);
      expect(repairCanCheck(q, '   '), isFalse);
      expect(repairCanCheck(q, 'Voy de la playa.'), isTrue);
      expect(
        repairCanCheck(q, 'voy de la playa', firstTry: 'Voy de la playa.'),
        isFalse,
      );
      expect(
        repairCanCheck(q, 'Voy a la playa.', firstTry: 'Voy de la playa.'),
        isTrue,
      );
    });
  });

  group('Spot the error', () {
    test('Check needs a choice, and a changed sentence to fix it', () {
      final q = built(GameType.spotError);
      expect(spotErrorCanCheck(q, saidCorrect: null, typed: ''), isFalse);
      expect(spotErrorCanCheck(q, saidCorrect: true, typed: ''), isTrue);
      expect(
        spotErrorCanCheck(q, saidCorrect: false, typed: q.promptText),
        isFalse,
      );
      expect(
        spotErrorCanCheck(q, saidCorrect: false, typed: 'Voy a la playa.'),
        isTrue,
      );
    });
  });

  group('Fill the gap', () {
    test('the prompt is cut at its gap', () {
      final parts = gapParts('Tengo ___ ir al médico.');
      expect(parts.before, 'Tengo ');
      expect(parts.after, ' ir al médico.');
      expect(gapParts('No gap.').before, 'No gap.');
    });
  });

  group('Sentence ordering', () {
    test('the built sentence follows the order the words were placed', () {
      expect(
        orderBuiltSentence(['la', 'Voy', 'playa.', 'a'], [1, 3, 0, 2]),
        'Voy a la playa.',
      );
      expect(orderBuiltSentence(['a', 'b'], []), '');
    });

    test('the order is checked against the accepted order', () {
      final q = built(GameType.order);
      expect(checkOrder(q, 'Voy a la playa.'), isTrue);
      expect(checkOrder(q, 'voy a la playa'), isTrue);
      expect(checkOrder(q, 'a Voy la playa.'), isFalse);
    });
  });

  group('Matching', () {
    final round = Question(
      id: 'R',
      game: GameType.match,
      category: 'Prepositions',
      type: QuestionType.grammar,
      prompt: 'Match each one with its correction',
      pairs: const [
        MatchPair('de', 'en'),
        MatchPair('soy', 'estoy'),
        MatchPair('esta', 'está'),
        MatchPair('por', 'para'),
      ],
    );

    test('the right-hand tiles never start lined up', () {
      for (var seed = 0; seed < 30; seed++) {
        final rights = shuffledMatchRights(round, Random(seed));
        expect(rights.toSet(), {'en', 'estoy', 'está', 'para'});
        expect(rights, isNot(['en', 'estoy', 'está', 'para']));
      }
    });
  });

  group('the right answer, shown after checking', () {
    test('each game gives its own form of the answer', () {
      expect(
        correctAnswerText(built(GameType.chooseCorrection)),
        'Voy a la playa.',
      );
      expect(correctAnswerText(built(GameType.fillGap)), 'Voy a la playa.');
      expect(correctAnswerText(built(GameType.repair)), 'Voy a la playa.');
      expect(correctAnswerText(built(GameType.spotError)), 'Voy a la playa.');
      expect(correctAnswerText(built(GameType.order)), 'Voy a la playa.');
    });

    test('a long ordering question gives the whole sentence', () {
      final q = Question(
        id: 'O',
        game: GameType.order,
        category: 'Prepositions',
        type: QuestionType.grammar,
        prompt: 'b c',
        answers: const ['b c'],
        fixedStart: 'a',
        fixedEnd: 'd.',
      );
      expect(correctAnswerText(q), 'a b c d.');
    });

    test('Matching lists every pair', () {
      final q = Question(
        id: 'R',
        game: GameType.match,
        category: '',
        type: QuestionType.grammar,
        prompt: 'Match',
        pairs: const [MatchPair('de', 'en'), MatchPair('soy', 'estoy')],
      );
      expect(correctAnswerText(q), 'de → en · soy → estoy');
    });
  });

  group('a round\'s result (step L.10)', () {
    Question q(String item, GameType game) => Question(
      id: '$item-${game.name}',
      item: item,
      game: game,
      category: 'Prepositions',
      type: QuestionType.grammar,
      prompt: 'Voy **en** la playa.',
      answers: const ['Voy a la playa.'],
    );

    GameOutcome outcome(
      String item,
      GameType game, {
      bool correct = true,
      bool hinted = false,
    }) => GameOutcome(
      question: q(item, game),
      correct: correct,
      answer: 'a',
      hinted: hinted,
    );

    test('a right Repair answer after the hint counts as a miss', () {
      expect(countsAsRightInRound(outcome('A', GameType.repair)), isTrue);
      expect(
        countsAsRightInRound(outcome('A', GameType.repair, hinted: true)),
        isFalse,
      );
      expect(
        countsAsRightInRound(outcome('A', GameType.repair, correct: false)),
        isFalse,
      );
      expect(countsAsRightInRound(outcome('A', GameType.fillGap)), isTrue);
    });

    test('a mistake is right only if every one of its answers is', () {
      final result = roundRightByItem([
        outcome('A', GameType.repair),
        outcome('A', GameType.fillGap),
        outcome('B', GameType.repair, hinted: true),
        outcome('C', GameType.fillGap),
        outcome('C', GameType.repair, correct: false),
      ]);
      expect(result, {'A': true, 'B': false, 'C': false});
    });
  });
}
