import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/data/practice_item_question_source.dart';
import 'package:spanish_correction_app/features/practice/domain/answer_check.dart';
import 'package:spanish_correction_app/features/practice/domain/ordering_window.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_builder.dart';
import 'package:spanish_correction_app/features/practice/domain/question_parser.dart';
import 'package:spanish_correction_app/features/practice/domain/sentence_diff.dart';

// Step P.7: questions built by fixed rules from one saved mistake. Every
// mistake here is made up. Each group below is one rule of the step.

QuestionSource mistake(
  String written,
  String corrected, {
  String id = 'M1',
  String explanation = 'A short explanation.',
  String category = 'Prepositions',
  int? originalStart,
  int? originalEnd,
  int? correctedStart,
  int? correctedEnd,
}) => QuestionSource(
  id: id,
  originalSentence: written,
  correctedSentence: corrected,
  explanation: explanation,
  category: category,
  originalStart: originalStart,
  originalEnd: originalEnd,
  correctedStart: correctedStart,
  correctedEnd: correctedEnd,
);

BuiltQuestions build(QuestionSource source, {int seed = 1}) =>
    buildQuestions(source, random: Random(seed));

/// The made-up mistakes, one or more for each rule. Every question built
/// from any of them is put through the check at the end of this file.
final tengoQue = mistake(
  'Tengo ir al médico mañana.',
  'Tengo que ir al médico mañana.',
);
final wrongPreposition = mistake('Voy en la playa.', 'Voy a la playa.');
final deletionAtEnd = mistake('Lo quiero mucho yo.', 'Lo quiero mucho.');
final deletionInside = mistake('Quiero de ir a casa.', 'Quiero ir a casa.');
final accentOnly = mistake(
  'Mi hermano esta en casa.',
  'Mi hermano está en casa.',
);
final longAnswer = mistake(
  'Espero verte.',
  'Espero que nos podamos ver muy pronto otra vez.',
);
final serEstar = mistake('Soy cansado.', 'Estoy cansado.');
final lastWord = mistake('Voy a la praia.', 'Voy a la playa.');
final addedAtEnd = mistake('Voy a casa.', 'Voy a casa ahora.');
final twoChanges = mistake(
  'Voy en la playa con mi amigos.',
  'Voy a la playa con mis amigos.',
);
final movedWord = mistake('Tengo hambre mucho.', 'Tengo mucha hambre.');

// Thirty words in three sentences; the change is "en" to "a" in the
// second sentence, three words after its start.
const longWritten =
    'Ayer por la mañana fui al mercado con mi hermana. Después nosotros '
    'fuimos en la playa con unos amigos de la universidad y comimos allí. '
    'Fue un día genial.';
const longCorrected =
    'Ayer por la mañana fui al mercado con mi hermana. Después nosotros '
    'fuimos a la playa con unos amigos de la universidad y comimos allí. '
    'Fue un día genial.';
final longSentence = mistake(longWritten, longCorrected);

final everyMistake = <String, QuestionSource>{
  'tengo que': tengoQue,
  'wrong preposition': wrongPreposition,
  'deletion at the end': deletionAtEnd,
  'deletion inside': deletionInside,
  'accent only': accentOnly,
  'long answer': longAnswer,
  'ser and estar': serEstar,
  'last word': lastWord,
  'added at the end': addedAtEnd,
  'two changes': twoChanges,
  'moved word': movedWord,
  'long sentence': longSentence,
};

