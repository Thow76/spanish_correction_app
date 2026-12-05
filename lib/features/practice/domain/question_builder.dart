/// Builds every game's question from one saved mistake by fixed rules
/// (practice track, step P.7; decision G5 as revised on 26 Nov 2026).
///
/// No AI, no storage and no screens. The input is the sentence as the
/// learner wrote it, the sentence as suggested, and, when known, where the
/// change sits in each. The output is questions in step P.1's format
/// (`question.dart`), one for each game that can be built honestly from
/// that mistake. Nothing is guessed: a game that cannot be built is left
/// out and the reason is given.
///
/// The rules, in the order the build plan lists them:
///
/// - **The change** is the words that differ between the two sentences,
///   found with step P.4's sentence comparison ([sentenceDiff]). Only those
///   words are ever hidden, offered as choices or marked. Every other word
///   stays exactly as it is in the suggested sentence.
/// - **How much is shown** (the window): the complete sentence that holds
///   the change, found from the change's position, never a cut-off piece
///   of it (Andrew, 5 Dec 2026). Only a sentence over
///   [sentenceMaxWords] words (often a spoken message with no full stops)
///   is shortened, and then only at a comma, semicolon or colon, keeping
///   at least [windowWordsBefore] words before the change and
///   [windowWordsAfter] after it.
/// - **Fill the gap**: the window with the changed words replaced by one
///   gap; the answer is the corrected words.
/// - **Spot the error** and **Repair**: the window as written; the hint is
///   the explanation.
/// - **Choose a correction**: the window with a gap; the options are the
///   corrected words, the words as written, and up to one more from the
///   fixed lists in [closedWordGroups].
/// - **Sentence ordering**: the corrected window, with step P.3's ordering
///   window ([orderWindow]) deciding which words are shuffled.
/// - **Matching**: [buildMatchRound] pairs the words as written with the
///   corrected words across several mistakes.
/// - **The check**: [builtQuestionProblem] puts each answer back and
///   compares the result with the corrected window, and runs step P.1's
///   parser over the question. A question that fails is not returned.
///
/// The translation question is not built here; it comes from step P.10
/// (`translation_question.dart`).
library;

import 'dart:math';

import 'package:characters/characters.dart';

import 'answer_check.dart';
import 'match_round_check.dart';
import 'ordering_window.dart';
import 'practice_subcategory.dart';
import 'question.dart';
import 'question_parser.dart';
import 'sentence_diff.dart';

/// A sentence of this many words or fewer is always shown whole.
const int sentenceMaxWords = 40;

/// In a longer sentence, the fewest words shown before the change.
const int windowWordsBefore = 6;

/// In a longer sentence, the fewest words shown after the change.
const int windowWordsAfter = 6;

/// Corrected words longer than this many words get no Fill the gap
/// question.
const int fillGapMaxAnswerWords = 6;

/// The fewest mistakes a Matching round can pair.
const int matchRoundMinPairs = 4;

/// The most mistakes a Matching round pairs.
const int matchRoundMaxPairs = 5;

/// The gap as it is written in a prompt.
const String gapMark = '___';

/// The instruction on a Matching round, used when none is given.
const String defaultMatchPrompt = 'Match what you wrote to the correction';

/// The fixed lists for closed groups of words, used for the third option
/// of a Choose a correction question. Each list is a group of words that
/// can stand in for one another: when the corrected word is in a list, one
/// more word from the same list is offered.
///
/// In order: prepositions; articles; object pronouns; forms of ser and
/// estar (one list for each person, so the extra option is a form the
/// same person could use); and words that exist both with and without a
/// written accent. The first list that holds both the corrected word and
/// the word as written is used; failing that, the first list that holds
/// the corrected word. These are the only language-specific lines in the
/// practice logic, and the step calls for them.
const List<List<String>> closedWordGroups = [
  // Prepositions.
  [
    'a',
    'de',
    'en',
    'por',
    'para',
    'con',
    'sin',
    'sobre',
    'desde',
    'hasta',
    'entre',
    'hacia',
    'contra',
    'durante',
    'según',
    'tras',
    'ante',
    'bajo',
  ],
  // Articles.
  ['el', 'la', 'un', 'una', 'los', 'las', 'unos', 'unas', 'lo'],
  ['al', 'del'],
  // Object pronouns.
  ['me', 'te', 'lo', 'la', 'le', 'se', 'nos', 'os', 'los', 'las', 'les'],
  // Ser and estar, one list for each person.
  ['ser', 'estar', 'sido', 'estado', 'siendo', 'estando'],
  [
    'soy',
    'estoy',
    'era',
    'estaba',
    'fui',
    'estuve',
    'sea',
    'esté',
    'seré',
    'estaré',
  ],
  [
    'eres',
    'estás',
    'eras',
    'estabas',
    'fuiste',
    'estuviste',
    'seas',
    'estés',
    'serás',
    'estarás',
  ],
  [
    'es',
    'está',
    'era',
    'estaba',
    'fue',
    'estuvo',
    'sea',
    'esté',
    'será',
    'estará',
  ],
  [
    'somos',
    'estamos',
    'éramos',
    'estábamos',
    'fuimos',
    'estuvimos',
    'seamos',
    'estemos',
    'seremos',
    'estaremos',
  ],
  [
    'sois',
    'estáis',
    'erais',
    'estabais',
    'fuisteis',
    'estuvisteis',
    'seáis',
    'estéis',
  ],
  [
    'son',
    'están',
    'eran',
    'estaban',
    'fueron',
    'estuvieron',
    'sean',
    'estén',
    'serán',
    'estarán',
  ],
  // The same word with and without its written accent.
  ['el', 'él'],
  ['tu', 'tú'],
  ['mi', 'mí'],
  ['si', 'sí'],
  ['se', 'sé'],
  ['te', 'té'],
  ['de', 'dé'],
  ['mas', 'más'],
  ['que', 'qué'],
  ['como', 'cómo'],
  ['cuando', 'cuándo'],
  ['donde', 'dónde'],
  ['quien', 'quién'],
  ['cual', 'cuál'],
  ['cuanto', 'cuánto'],
  ['aun', 'aún'],
  ['esta', 'está'],
  ['estas', 'estás'],
  ['este', 'esté'],
];

