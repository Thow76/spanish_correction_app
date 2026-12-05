/// The prompt that writes the games' questions, and everything around it
/// that is not the call itself (build steps L.8a and L.8b; decision G14).
///
/// Every stage is on the learner's own sentence (Andrew, 5 Dec 2026):
/// the same mistake goes through every stage and no new sentence is
/// written. The code decides how much of the sentence is shown, which
/// words are marked, where the gap goes, and whether the Spot the error
/// sentence is shown already corrected (at random, about one in three).
/// The AI writes the wrong options, the focus line and the hint, the base
/// verb for the typed gap, a Matching pair and the rule and meaning lines.
/// Every question is checked before it is kept.
///
/// First built in the test program `test/practice_question_prompt_harness.dart`
/// (L.8a), which still uses it to show samples.
library;

import 'dart:convert';
import 'dart:math';

import 'answer_check.dart';
import 'question.dart';
import 'question_builder.dart';
import 'question_parser.dart';
import 'sentence_diff.dart';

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
    this.originalStart,
    this.originalEnd,
    this.correctedStart,
    this.correctedEnd,
  });

  /// Where the mistake sits in [written] and the correction in
  /// [corrected], when known, so a sentence with other corrections in it
  /// shows the right one (P.7's rules).
  final int? originalStart;
  final int? originalEnd;
  final int? correctedStart;
  final int? correctedEnd;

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
    originalStart: originalStart,
    originalEnd: originalEnd,
    correctedStart: correctedStart,
    correctedEnd: correctedEnd,
    explanation: explanation,
    category: subcategory.isEmpty ? category : subcategory,
    type: questionTypeForCategory(category),
  );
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
    required this.gapPrompt,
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

  /// Fill the gap's prompt: the corrected window with one gap where the
  /// corrected words go. Empty when [chooseProblem] says why there is none.
  final String gapPrompt;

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
  if (chooseProblem != null) {
    // Every mistake gets a Choose a correction question (the original's
    // rule), so when the marks cannot be used as they are, the stretch is
    // found word by word and widened by a neighbour when one side is empty.
    final wider = _widerStretch(repair.promptText, window);
    if (wider != null) {
      prefix = wider.prefix;
      middle = wider.written;
      suffix = wider.suffix;
      answer = wider.corrected;
      chooseProblem = null;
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
      gapPrompt: chooseProblem == null ? '$prefix$gapMark$suffix' : '',
      boldWritten: middle,
      boldCorrected: answer,
      missingWord: repair.missingWord,
      spotErrorAlreadyCorrect: random.nextInt(3) == 0,
      chooseProblem: chooseProblem,
    ),
    problem: null,
  );
}

final RegExp _edgeClose = RegExp(r'[.,;:!?"»)…]+$');

/// The stretch that differs between [written] and [corrected], word by
/// word, with one neighbouring word taken in when either side would be
/// empty (a word only removed or only added). Closing punctuation both
/// sides share stays outside the stretch. Null when the two are the same.
({String prefix, String written, String corrected, String suffix})?
_widerStretch(String written, String corrected) {
  final w = written.trim().split(RegExp(r'\s+'));
  final c = corrected.trim().split(RegExp(r'\s+'));
  var p = 0;
  while (p < w.length && p < c.length && w[p] == c[p]) {
    p++;
  }
  var s = 0;
  while (s < w.length - p &&
      s < c.length - p &&
      w[w.length - 1 - s] == c[c.length - 1 - s]) {
    s++;
  }
  if (p == w.length && p == c.length) return null;
  if (w.length - p - s == 0 || c.length - p - s == 0) {
    if (p > 0) {
      p--;
    } else if (s > 0) {
      s--;
    }
  }
  var midW = w.sublist(p, w.length - s).join(' ');
  var midC = c.sublist(p, c.length - s).join(' ');
  if (midW.isEmpty || midC.isEmpty) return null;
  var close = '';
  final closeW = _edgeClose.stringMatch(midW) ?? '';
  final closeC = _edgeClose.stringMatch(midC) ?? '';
  if (closeW.isNotEmpty && closeW == closeC) {
    close = closeW;
    midW = midW.substring(0, midW.length - close.length);
    midC = midC.substring(0, midC.length - close.length);
  }
  if (midW.isEmpty || midC.isEmpty) return null;
  final before = c.sublist(0, p).join(' ');
  final after = c.sublist(c.length - s).join(' ');
  return (
    prefix: before.isEmpty ? '' : '$before ',
    written: midW,
    corrected: midC,
    suffix: '$close${after.isEmpty ? '' : ' $after'}',
  );
}

