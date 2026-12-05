// The question prompt in a test program (build step L.8a; decision G14).
//
// Purpose: show Andrew the prompt that will write the games' questions, on
// his own mistakes, before the app uses it (step L.8b). One AI call per
// mistake. No app code calls this.
//
// What the code decides, never the AI (P.7's rules, kept):
// - how much of his sentence is shown (the whole sentence up to 15 words,
//   otherwise 6 words either side of the change, cut at a sentence end);
// - which words are marked (only the changed words, widened to whole
//   words; for Choose a correction one stretch from the first change to
//   the last);
// - whether the Spot the error sentence is already correct or has the
//   mistake (at random, about one in three correct; to review later).
//
// What the AI writes, with the original games' rules: the wrong options for
// Choose a correction, the focus line and the hint, the new sentences for
// Fill the gap (with options and typed) and Spot the error, a Matching
// pair where the point has one, and the rule and meaning lines.
//
// Every question is checked with P.1's parser and the checks the brief
// lists, and the report shows each mistake, every question written for it,
// which checks failed, and the cost and time per mistake.
//
// Run offline (no API calls):
//   flutter test test/practice_question_prompt_harness.dart --exclude-tags live
//
// Run live deliberately (one call per mistake on GPT-5.5; real cost). The
// key comes from OPENAI_API_KEY in your terminal or, failing that, the .env
// file in the project folder:
//   QUESTIONS_LIVE=true \
//   flutter test test/practice_question_prompt_harness.dart --tags live --timeout none
//
// Optional settings:
// - QUESTIONS_ROWS: how many rows of the Test Review export to use,
//   defaults to 10. "all" uses every row.
// - QUESTIONS_FIRST_ROW: skip this many rows first, defaults to 0, so a
//   second run can look at different mistakes.
// - QUESTIONS_MADE_UP: "off" leaves out the made-up mistakes kept below;
//   on by default.
// - QUESTIONS_CSV: the export, defaults to secrets/test_review.csv.
// - QUESTIONS_OUTPUT: the report, defaults to docs/practice_question_prompt.md.
// - QUESTIONS_MODEL: defaults to gpt-5.5.
// - QUESTIONS_SEED: a number, to repeat the same random choices (option
//   order and which Spot the error sentences are already correct).
// - QUESTIONS_CALL_DELAY_MS: pause between calls, defaults to 300.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_builder.dart';
import 'package:spanish_correction_app/features/practice/domain/question_parser.dart';
import 'package:spanish_correction_app/features/practice/domain/sentence_diff.dart';
import 'package:spanish_correction_app/features/practice/domain/test_review_csv.dart';

import 'shared/model_pricing.dart';
import 'shared/openai_key.dart';

/// The model, in one setting (the app's usual model for its other calls).
const String defaultQuestionsModel = 'gpt-5.5';
const String defaultQuestionsOutputPath = 'docs/practice_question_prompt.md';
const String defaultQuestionsCsvPath = 'secrets/test_review.csv';
const int defaultQuestionsRows = 10;

/// The focus line's and the hint's word limits (the original's rules).
const int focusMaxWords = 6;
const int hintMaxWords = 12;

/// The label on a Fill the gap sentence with options.
const String newExampleLabel = '(new example)';

/// The grammar words a focus line or hint may use. Every other grammar word
/// is flagged.
const List<String> allowedGrammarWords = [
  'masculine',
  'feminine',
  'singular',
  'plural',
  'past',
  'present',
  'subjunctive',
];

/// Grammar words the original's rules keep out of a focus line or hint.
const List<String> flaggedGrammarWords = [
  'verb',
  'verbs',
  'noun',
  'nouns',
  'adjective',
  'adjectives',
  'adverb',
  'adverbs',
  'pronoun',
  'pronouns',
  'preposition',
  'prepositions',
  'article',
  'articles',
  'infinitive',
  'gerund',
  'participle',
  'conjugate',
  'conjugation',
  'indicative',
  'imperative',
  'conditional',
  'preterite',
  'imperfect',
  'tense',
  'clause',
  'agreement',
  'agree',
  'auxiliary',
  'reflexive',
  'object',
  'subject',
  'mood',
];

// ---------------------------------------------------------------------------
// The mistakes
// ---------------------------------------------------------------------------

/// One mistake to write questions for.
class PromptMistake {
  const PromptMistake({
    required this.id,
    required this.written,
    required this.corrected,
    required this.category,
    this.subcategory = '',
    this.explanation = '',
    this.message = '',
    this.note = '',
  });

  final String id;

  /// The sentence as he wrote it and as corrected.
  final String written;
  final String corrected;

  /// One of Corregir's four categories, and the subcategory label or empty.
  final String category;
  final String subcategory;

  final String explanation;

  /// The whole message the mistake came from, or empty.
  final String message;

  /// For the made-up mistakes: what each one is there to try.
  final String note;

  QuestionSource toSource() => QuestionSource(
    id: id,
    originalSentence: written,
    correctedSentence: corrected,
    explanation: explanation,
    category: subcategory.isEmpty ? category : subcategory,
    type: questionTypeForCategory(category),
  );
}

/// A few made-up mistakes kept in the program, so every kind is tried even
/// when his own rows have none: a missing word, a mistake in two places, a
/// verb form, a preposition and a long sentence.
const List<PromptMistake> madeUpMistakes = [
  PromptMistake(
    id: 'made-up-missing-word',
    written: 'El sábado voy cine con mis amigos.',
    corrected: 'El sábado voy al cine con mis amigos.',
    category: PracticeCategory.grammar,
    subcategory: 'Articles',
    explanation: 'ir a + el = al before a place',
    message: 'Hola! El sábado voy cine con mis amigos. ¿Quieres venir?',
    note: 'a missing word',
  ),
  PromptMistake(
    id: 'made-up-two-places',
    written: 'Ayer fue a la tienda y compré pan por mi madre.',
    corrected: 'Ayer fui a la tienda y compré pan para mi madre.',
    category: PracticeCategory.grammar,
    subcategory: 'Verb forms',
    explanation: 'yo fui = I went; para = for (someone)',
    message: 'Ayer fue a la tienda y compré pan por mi madre. Estaba cansado.',
    note: 'a mistake in two places',
  ),
  PromptMistake(
    id: 'made-up-verb-form',
    written: 'Espero que tienes un buen viaje.',
    corrected: 'Espero que tengas un buen viaje.',
    category: PracticeCategory.grammar,
    subcategory: 'Subjunctive',
    explanation: 'esperar que + subjunctive',
    message: '¡Qué bien! Espero que tienes un buen viaje.',
    note: 'a verb form',
  ),
  PromptMistake(
    id: 'made-up-preposition',
    written: 'Estoy pensando de cambiar de trabajo.',
    corrected: 'Estoy pensando en cambiar de trabajo.',
    category: PracticeCategory.grammar,
    subcategory: 'Prepositions',
    explanation: 'pensar en + infinitive = to be thinking of doing something',
    note: 'a preposition with a Matching pair',
  ),
  PromptMistake(
    id: 'made-up-long-sentence',
    written:
        'La semana pasada mis compañeros de trabajo y yo fuimos a un '
        'restaurante nuevo que está cerca de la oficina y la comida fue '
        'muy rico pero un poco cara.',
    corrected:
        'La semana pasada mis compañeros de trabajo y yo fuimos a un '
        'restaurante nuevo que está cerca de la oficina y la comida fue '
        'muy rica pero un poco cara.',
    category: PracticeCategory.grammar,
    subcategory: 'Gender agreement',
    explanation: 'la comida is feminine, so rica',
    note: 'a long sentence, so only part of it is shown',
  ),
];