/// What the rules need to know about one saved mistake. Plain values, so
/// the rules do not depend on the practice database.
class QuestionSource {
  const QuestionSource({
    required this.id,
    required this.originalSentence,
    required this.correctedSentence,
    this.originalStart,
    this.originalEnd,
    this.correctedStart,
    this.correctedEnd,
    this.explanation = '',
    this.category = '',
    this.type = QuestionType.grammar,
  });

  /// The id of the practice item. Question ids are made from it.
  final String id;

  /// The sentence as the learner wrote it.
  final String originalSentence;

  /// The sentence as suggested.
  final String correctedSentence;

  /// Where the mistake sits in [originalSentence], counted in characters
  /// as the reader sees them, the end not included. Null when not known.
  final int? originalStart;
  final int? originalEnd;

  /// Where the correction sits in [correctedSentence], counted the same
  /// way. Null when not known.
  final int? correctedStart;
  final int? correctedEnd;

  /// The short explanation of the point. It is each question's
  /// explanation, and the hint on Spot the error and Repair.
  final String explanation;

  /// The label shown with the question: the subcategory when the mistake
  /// has one, otherwise the category.
  final String category;

  /// Whether the point is a grammar mistake or a language note.
  final QuestionType type;
}

/// The kind of point a category makes: Word Choice and Natural phrasing
/// are language notes, Spelling and Grammar are mistakes.
QuestionType questionTypeForCategory(String category) =>
    category == PracticeCategory.wordChoice ||
        category == PracticeCategory.naturalPhrasing
    ? QuestionType.note
    : QuestionType.grammar;

/// The change in one mistake and the window it is shown in.
///
/// The words are kept in three parts: [before], then the changed stretch,
/// then [after]. The stretch has two versions, [correctedStretch] and
/// [writtenStretch]; the words before and after it are the same in every
/// question and always come from the suggested sentence.
class SentenceChange {
  const SentenceChange({
    required this.before,
    required this.after,
    required this.correctedStretch,
    required this.writtenStretch,
    required this.writtenChanged,
    required this.omissionPoints,
    required this.runCount,
    required this.onlyRemoves,
    this.writtenWordBefore,
    this.writtenWordAfter,
  });

  /// The words of the window before the change, as suggested.
  final List<String> before;

  /// The words of the window after the change, as suggested.
  final List<String> after;

  /// The suggested sentence's words from the first changed word to the
  /// last. Empty when the change only removes words.
  final List<String> correctedStretch;

  /// The learner's words from the first changed word to the last. Empty
  /// when the change only adds words.
  final List<String> writtenStretch;

  /// For each word of [writtenStretch], whether it is one of the words
  /// that changed. All true when the changed words are next to each other.
  final List<bool> writtenChanged;

  /// The places in [writtenStretch] where the learner left words out,
  /// each as the number of stretch words before it.
  final List<int> omissionPoints;

  /// How many separate runs of changed words the change has. One for most
  /// mistakes.
  final int runCount;

  /// True when the change only removes words, so there is nothing to fill
  /// in.
  final bool onlyRemoves;

  /// The learner's own word just before and just after the stretch, used
  /// to put back a full stop or comma that the change moved.
  final String? writtenWordBefore;
  final String? writtenWordAfter;

  /// True when the changed words are next to each other, so one gap can
  /// hide them and nothing else.
  bool get isOneRun => runCount == 1;

  /// The window of the suggested sentence, word for word.
  String get correctedWindow =>
      [...before, ...correctedStretch, ...after].join(' ');

  /// The corrected words: the answer of a gap. Punctuation on their outer
  /// edges is left in the sentence, so it is not part of the answer.
  String get correctedWords => _coreOf(correctedStretch);

  /// The words as written, without the punctuation on their outer edges.
  String get writtenWords => _coreOf(writtenStretch);