// ---------------------------------------------------------------------------
// The prompt
// ---------------------------------------------------------------------------

/// The instructions for the one call per mistake. L.8b moves them into
/// the app once Andrew is content with the samples.
const String questionPromptInstructions = '''
You help write practice questions for a learner of Spanish, from one mistake they made. Every question is on the learner's own sentence; the program builds the questions and has already decided how much of the sentence is shown and which words are marked in bold. Never write a new sentence, and never rewrite the learner's sentence.

You are given: the sentence as written and as corrected, the part of it that is shown (the window), the bold words as written and the words that replace them, whether a word was left out, the category and subcategory, the explanation, and the whole message the sentence came from when there is one. Read the message to understand what the learner meant.

Write these:

1. wrong_options: three wrong replacements for the bold words, in Spanish. With the right replacement there will be four options and exactly one right. A wrong option must be really wrong in this sentence: never the learner's own unchanged wording, never a synonym or another acceptable wording, never a second right answer. Each option replaces the whole bold stretch, so when a word was left out, write whole replacement phrases for the bold words, not single words. Keep the options the same shape and length as the right one.

2. focus: a focus line of 6 words at most, in English, naming what to look at without giving the answer.

3. hint: a hint of 12 words at most, in plain spoken English, nudging towards the rule. The focus and the hint must never contain the answer, the corrected words or any option. Use no grammar words except masculine, feminine, singular, plural, past, present and subjunctive.

4. english_word: the English for the corrected bold words, as a hint for a learner who has to recall them, for example "to have" for "tengas", or "we had a great time" for "nos lo pasamos genial". Never Spanish. At most 6 words. When there is no sensible English equivalent (for example a lone article or preposition), an empty string.

5. match_pair (Matching): one short pattern pair if the point has one, such as a verb and its preposition ("pensar" and "en") or a short phrase and its meaning in English. Each side at most four words. If the point has no such pair, set has_pair to false and leave both sides empty.

6. rule: the pattern, briefly, for the result screen, for example "pensar en + infinitive". meaning: what it means, in English, for example "to be thinking of doing something".

Answer with the JSON object only.''';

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
        'wrong_options',
        'focus',
        'hint',
        'english_word',
        'match_pair',
        'rule',
        'meaning',
      ],
      'properties': {
        'wrong_options': {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'focus': {'type': 'string'},
        'hint': {'type': 'string'},
        'english_word': {'type': 'string'},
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
    });

// ---------------------------------------------------------------------------
// The AI's reply
// ---------------------------------------------------------------------------

/// What the AI wrote for one mistake.
class AiPart {
  const AiPart({
    required this.wrongOptions,
    required this.focus,
    required this.hint,
    required this.englishWord,
    required this.hasPair,
    required this.pairLeft,
    required this.pairRight,
    required this.rule,
    required this.meaning,
  });

  /// Wrong replacements for the bold words, used by Choose a correction
  /// and by Fill the gap with options.
  final List<String> wrongOptions;
  final String focus;
  final String hint;

  /// The English for the corrected words, the hint after a wrong first
  /// try in Fill the gap typed, or empty.
  final String englishWord;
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
  String str(Map<dynamic, dynamic> m, String key) {
    final v = m[key];
    if (v is! String) throw FormatException('"$key" is not text');
    return v.trim();
  }