/// His mistake from a Test Review row (P.11's reader). The sheet keeps no
/// separate message, so the text as written stands for it.
PromptMistake mistakeFromRow(TestReviewRow row) => PromptMistake(
  id: row.itemId.isEmpty ? 'row-${row.rowNumber}' : row.itemId,
  written: row.original,
  corrected: row.corrected,
  category: row.category,
  subcategory: row.subcategory?.label ?? '',
  explanation: explanationWithoutCorrection(row.explanation, row.corrected),
  message: row.original,
);

/// The rows the switch chooses: [count] rows after skipping [skip]; null
/// count means every row.
List<TestReviewRow> chosenRows(
  List<TestReviewRow> rows, {
  int? count,
  int skip = 0,
}) {
  final after = rows.skip(skip);
  return (count == null ? after : after.take(count)).toList();
}

// ---------------------------------------------------------------------------
// What the code decides
// ---------------------------------------------------------------------------

/// The code's part of one mistake's questions.
class CodePart {
  const CodePart({
    required this.window,
    required this.writtenWindow,
    required this.repairPrompt,
    required this.choosePrompt,
    required this.boldWritten,
    required this.boldCorrected,
    required this.missingWord,
    required this.spotErrorAlreadyCorrect,
    this.chooseProblem,
  });

  /// The corrected window: how much of the corrected sentence is shown.
  final String window;

  /// The same window as he wrote it, with no marks.
  final String writtenWindow;

  /// Repair's prompt: the window as written with each changed word marked.
  final String repairPrompt;

  /// Choose a correction's prompt: the window as written with one marked
  /// stretch from the first change to the last. Empty when [chooseProblem]
  /// says why there is none.
  final String choosePrompt;

  /// The marked stretch as written, and the words that replace it.
  final String boldWritten;
  final String boldCorrected;

  /// Whether he left a word out (the words either side are marked).
  final bool missingWord;

  /// The code's random choice for Spot the error.
  final bool spotErrorAlreadyCorrect;

  /// Why there is no Choose a correction question, or null.
  final String? chooseProblem;
}

/// Works out the code's part, or returns the reason it cannot. Uses P.7's
/// rules through [buildQuestions]: the Repair question it builds holds the
/// window and the marks.
({CodePart? part, String? problem}) codePartFor(
  PromptMistake mistake, {
  required Random random,
}) {
  final source = mistake.toSource();
  final change = findChange(source);
  if (change == null) {
    return (
      part: null,
      problem:
          'the sentence as written and as corrected do not differ by a word',
    );
  }
  final built = buildQuestions(source, random: Random(0));
  final repair = built.forGame(GameType.repair);
  if (repair == null) {
    final why = built.skipped
        .where((s) => s.game == GameType.repair)
        .map((s) => s.reason)
        .join('; ');
    return (part: null, problem: 'P.7 built no Repair question: $why');
  }
  final window = change.correctedWindow;
  final runs = repair.promptRuns;
  final first = runs.indexWhere((r) => r.marked);
  final last = runs.lastIndexWhere((r) => r.marked);
  var prefix = runs.take(first).map((r) => r.text).join();
  var middle = runs.sublist(first, last + 1).map((r) => r.text).join();
  var suffix = runs.skip(last + 1).map((r) => r.text).join();

  String? chooseProblem;
  var answer = '';
  if (!window.startsWith(prefix) ||
      !window.endsWith(suffix) ||
      prefix.length + suffix.length > window.length) {
    chooseProblem =
        'the words around the marks are not the same in the corrected '
        'window';
  } else {
    answer = window.substring(prefix.length, window.length - suffix.length);
    // Spaces at the edges belong to the sentence, not the answer.
    final lead = answer.length - answer.trimLeft().length;
    final trail = answer.length - answer.trimRight().length;
    prefix += answer.substring(0, lead);
    suffix = answer.substring(answer.length - trail) + suffix;
    answer = answer.trim();
    if (answer.isEmpty) {
      chooseProblem =
          'the change only removes words, so there is nothing to choose';
    }
  }
  final choosePrompt = chooseProblem == null
      ? '$prefix$promptMark$middle$promptMark$suffix'
      : '';
  return (
    part: CodePart(
      window: window,
      writtenWindow: repair.promptText,
      repairPrompt: repair.prompt,
      choosePrompt: choosePrompt,
      boldWritten: middle,
      boldCorrected: answer,
      missingWord: repair.missingWord,
      spotErrorAlreadyCorrect: random.nextInt(3) == 0,
      chooseProblem: chooseProblem,
    ),
    problem: null,
  );
}

// ---------------------------------------------------------------------------
// The prompt
// ---------------------------------------------------------------------------

/// The instructions for the one call per mistake. L.8b moves them into
/// the app once Andrew is content with the samples.
const String questionPromptInstructions = '''
You write practice questions for a learner of Spanish, from one mistake they made. The program has already decided how much of their sentence is shown and which words are marked in bold. Never rewrite, shorten or extend their sentence, and never change which words are bold.

You are given: the sentence as written and as corrected, the part of it that is shown (the window), the bold words as written and the words that replace them, whether a word was left out, the category and subcategory, the explanation, and the whole message the sentence came from when there is one. Read the message to understand what the learner meant.

Write these, in Spanish except where English is asked for:

1. choose_wrong_options (Choose a correction): two or three wrong replacements for the bold words. With the right replacement there will be three or four options and exactly one right. A wrong option must be really wrong in this sentence: never the learner's own unchanged wording, never a synonym or another acceptable wording, never a second right answer. Each option replaces the whole bold stretch, so when a word was left out, write whole replacement phrases for the bold words, not single words. Keep the options the same shape and length as the right one.

2. focus: a focus line of 6 words at most, in English, naming what to look at without giving the answer.

3. hint: a hint of 12 words at most, in plain spoken English, nudging towards the rule. The focus and the hint must never contain the answer, the corrected words or any option. Use no grammar words except masculine, feminine, singular, plural, past, present and subjunctive.

4. fill_gap_options (Fill the gap with options): a new short sentence on the same pattern, not the learner's sentence, with exactly one gap written ___ . Give the right answer and two or three wrong options; exactly one option is right. The rest of the sentence must make only one option fit.

5. fill_gap_typed (Fill the gap typed): another new sentence on the same pattern with exactly one gap written ___ . When the answer is a verb form, put the base verb in brackets straight after the gap, for example: Espero que ___ (tener) un buen viaje. Otherwise put nothing in brackets. Give the answer.

6. spot_error (Spot the error): a new sentence on the same pattern, with nothing marked. The request says whether it must contain the same kind of mistake or be already correct. Give the sentence and its corrected version; when it is already correct, the corrected version is the same sentence, character for character.

7. match_pair (Matching): one short pattern pair if the point has one, such as a verb and its preposition ("pensar" and "en") or a short phrase and its meaning in English. Each side at most four words. If the point has no such pair, set has_pair to false and leave both sides empty.

8. rule: the pattern, briefly, for the result screen, for example "pensar en + infinitive". meaning: what it means, in English, for example "to be thinking of doing something".

Use the same kind of Spanish as the learner's sentence. Answer with the JSON object only.''';