  /// The window as written: the corrected window with the changed stretch
  /// put back as the learner wrote it.
  String get writtenWindow => _written().words.join(' ');

  /// The window with [text] where the corrected words are. Punctuation on
  /// the edges of the corrected words stays outside [text].
  String _withInStretch(String text) {
    final lead = correctedStretch.isEmpty ? '' : _lead(correctedStretch.first);
    final trail = correctedStretch.isEmpty ? '' : _trail(correctedStretch.last);
    return [...before, '$lead$text$trail', ...after].join(' ');
  }

  /// The window as written, with a mark on each word that is to be found
  /// or fixed.
  ({List<String> words, List<bool> marked}) _written() {
    final pre = [...before];
    final post = [...after];
    final mid = [...writtenStretch];
    if (mid.isNotEmpty && correctedStretch.isNotEmpty) {
      // Words were replaced. The learner's words take the punctuation the
      // corrected words carry on their outer edges, so that putting the
      // corrected words back gives the corrected window exactly.
      mid[0] = _setLead(mid[0], _lead(correctedStretch.first));
      mid[mid.length - 1] = _setTrail(mid.last, _trail(correctedStretch.last));
    } else {
      // Words were only added or only removed, so the words either side
      // now touch something different. They take the punctuation the
      // learner gave them on the side that faces the change: "mucho yo."
      // corrected to "mucho." is shown as written, not as "mucho. yo".
      final wordBefore = writtenWordBefore;
      if (pre.isNotEmpty && wordBefore != null) {
        pre[pre.length - 1] = _setTrail(pre.last, _trail(wordBefore));
      }
      final wordAfter = writtenWordAfter;
      if (post.isNotEmpty && wordAfter != null) {
        post[0] = _setLead(post.first, _lead(wordAfter));
      }
    }
    final words = [...pre, ...mid, ...post];
    final marked = [
      for (final _ in pre) false,
      ...writtenChanged,
      for (final _ in post) false,
    ];
    // Where the learner left a word out there is nothing of theirs to
    // mark, so the words either side of the place are marked, as step
    // P.1's `missing_word` describes.
    for (final point in omissionPoints) {
      final index = pre.length + point;
      if (index > 0) marked[index - 1] = true;
      if (index < words.length) marked[index] = true;
    }
    return (words: words, marked: marked);
  }
}

/// Finds the change in [source] and the window around it, or null when
/// the two sentences do not differ by a word. Capital letters and the
/// punctuation on the edges of a word are not a difference (step P.4), and
/// the games' answer checking could not mark one.
///
/// The differing words are found with [sentenceDiff]. When the positions
/// are known, they are widened to whole words and only the differing
/// words they touch are the change: a saved sentence can hold other
/// corrections, and those stay as suggested in every question. When the
/// positions are not known, or touch no differing word, every differing
/// word is the change.
SentenceChange? findChange(QuestionSource source) {
  final written = sentenceWords(source.originalSentence);
  final corrected = sentenceWords(source.correctedSentence);
  if (corrected.isEmpty) return null;

  final diff = sentenceDiff(source.originalSentence, source.correctedSentence);
  final runs = _differingRuns(written, corrected, diff);
  if (runs == null || runs.isEmpty) return null;

  final writtenTouched = _wordsInRange(
    source.originalSentence,
    written.length,
    source.originalStart,
    source.originalEnd,
  );
  final correctedTouched = _wordsInRange(
    source.correctedSentence,
    corrected.length,
    source.correctedStart,
    source.correctedEnd,
  );
  bool touched(_Run run) =>
      writtenTouched.any((i) => i >= run.writtenFrom && i < run.writtenTo) ||
      correctedTouched.any(
        (i) => i >= run.correctedFrom && i < run.correctedTo,
      );
  var first = runs.indexWhere(touched);
  var last = runs.lastIndexWhere(touched);
  if (first < 0) {
    first = 0;
    last = runs.length - 1;
  }
  final chosen = runs.sublist(first, last + 1);

  final writtenFrom = chosen.first.writtenFrom;
  final writtenTo = chosen.last.writtenTo;
  final correctedFrom = chosen.first.correctedFrom;
  final correctedTo = chosen.last.correctedTo;
  final writtenStretch = written.sublist(writtenFrom, writtenTo);
  final onlyRemoves = chosen.every((r) => r.correctedFrom == r.correctedTo);

  final window = _window(
    corrected,
    correctedFrom,
    correctedTo,
    removedWordsEndSentence:
        writtenStretch.isNotEmpty && _endsSentence(writtenStretch.last),
  );

  return SentenceChange(
    before: corrected.sublist(window.start, correctedFrom),
    after: corrected.sublist(correctedTo, window.end),
    correctedStretch: corrected.sublist(correctedFrom, correctedTo),
    writtenStretch: writtenStretch,
    writtenChanged: [
      for (var i = writtenFrom; i < writtenTo; i++) diff[i].changed,
    ],
    omissionPoints: [
      for (final run in chosen)
        if (run.writtenFrom == run.writtenTo) run.writtenFrom - writtenFrom,
    ],
    runCount: chosen.length,
    onlyRemoves: onlyRemoves,
    writtenWordBefore: writtenFrom > 0 ? written[writtenFrom - 1] : null,
    writtenWordAfter: writtenTo < written.length ? written[writtenTo] : null,
  );
}