  final options = decoded['wrong_options'];
  if (options is! List || options.any((e) => e is! String)) {
    throw const FormatException('"wrong_options" is not a list of text');
  }
  final pair = decoded['match_pair'];
  if (pair is! Map)
    throw const FormatException('"match_pair" is not an object');
  final hasPair = pair['has_pair'];
  if (hasPair is! bool) {
    throw const FormatException('"has_pair" is not true or false');
  }
  return AiPart(
    wrongOptions: [for (final e in options) (e as String).trim()],
    focus: str(decoded, 'focus'),
    hint: str(decoded, 'hint'),
    englishWord: str(decoded, 'english_word'),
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
///
/// Every stage is on the learner's own sentence (Andrew, 5 Dec 2026): the
/// same mistake goes through every stage, and no new sentence is written.
/// Stage 1 is his sentence with the error in bold and options; stage 2 the
/// corrected sentence with a gap where the error was, and the same
/// options; stage 3 Repair; stage 4 the same gap, typed, with the base
/// verb in brackets when the answer is a verb form; stage 5 his sentence
/// with nothing marked, as he wrote it or, about one time in three,
/// already corrected.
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
  final matchPair =
      ai.hasPair && ai.pairLeft.isNotEmpty && ai.pairRight.isNotEmpty
      ? [ai.pairLeft, ai.pairRight]
      : null;
  final wrong = usableWrongOptions(
    ai.wrongOptions,
    answer: part.boldCorrected,
    ownWording: part.boldWritten,
  );
  final englishWord = usableEnglishWord(
    ai.englishWord,
    answer: part.boldCorrected,
  );
  // Fill the gap typed: no word in brackets (it gives the answer away);
  // after a wrong first try, the English for the answer, or else the
  // hint (Andrew, 5 Dec 2026).
  final typedHint = englishWord.isNotEmpty
      ? '$englishHintPrefix$englishWord'
      : ai.hint;
  final hasGap = part.chooseProblem == null;
  return [
    if (hasGap)
      {
        'id': '${mistake.id}-s1',
        'game': GameType.chooseCorrection.jsonValue,
        ...shared,
        'prompt': part.choosePrompt,
        'answers': [part.boldCorrected],
        'options': shuffled([part.boldCorrected, ...wrong]),
        if (part.missingWord) 'missing_word': true,
        // No hint and no second try here: the answer is among the
        // options on screen (Andrew, rulebook, 5 Dec 2026).
        'focus': ai.focus,
      },
    if (hasGap)
      {
        'id': '${mistake.id}-s2',
        'game': GameType.fillGap.jsonValue,
        ...shared,
        'prompt': part.gapPrompt,
        'answers': [part.boldCorrected],
        'options': shuffled([part.boldCorrected, ...wrong]),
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
      'match_pair': ?matchPair,
    },
    if (hasGap)
      {
        'id': '${mistake.id}-s4',
        'game': GameType.fillGap.jsonValue,
        ...shared,
        'prompt': part.gapPrompt,
        'answers': [part.boldCorrected],
        if (typedHint.isNotEmpty) 'hint': typedHint,
      },
    {
      'id': '${mistake.id}-s5',
      'game': GameType.spotError.jsonValue,
      ...shared,
      'prompt': part.spotErrorAlreadyCorrect ? part.window : part.writtenWindow,
      'answers': [part.window],
      // Nothing is marked here, so the learner can ask for the hint
      // (Andrew, rulebook, 5 Dec 2026).
      if (ai.hint.isNotEmpty) 'hint': ai.hint,
    },
  ];
}

/// How the English hint starts in Fill the gap typed.
const String englishHintPrefix = 'In English: ';

/// The English for the answer to show as a hint, or empty: six words at
/// most, and never the Spanish answer itself.
String usableEnglishWord(String englishWord, {required String answer}) {
  final word = englishWord.trim();
  if (word.isEmpty || wordCount(word) > 6) return '';
  if (normaliseAnswer(word) == normaliseAnswer(answer)) return '';
  if (holdsPhrase(word, answer)) return '';
  return word;
}

/// The key on a stored Repair question that carries the mistake's
/// Matching pair, when the AI gave one.
const String matchPairKey = 'match_pair';

/// The wrong options that can be offered, three at most: never the right
/// answer, never his own wording, and none twice. The code takes these
/// out so a slip by the AI does not cost the mistake its question.
List<String> usableWrongOptions(
  List<String> wrong, {
  required String answer,
  String ownWording = '',
}) {
  final taken = <String>{normaliseAnswer(answer)};
  if (ownWording.trim().isNotEmpty) taken.add(normaliseAnswer(ownWording));
  final kept = <String>[];
  for (final option in wrong) {
    final key = normaliseAnswer(option);
    if (key.isEmpty || !taken.add(key)) continue;
    kept.add(option.trim());
    if (kept.length == 3) break;
  }
  return kept;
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

/// What a failed check does to the questions the app keeps.
enum CheckEffect {
  /// The question it names is not kept.
  dropsQuestion,

  /// The focus line and the hint are left off; the questions are kept.
  dropsFocusAndHint,

  /// Asked for once more; if it still fails the question is kept, because
  /// it can be played and no mistake may go without its question.
  retryThenKeep,

  /// Shown in the test program's report only.
  noteOnly,
}

/// One failed check.
class QuestionCheck {
  const QuestionCheck(
    this.message, {
    this.stage,
    this.effect = CheckEffect.dropsQuestion,
  });

  /// What failed, in plain English.
  final String message;

  /// The question it is about, as the end of its id ("s1" to "s5"), or
  /// null when it is about no single question.
  final String? stage;

  final CheckEffect effect;
}

/// The checks for one mistake's questions, as plain English lines. Empty
/// when everything passed.
List<String> checkQuestions({
  required PromptMistake mistake,
  required CodePart part,
  required AiPart ai,
  required List<Map<String, Object?>> questions,
}) => [
  for (final p in findQuestionProblems(
    mistake: mistake,
    part: part,
    ai: ai,
    questions: questions,
  ))
    p.message,
];

/// The checks for one mistake's questions: every problem found, with what
/// it does to the questions kept. Empty when everything passed.
List<QuestionCheck> findQuestionProblems({
  required PromptMistake mistake,
  required CodePart part,
  required AiPart ai,
  required List<Map<String, Object?>> questions,
}) {
  final problems = <QuestionCheck>[];
  void add(
    String message,
    String? stage, [
    CheckEffect effect = CheckEffect.dropsQuestion,
  ]) => problems.add(QuestionCheck(message, stage: stage, effect: effect));
  final parsed = <String, Question>{};
  for (final json in questions) {
    final id = json['id']! as String;
    try {
      parsed[id] = questionFromJson(json);
    } on FormatException catch (e) {
      add('${_gameName(id)} does not parse: ${e.message}', id.split('-').last);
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
    for (final o in ai.wrongOptions) {
      if (sameKey(o) == sameKey(part.boldWritten)) {
        add(
          'Choose a correction offers his own wording "$o" (taken out)',
          's1',
          CheckEffect.noteOnly,
        );
      }
      if (sameKey(o) == sameKey(part.boldCorrected)) {
        add(
          'Choose a correction offers the right answer twice (taken out)',
          's1',
          CheckEffect.noteOnly,
        );
      }
    }
  }
  final choose = parsed['${mistake.id}-s1'];
  if (choose != null) {
    final options = choose.options ?? const [];
    if (options.length < 3 || options.length > 4) {
      add(
        'Choose a correction has ${options.length} options, not 3 or 4',
        's1',
        CheckEffect.retryThenKeep,
      );
    }
    final putBack = choose.replaceMarkedSpans(part.boldCorrected);
    if (sentenceWords(putBack).join(' ') !=
        sentenceWords(part.window).join(' ')) {
      add(
        'Choose a correction with its answer put back reads "$putBack", '
            'not the corrected window "${part.window}"',
        's1',
      );
    }
  }

  // The two Fill the gap questions: his sentence with one gap, and the
  // answer put back gives the corrected window.
  for (final stage in ['s2', 's4']) {
    final q = parsed['${mistake.id}-$stage'];
    if (q == null) continue;
    final gaps = gapMark.allMatches(q.prompt).length;
    if (gaps != 1) {
      add('${_gameName(stage)} has $gaps gaps, not one', stage);
      continue;
    }
    final putBack = q.prompt
        .replaceFirst(RegExp('$gapMark \\([^)]*\\)'), gapMark)
        .replaceFirst(gapMark, part.boldCorrected);
    if (putBack != part.window) {
      add(
        '${_gameName(stage)} with its answer put back reads "$putBack", '
        'not the corrected window "${part.window}"',
        stage,
      );
    }
  }
  final fill = parsed['${mistake.id}-s2'];
  if (fill != null) {
    final n = fill.options?.length ?? 0;
    if (n < 3 || n > 4) {
      add(
        'Fill the gap with options has $n options, not 3 or 4',
        's2',
        CheckEffect.retryThenKeep,
      );
    }
  }

  // The focus line and the hint.
  if (wordCount(ai.focus) > focusMaxWords) {
    add(
      'the focus line has ${wordCount(ai.focus)} words, over $focusMaxWords',
      null,
      CheckEffect.dropsFocusAndHint,
    );
  }
  if (wordCount(ai.hint) > hintMaxWords) {
    add(
      'the hint has ${wordCount(ai.hint)} words, over $hintMaxWords',
      null,
      CheckEffect.dropsFocusAndHint,
    );
  }
  final giveaways = {part.boldCorrected, ...ai.wrongOptions};
  for (final entry in {'focus line': ai.focus, 'hint': ai.hint}.entries) {
    for (final g in giveaways) {
      if (holdsPhrase(entry.value, g)) {
        add(
          'the ${entry.key} gives away "$g"',
          null,
          CheckEffect.dropsFocusAndHint,
        );
      }
    }
    final grammar = grammarWordsIn(entry.value);
    if (grammar.isNotEmpty) {
      add(
        'the ${entry.key} uses grammar words: ${grammar.join(', ')}',
        null,
        CheckEffect.noteOnly,
      );
    }
  }

  // Matching, and the result screen lines.
  if (ai.hasPair) {
    if (ai.pairLeft.isEmpty || ai.pairRight.isEmpty) {
      add('the Matching pair has an empty side', null, CheckEffect.noteOnly);
    }
    if (wordCount(ai.pairLeft) > 4 || wordCount(ai.pairRight) > 4) {
      add(
        'the Matching pair is longer than four words a side',
        null,
        CheckEffect.noteOnly,
      );
    }
    if (sameKey(ai.pairLeft) == sameKey(ai.pairRight)) {
      add(
        'the Matching pair has the same words on both sides',
        null,
        CheckEffect.noteOnly,
      );
    }
  }
  if (ai.rule.isEmpty) add('there is no rule line', null, CheckEffect.noteOnly);
  if (ai.meaning.isEmpty)
    add('there is no meaning line', null, CheckEffect.noteOnly);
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
/// or null when fewer than four mistakes have a pair (Matching runs only
/// with at least four genuine pairs; otherwise it is skipped).
Map<String, Object?>? matchRoundFrom(List<AiPart> parts) {
  final pairs = [
    for (final p in parts)
      if (p.hasPair && p.pairLeft.isNotEmpty && p.pairRight.isNotEmpty)
        [p.pairLeft, p.pairRight],
  ];
  if (pairs.length < matchRoundMinPairs) return null;
  return {
    'id': 'sample-match',
    'game': GameType.match.jsonValue,
    'type': QuestionType.grammar.jsonValue,
    'category': 'Matching',
    'prompt': defaultMatchPrompt,
    'answers': pairs.take(matchRoundMaxPairs).toList(),
  };
}

/// The key on a stored question that says the AI wrote it (step L.8b).
/// Questions without it were built by the old fixed rules and are written
/// again by the AI.
const String writtenByKey = 'written_by';
// The number goes up when the way questions are written changes, so every
// mistake is written once more.
const String writtenByAi = 'ai-6';

/// The questions the app keeps from [questions] after [problems]: a
/// question a check refused is left out, and when the focus line or the
/// hint failed they are left off. Each kept question is marked as written
/// by the AI ([writtenByKey]).
List<Map<String, Object?>> keptQuestions(
  List<Map<String, Object?>> questions,
  List<QuestionCheck> problems,
) {
  final dropped = {
    for (final p in problems)
      if (p.effect == CheckEffect.dropsQuestion && p.stage != null) p.stage,
  };
  final noFocus = problems.any(
    (p) => p.effect == CheckEffect.dropsFocusAndHint,
  );
  return [
    for (final q in questions)
      if (!dropped.contains((q['id']! as String).split('-').last))
        {
          for (final e in q.entries)
            if (!(noFocus &&
                (e.key == 'focus' ||
                    (e.key == 'hint' &&
                        !'${e.value}'.startsWith(englishHintPrefix)))))
              e.key: e.value,
          writtenByKey: writtenByAi,
        },
  ];
}

/// Whether [problems] call for the questions to be asked for once more.
bool wantsAnotherTry(List<QuestionCheck> problems) => problems.any(
  (p) =>
      p.effect == CheckEffect.dropsQuestion ||
      p.effect == CheckEffect.retryThenKeep,
);