/// The response shape the call asks for (structured output, strict).
const Map<String, Object?> questionResponseFormat = {
  'type': 'json_schema',
  'json_schema': {
    'name': 'practice_questions',
    'strict': true,
    'schema': {
      'type': 'object',
      'additionalProperties': false,
      'required': [
        'choose_wrong_options',
        'focus',
        'hint',
        'fill_gap_options',
        'fill_gap_typed',
        'spot_error',
        'match_pair',
        'rule',
        'meaning',
      ],
      'properties': {
        'choose_wrong_options': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'focus': {'type': 'string'},
        'hint': {'type': 'string'},
        'fill_gap_options': {
          'type': 'object',
          'additionalProperties': false,
          'required': ['sentence', 'answer', 'wrong_options'],
          'properties': {
            'sentence': {'type': 'string'},
            'answer': {'type': 'string'},
            'wrong_options': {
              'type': 'array',
              'items': {'type': 'string'},
            },
          },
        },
        'fill_gap_typed': {
          'type': 'object',
          'additionalProperties': false,
          'required': ['sentence', 'answer'],
          'properties': {
            'sentence': {'type': 'string'},
            'answer': {'type': 'string'},
          },
        },
        'spot_error': {
          'type': 'object',
          'additionalProperties': false,
          'required': ['sentence', 'corrected'],
          'properties': {
            'sentence': {'type': 'string'},
            'corrected': {'type': 'string'},
          },
        },
        'match_pair': {
          'type': 'object',
          'additionalProperties': false,
          'required': ['has_pair', 'left', 'right'],
          'properties': {
            'has_pair': {'type': 'boolean'},
            'left': {'type': 'string'},
            'right': {'type': 'string'},
          },
        },
        'rule': {'type': 'string'},
        'meaning': {'type': 'string'},
      },
    },
  },
};

/// The user message for one mistake: what the code decided, as JSON.
String questionRequest(PromptMistake mistake, CodePart part) =>
    const JsonEncoder.withIndent('  ').convert({
      'sentence_as_written': mistake.written,
      'sentence_as_corrected': mistake.corrected,
      'window_shown_as_written': part.writtenWindow,
      'window_shown_as_corrected': part.window,
      'bold_words_as_written': part.boldWritten,
      'bold_words_corrected': part.boldCorrected,
      'word_left_out': part.missingWord,
      'category': mistake.category,
      'subcategory': mistake.subcategory,
      'explanation': mistake.explanation,
      'whole_message': mistake.message,
      'spot_error_sentence_must_be': part.spotErrorAlreadyCorrect
          ? 'already correct'
          : 'with the same kind of mistake',
    });

// ---------------------------------------------------------------------------
// The AI's reply
// ---------------------------------------------------------------------------

/// What the AI wrote for one mistake.
class AiPart {
  const AiPart({
    required this.chooseWrongOptions,
    required this.focus,
    required this.hint,
    required this.fillGapSentence,
    required this.fillGapAnswer,
    required this.fillGapWrongOptions,
    required this.typedSentence,
    required this.typedAnswer,
    required this.spotSentence,
    required this.spotCorrected,
    required this.hasPair,
    required this.pairLeft,
    required this.pairRight,
    required this.rule,
    required this.meaning,
  });

  final List<String> chooseWrongOptions;
  final String focus;
  final String hint;
  final String fillGapSentence;
  final String fillGapAnswer;
  final List<String> fillGapWrongOptions;
  final String typedSentence;
  final String typedAnswer;
  final String spotSentence;
  final String spotCorrected;
  final bool hasPair;
  final String pairLeft;
  final String pairRight;
  final String rule;
  final String meaning;
}

/// Reads the AI's JSON reply. Throws [FormatException] when it does not
/// have the shape asked for.
AiPart parseAiPart(String text) {
  final decoded = jsonDecode(text);
  if (decoded is! Map) throw const FormatException('not a JSON object');
  Map<dynamic, dynamic> obj(String key) {
    final v = decoded[key];
    if (v is! Map) throw FormatException('"$key" is not an object');
    return v;
  }

  String str(Map<dynamic, dynamic> m, String key) {
    final v = m[key];
    if (v is! String) throw FormatException('"$key" is not text');
    return v.trim();
  }

  List<String> list(Map<dynamic, dynamic> m, String key) {
    final v = m[key];
    if (v is! List || v.any((e) => e is! String)) {
      throw FormatException('"$key" is not a list of text');
    }
    return [for (final e in v) (e as String).trim()];
  }

  final fill = obj('fill_gap_options');
  final typed = obj('fill_gap_typed');
  final spot = obj('spot_error');
  final pair = obj('match_pair');
  final hasPair = pair['has_pair'];
  if (hasPair is! bool) {
    throw const FormatException('"has_pair" is not true or false');
  }
  return AiPart(
    chooseWrongOptions: list(decoded, 'choose_wrong_options'),
    focus: str(decoded, 'focus'),
    hint: str(decoded, 'hint'),
    fillGapSentence: str(fill, 'sentence'),
    fillGapAnswer: str(fill, 'answer'),
    fillGapWrongOptions: list(fill, 'wrong_options'),
    typedSentence: str(typed, 'sentence'),
    typedAnswer: str(typed, 'answer'),
    spotSentence: str(spot, 'sentence'),
    spotCorrected: str(spot, 'corrected'),
    hasPair: hasPair,
    pairLeft: str(pair, 'left'),
    pairRight: str(pair, 'right'),
    rule: str(decoded, 'rule'),
    meaning: str(decoded, 'meaning'),
  );
}

// ---------------------------------------------------------------------------
// Putting the questions together, and the checks
// ---------------------------------------------------------------------------

/// The questions for one mistake, in P.1's JSON format, ladder order. Each
/// entry is the JSON object as the app would store it.
List<Map<String, Object?>> assembleQuestions({
  required PromptMistake mistake,
  required CodePart part,
  required AiPart ai,
  required Random random,
}) {
  final shared = <String, Object?>{
    'item': mistake.id,
    'type': mistake.toSource().type.jsonValue,
    'category': mistake.toSource().category,
    'explanation': mistake.explanation,
    if (ai.rule.isNotEmpty) 'rule': ai.rule,
    if (ai.meaning.isNotEmpty) 'meaning': ai.meaning,
  };
  List<String> shuffled(List<String> items) => [...items]..shuffle(random);
  return [
    if (part.chooseProblem == null)
      {
        'id': '${mistake.id}-s1',
        'game': GameType.chooseCorrection.jsonValue,
        ...shared,
        'prompt': part.choosePrompt,
        'answers': [part.boldCorrected],
        'options': shuffled([part.boldCorrected, ...ai.chooseWrongOptions]),
        if (part.missingWord) 'missing_word': true,
        'focus': ai.focus,
        'hint': ai.hint,
      },
    {
      'id': '${mistake.id}-s2',
      'game': GameType.fillGap.jsonValue,
      ...shared,
      'prompt': '$newExampleLabel ${ai.fillGapSentence}',
      'answers': [ai.fillGapAnswer],
      'options': shuffled([ai.fillGapAnswer, ...ai.fillGapWrongOptions]),
    },
    {
      'id': '${mistake.id}-s3',
      'game': GameType.repair.jsonValue,
      ...shared,
      'prompt': part.repairPrompt,
      'answers': [part.window],
      if (part.missingWord) 'missing_word': true,
      'focus': ai.focus,
      'hint': ai.hint,
    },
    {
      'id': '${mistake.id}-s4',
      'game': GameType.fillGap.jsonValue,
      ...shared,
      'prompt': ai.typedSentence,
      'answers': [ai.typedAnswer],
    },
    {
      'id': '${mistake.id}-s5',
      'game': GameType.spotError.jsonValue,
      ...shared,
      'prompt': ai.spotSentence,
      'answers': [ai.spotCorrected],
    },
  ];
}