/// One game that was not built for a mistake, and why.
class SkippedGame {
  const SkippedGame(this.game, this.reason);

  final GameType game;
  final String reason;

  @override
  String toString() => '${game.jsonValue}: $reason';
}

/// The questions built from one mistake.
class BuiltQuestions {
  const BuiltQuestions({required this.questions, required this.skipped});

  /// The questions that were built and passed the check, in ladder order.
  final List<Question> questions;

  /// The games that have no question for this mistake, each with its
  /// reason.
  final List<SkippedGame> skipped;

  /// The question for [game], or null when it was not built.
  Question? forGame(GameType game) {
    for (final q in questions) {
      if (q.game == game) return q;
    }
    return null;
  }

  /// The games that have a question.
  Set<GameType> get games => {for (final q in questions) q.game};
}

/// Builds the questions for one mistake: Choose a correction, Repair,
/// Fill the gap, Spot the error and Sentence ordering, each only when the
/// rules allow it and the check passes. Matching is built across several
/// mistakes by [buildMatchRound]; the translation question comes from step
/// P.10 (`buildTranslationQuestion` in `translation_question.dart`).
///
/// [random] decides the order of the options of Choose a correction, so
/// the right one is not always first. Pass a seeded one for a repeatable
/// result.
BuiltQuestions buildQuestions(QuestionSource source, {required Random random}) {
  const games = [
    GameType.chooseCorrection,
    GameType.repair,
    GameType.fillGap,
    GameType.spotError,
    GameType.order,
  ];
  final change = findChange(source);
  if (change == null) {
    return BuiltQuestions(
      questions: const [],
      skipped: [
        for (final game in games)
          SkippedGame(
            game,
            'the sentence as written and as suggested do not differ by a word',
          ),
      ],
    );
  }

  final questions = <Question>[];
  final skipped = <SkippedGame>[];
  void offer(GameType game, Question? question, String? reason) {
    if (question == null) {
      skipped.add(SkippedGame(game, reason ?? 'it could not be built'));
      return;
    }
    final problem = builtQuestionProblem(question, change);
    if (problem == null) {
      questions.add(question);
    } else {
      skipped.add(SkippedGame(game, 'it failed the check: $problem'));
    }
  }

  // The two games that hide the changed words behind one gap share their
  // reasons for not being built.
  String? noGap;
  if (change.onlyRemoves) {
    noGap = 'the change only removes words, so there is nothing to fill in';
  } else if (!change.isOneRun) {
    noGap =
        'the changed words are not next to each other, so one gap cannot '
        'hide them and nothing else';
  }
  final explanation = source.explanation.trim();
  final hint = explanation.isEmpty ? null : explanation;
  final window = change.correctedWindow;
  final written = change._written();

  // Choose a correction (stage 1).
  final options = noGap == null ? _options(change, random) : const <String>[];
  if (noGap != null) {
    offer(GameType.chooseCorrection, null, noGap);
  } else if (options.length < 2) {
    offer(
      GameType.chooseCorrection,
      null,
      'there is only one option to offer: nothing was written in its '
      'place and no fixed list has the corrected word',
    );
  } else {
    offer(
      GameType.chooseCorrection,
      Question(
        id: '${source.id}-s1',
        item: source.id,
        game: GameType.chooseCorrection,
        category: source.category,
        type: source.type,
        prompt: change._withInStretch('$promptMark$gapMark$promptMark'),
        answers: [change.correctedWords],
        options: options,
        explanation: explanation,
      ),
      null,
    );
  }

  // Repair (stage 3).
  offer(
    GameType.repair,
    Question(
      id: '${source.id}-s3',
      item: source.id,
      game: GameType.repair,
      category: source.category,
      type: source.type,
      prompt: _renderMarked(written.words, written.marked),
      answers: [window],
      missingWord: change.omissionPoints.isNotEmpty,
      explanation: explanation,
      hint: hint,
    ),
    null,
  );

  // Fill the gap, typed (stage 4).
  if (noGap != null) {
    offer(GameType.fillGap, null, noGap);
  } else if (change.correctedStretch.length > fillGapMaxAnswerWords) {
    offer(
      GameType.fillGap,
      null,
      'the corrected words are more than $fillGapMaxAnswerWords words long',
    );
  } else {
    offer(
      GameType.fillGap,
      Question(
        id: '${source.id}-s4',
        item: source.id,
        game: GameType.fillGap,
        category: source.category,
        type: source.type,
        prompt: change._withInStretch(gapMark),
        answers: [change.correctedWords],
        explanation: explanation,
      ),
      null,
    );
  }

  // Spot the error (stage 5).
  offer(
    GameType.spotError,
    Question(
      id: '${source.id}-s5',
      item: source.id,
      game: GameType.spotError,
      category: source.category,
      type: source.type,
      prompt: written.words.join(' '),
      answers: [window],
      explanation: explanation,
      hint: hint,
    ),
    null,
  );

  // Sentence ordering (consolidation).
  final windowWords = sentenceWords(window);
  if (change.onlyRemoves) {
    offer(
      GameType.order,
      null,
      'the change only removes words, so only Spot the error and Repair '
      'are built',
    );
  } else if (windowWords.toSet().length < 2) {
    offer(GameType.order, null, 'there are not two different words to order');
  } else {
    final ordering = orderWindow(window, [window], change.writtenWindow);
    offer(
      GameType.order,
      Question(
        id: '${source.id}-sc1',
        item: source.id,
        game: GameType.order,
        category: source.category,
        type: source.type,
        prompt: ordering?.prompt ?? window,
        answers: [ordering?.prompt ?? window],
        fixedStart: ordering?.fixedStart,
        fixedEnd: ordering?.fixedEnd,
        explanation: explanation,
      ),
      null,
    );
  }

  return BuiltQuestions(questions: questions, skipped: skipped);
}

