import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/data/practice_item_question_source.dart';
import 'package:spanish_correction_app/features/practice/domain/answer_check.dart';
import 'package:spanish_correction_app/features/practice/domain/guided_rules.dart';
import 'package:spanish_correction_app/features/practice/domain/ladder_locks.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_parser.dart';
import 'package:spanish_correction_app/features/practice/domain/stage_ladder.dart';
import 'package:spanish_correction_app/features/practice/domain/translation_question.dart';

// Step P.10: the translation stage (decision G7). Every saved point here is
// made up. No AI is called anywhere.

/// A saved point as the translation stage reads it. [highlight] is the part
/// of [english] that is highlighted; its place is worked out here so the
/// tests stay readable.
TranslationSource point(
  String english,
  String? highlight,
  String correctedPhrase, {
  String id = 'M1',
  String explanation = 'A short explanation.',
  String category = 'Prepositions',
  QuestionType type = QuestionType.grammar,
}) {
  final start = highlight == null ? null : english.indexOf(highlight);
  return TranslationSource(
    id: id,
    englishSentence: english,
    highlightStart: start,
    highlightEnd: start == null ? null : start + highlight!.length,
    correctedPhrase: correctedPhrase,
    explanation: explanation,
    category: category,
    type: type,
  );
}

final thinkingOf = point(
  'I am thinking of changing jobs.',
  'of changing',
  'en cambiar',
);