int wordCount(String text) =>
    text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;

/// Lower case with spaces collapsed and outer punctuation off, for "is this
/// the same sentence" checks.
String sameKey(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'^[¿¡"«(]+|[.,;:!?"»)]+$'), '');

/// Whether [text] holds [phrase] as whole words, case ignored. A phrase of
/// one letter is not looked for, because English hints are full of "a".
bool holdsPhrase(String text, String phrase) {
  final p = phrase.trim().toLowerCase();
  if (p.replaceAll(RegExp(r'\W'), '').length < 2) return false;
  final pattern = RegExp(
    '(^|[^\\p{L}])${RegExp.escape(p)}(\$|[^\\p{L}])',
    unicode: true,
  );
  return pattern.hasMatch(text.toLowerCase());
}

/// The grammar words in [text] the original's rules keep out.
List<String> grammarWordsIn(String text) {
  final words = RegExp(
    r'[a-zA-Z]+',
  ).allMatches(text.toLowerCase()).map((m) => m.group(0)!).toSet();
  return [
    for (final w in flaggedGrammarWords)
      if (words.contains(w)) w,
  ];
}

/// The checks for one mistake's questions: every problem found, in plain
/// English. Empty when everything passed.
List<String> checkQuestions({
  required PromptMistake mistake,
  required CodePart part,
  required AiPart ai,
  required List<Map<String, Object?>> questions,
}) {
  final problems = <String>[];
  final parsed = <String, Question>{};
  for (final json in questions) {
    final id = json['id']! as String;
    try {
      parsed[id] = questionFromJson(json);
    } on FormatException catch (e) {
      problems.add('${_gameName(id)} does not parse: ${e.message}');
    }
  }

  final own = {
    sameKey(mistake.written),
    sameKey(mistake.corrected),
    sameKey(part.writtenWindow),
    sameKey(part.window),
  };
  bool isOwnSentence(String s) => own.contains(sameKey(s));

  // Choose a correction. His own wording and a second right answer are
  // looked for even when the parser has already refused the question.
  if (part.chooseProblem == null) {
    for (final o in ai.chooseWrongOptions) {
      if (sameKey(o) == sameKey(part.boldWritten)) {
        problems.add('Choose a correction offers his own wording "$o"');
      }
      if (sameKey(o) == sameKey(part.boldCorrected)) {
        problems.add('Choose a correction offers the right answer twice');
      }
    }
  }
  final choose = parsed['${mistake.id}-s1'];
  if (choose != null) {
    final options = choose.options ?? const [];
    if (options.length < 3 || options.length > 4) {
      problems.add(
        'Choose a correction has ${options.length} options, not 3 or 4',
      );
    }
    final putBack = choose.replaceMarkedSpans(part.boldCorrected);
    if (sentenceWords(putBack).join(' ') !=
        sentenceWords(part.window).join(' ')) {
      problems.add(
        'Choose a correction with its answer put back reads "$putBack", '
        'not the corrected window "${part.window}"',
      );
    }
  }

  // The two new Fill the gap sentences and the Spot the error sentence.
  void gapChecks(String name, String sentence, String answer) {
    final gaps = '___'.allMatches(sentence).length;
    if (gaps != 1) problems.add('$name has $gaps gaps, not one');
    if (answer.isEmpty) problems.add('$name has no answer');
    if (isOwnSentence(sentence.replaceAll('___', answer))) {
      problems.add('$name is his own sentence, not a new one');
    }
  }

  gapChecks('Fill the gap with options', ai.fillGapSentence, ai.fillGapAnswer);
  final fillOptions = 1 + ai.fillGapWrongOptions.length;
  if (fillOptions < 3 || fillOptions > 4) {
    problems.add('Fill the gap with options has $fillOptions options');
  }
  gapChecks('Fill the gap typed', ai.typedSentence, ai.typedAnswer);
  if (RegExp(r'\(').hasMatch(ai.typedSentence) &&
      !RegExp(r'___\s*\([^)]+\)').hasMatch(ai.typedSentence)) {
    problems.add(
      'Fill the gap typed has brackets, but not straight after the gap',
    );
  }

  if (ai.spotSentence.contains('**') || ai.spotSentence.contains('___')) {
    problems.add('Spot the error has marks or a gap');
  }
  if (isOwnSentence(ai.spotSentence)) {
    problems.add('Spot the error is his own sentence, not a new one');
  }
  final spotSame = ai.spotSentence.trim() == ai.spotCorrected.trim();
  if (part.spotErrorAlreadyCorrect && !spotSame) {
    problems.add(
      'Spot the error was to be already correct, but its corrected version '
      'differs',
    );
  }
  if (!part.spotErrorAlreadyCorrect && spotSame) {
    problems.add(
      'Spot the error was to have the mistake, but it is already correct',
    );
  }

  // The focus line and the hint.
  if (wordCount(ai.focus) > focusMaxWords) {
    problems.add(
      'the focus line has ${wordCount(ai.focus)} words, over $focusMaxWords',
    );
  }
  if (wordCount(ai.hint) > hintMaxWords) {
    problems.add(
      'the hint has ${wordCount(ai.hint)} words, over $hintMaxWords',
    );
  }
  final giveaways = {
    part.boldCorrected,
    ...ai.chooseWrongOptions,
    ai.fillGapAnswer,
    ai.typedAnswer,
  };
  for (final entry in {'focus line': ai.focus, 'hint': ai.hint}.entries) {
    for (final g in giveaways) {
      if (holdsPhrase(entry.value, g)) {
        problems.add('the ${entry.key} gives away "$g"');
      }
    }
    final grammar = grammarWordsIn(entry.value);
    if (grammar.isNotEmpty) {
      problems.add(
        'the ${entry.key} uses grammar words: ${grammar.join(', ')}',
      );
    }
  }

  // Matching, and the result screen lines.
  if (ai.hasPair) {
    if (ai.pairLeft.isEmpty || ai.pairRight.isEmpty) {
      problems.add('the Matching pair has an empty side');
    }
    if (wordCount(ai.pairLeft) > 4 || wordCount(ai.pairRight) > 4) {
      problems.add('the Matching pair is longer than four words a side');
    }
    if (sameKey(ai.pairLeft) == sameKey(ai.pairRight)) {
      problems.add('the Matching pair has the same words on both sides');
    }
  }
  if (ai.rule.isEmpty) problems.add('there is no rule line');
  if (ai.meaning.isEmpty) problems.add('there is no meaning line');
  return problems;
}

String _gameName(String id) => switch (id.split('-').last) {
  's1' => 'Choose a correction',
  's2' => 'Fill the gap with options',
  's3' => 'Repair',
  's4' => 'Fill the gap typed',
  's5' => 'Spot the error',
  _ => id,
};