/// The check on every question built from [change]. Returns null when the
/// question is sound, otherwise why it is not.
///
/// Every question must read back through step P.1's parser, which holds
/// the rule that a choice question has exactly one right option. Then the
/// answer is put back into the question and the result compared with the
/// corrected window, word for word, so nothing else in the sentence can
/// have been dropped or changed.
String? builtQuestionProblem(Question question, SentenceChange change) {
  try {
    questionFromJson(question.toJson());
  } on FormatException catch (e) {
    return e.message;
  }
  final window = change.correctedWindow;
  final windowWords = sentenceWords(window);
  switch (question.game) {
    case GameType.fillGap:
      if (gapMark.allMatches(question.prompt).length != 1) {
        return 'the prompt must have exactly one gap';
      }
      if (question.prompt.replaceFirst(gapMark, question.answers.first) !=
          window) {
        return 'putting the answer in the gap does not give the corrected '
            'window';
      }
    case GameType.chooseCorrection:
      final options = question.options ?? const <String>[];
      final optionProblem = optionsAnswerProblem(options, question.answers);
      if (optionProblem != null) return optionProblem;
      if (question.markedSpans.length != 1 ||
          question.markedSpans.single != gapMark) {
        return 'the gap must be the one marked part of the prompt';
      }
      if (question.replaceMarkedSpans(question.answers.first) != window) {
        return 'putting the answer in the gap does not give the corrected '
            'window';
      }
    case GameType.repair:
      if (question.answers.first != window) {
        return 'the answer is not the corrected window';
      }
      if (isAcceptedAnswer(question.promptText, question.answers)) {
        return 'the sentence as written is already an accepted answer';
      }
      return _repairMarksProblem(question, windowWords);
    case GameType.spotError:
      if (question.answers.first != window) {
        return 'the answer is not the corrected window';
      }
      if (spotErrorSentenceIsCorrect(question) ||
          !checkSpotError(question, saidCorrect: false, typed: window)) {
        return 'the sentence as written is already an accepted answer';
      }
      final shown = sentenceWords(question.prompt);
      if (!_sameWords(shown, windowWords, change.before.length, 0) ||
          !_sameWords(shown, windowWords, 0, change.after.length)) {
        return 'a word outside the change differs from the corrected window';
      }
    case GameType.order:
      final whole = sentenceWords(
        question.withFixedEnds(question.answers.first),
      ).join(' ');
      if (whole != window) {
        return 'the ordered words and the fixed text do not give the '
            'corrected window';
      }
      if (!isAcceptedAnswer(question.prompt, question.answers)) {
        return 'the words to order are not an accepted answer';
      }
    case GameType.match:
      return 'a Matching round is checked by matchRoundProblem';
    case GameType.translate:
      return 'a translation question is checked by builtTranslationProblem';
  }
  return null;
}

/// The words of an ordering question's prompt in a shuffled order, for the
/// game to show. The order is never the right one. Only the words inside
/// step P.3's ordering window are in the prompt, so only those move; the
/// fixed start and end stay on the question.
List<String> shuffledOrderWords(Question question, Random random) {
  final words = sentenceWords(question.prompt);
  final shuffled = [...words]..shuffle(random);
  if (words.toSet().length < 2) return shuffled;
  if (shuffled.join(' ') == words.join(' ')) {
    // The shuffle happened to give the right order. Moving the first word
    // to the end always changes the order of words that are not all the
    // same.
    shuffled.add(shuffled.removeAt(0));
  }
  return shuffled;
}

/// The pair one mistake gives a Matching round: the words as written and
/// the corrected words. Null when there is no honest pair: the change
/// only adds or only removes words, or its changed words are not next to
/// each other.
MatchPair? matchPairFor(QuestionSource source) {
  final change = findChange(source);
  if (change == null || !change.isOneRun) return null;
  final written = change.writtenWords;
  final corrected = change.correctedWords;
  if (normaliseAnswer(written).isEmpty || normaliseAnswer(corrected).isEmpty) {
    return null;
  }
  if (normaliseAnswer(written) == normaliseAnswer(corrected)) return null;
  return MatchPair(written, corrected);
}