void main() {
  group('building the question', () {
    test('the English version is shown with the highlighted part marked, '
        'and the answer is the corrected Spanish for that part only', () {
      final built = buildTranslationQuestion(thinkingOf);
      expect(built.isBuilt, isTrue, reason: built.reason);
      final question = built.question!;

      expect(question.prompt, 'I am thinking **of changing** jobs.');
      expect(question.promptText, 'I am thinking of changing jobs.');
      expect(question.markedSpans, ['of changing']);
      expect(question.answers, ['en cambiar']);
      expect(question.options, isNull);
      expect(question.game, GameType.translate);
      expect(question.id, 'M1-s6');
      expect(question.item, 'M1');
      expect(question.category, 'Prepositions');
      expect(question.explanation, 'A short explanation.');
    });

    test('the question reads back through the question parser '
        'unchanged', () {
      final question = buildTranslationQuestion(thinkingOf).question!;
      final parsed = parseQuestions(jsonEncode([question.toJson()]));
      expect(parsed.problems, isEmpty, reason: parsed.problems.join('\n'));
      expect(parsed.questions.single.toJson(), question.toJson());
      expect(builtTranslationProblem(question, thinkingOf), isNull);
    });

    test('a highlight at the very start or the very end of the English '
        'version is marked', () {
      final atStart = buildTranslationQuestion(
        point('He is at home.', 'He is', 'Está'),
      ).question!;
      expect(atStart.prompt, '**He is** at home.');

      final atEnd = buildTranslationQuestion(
        point('I am going to the beach.', 'the beach.', 'la playa'),
      ).question!;
      // The full stop stays outside the marks.
      expect(atEnd.prompt, 'I am going to **the beach**.');
    });

    test('a highlight that cuts a word is widened to the whole word', () {
      final built = buildTranslationQuestion(
        const TranslationSource(
          id: 'M1',
          englishSentence: 'I have to go to the doctor tomorrow.',
          // "ave t": the middle of "have to".
          highlightStart: 3,
          highlightEnd: 8,
          correctedPhrase: 'Tengo que',
        ),
      );
      expect(
        built.question!.prompt,
        'I **have to** go to the doctor tomorrow.',
      );
    });

    test('spaces and punctuation on the edges of the highlight stay '
        'outside the marks', () {
      final built = buildTranslationQuestion(
        point(
          'Well, "see you soon," she said.',
          ' "see you soon," ',
          'hasta pronto',
        ),
      );
      expect(built.question!.prompt, 'Well, "**see you soon**," she said.');
      expect(built.question!.promptText, 'Well, "see you soon," she said.');
    });

    test('positions are counted in characters as the reader sees them, so '
        'an emoji before the highlight does not move it', () {
      const english = 'Great 👍🏽 I am going to the beach.';
      final built = buildTranslationQuestion(
        const TranslationSource(
          id: 'M1',
          englishSentence: english,
          // "to" is the 20th to 21st character as read.
          highlightStart: 19,
          highlightEnd: 21,
          correctedPhrase: 'a',
        ),
      );
      expect(built.question!.prompt, 'Great 👍🏽 I am going **to** the beach.');
    });

    test('Word Choice and Natural phrasing points are language notes', () {
      final built = buildTranslationQuestion(
        point(
          'I asked a question.',
          'asked a question',
          'hice una pregunta',
          category: 'Word Choice',
          type: QuestionType.note,
        ),
      );
      expect(built.question!.type, QuestionType.note);
      expect(built.question!.category, 'Word Choice');
    });
  });

  group('when there is no translation question', () {
    void skipped(TranslationSource source, String reason) {
      final built = buildTranslationQuestion(source);
      expect(built.isBuilt, isFalse);
      expect(built.question, isNull);
      expect(built.reason, contains(reason));
    }

    test('no English version', () {
      skipped(
        const TranslationSource(
          id: 'M1',
          englishSentence: '',
          highlightStart: 0,
          highlightEnd: 3,
          correctedPhrase: 'a',
        ),
        'no English version',
      );
      skipped(point('   ', null, 'a'), 'no English version');
    });

    test('no highlight', () {
      skipped(
        point('I am going to the beach.', null, 'a'),
        'no highlighted part',
      );
      skipped(
        const TranslationSource(
          id: 'M1',
          englishSentence: 'I am going to the beach.',
          highlightStart: 11,
          correctedPhrase: 'a',
        ),
        'no highlighted part',
      );
    });

    test('a highlight that does not fit inside the English version', () {
      for (final (start, end) in [(-1, 4), (5, 5), (8, 3), (11, 99)]) {
        skipped(
          TranslationSource(
            id: 'M1',
            englishSentence: 'I am going to the beach.',
            highlightStart: start,
            highlightEnd: end,
            correctedPhrase: 'a',
          ),
          'does not fit',
        );
      }
    });

    test('a highlight that holds only a space or only punctuation', () {
      skipped(
        const TranslationSource(
          id: 'M1',
          englishSentence: 'I am going to the beach.',
          highlightStart: 4,
          highlightEnd: 5,
          correctedPhrase: 'a',
        ),
        'is empty',
      );
      skipped(
        const TranslationSource(
          id: 'M1',
          englishSentence: 'Yes ... I am going.',
          highlightStart: 4,
          highlightEnd: 7,
          correctedPhrase: 'a',
        ),
        'holds no words',
      );
    });

    test('no corrected Spanish for the part, as when the suggestion only '
        'removes words', () {
      skipped(point('I love him a lot.', 'I', ''), 'no corrected Spanish');
      skipped(point('I love him a lot.', 'I', ' . '), 'no corrected Spanish');
    });

    test('an English version that already contains the mark', () {
      skipped(
        point('I am **going** to the beach.', 'to', 'a'),
        'already contains the mark',
      );
    });
  });

  group('marking the answer', () {
    final question = buildTranslationQuestion(thinkingOf).question!;

    test('the saved correction is right', () {
      expect(checkTranslation(question, 'en cambiar'), isTrue);
    });

    test('checked strictly (step L.9): a capital, an extra space or a full '
        'stop inside the answer is not right; spaces around it do not '
        'count', () {
      expect(checkTranslation(question, '  en cambiar '), isTrue);
      expect(checkTranslation(question, 'En cambiar'), isFalse);
      expect(checkTranslation(question, 'en  cambiar'), isFalse);
      expect(checkTranslation(question, 'en cambiar.'), isFalse);
      expect(checkTranslation(question, 'EN CAMBIAR!'), isFalse);
    });

    test('accents must match', () {
      final accent = buildTranslationQuestion(
        point('My brother is at home.', 'is', 'está'),
      ).question!;
      expect(checkTranslation(accent, 'está'), isTrue);
      expect(checkTranslation(accent, 'esta'), isFalse);
    });

    test('no other wording is accepted, however close in meaning', () {
      expect(checkTranslation(question, 'de cambiar'), isFalse);
      expect(checkTranslation(question, 'en cambiarme'), isFalse);
      expect(checkTranslation(question, 'sobre cambiar'), isFalse);
    });

    test('he may translate the whole sentence: it is right when it holds '
        'the saved correction (Andrew, 5 Dec 2026)', () {
      expect(
        checkTranslation(question, 'Estoy pensando en cambiar de trabajo.'),
        isTrue,
      );
      expect(
        checkTranslation(question, 'Estoy pensando de cambiar de trabajo.'),
        isFalse,
      );
    });

    test('nothing typed is wrong', () {
      expect(checkTranslation(question, ''), isFalse);
      expect(checkTranslation(question, '  .  '), isFalse);
    });
  });

  group('the question format', () {
    Map<String, dynamic> raw({Map<String, dynamic> overrides = const {}}) => {
      ...buildTranslationQuestion(thinkingOf).question!.toJson(),
      ...overrides,
    };

    String? problemOf(Map<String, dynamic> json) {
      final result = parseQuestionList([json]);
      return result.problems.isEmpty ? null : result.problems.single.message;
    }

    test('a translation question is a recall question in the final '
        'round', () {
      final question = questionFromJson(raw());
      expect(question.phase, QuestionPhase.recall);
      expect(question.stage, LadderStage.consolidation);
      expect(raw()['stage'], 'consolidation');
      expect(raw()['game'], 'translate');
      expect(GameType.fromJson('translate'), GameType.translate);
      expect(GameType.translate.label, 'Translation');
    });

    test('its prompt must mark exactly one part', () {
      expect(
        problemOf(raw(overrides: {'prompt': 'I am thinking of changing.'})),
        contains('must mark the part to translate'),
      );
      expect(
        problemOf(raw(overrides: {'prompt': '**I** am **thinking**.'})),
        contains('exactly one span'),
      );
      expect(
        problemOf(raw(overrides: {'prompt': 'I am **thinking.'})),
        contains('unclosed'),
      );
    });

    test('it takes no options and no missing-word flag', () {
      expect(
        problemOf(
          raw(
            overrides: {
              'options': ['en cambiar', 'de cambiar'],
            },
          ),
        ),
        contains('"options" is only allowed'),
      );
      expect(
        problemOf(raw(overrides: {'missing_word': true})),
        contains('"missing_word" is only for phase 1'),
      );
    });

    test('the other recall games still take no marks', () {
      expect(
        promptMarkProblem('Voy **a** la playa.', GameType.spotError),
        contains('must not contain ** marks'),
      );
      expect(GameType.spotError.marksPrompt, isFalse);
      expect(GameType.repair.marksPrompt, isTrue);
      expect(GameType.translate.marksPrompt, isTrue);
      expect(GameType.translate.isPhase1, isFalse);
    });
  });

  group('the stage on the ladder', () {
    test('it is the final round, straight after Sentence ordering at '
        'stage 6 (Andrew, 5 Dec 2026)', () {
      expect(
        LadderStage.forGame(GameType.spotError, hasOptions: false),
        LadderStage.five,
      );
      expect(
        LadderStage.forGame(GameType.order, hasOptions: false),
        LadderStage.six,
      );
      expect(
        LadderStage.forGame(GameType.translate, hasOptions: false),
        LadderStage.consolidation,
      );
      expect(stageRank(LadderStage.six), stageRank(LadderStage.five) + 1);
      expect(consolidationRank, stageRank(LadderStage.six) + 1);
      expect(retiredRank, consolidationRank + 1);
      expect(LadderStage.fromJson(6), LadderStage.six);
      expect(LadderStage.six.gameDescription, 'order or match');
      expect(LadderStage.consolidation.gameDescription, 'translate');
    });

    test('right at Spot the error moves a mistake to the translation '
        'stage, and right there moves it to consolidation', () {
      const start = LadderPosition(stage: 5);
      final afterSpot = nextStage(start, at: LadderStage.five, right: true);
      expect(afterSpot, const LadderPosition(stage: 6));
      expect(
        nextStage(afterSpot, at: LadderStage.six, right: true),
        const LadderPosition(stage: consolidationRank),
      );
    });

    test('wrong at the translation stage drops back to Spot the error '
        'with the translation stage locked, and right there wins it '
        'back', () {
      final dropped = nextStage(
        const LadderPosition(stage: 6),
        at: LadderStage.six,
        right: false,
      );
      expect(dropped, const LadderPosition(stage: 5, lockedStage: 6));
      expect(
        nextStage(dropped, at: LadderStage.five, right: true),
        const LadderPosition(stage: 6),
      );
    });

    test('the Translation card comes after Spot the error among the '
        'mistake cards, and is locked while earlier stages are on show', () {
      expect(HomeGroup.yourMistakes.games.last, GameType.translate);
      expect(cardFirstStage(GameType.translate), consolidationRank);

      final spot = Question(
        id: 'M2-s5',
        game: GameType.spotError,
        category: 'Prepositions',
        type: QuestionType.grammar,
        prompt: 'Voy en la playa.',
        answers: const ['Voy a la playa.'],
      );
      final translation = buildTranslationQuestion(thinkingOf).question!;
      bool none(String id) => false;

      final early = cardStates([spot], fileIds: {spot.id}, passed: none);
      expect(early[GameType.translate]!.lock, CardLock.locked);
      expect(early[GameType.order]!.lock, CardLock.locked);

      final ready = cardStates(
        [translation],
        fileIds: {translation.id},
        passed: none,
      );
      expect(ready[GameType.translate]!.lock, CardLock.open);
      expect(ready[GameType.translate]!.open.single.id, 'M1-s6');
      expect(ready[GameType.spotError]!.lock, CardLock.empty);
      expect(ready[GameType.order]!.lock, CardLock.empty);
    });

    test('a group waits two weeks after Spot the error and two weeks '
        'after the translation stage, before the final round', () {
      expect(gapAfterStage(5), const Duration(days: 14));
      expect(gapAfterStage(6), const Duration(days: 14));
      expect(finalRoundRank, consolidationRank);
      expect(gapAfterStage(finalRoundRank), isNull);
    });
  });

  group('from a practice item', () {
    PracticeItem item({
      String english = 'I am going to the beach.',
      int? start = 11,
      int? end = 13,
      String correctedPhrase = 'a',
    }) {
      final now = DateTime(2026, 11, 30);
      return PracticeItem(
        id: 'item-1',
        changedAt: now,
        createdAt: now,
        language: 'spanish',
        originalSentence: 'Voy en la playa.',
        correctedSentence: 'Voy a la playa.',
        originalPhrase: 'en',
        correctedPhrase: correctedPhrase,
        originalStart: 4,
        originalEnd: 6,
        correctedStart: 4,
        correctedEnd: 5,
        explanation: 'ir a + place',
        englishSentence: english,
        englishHighlightStart: start,
        englishHighlightEnd: end,
        category: PracticeCategory.grammar,
        subcategory: PracticeSubcategory.prepositions,
        contextText: '',
        inputMode: PracticeInputMode.typed,
        ladderStage: 0,
        lockedStage: 0,
        retired: false,
      );
    }

    test('the stored English version, highlight and corrected phrase make '
        'the question', () {
      final source = item().toTranslationSource();
      expect(source.id, 'item-1');
      expect(source.category, 'Prepositions');
      expect(source.type, QuestionType.grammar);

      final question = buildTranslationQuestion(source).question!;
      expect(question.id, 'item-1-s6');
      expect(question.item, 'item-1');
      expect(question.prompt, 'I am going **to** the beach.');
      expect(question.answers, ['a']);
      expect(question.explanation, 'ir a + place');
      expect(checkTranslation(question, 'a'), isTrue);
      expect(checkTranslation(question, 'en'), isFalse);
    });

    test('an item with no English version or no highlight has no '
        'translation question', () {
      expect(
        buildTranslationQuestion(
          item(english: '').toTranslationSource(),
        ).isBuilt,
        isFalse,
      );
      expect(
        buildTranslationQuestion(
          item(start: null, end: null).toTranslationSource(),
        ).isBuilt,
        isFalse,
      );
    });
  });
}