/// The Matching pairs of several mistakes as one round, in P.1's format,
/// or null when fewer than two mistakes have a pair.
Map<String, Object?>? matchRoundFrom(List<AiPart> parts) {
  final pairs = [
    for (final p in parts)
      if (p.hasPair && p.pairLeft.isNotEmpty && p.pairRight.isNotEmpty)
        [p.pairLeft, p.pairRight],
  ];
  if (pairs.length < 2) return null;
  return {
    'id': 'sample-match',
    'game': GameType.match.jsonValue,
    'type': QuestionType.grammar.jsonValue,
    'category': 'Matching',
    'prompt': defaultMatchPrompt,
    'answers': pairs.take(matchRoundMaxPairs).toList(),
  };
}

// ---------------------------------------------------------------------------
// The call
// ---------------------------------------------------------------------------

class QuestionCallException implements Exception {
  const QuestionCallException(this.message);
  final String message;
  @override
  String toString() => message;
}

class CallResult {
  const CallResult({
    required this.text,
    required this.inputTokens,
    required this.outputTokens,
    required this.ms,
  });
  final String text;
  final int inputTokens;
  final int outputTokens;
  final int ms;
}

/// One call, with up to three retries on a failed connection.
Future<CallResult> callForQuestions({
  required HttpClient httpClient,
  required String apiKey,
  required String model,
  required String request,
}) async {
  final stopwatch = Stopwatch()..start();
  var attempt = 0;
  while (true) {
    try {
      final http = await httpClient
          .postUrl(Uri.https('api.openai.com', '/v1/chat/completions'))
          .timeout(const Duration(seconds: 15));
      http.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $apiKey')
        ..set(HttpHeaders.contentTypeHeader, ContentType.json.mimeType);
      http.add(
        utf8.encode(
          jsonEncode({
            'model': model,
            'messages': [
              {'role': 'system', 'content': questionPromptInstructions},
              {'role': 'user', 'content': request},
            ],
            'response_format': questionResponseFormat,
          }),
        ),
      );
      final response = await http.close().timeout(const Duration(seconds: 180));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw QuestionCallException('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final choices = decoded['choices'] as List<dynamic>;
      final message = (choices.first as Map<String, dynamic>)['message'];
      final content = (message as Map<String, dynamic>)['content'] as String?;
      if (content == null || content.trim().isEmpty) {
        throw const QuestionCallException('the reply was empty');
      }
      final usage = decoded['usage'] as Map<String, dynamic>? ?? const {};
      stopwatch.stop();
      return CallResult(
        text: content.trim(),
        inputTokens: (usage['prompt_tokens'] as num?)?.toInt() ?? 0,
        outputTokens: (usage['completion_tokens'] as num?)?.toInt() ?? 0,
        ms: stopwatch.elapsedMilliseconds,
      );
    } on Exception catch (e) {
      attempt++;
      if (attempt > 3) {
        throw QuestionCallException('the call failed after retries: $e');
      }
      final pause = Duration(seconds: 1 << attempt);
      // ignore: avoid_print
      print('    call failed ($e); retrying in ${pause.inSeconds}s');
      await Future<void>.delayed(pause);
    }
  }
}

// ---------------------------------------------------------------------------
// One mistake's result, and the report
// ---------------------------------------------------------------------------

class MistakeResult {
  const MistakeResult({
    required this.mistake,
    this.part,
    this.ai,
    this.questions = const [],
    this.problems = const [],
    this.error,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.ms = 0,
  });

  final PromptMistake mistake;
  final CodePart? part;
  final AiPart? ai;
  final List<Map<String, Object?>> questions;

  /// The checks that failed.
  final List<String> problems;

  /// Why no questions were written (the code could not do its part, or
  /// the call failed), or null.
  final String? error;
  final int inputTokens;
  final int outputTokens;
  final int ms;

  bool get passed => error == null && problems.isEmpty;
}

/// Everything after the call for one mistake: read the reply, put the
/// questions together and check them.
MistakeResult resultFromReply({
  required PromptMistake mistake,
  required CodePart part,
  required CallResult reply,
  required Random random,
}) {
  final AiPart ai;
  try {
    ai = parseAiPart(reply.text);
  } on FormatException catch (e) {
    return MistakeResult(
      mistake: mistake,
      part: part,
      error: 'the reply could not be read: ${e.message}',
      inputTokens: reply.inputTokens,
      outputTokens: reply.outputTokens,
      ms: reply.ms,
    );
  }
  final questions = assembleQuestions(
    mistake: mistake,
    part: part,
    ai: ai,
    random: random,
  );
  return MistakeResult(
    mistake: mistake,
    part: part,
    ai: ai,
    questions: questions,
    problems: [
      if (part.chooseProblem != null)
        'no Choose a correction question: ${part.chooseProblem}',
      ...checkQuestions(
        mistake: mistake,
        part: part,
        ai: ai,
        questions: questions,
      ),
    ],
    inputTokens: reply.inputTokens,
    outputTokens: reply.outputTokens,
    ms: reply.ms,
  );
}

String _seconds(int ms) => '${(ms / 1000).toStringAsFixed(1)} s';

String buildQuestionReport({
  required String model,
  required List<MistakeResult> results,
  required DateTime generatedAt,
}) {
  final b = StringBuffer();
  final input = results.fold<int>(0, (s, r) => s + r.inputTokens);
  final output = results.fold<int>(0, (s, r) => s + r.outputTokens);
  final ms = results.fold<int>(0, (s, r) => s + r.ms);
  final total = estimateCostUsd(
    model: model,
    inputTokens: input,
    outputTokens: output,
  );
  final called = results.where((r) => r.ai != null).length;
  final passed = results.where((r) => r.passed).length;
  final errors = results.where((r) => r.error != null).length;

  b
    ..writeln('# Game questions written by the AI: samples')
    ..writeln()
    ..writeln(
      'Made ${generatedAt.toUtc().toIso8601String()} on `$model`, one call '
      'per mistake.',
    )
    ..writeln()
    ..writeln('## Summary')
    ..writeln()
    ..writeln('- Mistakes: ${results.length}')
    ..writeln('- Every check passed: $passed of ${results.length}')
    ..writeln('- Stopped before any questions: $errors')
    ..writeln('- Total cost: ${total.display}')
    ..writeln(
      '- Average cost per mistake: '
      '${called == 0 ? 'n/a' : estimateCostUsd(model: model, inputTokens: input ~/ called, outputTokens: output ~/ called).display}',
    )
    ..writeln(
      '- Average time per mistake: '
      '${called == 0 ? 'n/a' : _seconds(ms ~/ called)}',
    )
    ..writeln()
    ..writeln(
      'The code decides how much of the sentence is shown, which words are '
      'bold, and whether the Spot the error sentence is already correct. '
      'Everything else in each question is written by the AI. The checks '
      'are automatic, so please read the questions too: whether the wrong '
      'options are really wrong and the hints are helpful is for you to '
      'judge.',
    )
    ..writeln();

  for (final r in results) {
    final m = r.mistake;
    b
      ..writeln('---')
      ..writeln()
      ..writeln('## ${m.id}${m.note.isEmpty ? '' : ' (made up: ${m.note})'}')
      ..writeln()
      ..writeln('- **As written:** ${m.written}')
      ..writeln('- **Corrected:** ${m.corrected}')
      ..writeln(
        '- **Kind:** ${m.category}'
        '${m.subcategory.isEmpty ? '' : ' · ${m.subcategory}'}',
      );
    if (m.explanation.isNotEmpty) {
      b.writeln('- **Explanation:** ${m.explanation}');
    }
    if (m.message.isNotEmpty && m.message != m.written) {
      b.writeln('- **Whole message:** ${m.message}');
    }
    final part = r.part;
    if (part != null) {
      b
        ..writeln('- **Shown (decided by the code):** ${part.repairPrompt}')
        ..writeln(
          '- **Spot the error (decided by the code):** '
          '${part.spotErrorAlreadyCorrect ? 'already correct' : 'with the mistake'}',
        );
    }
    b.writeln(
      '- **Cost and time:** '
      '${estimateCostUsd(model: model, inputTokens: r.inputTokens, outputTokens: r.outputTokens).display}, '
      '${_seconds(r.ms)}',
    );
    b.writeln();
    if (r.error != null) {
      b
        ..writeln('**No questions:** ${r.error}')
        ..writeln();
      continue;
    }
    final ai = r.ai!;
    for (final q in r.questions) {
      final id = q['id']! as String;
      final options = q['options'] as List<String>?;
      final answers = q['answers']! as List<Object?>;
      b
        ..writeln('### ${_stageLine(id)}')
        ..writeln()
        ..writeln('> ${q['prompt']}')
        ..writeln();
      if (options != null) b.writeln('- Options: ${options.join(' · ')}');
      b.writeln('- Right answer: ${answers.first}');
      if (q['focus'] != null) b.writeln('- Focus: ${q['focus']}');
      if (q['hint'] != null) b.writeln('- Hint: ${q['hint']}');
      b.writeln();
    }
    b
      ..writeln(
        '- **Matching pair:** '
        '${ai.hasPair ? '${ai.pairLeft} = ${ai.pairRight}' : 'none'}',
      )
      ..writeln('- **Rule:** ${ai.rule}')
      ..writeln('- **Meaning:** ${ai.meaning}')
      ..writeln();
    if (r.problems.isEmpty) {
      b.writeln('**Checks:** all passed.');
    } else {
      b.writeln('**Checks that failed:**');
      for (final p in r.problems) {
        b.writeln('- $p');
      }
    }
    b.writeln();
  }

  final round = matchRoundFrom([
    for (final r in results)
      if (r.ai != null) r.ai!,
  ]);
  b
    ..writeln('---')
    ..writeln()
    ..writeln('## A Matching round from these pairs')
    ..writeln();
  if (round == null) {
    b.writeln('Fewer than two mistakes had a pair, so there is no round.');
  } else {
    var parses = 'it parses';
    try {
      questionFromJson(round);
    } on FormatException catch (e) {
      parses = 'it does not parse: ${e.message}';
    }
    for (final pair in round['answers']! as List<Object?>) {
      final p = pair! as List<String>;
      b.writeln('- ${p[0]} = ${p[1]}');
    }
    b
      ..writeln()
      ..writeln('Check: $parses.');
  }
  b
    ..writeln()
    ..writeln(pricingSection([model]));
  return b.toString();
}

String _stageLine(String id) => switch (id.split('-').last) {
  's1' => 'Stage 1 · Choose a correction',
  's2' => 'Stage 2 · Fill the gap with options',
  's3' => 'Stage 3 · Repair',
  's4' => 'Stage 4 · Fill the gap typed',
  's5' => 'Stage 5 · Spot the error',
  _ => id,
};

// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

String _setting(Map<String, String> env, String key, String fallback) {
  final value = env[key]?.trim() ?? '';
  return value.isEmpty ? fallback : value;
}

bool questionsLiveOptIn(Map<String, String> env) =>
    env['QUESTIONS_LIVE']?.trim().toLowerCase() == 'true';

/// How many rows to use: a number, or null for "all".
int? questionsRowCount(Map<String, String> env) {
  final v = env['QUESTIONS_ROWS']?.trim().toLowerCase() ?? '';
  if (v.isEmpty) return defaultQuestionsRows;
  if (v == 'all') return null;
  final n = int.tryParse(v);
  if (n == null || n < 0) {
    throw ArgumentError('QUESTIONS_ROWS must be a number or "all", not "$v".');
  }
  return n;
}

int questionsFirstRow(Map<String, String> env) =>
    int.tryParse(env['QUESTIONS_FIRST_ROW']?.trim() ?? '') ?? 0;

bool questionsMadeUp(Map<String, String> env) {
  final v = env['QUESTIONS_MADE_UP']?.trim().toLowerCase() ?? '';
  return v != 'off' && v != 'false';
}

Random questionsRandom(Map<String, String> env) {
  final seed = int.tryParse(env['QUESTIONS_SEED']?.trim() ?? '');
  return seed == null ? Random() : Random(seed);
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

/// A reply that keeps every rule, for the made-up preposition mistake.
const String goodPrepositionReply = '''
{
  "choose_wrong_options": ["a", "por"],
  "focus": "Which word follows pensando here?",
  "hint": "Think of the word you use for thinking about something.",
  "fill_gap_options": {"sentence": "Siempre pienso ___ mis vacaciones.", "answer": "en", "wrong_options": ["de", "a"]},
  "fill_gap_typed": {"sentence": "Ella está pensando ___ mudarse a Madrid.", "answer": "en"},
  "spot_error": {"sentence": "Mi hermano piensa de viajar a Perú.", "corrected": "Mi hermano piensa en viajar a Perú."},
  "match_pair": {"has_pair": true, "left": "pensar", "right": "en"},
  "rule": "pensar en + infinitive",
  "meaning": "to be thinking of doing something"
}''';

void main() {
  group('the code decides the window and the marks', () {
    CodePart partOf(String id, {bool correct = false}) {
      final m = madeUpMistakes.firstWhere((m) => m.id == id);
      final part = codePartFor(m, random: _FixedRandom(correct ? 0 : 1)).part;
      expect(part, isNotNull, reason: id);
      return part!;
    }

    test('a preposition: one bold word and its replacement', () {
      final part = partOf('made-up-preposition');
      expect(part.choosePrompt, 'Estoy pensando **de** cambiar de trabajo.');
      expect(part.repairPrompt, 'Estoy pensando **de** cambiar de trabajo.');
      expect(part.boldWritten, 'de');
      expect(part.boldCorrected, 'en');
      expect(part.window, 'Estoy pensando en cambiar de trabajo.');
      expect(part.missingWord, isFalse);
      expect(part.chooseProblem, isNull);
    });

    test('a missing word: the words either side are bold, and the answer '
        'is the whole phrase', () {
      final part = partOf('made-up-missing-word');
      expect(part.missingWord, isTrue);
      expect(part.choosePrompt, 'El sábado **voy cine** con mis amigos.');
      expect(part.boldCorrected, 'voy al cine');
    });

    test('two places: one stretch from the first change to the last', () {
      final part = partOf('made-up-two-places');
      expect(
        part.choosePrompt,
        'Ayer **fue a la tienda y compré pan por** mi madre.',
      );
      expect(part.repairPrompt, contains('**fue**'));
      expect(part.repairPrompt, contains('**por**'));
      expect(part.boldCorrected, 'fui a la tienda y compré pan para');
    });

    test('a long sentence shows only part of it', () {
      final part = partOf('made-up-long-sentence');
      expect(wordCount(part.window), lessThanOrEqualTo(13));
      expect(part.window, contains('muy rica'));
      expect(part.choosePrompt, contains('**rico**'));
      expect(part.window, isNot(startsWith('La semana pasada')));
    });

    test('a sentence with no change gets no questions, and says why', () {
      final result = codePartFor(
        const PromptMistake(
          id: 'same',
          written: 'Hola.',
          corrected: 'Hola.',
          category: PracticeCategory.grammar,
        ),
        random: Random(1),
      );
      expect(result.part, isNull);
      expect(result.problem, contains('do not differ'));
    });

    test('about one in three Spot the error sentences are already '
        'correct', () {
      final random = Random(7);
      var correct = 0;
      for (var i = 0; i < 3000; i++) {
        final part = codePartFor(madeUpMistakes.first, random: random).part!;
        if (part.spotErrorAlreadyCorrect) correct++;
      }
      expect(correct / 3000, closeTo(1 / 3, 0.03));
    });
  });

  group('the prompt', () {
    test('keeps the original rules', () {
      const p = questionPromptInstructions;
      expect(p, contains('Never rewrite'));
      expect(p, contains('never the learner\'s own unchanged wording'));
      expect(p, contains('never a synonym'));
      expect(p, contains('whole replacement phrases'));
      expect(p, contains('6 words at most'));
      expect(p, contains('12 words at most'));
      expect(
        p,
        contains(
          'except masculine, feminine, singular, plural, past, present and '
          'subjunctive',
        ),
      );
      expect(p, contains('Espero que ___ (tener) un buen viaje.'));
      expect(p, contains('the same sentence, character for character'));
      expect(p, contains('"pensar" and "en"'));
    });

    test('the response shape is strict: every field required, nothing '
        'extra', () {
      void strict(Map<String, Object?> schema) {
        if (schema['type'] != 'object') return;
        final props = schema['properties']! as Map<String, Object?>;
        expect(schema['additionalProperties'], isFalse);
        expect((schema['required']! as List).toSet(), props.keys.toSet());
        for (final p in props.values) {
          strict(p! as Map<String, Object?>);
        }
      }

      final js = questionResponseFormat['json_schema']! as Map<String, Object?>;
      expect(js['strict'], isTrue);
      strict(js['schema']! as Map<String, Object?>);
    });

    test('the request carries what the code decided, and the random '
        'Spot the error choice', () {
      final m = madeUpMistakes.firstWhere((m) => m.id == 'made-up-verb-form');
      final part = codePartFor(m, random: _FixedRandom(0)).part!;
      final request = jsonDecode(questionRequest(m, part)) as Map;
      expect(request['bold_words_as_written'], 'tienes');
      expect(request['bold_words_corrected'], 'tengas');
      expect(request['whole_message'], m.message);
      expect(request['spot_error_sentence_must_be'], 'already correct');
      expect(request['subcategory'], 'Subjunctive');
    });

    test('names no model', () {
      expect(questionPromptInstructions.toLowerCase(), isNot(contains('gpt')));
    });
  });

  group('the questions and the checks', () {
    final mistake = madeUpMistakes.firstWhere(
      (m) => m.id == 'made-up-preposition',
    );
    final part = codePartFor(mistake, random: _FixedRandom(1)).part!;
    const reply = CallResult(
      text: goodPrepositionReply,
      inputTokens: 1000,
      outputTokens: 400,
      ms: 4200,
    );

    MistakeResult resultWith(String text, {CodePart? codePart}) =>
        resultFromReply(
          mistake: mistake,
          part: codePart ?? part,
          reply: CallResult(
            text: text,
            inputTokens: 1000,
            outputTokens: 400,
            ms: 4200,
          ),
          random: Random(3),
        );

    String edited(String key, Object? value) {
      final json = jsonDecode(goodPrepositionReply) as Map<String, dynamic>;
      json[key] = value;
      return jsonEncode(json);
    }

    test('a reply that keeps every rule gives five questions that parse '
        'and pass', () {
      final result = resultFromReply(
        mistake: mistake,
        part: part,
        reply: reply,
        random: Random(3),
      );
      expect(result.problems, isEmpty);
      expect(result.questions, hasLength(5));
      final questions = [for (final q in result.questions) questionFromJson(q)];
      expect(questions.map((q) => q.stage.number), [1, 2, 3, 4, 5]);
      final choose = questions.first;
      expect(choose.options, hasLength(3));
      expect(choose.options, contains('en'));
      expect(choose.focus, isNotNull);
      expect(choose.rule, 'pensar en + infinitive');
      expect(questions[1].prompt, startsWith(newExampleLabel));
      expect(questions[2].answers, ['Estoy pensando en cambiar de trabajo.']);
    });

    test('his own wording as an option is caught', () {
      final r = resultWith(edited('choose_wrong_options', ['de', 'a']));
      expect(r.problems, contains(contains('offers his own wording "de"')));
    });

    test('two right options are caught by the parser', () {
      final r = resultWith(edited('choose_wrong_options', ['en', 'a']));
      expect(r.problems.join('\n'), contains('does not parse'));
    });

    test('a hint that gives the answer, or is too long, is caught', () {
      final r = resultWith(
        edited(
          'hint',
          'Use en after pensando because that is the rule for thinking about things.',
        ),
      );
      expect(r.problems, contains(contains('the hint gives away "en"')));
      expect(r.problems, contains(contains('the hint has 13 words')));
    });

    test('a focus line with a grammar word is caught', () {
      final r = resultWith(edited('focus', 'The preposition after pensar'));
      expect(r.problems, contains(contains('grammar words: preposition')));
      expect(grammarWordsIn('Think about the subjunctive'), isEmpty);
    });

    test('a new sentence that is his own sentence is caught', () {
      final r = resultWith(
        edited('fill_gap_typed', {
          'sentence': 'Estoy pensando ___ cambiar de trabajo.',
          'answer': 'en',
        }),
      );
      expect(r.problems, contains(contains('Fill the gap typed is his own')));
    });

    test('a Spot the error sentence of the wrong kind is caught', () {
      final correctPart = codePartFor(mistake, random: _FixedRandom(0)).part!;
      expect(correctPart.spotErrorAlreadyCorrect, isTrue);
      final r = resultWith(goodPrepositionReply, codePart: correctPart);
      expect(r.problems, contains(contains('was to be already correct')));
    });

    test('a gap missing or doubled is caught', () {
      final r = resultWith(
        edited('fill_gap_options', {
          'sentence': 'Pienso ___ ti y ___ ella.',
          'answer': 'en',
          'wrong_options': ['de', 'a'],
        }),
      );
      expect(r.problems, contains(contains('has 2 gaps')));
    });

    test('a reply of the wrong shape is reported, not hidden', () {
      final r = resultWith('{"focus": 3}');
      expect(r.error, contains('could not be read'));
      expect(r.passed, isFalse);
    });

    test('a one-letter answer is not looked for in an English hint', () {
      expect(holdsPhrase('Think of a place', 'a'), isFalse);
      expect(holdsPhrase('Use en here', 'en'), isTrue);
      expect(holdsPhrase('Then go', 'en'), isFalse);
    });

    test('Matching pairs from several mistakes make a round that '
        'parses', () {
      final ai = parseAiPart(goodPrepositionReply);
      expect(matchRoundFrom([ai]), isNull);
      final round = matchRoundFrom([ai, ai])!;
      expect(questionFromJson(round).pairs, hasLength(2));
    });
  });

  group('his rows and the settings', () {
    TestReviewRow row(int n) => TestReviewRow(
      rowNumber: n,
      itemId: 'FB-$n',
      original: 'Voy en la playa.',
      corrected: 'Voy a la playa.',
      originalPhrase: 'en',
      correctedPhrase: 'a',
      explanation: 'ir a + place',
      source: '',
      label: 'Prepositions',
      category: PracticeCategory.grammar,
      subcategory: PracticeSubcategory.prepositions,
      ladderStage: 0,
      lockedStage: 0,
      retired: false,
    );

    test('a row becomes a mistake with its subcategory and message', () {
      final m = mistakeFromRow(row(5));
      expect(m.id, 'FB-5');
      expect(m.subcategory, 'Prepositions');
      expect(m.message, 'Voy en la playa.');
      expect(codePartFor(m, random: Random(1)).part!.boldCorrected, 'a');
    });

    test('the switch chooses how many rows, and from where', () {
      final rows = [for (var i = 2; i < 30; i++) row(i)];
      expect(chosenRows(rows, count: 10), hasLength(10));
      expect(chosenRows(rows, count: 3, skip: 5).first.rowNumber, 7);
      expect(chosenRows(rows), hasLength(28));
      expect(questionsRowCount({}), defaultQuestionsRows);
      expect(questionsRowCount({'QUESTIONS_ROWS': 'all'}), isNull);
      expect(questionsRowCount({'QUESTIONS_ROWS': '25'}), 25);
      expect(
        () => questionsRowCount({'QUESTIONS_ROWS': 'lots'}),
        throwsArgumentError,
      );
      expect(questionsFirstRow({'QUESTIONS_FIRST_ROW': '40'}), 40);
      expect(questionsMadeUp({}), isTrue);
      expect(questionsMadeUp({'QUESTIONS_MADE_UP': 'off'}), isFalse);
      expect(questionsLiveOptIn({}), isFalse);
      expect(questionsLiveOptIn({'QUESTIONS_LIVE': 'true'}), isTrue);
    });

    test('the model is GPT-5.5, in one setting, with a known price', () {
      expect(defaultQuestionsModel, 'gpt-5.5');
      expect(
        verifiedPricingPerModel.containsKey(defaultQuestionsModel),
        isTrue,
      );
    });
  });

  group('the report', () {
    final mistake = madeUpMistakes.firstWhere(
      (m) => m.id == 'made-up-preposition',
    );
    final part = codePartFor(mistake, random: _FixedRandom(1)).part!;
    final good = resultFromReply(
      mistake: mistake,
      part: part,
      reply: const CallResult(
        text: goodPrepositionReply,
        inputTokens: 1000,
        outputTokens: 400,
        ms: 4200,
      ),
      random: Random(3),
    );

    test('shows each mistake, every question, the checks, cost and '
        'time', () {
      final report = buildQuestionReport(
        model: defaultQuestionsModel,
        results: [
          good,
          MistakeResult(mistake: madeUpMistakes.first, error: 'HTTP 500'),
        ],
        generatedAt: DateTime.utc(2026, 12, 5),
      );
      expect(report, contains('## Summary'));
      expect(report, contains('Every check passed: 1 of 2'));
      expect(report, contains('Stopped before any questions: 1'));
      // 1,000 input and 400 output tokens at \$5 and \$30 per million.
      expect(report, contains('\$0.017000'));
      expect(report, contains('4.2 s'));
      expect(report, contains('### Stage 1 · Choose a correction'));
      expect(report, contains('> Estoy pensando **de** cambiar de trabajo.'));
      expect(report, contains('### Stage 5 · Spot the error'));
      expect(report, contains('**Matching pair:** pensar = en'));
      expect(report, contains('**Checks:** all passed.'));
      expect(report, contains('**No questions:** HTTP 500'));
      expect(report, contains('(made up: a preposition with a Matching pair)'));
    });

    test('lists the checks that failed', () {
      final bad = resultFromReply(
        mistake: mistake,
        part: part,
        reply: CallResult(
          text: goodPrepositionReply.replaceFirst('"a", "por"', '"de", "por"'),
          inputTokens: 1,
          outputTokens: 1,
          ms: 1,
        ),
        random: Random(3),
      );
      final report = buildQuestionReport(
        model: defaultQuestionsModel,
        results: [bad],
        generatedAt: DateTime.utc(2026, 12, 5),
      );
      expect(report, contains('**Checks that failed:**'));
      expect(report, contains('offers his own wording "de"'));
    });
  });

  test('game questions written for his mistakes', tags: 'live', () async {
    final env = Platform.environment;
    if (!questionsLiveOptIn(env)) {
      // ignore: avoid_print
      print('Skipping the live run. Set QUESTIONS_LIVE=true to opt in.');
      return;
    }
    final apiKey = openAiApiKeyFor(env);
    if (apiKey.isEmpty) fail(noApiKeyMessage);

    final model = _setting(env, 'QUESTIONS_MODEL', defaultQuestionsModel);
    final output = _setting(
      env,
      'QUESTIONS_OUTPUT',
      defaultQuestionsOutputPath,
    );
    final csvPath = _setting(env, 'QUESTIONS_CSV', defaultQuestionsCsvPath);
    final delay = Duration(
      milliseconds:
          int.tryParse(env['QUESTIONS_CALL_DELAY_MS']?.trim() ?? '') ?? 300,
    );
    final random = questionsRandom(env);

    final mistakes = <PromptMistake>[];
    final csv = File(csvPath);
    if (csv.existsSync()) {
      final file = readTestReview(csv.readAsStringSync());
      if (file.problem != null) fail('$csvPath: ${file.problem}');
      mistakes.addAll(
        chosenRows(
          file.rows,
          count: questionsRowCount(env),
          skip: questionsFirstRow(env),
        ).map(mistakeFromRow),
      );
    } else {
      // ignore: avoid_print
      print('No $csvPath found; using the made-up mistakes only.');
    }
    if (questionsMadeUp(env) || mistakes.isEmpty) {
      mistakes.addAll(madeUpMistakes);
    }

    final httpClient = HttpClient();
    final results = <MistakeResult>[];
    for (final mistake in mistakes) {
      final code = codePartFor(mistake, random: random);
      final part = code.part;
      if (part == null) {
        results.add(MistakeResult(mistake: mistake, error: code.problem));
        continue;
      }
      try {
        final reply = await callForQuestions(
          httpClient: httpClient,
          apiKey: apiKey,
          model: model,
          request: questionRequest(mistake, part),
        );
        results.add(
          resultFromReply(
            mistake: mistake,
            part: part,
            reply: reply,
            random: random,
          ),
        );
      } on QuestionCallException catch (e) {
        results.add(
          MistakeResult(mistake: mistake, part: part, error: e.message),
        );
      }
      final last = results.last;
      // ignore: avoid_print
      print(
        '=== ${mistake.id}: '
        '${last.error ?? (last.passed ? 'all checks passed' : '${last.problems.length} checks failed')}',
      );
      await Future<void>.delayed(delay);
    }
    httpClient.close();

    final report = buildQuestionReport(
      model: model,
      results: results,
      generatedAt: DateTime.now(),
    );
    final file = File(output);
    await file.parent.create(recursive: true);
    await file.writeAsString(report);
    // ignore: avoid_print
    print('Wrote the samples to $output');
  });
}

/// A random source whose nextInt always gives [value] (kept in range), so
/// a test can fix the Spot the error choice: 0 means already correct.
class _FixedRandom implements Random {
  _FixedRandom(this.value);
  final int value;
  @override
  int nextInt(int max) => value % max;
  @override
  double nextDouble() => 0;
  @override
  bool nextBool() => false;
}