/// A Matching round and the mistakes it was made from.
class MatchRound {
  const MatchRound({required this.question, required this.itemIds});

  /// The round, as a `match` question in step P.1's format.
  final Question question;

  /// The ids of the mistakes whose pairs are in the round, in pair order.
  final List<String> itemIds;
}

/// Builds one Matching round from [sources], taken in the order given:
/// each mistake's words as written are paired with its corrected words,
/// up to [matchRoundMaxPairs] pairs.
///
/// A mistake with no pair ([matchPairFor]) is passed over. So is one
/// whose words as written or whose corrected words are already in the
/// round, which is how the same pair never appears twice and no tile has
/// two right partners. Returns null when fewer than [matchRoundMinPairs]
/// pairs are left, or the round fails [matchRoundProblem].
///
/// [id] is the round's question id. The game shuffles the tiles.
MatchRound? buildMatchRound(
  Iterable<QuestionSource> sources, {
  required String id,
  String prompt = defaultMatchPrompt,
}) {
  final pairs = <MatchPair>[];
  final used = <QuestionSource>[];
  final lefts = <String>{};
  final rights = <String>{};
  for (final source in sources) {
    if (pairs.length == matchRoundMaxPairs) break;
    final pair = matchPairFor(source);
    if (pair == null) continue;
    final left = normaliseAnswer(pair.left);
    final right = normaliseAnswer(pair.right);
    if (lefts.contains(left) || rights.contains(right)) continue;
    lefts.add(left);
    rights.add(right);
    pairs.add(pair);
    used.add(source);
  }
  if (pairs.length < matchRoundMinPairs) return null;

  final categories = {for (final s in used) s.category};
  final types = {for (final s in used) s.type};
  final question = Question(
    id: id,
    game: GameType.match,
    category: categories.length == 1 ? categories.single : '',
    type: types.length == 1 ? types.single : QuestionType.grammar,
    prompt: prompt,
    pairs: pairs,
  );
  if (matchRoundProblem(question) != null) return null;
  return MatchRound(question: question, itemIds: [for (final s in used) s.id]);
}

/// The check on a Matching round. Returns null when the round is sound,
/// otherwise why it is not.
///
/// The round must read back through step P.1's parser, hold between
/// [matchRoundMinPairs] and [matchRoundMaxPairs] pairs, and pass step
/// P.3's round check ([checkMatchRound]) against a rule made from its own
/// pairs: one slot for each start, with its one fixed answer. That check
/// refuses a start or an answer that appears twice.
String? matchRoundProblem(Question question) {
  try {
    questionFromJson(question.toJson());
  } on FormatException catch (e) {
    return e.message;
  }
  final pairs = question.pairs;
  if (pairs.length < matchRoundMinPairs || pairs.length > matchRoundMaxPairs) {
    return 'a round pairs $matchRoundMinPairs to $matchRoundMaxPairs '
        'mistakes, not ${pairs.length}';
  }
  final starts = {for (final p in pairs) ruleKey(p.left)};
  if (starts.length != pairs.length) {
    return 'the same words as written appear twice';
  }
  final rule = MatchRule(
    name: question.id,
    slots: [
      for (var i = 0; i < pairs.length; i++)
        MatchSlot(
          slot: '${i + 1}',
          starts: [pairs[i].left],
          fixed: pairs[i].right,
        ),
    ],
  );
  return checkMatchRound(
    question.id,
    [for (final p in pairs) p.toJson()],
    {question.id: rule},
  );
}

/// One run of differing words: where it sits in the sentence as written
/// and in the suggested sentence. Either side can be empty.
class _Run {
  const _Run(
    this.writtenFrom,
    this.writtenTo,
    this.correctedFrom,
    this.correctedTo,
  );

  final int writtenFrom;
  final int writtenTo;
  final int correctedFrom;
  final int correctedTo;
}

/// The runs of differing words between the two sentences, in order.
///
/// [diff] says which of the learner's words are shared with the suggested
/// sentence. Each shared word is found in the suggested sentence, moving
/// left to right, and whatever lies between two shared words on either
/// side is one run. Returns null if a shared word cannot be found, which
/// the comparison does not allow.
List<_Run>? _differingRuns(
  List<String> written,
  List<String> corrected,
  List<DiffWord> diff,
) {
  final correctedKeys = corrected.map(wordKey).toList();
  final runs = <_Run>[];
  var writtenAt = 0;
  var correctedAt = 0;
  void close(int writtenTo, int correctedTo) {
    if (writtenTo > writtenAt || correctedTo > correctedAt) {
      runs.add(_Run(writtenAt, writtenTo, correctedAt, correctedTo));
    }
    writtenAt = writtenTo + 1;
    correctedAt = correctedTo + 1;
  }

  for (var i = 0; i < written.length; i++) {
    if (diff[i].changed) continue;
    final key = wordKey(written[i]);
    var j = correctedAt;
    while (j < corrected.length && correctedKeys[j] != key) {
      j++;
    }
    if (j == corrected.length) return null;
    close(i, j);
  }
  close(written.length, corrected.length);
  return runs;
}