void main() {
  group('the change', () {
    test('the "tengo que" case: a gap for "que" keeps "tengo"', () {
      final change = findChange(tengoQue)!;
      expect(change.correctedWords, 'que');
      expect(change.writtenWords, '');
      expect(change.before, ['Tengo']);
      expect(change.after, ['ir', 'al', 'médico', 'mañana.']);

      final built = build(tengoQue);
      expect(
        built.forGame(GameType.fillGap)!.prompt,
        'Tengo ___ ir al médico mañana.',
      );
      expect(built.forGame(GameType.fillGap)!.answers, ['que']);
    });

    test('a wrong word: only that word is hidden, offered or marked', () {
      final change = findChange(wrongPreposition)!;
      expect(change.writtenWords, 'en');
      expect(change.correctedWords, 'a');
      expect(change.isOneRun, isTrue);
      expect(change.onlyRemoves, isFalse);
      expect(change.correctedWindow, 'Voy a la playa.');
      expect(change.writtenWindow, 'Voy en la playa.');
    });

    test('punctuation on the edge of the changed word stays in the '
        'sentence', () {
      final built = build(lastWord);
      expect(built.forGame(GameType.fillGap)!.prompt, 'Voy a la ___.');
      expect(built.forGame(GameType.fillGap)!.answers, ['playa']);
      expect(built.forGame(GameType.repair)!.prompt, 'Voy a la **praia**.');
    });

    test('no word differs: no change and no questions', () {
      final same = mistake('hola, como estás', 'Hola, como estás.');
      expect(findChange(same), isNull);
      final built = build(same);
      expect(built.questions, isEmpty);
      expect(built.skipped, hasLength(5));
    });

    test('the positions pick this mistake\'s change out of a sentence '
        'with two; the other stays as suggested', () {
      const corrected = 'Voy a la playa con mis amigos.';
      final start = corrected.indexOf('mis');
      final second = mistake(
        twoChanges.originalSentence,
        corrected,
        correctedStart: start,
        correctedEnd: start + 3,
      );
      final change = findChange(second)!;
      expect(change.writtenWords, 'mi');
      expect(change.correctedWords, 'mis');
      expect(change.writtenWindow, 'Voy a la playa con mi amigos.');

      final first = mistake(
        twoChanges.originalSentence,
        corrected,
        originalStart: 4,
        originalEnd: 6,
      );
      expect(findChange(first)!.writtenWords, 'en');
      expect(
        findChange(first)!.writtenWindow,
        'Voy en la playa con mis amigos.',
      );
    });

    test('positions inside a longer phrase are widened to whole words and '
        'only the differing words are the change', () {
      // The phrase is "en la playa"; only "en" differs.
      final phrase = mistake(
        twoChanges.originalSentence,
        twoChanges.correctedSentence,
        originalStart: 5,
        originalEnd: 14,
      );
      expect(findChange(phrase)!.writtenWords, 'en');
      expect(findChange(phrase)!.correctedWords, 'a');
    });

    test('positions that touch no differing word, or do not fit, fall '
        'back to every differing word', () {
      final none = mistake(
        twoChanges.originalSentence,
        twoChanges.correctedSentence,
        correctedStart: 6,
        correctedEnd: 8,
      );
      expect(findChange(none)!.runCount, 2);
      final bad = mistake(
        twoChanges.originalSentence,
        twoChanges.correctedSentence,
        correctedStart: 400,
        correctedEnd: 410,
      );
      expect(findChange(bad)!.runCount, 2);
    });
  });

  group('how much is shown', () {
    test('the numbers are named', () {
      expect(sentenceMaxWords, 40);
      expect(windowWordsBefore, 6);
      expect(windowWordsAfter, 6);
      expect(fillGapMaxAnswerWords, 6);
      expect(matchRoundMinPairs, 4);
      expect(matchRoundMaxPairs, 5);
    });

    test('a long sentence is shown whole, never cut off (Andrew, '
        '5 Dec 2026)', () {
      const corrected =
          'Mañana voy a la playa con mis amigos y con toda la familia de Ana '
          'porque hace muy buen tiempo y queremos nadar un rato.';
      final change = findChange(
        mistake(corrected.replaceFirst(' a ', ' en '), corrected),
      )!;
      expect(change.correctedWindow, corrected);
    });

    test('a sentence over 40 words is cut only at a comma, with at least '
        '6 words either side', () {
      final words = [for (var i = 1; i <= 45; i++) 'p$i'];
      words[9] = 'p10,';
      words[29] = 'p30,';
      final corrected = '${words.join(' ')}.';
      final change = findChange(
        mistake(corrected.replaceFirst('p20 ', 'p20x '), corrected),
      )!;
      expect(change.correctedWindow, words.sublist(10, 30).join(' '));
    });

    test('only the sentence that holds the change, in full', () {
      final change = findChange(longSentence)!;
      const sentence =
          'Después nosotros fuimos a la playa con unos amigos de la '
          'universidad y comimos allí.';
      expect(change.correctedWindow, sentence);
      final built = build(longSentence);
      expect(
        built.forGame(GameType.fillGap)!.prompt,
        sentence.replaceFirst(' a la', ' ___ la'),
      );
      expect(
        built.forGame(GameType.spotError)!.prompt,
        sentence.replaceFirst(' a la', ' en la'),
      );
    });

    test('a change near the end of a sentence still shows all of it', () {
      final change = findChange(
        mistake(
          longWritten.replaceFirst('comimos allí', 'comemos allí'),
          longCorrected,
          correctedStart: longCorrected.indexOf('comimos'),
          correctedEnd: longCorrected.indexOf('comimos') + 7,
        ),
      )!;
      expect(
        change.correctedWindow,
        'Después nosotros fuimos a la playa con unos amigos de la '
        'universidad y comimos allí.',
      );
    });

    test('removed words that ended a sentence belong to that sentence', () {
      const corrected =
          'Ayer por la mañana fui al mercado con mi hermana. Después '
          'nosotros fuimos a la playa con unos amigos.';
      final change = findChange(
        mistake(corrected.replaceFirst('hermana.', 'hermana mía.'), corrected),
      )!;
      expect(
        change.correctedWindow,
        'Ayer por la mañana fui al mercado con mi hermana.',
      );
      expect(
        change.writtenWindow,
        'Ayer por la mañana fui al mercado con mi hermana mía.',
      );
    });

    test('removed words that started a sentence belong to that sentence', () {
      const corrected =
          'Ayer por la mañana fui al mercado con mi hermana. Fuimos a la '
          'playa con unos amigos.';
      final change = findChange(
        mistake(corrected.replaceFirst('Fuimos', 'Nosotros fuimos'), corrected),
      )!;
      expect(change.correctedWindow, 'Fuimos a la playa con unos amigos.');
      expect(
        change.writtenWindow,
        'Nosotros Fuimos a la playa con unos amigos.',
      );
    });
  });

  group('Fill the gap', () {
    test('the window with one gap; the answer is the corrected words', () {
      final q = build(wrongPreposition).forGame(GameType.fillGap)!;
      expect(q.id, 'M1-s4');
      expect(q.item, 'M1');
      expect(q.stage, LadderStage.four);
      expect(q.prompt, 'Voy ___ la playa.');
      expect(q.answers, ['a']);
      expect(q.options, isNull);
      expect(q.explanation, 'A short explanation.');
      expect(q.category, 'Prepositions');
    });

    test('several corrected words next to each other are one gap', () {
      final q = build(
        mistake('Pienso de ello mucho.', 'Pienso en eso mucho.'),
      ).forGame(GameType.fillGap)!;
      expect(q.prompt, 'Pienso ___ mucho.');
      expect(q.answers, ['en eso']);
    });
  });

  group('Spot the error and Repair', () {
    test('the window as written; the changed words are marked for '
        'Repair; the hint is the explanation', () {
      final built = build(wrongPreposition);
      final repair = built.forGame(GameType.repair)!;
      expect(repair.id, 'M1-s3');
      expect(repair.stage, LadderStage.three);
      expect(repair.prompt, 'Voy **en** la playa.');
      expect(repair.markedSpans, ['en']);
      expect(repair.answers, ['Voy a la playa.']);
      expect(repair.hint, 'A short explanation.');
      expect(repair.missingWord, isFalse);
      expect(checkRepair(repair, 'a'), isTrue);
      expect(checkRepair(repair, 'Voy a la playa'), isTrue);
      expect(checkRepair(repair, 'de'), isFalse);

      final spot = built.forGame(GameType.spotError)!;
      expect(spot.id, 'M1-s5');
      expect(spot.stage, LadderStage.five);
      expect(spot.prompt, 'Voy en la playa.');
      expect(spot.answers, ['Voy a la playa.']);
      expect(spot.hint, 'A short explanation.');
      expect(spotErrorSentenceIsCorrect(spot), isFalse);
    });

    test('a word left out: the words either side are marked and the '
        'question says a word is missing', () {
      final repair = build(tengoQue).forGame(GameType.repair)!;
      expect(repair.prompt, '**Tengo ir** al médico mañana.');
      expect(repair.missingWord, isTrue);
      expect(checkRepair(repair, 'tengo que ir'), isTrue);
      expect(
        build(tengoQue).forGame(GameType.spotError)!.prompt,
        'Tengo ir al médico mañana.',
      );
    });

    test('a word left out at the end keeps the learner\'s full stop', () {
      final built = build(addedAtEnd);
      expect(built.forGame(GameType.spotError)!.prompt, 'Voy a casa.');
      expect(built.forGame(GameType.repair)!.prompt, 'Voy a **casa**.');
      expect(built.forGame(GameType.fillGap)!.prompt, 'Voy a casa ___.');
      expect(built.forGame(GameType.fillGap)!.answers, ['ahora']);
    });

    test('changed words that are not next to each other are each '
        'marked', () {
      final repair = build(twoChanges).forGame(GameType.repair)!;
      expect(repair.prompt, 'Voy **en** la playa con **mi** amigos.');
      expect(checkRepair(repair, 'a la playa con mis'), isTrue);
    });

    test('a word moved: the stretch is shown as written', () {
      final built = build(movedWord);
      expect(built.forGame(GameType.spotError)!.prompt, 'Tengo hambre mucho.');
      expect(built.forGame(GameType.repair)!.prompt, '**Tengo hambre mucho**.');
      expect(built.forGame(GameType.repair)!.answers, ['Tengo mucha hambre.']);
    });

    test('no explanation: no hint', () {
      final built = build(
        mistake('Voy en la playa.', 'Voy a la playa.', explanation: '  '),
      );
      expect(built.forGame(GameType.repair)!.hint, isNull);
      expect(built.forGame(GameType.spotError)!.hint, isNull);
    });
  });

  group('Choose a correction', () {
    test('the window with a gap; a preposition gets a third option from '
        'the list', () {
      final q = build(wrongPreposition).forGame(GameType.chooseCorrection)!;
      expect(q.id, 'M1-s1');
      expect(q.stage, LadderStage.one);
      expect(q.prompt, 'Voy **___** la playa.');
      expect(q.promptText, 'Voy ___ la playa.');
      expect(q.answers, ['a']);
      expect(q.options, unorderedEquals(['a', 'en', 'de']));
      expect(q.correctedSentence, 'Voy a la playa.');
    });

    test('an article', () {
      final q = build(
        mistake('Me gusta el playa.', 'Me gusta la playa.'),
      ).forGame(GameType.chooseCorrection)!;
      expect(q.options, unorderedEquals(['la', 'el', 'un']));
    });

    test('an object pronoun', () {
      final q = build(
        mistake('Lo dije la verdad.', 'Le dije la verdad.'),
      ).forGame(GameType.chooseCorrection)!;
      expect(q.options, unorderedEquals(['Le', 'Lo', 'Se']));
    });

    test('ser and estar: the third option is a form for the same person, '
        'written with a capital like the answer', () {
      final q = build(serEstar).forGame(GameType.chooseCorrection)!;
      expect(q.prompt, '**___** cansado.');
      expect(q.options, unorderedEquals(['Estoy', 'Soy', 'Era']));
    });

    test('an accent-only change: the word with and without its accent', () {
      final q = build(accentOnly).forGame(GameType.chooseCorrection)!;
      expect(q.prompt, 'Mi hermano **___** en casa.');
      expect(q.answers, ['está']);
      expect(q.options, unorderedEquals(['está', 'esta']));
    });

    test('a corrected word with an accent, in no list, is also offered '
        'without it', () {
      final q = build(
        mistake('Ayer comer pollo.', 'Ayer cenó pollo.'),
      ).forGame(GameType.chooseCorrection)!;
      expect(q.options, unorderedEquals(['cenó', 'comer', 'ceno']));
    });

    test('no list applies: two options', () {
      final q = build(lastWord).forGame(GameType.chooseCorrection)!;
      expect(q.options, unorderedEquals(['playa', 'praia']));
    });

    test('a word left out: the corrected word and one from its list', () {
      final q = build(tengoQue).forGame(GameType.chooseCorrection)!;
      expect(q.prompt, 'Tengo **___** ir al médico mañana.');
      expect(q.options, unorderedEquals(['que', 'qué']));
    });

    test('a word left out with no list: one option only, so no question', () {
      final built = build(addedAtEnd);
      expect(built.forGame(GameType.chooseCorrection), isNull);
      expect(
        built.skipped
            .singleWhere((s) => s.game == GameType.chooseCorrection)
            .reason,
        contains('only one option'),
      );
    });

    test('the order of the options comes from the Random passed in', () {
      final a = build(wrongPreposition, seed: 7);
      final b = build(wrongPreposition, seed: 7);
      expect(
        a.forGame(GameType.chooseCorrection)!.options,
        b.forGame(GameType.chooseCorrection)!.options,
      );
      final orders = {
        for (var seed = 0; seed < 20; seed++)
          build(
            wrongPreposition,
            seed: seed,
          ).forGame(GameType.chooseCorrection)!.options!.join(' '),
      };
      expect(orders.length, greaterThan(1));
    });

    test('every word in the fixed lists is one lower-case word', () {
      for (final group in closedWordGroups) {
        expect(group.length, greaterThanOrEqualTo(2));
        expect(group.toSet().length, group.length);
        for (final word in group) {
          expect(word, word.toLowerCase().trim());
          expect(word.contains(' '), isFalse);
        }
      }
    });
  });

  group('Sentence ordering', () {
    test('a window of 8 words or fewer is shuffled whole', () {
      final q = build(wrongPreposition).forGame(GameType.order)!;
      expect(q.id, 'M1-sc1');
      expect(q.stage, LadderStage.consolidation);
      expect(q.prompt, 'Voy a la playa.');
      expect(q.answers, ['Voy a la playa.']);
      expect(q.hasFixedEnds, isFalse);
    });

    test('a longer window shuffles only P.3\'s ordering window; the rest '
        'is fixed text', () {
      final q = build(longSentence).forGame(GameType.order)!;
      expect(sentenceWords(q.prompt), hasLength(orderWindowSize));
      expect(q.prompt, 'Después nosotros fuimos a la playa con unos');
      expect(q.fixedStart, isNull);
      expect(q.fixedEnd, 'amigos de la universidad y comimos allí.');
      expect(
        q.withFixedEnds(q.answers.first),
        findChange(longSentence)!.correctedWindow,
      );
    });

    test('the shuffled words are the same words, never in the right '
        'order, and repeat with the same seed', () {
      final q = build(longSentence).forGame(GameType.order)!;
      final right = sentenceWords(q.prompt);
      for (var seed = 0; seed < 50; seed++) {
        final shuffled = shuffledOrderWords(q, Random(seed));
        expect(shuffled, unorderedEquals(right));
        expect(shuffled, isNot(right));
        expect(shuffledOrderWords(q, Random(seed)), shuffled);
      }
      // Two words have one wrong order.
      final two = Question(
        id: 'two',
        game: GameType.order,
        category: '',
        type: QuestionType.grammar,
        prompt: 'Estoy cansado.',
        answers: const ['Estoy cansado.'],
      );
      for (var seed = 0; seed < 10; seed++) {
        expect(shuffledOrderWords(two, Random(seed)), ['cansado.', 'Estoy']);
      }
    });
  });

  group('when a game cannot be built', () {
    test('the change only removes words: only Spot the error and Repair', () {
      for (final source in [deletionAtEnd, deletionInside]) {
        final built = build(source);
        expect(built.games, {GameType.spotError, GameType.repair});
        expect(built.skipped.map((s) => s.game), [
          GameType.chooseCorrection,
          GameType.fillGap,
          GameType.order,
        ]);
        expect(built.skipped.first.reason, contains('only removes words'));
        expect(matchPairFor(source), isNull);
      }
      final atEnd = build(deletionAtEnd);
      expect(atEnd.forGame(GameType.spotError)!.prompt, 'Lo quiero mucho yo.');
      expect(atEnd.forGame(GameType.repair)!.prompt, 'Lo quiero mucho **yo**.');
      expect(atEnd.forGame(GameType.repair)!.answers, ['Lo quiero mucho.']);
      expect(
        build(deletionInside).forGame(GameType.repair)!.prompt,
        'Quiero **de** ir a casa.',
      );
    });

    test('corrected words longer than 6 words: no Fill the gap', () {
      final change = findChange(longAnswer)!;
      expect(sentenceWords(change.correctedWords), hasLength(8));
      final built = build(longAnswer);
      expect(built.forGame(GameType.fillGap), isNull);
      expect(
        built.skipped.single.reason,
        'the corrected words are more than 6 words long',
      );
      expect(built.games, {
        GameType.chooseCorrection,
        GameType.repair,
        GameType.spotError,
        GameType.order,
      });
      expect(
        built.forGame(GameType.chooseCorrection)!.options,
        unorderedEquals(['que nos podamos ver muy pronto otra vez', 'verte']),
      );
    });

    test('corrected words of exactly 6 words still get Fill the gap', () {
      final built = build(
        mistake('Espero verte.', 'Espero que nos podamos ver pronto.'),
      );
      expect(built.forGame(GameType.fillGap)!.prompt, 'Espero ___.');
      expect(built.forGame(GameType.fillGap)!.answers, [
        'que nos podamos ver pronto',
      ]);
    });

    test('changed words that are not next to each other: no gap, since '
        'one gap would hide a word that did not change', () {
      for (final source in [twoChanges, movedWord]) {
        final built = build(source);
        expect(built.games, {
          GameType.repair,
          GameType.spotError,
          GameType.order,
        });
        expect(matchPairFor(source), isNull);
      }
    });
  });

  group('Matching', () {
    final sources = [
      mistake('Voy en la playa.', 'Voy a la playa.', id: 'A'),
      mistake('Me gusta el playa.', 'Me gusta la playa.', id: 'B'),
      mistake('Soy cansado.', 'Estoy cansado.', id: 'C'),
      mistake('Mi hermano esta en casa.', 'Mi hermano está en casa.', id: 'D'),
      mistake('Voy a la praia.', 'Voy a la playa.', id: 'E'),
      mistake('Pienso de ti.', 'Pienso en ti.', id: 'F'),
    ];

    test('one mistake gives one pair: the words as written and the '
        'corrected words', () {
      expect(matchPairFor(sources[0]), const MatchPair('en', 'a'));
      expect(matchPairFor(sources[2]), const MatchPair('Soy', 'Estoy'));
      // Nothing was written where "que" goes, so there is no pair.
      expect(matchPairFor(tengoQue), isNull);
    });

    test('a round pairs the first 5 mistakes', () {
      final round = buildMatchRound(sources, id: 'round-1')!;
      expect(round.itemIds, ['A', 'B', 'C', 'D', 'E']);
      final q = round.question;
      expect(q.id, 'round-1');
      expect(q.game, GameType.match);
      expect(q.stage, LadderStage.consolidation);
      expect(q.prompt, defaultMatchPrompt);
      expect(q.pairs, const [
        MatchPair('en', 'a'),
        MatchPair('el', 'la'),
        MatchPair('Soy', 'Estoy'),
        MatchPair('esta', 'está'),
        MatchPair('praia', 'playa'),
      ]);
      expect(isMatchingPair(q, 'soy', 'estoy'), isTrue);
      expect(isMatchingPair(q, 'en', 'la'), isFalse);
      expect(matchRoundProblem(q), isNull);
    });

    test('a round of 4 is allowed; 3 is not', () {
      expect(buildMatchRound(sources.take(4), id: 'r')!.itemIds, hasLength(4));
      expect(buildMatchRound(sources.take(3), id: 'r'), isNull);
    });

    test('the same pair never appears twice in a round', () {
      final again = mistake('Fui en la tienda.', 'Fui a la tienda.', id: 'A2');
      final round = buildMatchRound([
        sources[0],
        again,
        ...sources.skip(1),
      ], id: 'r')!;
      expect(round.itemIds, ['A', 'B', 'C', 'D', 'E']);
      expect(
        round.question.pairs.where((p) => p == const MatchPair('en', 'a')),
        hasLength(1),
      );
      // With only the repeat to make up the fourth pair there is no round.
      expect(buildMatchRound([...sources.take(3), again], id: 'r'), isNull);
    });

    test('words as written or corrected words already in the round are '
        'passed over, so no tile has two right partners', () {
      final sameAnswer = mistake('Voy de Madrid.', 'Voy a Madrid.', id: 'G');
      final sameStart = mistake('Vivo en Ana.', 'Vivo con Ana.', id: 'H');
      final round = buildMatchRound([
        sources[0],
        sameAnswer,
        sameStart,
        ...sources.skip(1),
      ], id: 'r')!;
      expect(round.itemIds, ['A', 'B', 'C', 'D', 'E']);
    });

    test('mistakes with no pair are passed over', () {
      final round = buildMatchRound([
        tengoQue,
        deletionAtEnd,
        twoChanges,
        ...sources,
      ], id: 'r')!;
      expect(round.itemIds, ['A', 'B', 'C', 'D', 'E']);
    });

    test('the round check refuses a repeated pair, a repeated answer and '
        'a round of the wrong size', () {
      Question round(List<MatchPair> pairs) => Question(
        id: 'r',
        game: GameType.match,
        category: '',
        type: QuestionType.grammar,
        prompt: defaultMatchPrompt,
        pairs: pairs,
      );
      const good = [
        MatchPair('en', 'a'),
        MatchPair('el', 'la'),
        MatchPair('Soy', 'Estoy'),
        MatchPair('esta', 'está'),
      ];
      expect(matchRoundProblem(round(good)), isNull);
      expect(
        matchRoundProblem(round([...good.take(3), const MatchPair('En', 'a')])),
        contains('twice'),
      );
      expect(
        matchRoundProblem(round([...good.take(3), const MatchPair('de', 'a')])),
        contains('twice'),
      );
      expect(
        matchRoundProblem(round(good.take(3).toList())),
        contains('not 3'),
      );
    });
  });

  group('the check on every question', () {
    test('every question built from every made-up mistake passes the '
        'check and reads back through P.1\'s parser', () {
      for (final entry in everyMistake.entries) {
        final change = findChange(entry.value)!;
        final built = build(entry.value);
        expect(built.questions, isNotEmpty, reason: entry.key);
        for (final q in built.questions) {
          expect(
            builtQuestionProblem(q, change),
            isNull,
            reason: '${entry.key}: ${q.game.jsonValue}',
          );
        }
        final parsed = parseQuestionList([
          for (final q in built.questions) q.toJson(),
        ]);
        expect(parsed.problems, isEmpty, reason: entry.key);
        expect(parsed.questions, hasLength(built.questions.length));
        // Every game is either built or has its reason.
        expect(
          built.questions.length + built.skipped.length,
          5,
          reason: entry.key,
        );
      }
    });

    test('putting the answer back gives the corrected window, word for '
        'word', () {
      for (final entry in everyMistake.entries) {
        final window = findChange(entry.value)!.correctedWindow;
        final built = build(entry.value);
        final gap = built.forGame(GameType.fillGap);
        if (gap != null) {
          expect(
            gap.prompt.replaceFirst(gapMark, gap.answers.first),
            window,
            reason: entry.key,
          );
        }
        final choose = built.forGame(GameType.chooseCorrection);
        if (choose != null) {
          expect(
            choose.replaceMarkedSpans(choose.answers.first),
            window,
            reason: entry.key,
          );
        }
        for (final game in [GameType.repair, GameType.spotError]) {
          expect(built.forGame(game)!.answers, [window], reason: entry.key);
        }
        final order = built.forGame(GameType.order);
        if (order != null) {
          expect(
            order.withFixedEnds(order.answers.first),
            window,
            reason: entry.key,
          );
        }
      }
    });

    test('each choice question has exactly one right option', () {
      for (final entry in everyMistake.entries) {
        final choose = build(entry.value).forGame(GameType.chooseCorrection);
        if (choose == null) continue;
        expect(
          optionsAnswerProblem(choose.options!, choose.answers),
          isNull,
          reason: entry.key,
        );
        expect(
          choose.options!.where((o) => isAcceptedAnswer(o, choose.answers)),
          hasLength(1),
          reason: entry.key,
        );
      }
    });

    Question copy(
      Question q, {
      String? prompt,
      List<String>? answers,
      List<String>? options,
      String? fixedEnd,
    }) => Question(
      id: q.id,
      item: q.item,
      game: q.game,
      category: q.category,
      type: q.type,
      prompt: prompt ?? q.prompt,
      answers: answers ?? q.answers,
      options: options ?? q.options,
      fixedStart: q.fixedStart,
      fixedEnd: fixedEnd ?? q.fixedEnd,
      explanation: q.explanation,
    );

    test('a gap question that drops another word fails (the fault the '
        'old questions had)', () {
      final change = findChange(tengoQue)!;
      final gap = build(tengoQue).forGame(GameType.fillGap)!;
      expect(
        builtQuestionProblem(
          copy(gap, prompt: '___ ir al médico mañana.'),
          change,
        ),
        contains('does not give the corrected window'),
      );
      expect(
        builtQuestionProblem(copy(gap, answers: ['de']), change),
        contains('does not give the corrected window'),
      );
    });

    test('a choice question with two right options, or none, fails', () {
      final change = findChange(wrongPreposition)!;
      final choose = build(
        wrongPreposition,
      ).forGame(GameType.chooseCorrection)!;
      expect(
        builtQuestionProblem(copy(choose, options: ['a', 'A.', 'en']), change),
        contains('exactly one right option'),
      );
      expect(
        builtQuestionProblem(copy(choose, options: ['de', 'en']), change),
        contains('none of'),
      );
    });

    test('a Repair or Spot the error question with another word changed '
        'fails', () {
      final change = findChange(wrongPreposition)!;
      final built = build(wrongPreposition);
      expect(
        builtQuestionProblem(
          copy(built.forGame(GameType.repair)!, prompt: 'Voy **en** el playa.'),
          change,
        ),
        contains('outside the marks'),
      );
      expect(
        builtQuestionProblem(
          copy(built.forGame(GameType.spotError)!, prompt: 'Voy en el playa.'),
          change,
        ),
        contains('outside the change'),
      );
      expect(
        builtQuestionProblem(
          copy(built.forGame(GameType.spotError)!, prompt: 'Voy a la playa.'),
          change,
        ),
        contains('already an accepted answer'),
      );
    });

    test('an ordering question whose fixed text is wrong fails', () {
      final change = findChange(longSentence)!;
      final order = build(longSentence).forGame(GameType.order)!;
      expect(
        builtQuestionProblem(copy(order, fixedEnd: 'amigos'), change),
        contains('do not give the corrected window'),
      );
    });

    test('a question that fails the check is not returned', () {
      // The sentence holds the gap mark itself, so a gap question would
      // have two gaps and a marked prompt would not parse.
      final built = build(
        mistake('Escribe ___ en la línea.', 'Escribe ___ sobre la línea.'),
      );
      expect(built.forGame(GameType.fillGap), isNull);
      expect(
        built.skipped.singleWhere((s) => s.game == GameType.fillGap).reason,
        startsWith('it failed the check'),
      );
      expect(built.forGame(GameType.repair), isNotNull);
    });
  });

  group('any pair of sentences', () {
    test('made-up sentences with random changes never break the rules: '
        'whatever is returned passes the check', () {
      const pool = [
        'Voy',
        'a',
        'la',
        'playa.',
        'en',
        '¿Qué',
        'tal?',
        'está',
        'esta',
        'casa,',
        'con',
        'mis',
        'amigos',
        '«hola»',
        'y',
        '(bien).',
        'que',
        'el',
        'Ana',
        '¡Vale!',
        '?',
        '...',
        'de',
        'muy',
        'tarde;',
      ];
      final random = Random(42);
      var builtCount = 0;
      for (var round = 0; round < 400; round++) {
        final corrected = [
          for (var i = 0; i < 1 + random.nextInt(24); i++)
            pool[random.nextInt(pool.length)],
        ];
        final written = [...corrected];
        for (var edits = 1 + random.nextInt(3); edits > 0; edits--) {
          final at = random.nextInt(written.length + 1);
          final kind = random.nextInt(3);
          if (kind == 0 || written.isEmpty) {
            written.insert(at, pool[random.nextInt(pool.length)]);
          } else if (kind == 1) {
            written.removeAt(min(at, written.length - 1));
          } else {
            written[min(at, written.length - 1)] =
                pool[random.nextInt(pool.length)];
          }
        }
        final withPositions = random.nextBool();
        final source = mistake(
          written.join(' '),
          corrected.join(' '),
          correctedStart: withPositions ? random.nextInt(30) : null,
          correctedEnd: withPositions ? 30 + random.nextInt(30) : null,
        );
        final built = buildQuestions(source, random: random);
        final change = findChange(source);
        if (change == null) {
          expect(built.questions, isEmpty);
          continue;
        }
        expect(built.questions.length + built.skipped.length, 5);
        for (final q in built.questions) {
          builtCount++;
          expect(builtQuestionProblem(q, change), isNull);
          expect(q.answers.first.trim(), isNotEmpty);
          if (q.game == GameType.order) {
            shuffledOrderWords(q, random);
          }
        }
        if (change.onlyRemoves) {
          expect(
            built.games.difference({GameType.repair, GameType.spotError}),
            isEmpty,
          );
        }
        matchPairFor(source);
      }
      expect(builtCount, greaterThan(400));
    });
  });

  group('from a practice item', () {
    test('the stored item is copied into the plain values the rules '
        'read', () {
      final now = DateTime(2026, 11, 29);
      final item = PracticeItem(
        id: 'item-1',
        changedAt: now,
        createdAt: now,
        language: 'spanish',
        originalSentence: 'Voy en la playa.',
        correctedSentence: 'Voy a la playa.',
        originalPhrase: 'en',
        correctedPhrase: 'a',
        originalStart: 4,
        originalEnd: 6,
        correctedStart: 4,
        correctedEnd: 5,
        explanation: 'ir a + place',
        englishSentence: '',
        category: PracticeCategory.grammar,
        subcategory: PracticeSubcategory.prepositions,
        contextText: '',
        inputMode: PracticeInputMode.typed,
        ladderStage: 0,
        lockedStage: 0,
        retired: false,
      );
      final source = item.toQuestionSource();
      expect(source.id, 'item-1');
      expect(source.category, 'Prepositions');
      expect(source.type, QuestionType.grammar);
      expect(source.correctedEnd, 5);

      final built = build(source);
      expect(built.questions.map((q) => q.id), [
        'item-1-s1',
        'item-1-s3',
        'item-1-s4',
        'item-1-s5',
        'item-1-sc1',
      ]);
      expect(built.questions.every((q) => q.item == 'item-1'), isTrue);
      expect(built.forGame(GameType.repair)!.hint, 'ir a + place');
    });

    test('Word Choice and Natural phrasing are language notes', () {
      expect(
        questionTypeForCategory(PracticeCategory.wordChoice),
        QuestionType.note,
      );
      expect(
        questionTypeForCategory(PracticeCategory.naturalPhrasing),
        QuestionType.note,
      );
      expect(
        questionTypeForCategory(PracticeCategory.spelling),
        QuestionType.grammar,
      );
    });
  });
}