/// The whole words of [sentence] that the characters from [start] up to
/// [end] touch, as word numbers. Empty when the positions are not known
/// or do not fit the sentence.
Set<int> _wordsInRange(String sentence, int wordCount, int? start, int? end) {
  if (start == null || end == null || start < 0 || end < start) return {};
  final spans = <({int from, int to})>[];
  var index = 0;
  int? wordStart;
  for (final character in sentence.characters) {
    final isSpace = character.trim().isEmpty;
    if (!isSpace && wordStart == null) wordStart = index;
    if (isSpace && wordStart != null) {
      spans.add((from: wordStart, to: index));
      wordStart = null;
    }
    index++;
  }
  if (wordStart != null) spans.add((from: wordStart, to: index));
  if (end > index || spans.length != wordCount) return {};
  return {
    for (var i = 0; i < spans.length; i++)
      if (spans[i].from < end && spans[i].to > start) i,
  };
}

/// The part of the suggested sentence that is shown: all of it when it is
/// short, otherwise a few words either side of the change, stopping where
/// a sentence ends. [from] and [to] are the changed stretch; they are
/// equal when the change only removes words.
({int start, int end}) _window(
  List<String> corrected,
  int from,
  int to, {
  required bool removedWordsEndSentence,
}) {
  // When words were only removed there is no corrected word to stand on,
  // so the removed words decide which sentence the place belongs to: the
  // one before it if they ended a sentence, otherwise the one after it.
  final nothingLeft = from == to;
  var start = from;
  var taken = 0;
  while (start > 0) {
    final free = nothingLeft && taken == 0 && removedWordsEndSentence;
    if (_endsSentence(corrected[start - 1]) && !free) break;
    start--;
    taken++;
  }
  var end = to;
  taken = 0;
  while (end < corrected.length) {
    final free = nothingLeft && taken == 0 && !removedWordsEndSentence;
    if (end > 0 && _endsSentence(corrected[end - 1]) && !free) break;
    end++;
    taken++;
  }
  if (end - start <= sentenceMaxWords) return (start: start, end: end);

  // A very long sentence: whole clauses only, cut after a comma, semicolon
  // or colon, with at least the set number of words either side.
  var clauseStart = from;
  taken = 0;
  while (clauseStart > start &&
      !(taken >= windowWordsBefore &&
          _endsClause(corrected[clauseStart - 1]))) {
    clauseStart--;
    taken++;
  }
  var clauseEnd = to;
  taken = 0;
  while (clauseEnd < end &&
      !(taken >= windowWordsAfter &&
          clauseEnd > 0 &&
          _endsClause(corrected[clauseEnd - 1]))) {
    clauseEnd++;
    taken++;
  }
  return (start: clauseStart, end: clauseEnd);
}

/// Whether [word] ends a clause: a comma, semicolon or colon at its end.
bool _endsClause(String word) => RegExp(r'[,;:]["»)]*$').hasMatch(word);

/// The options of a Choose a correction question, shuffled: the corrected
/// words, the words as written when there are some, and up to one more
/// from the fixed lists.
List<String> _options(SentenceChange change, Random random) {
  final corrected = change.correctedWords;
  final written = change.writtenWords;
  final options = <String>[corrected];
  bool taken(String option) =>
      options.any((o) => normaliseAnswer(o) == normaliseAnswer(option));
  if (normaliseAnswer(written).isNotEmpty && !taken(written)) {
    options.add(written);
  }
  final extra = _extraOption(corrected, written);
  if (extra != null && !taken(extra)) options.add(extra);
  return options..shuffle(random);
}

/// One more option for a corrected word that belongs to a closed group,
/// or null when no list applies. The option is the next word after the
/// corrected one in its list, passing over the word as written. A
/// corrected word with a written accent that is in no list gets itself
/// without the accent. Only single words have lists.
String? _extraOption(String corrected, String written) {
  final key = normaliseAnswer(corrected);
  final writtenKey = normaliseAnswer(written);
  if (key.isEmpty || key.contains(' ')) return null;

  List<String>? group;
  for (final candidate in closedWordGroups) {
    if (candidate.contains(key) && candidate.contains(writtenKey)) {
      group = candidate;
      break;
    }
  }
  if (group == null) {
    for (final candidate in closedWordGroups) {
      if (candidate.contains(key)) {
        group = candidate;
        break;
      }
    }
  }

  String? extra;
  if (group != null) {
    final at = group.indexOf(key);
    for (var step = 1; step < group.length; step++) {
      final word = group[(at + step) % group.length];
      if (word != key && word != writtenKey) {
        extra = word;
        break;
      }
    }
  } else {
    final plain = _withoutAccents(key);
    if (plain != key && plain != writtenKey) extra = plain;
  }
  if (extra == null) return null;
  // The extra option is written as the corrected word is: with a capital
  // when that has one.
  final first = corrected.trim().characters.first;
  final capital = first != first.toLowerCase();
  return capital ? extra[0].toUpperCase() + extra.substring(1) : extra;
}

/// [word] without its written accents. The letter ñ and the two dots on ü
/// are not accents and stay.
String _withoutAccents(String word) {
  const accents = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u'};
  return word.split('').map((c) => accents[c] ?? c).join();
}

/// The check on a Repair prompt's marks: the words before the first mark
/// and after the last are the corrected window's own, and putting the
/// corrected words where the marks are gives the corrected window.
String? _repairMarksProblem(Question question, List<String> windowWords) {
  final runs = question.promptRuns;
  final firstMark = runs.indexWhere((r) => r.marked);
  final lastMark = runs.lastIndexWhere((r) => r.marked);
  final textBefore = runs.sublist(0, firstMark).map((r) => r.text).join();
  final textAfter = runs.sublist(lastMark + 1).map((r) => r.text).join();
  // Punctuation that touches a mark belongs to the marked word, so it is
  // not counted as a word of its own.
  final wordsBefore = sentenceWords(textBefore);
  if (wordsBefore.isNotEmpty && textBefore.trimRight() == textBefore) {
    wordsBefore.removeLast();
  }
  final wordsAfter = sentenceWords(textAfter);
  if (wordsAfter.isNotEmpty && textAfter.trimLeft() == textAfter) {
    wordsAfter.removeAt(0);
  }
  if (wordsBefore.length + wordsAfter.length > windowWords.length ||
      !_sameWords(wordsBefore, windowWords, wordsBefore.length, 0) ||
      !_sameWords(wordsAfter, windowWords, 0, wordsAfter.length)) {
    return 'a word outside the marks differs from the corrected window';
  }
  final part = windowWords
      .sublist(wordsBefore.length, windowWords.length - wordsAfter.length)
      .join(' ');
  if (normaliseAnswer(part).isNotEmpty && !checkRepair(question, part)) {
    return 'putting the corrected words where the marks are does not give '
        'the corrected window';
  }
  return null;
}

/// Whether the first [fromStart] words and the last [fromEnd] words of
/// [a] and [b] are the same, compared as step P.4 compares words.
bool _sameWords(List<String> a, List<String> b, int fromStart, int fromEnd) {
  if (fromStart > a.length || fromStart > b.length) return false;
  if (fromEnd > a.length || fromEnd > b.length) return false;
  for (var i = 0; i < fromStart; i++) {
    if (wordKey(a[i]) != wordKey(b[i])) return false;
  }
  for (var i = 1; i <= fromEnd; i++) {
    if (wordKey(a[a.length - i]) != wordKey(b[b.length - i])) return false;
  }
  return true;
}

/// [words] joined into a prompt, with `**` round each run of marked
/// words. Punctuation on the outer edges of a run stays outside the mark.
String _renderMarked(List<String> words, List<bool> marked) {
  final out = <String>[];
  var i = 0;
  while (i < words.length) {
    if (!marked[i]) {
      out.add(words[i]);
      i++;
      continue;
    }
    var j = i;
    while (j + 1 < words.length && marked[j + 1]) {
      j++;
    }
    final run = words.sublist(i, j + 1);
    final text = run.join(' ');
    final lead = _lead(run.first);
    final trail = _trail(run.last);
    final inner = text.length >= lead.length + trail.length
        ? text.substring(lead.length, text.length - trail.length)
        : '';
    out.add(
      inner.trim().isEmpty ? text : '$lead$promptMark$inner$promptMark$trail',
    );
    i = j + 1;
  }
  return out.join(' ');
}

/// The punctuation step P.4's comparison ignores at the start of a word.
final RegExp _leadPattern = RegExp(r'^[¿¡"«(]+');

/// The punctuation step P.4's comparison ignores at the end of a word.
final RegExp _trailPattern = RegExp(r'[.,;:!?"»)]+$');

/// A word that ends a sentence.
final RegExp _sentenceEndPattern = RegExp(r'[.!?…]["»)]*$');

bool _endsSentence(String word) => _sentenceEndPattern.hasMatch(word);

/// The opening punctuation at the start of [word], or nothing.
String _lead(String word) => _leadPattern.stringMatch(word) ?? '';

/// The closing punctuation at the end of [word], or nothing.
String _trail(String word) =>
    _trailPattern.stringMatch(word.substring(_lead(word).length)) ?? '';

/// [word] with [lead] as its opening punctuation.
String _setLead(String word, String lead) =>
    lead + word.substring(_lead(word).length);

/// [word] with [trail] as its closing punctuation.
String _setTrail(String word, String trail) =>
    word.substring(0, word.length - _trail(word).length) + trail;

/// [words] joined, without the punctuation on the outer edges.
String _coreOf(List<String> words) {
  if (words.isEmpty) return '';
  final text = words.join(' ');
  final lead = _lead(words.first);
  final trail = _trail(words.last);
  if (text.length < lead.length + trail.length) return '';
  return text.substring(lead.length, text.length - trail.length);
}
