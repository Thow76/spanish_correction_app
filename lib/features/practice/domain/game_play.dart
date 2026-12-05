/// Small helpers the game screens use to show a question and its result
/// (slice L, build step L.3; decision G10).
///
/// The screens in `lib/features/learn/presentation/games/` hold no rules of
/// their own: what they show comes from here, and every answer is checked
/// with step P.1's answer checking (`answer_check.dart`). Ported from the
/// small static helpers on the Spanish Games app's screens and widgets
/// (`docs/games_port_source/screens/` and `widgets/`), as plain functions
/// with no widget code.
library;

import 'dart:math';

import 'answer_check.dart';
import 'practice_subcategory.dart';
import 'question.dart';
import 'sentence_diff.dart';

/// The gap in a Fill the gap prompt, and the slot in a Choose a correction
/// prompt.
const String gapMarker = '___';

/// What one checked question came to, for whoever plays the round. Step
/// L.4 stores it as an attempt; the preview of step L.3 only shows it.
class GameOutcome {
  const GameOutcome({
    required this.question,
    required this.correct,
    required this.answer,
    this.hinted = false,
  });

  final Question question;

  /// Whether the answer was right.
  final bool correct;

  /// Repair only: right on the second try, after the hint.
  final bool hinted;

  /// What the learner answered, as they gave it.
  final String answer;
}

/// Whether [outcome] counts as right in a round's result (G14; step
/// L.10): a right answer, except a right answer to Repair after the hint,
/// which counts as a miss.
bool countsAsRightInRound(GameOutcome outcome) =>
    outcome.correct &&
    !(outcome.question.game == GameType.repair && outcome.hinted);

/// A round's result for each mistake, from every checked question in it:
/// right only if every one of its answers counts as right
/// ([countsAsRightInRound]). Keyed by the mistake's id (the question's
/// item), as `GuidedPractice.finishRound` takes it.
Map<String, bool> roundRightByItem(Iterable<GameOutcome> outcomes) {
  final right = <String, bool>{};
  for (final outcome in outcomes) {
    final item = outcome.question.item;
    right[item] = (right[item] ?? true) && countsAsRightInRound(outcome);
  }
  return right;
}

/// "Question 2 of 7": the round count beside the category chip. The games
/// have no progress bar; this line is the only sign of how far the round
/// has gone.
String roundCountText(int current, int total) => 'Question $current of $total';

/// The words on the category chip: "Grammar error · Prepositions" or
/// "Language note · Word Choice", as the web games wrote them.
String categoryChipText(Question question) {
  final type = question.type.label;
  final category = question.category.trim();
  return category.isEmpty ? type : '$type · $category';
}

/// The main category (one of [PracticeCategory.all]) a question's label
/// belongs to, so the chip can take that category's colour. The label is
/// a subcategory or a main category (see `practice_item_question_source`).
/// Null when it is neither, for example a Matching round mixing kinds.
String? mainCategoryOf(Question question) {
  final label = question.category.trim();
  for (final category in PracticeCategory.all) {
    if (category == label) return category;
  }
  for (final subcategory in PracticeSubcategory.values) {
    if (subcategory.label == label) return subcategory.category;
  }
  return null;
}

/// The instruction above the prompt card for each game. Spot the error
/// asks its question inside the card instead, and Matching uses the
/// question's own prompt.
String gameInstruction(Question question) => switch (question.game) {
  GameType.chooseCorrection => 'Choose the correction for the marked words',
  GameType.fillGap =>
    question.hasOptions ? 'Choose the missing word' : 'Type the missing word',
  GameType.repair => 'Correct the marked words',
  GameType.spotError => spotErrorQuestion,
  GameType.order => 'Put the words in order',
  GameType.match => question.prompt,
  GameType.translate => 'Write the Spanish for the highlighted words',
};

/// Spot the error's question, asked inside the prompt card.
const String spotErrorQuestion = 'Is this sentence correct?';

/// Shown under a prompt whose mistake is a word left out.
const String missingWordNote = 'A word is missing near the marked words.';

/// Repair's focus line above the field: the question's focus, or its
/// category when it has none. It names the point, never the answer.
String repairFocusText(Question question) {
  final focus = question.focus?.trim();
  return focus == null || focus.isEmpty ? question.category : focus;
}

/// Repair's hint after a wrong first try: the question's hint, or a pointer
/// back to the marked words when it has none.
String repairHintText(Question question) {
  final hint = question.hint?.trim();
  return hint == null || hint.isEmpty
      ? 'Look again at the marked words: ${question.category}'
      : hint;
}

/// Whether Repair's Check can be pressed: the field differs from the
/// sentence it started with, is not empty and, on the second try, differs
/// from the first try.
bool repairCanCheck(Question question, String typed, {String? firstTry}) {
  final given = normaliseAnswer(typed);
  if (given.isEmpty) return false;
  if (typed.trim() == question.promptText.trim()) return false;
  if (firstTry != null && given == normaliseAnswer(firstTry)) return false;
  return true;
}

/// Whether Spot the error's Check can be pressed. [saidCorrect] is null
/// before the learner chooses; after "It needs fixing" the field must have
/// been changed from the sentence and not be empty.
bool spotErrorCanCheck(
  Question question, {
  required bool? saidCorrect,
  required String typed,
}) {
  if (saidCorrect == null) return false;
  if (saidCorrect) return true;
  return normaliseAnswer(typed).isNotEmpty &&
      typed.trim() != question.promptText.trim();
}

/// Spot the error, once the learner has said the sentence needs fixing:
/// the sentence with the wrong words marked (the words not in the
/// corrected sentence). When a word was only left out, nothing was
/// written wrong, so the words either side of the gap are marked
/// instead. Empty when the sentence is already correct.
List<PromptRun> spotErrorMarkedRuns(Question question) {
  if (question.answers.isEmpty) return const [];
  final prompt = question.promptText.trim();
  final corrected = question.answers.first.trim();
  final diff = sentenceDiff(prompt, corrected);
  var marked = [for (final w in diff) w.changed];
  if (!marked.contains(true)) {
    // A word left out: mark the words either side of where it goes.
    final other = sentenceDiff(corrected, prompt);
    final at = other.indexWhere((w) => w.changed);
    if (at < 0) return const [];
    marked = List<bool>.filled(diff.length, false);
    if (at - 1 >= 0 && at - 1 < diff.length) marked[at - 1] = true;
    if (at < diff.length) marked[at] = true;
  }
  final runs = <PromptRun>[];
  for (var i = 0; i < diff.length; i++) {
    final text = (i == 0 ? '' : ' ') + diff[i].word;
    final mark = marked[i];
    if (runs.isNotEmpty && runs.last.marked == mark) {
      runs[runs.length - 1] = PromptRun(runs.last.text + text, marked: mark);
    } else if (mark && i > 0) {
      // Keep the space outside the marked words.
      runs.add(const PromptRun(' ', marked: false));
      runs.add(PromptRun(diff[i].word, marked: true));
    } else {
      runs.add(PromptRun(text, marked: mark));
    }
  }
  return _mergedRuns(runs);
}

/// Spot the error: true when the mistake was only a word left out, so the
/// marked words are the ones either side of the gap.
bool spotErrorWordLeftOut(Question question) {
  if (question.answers.isEmpty || spotErrorSentenceIsCorrect(question)) {
    return false;
  }
  return !sentenceDiff(
    question.promptText,
    question.answers.first,
  ).any((w) => w.changed);
}

List<PromptRun> _mergedRuns(List<PromptRun> runs) {
  final out = <PromptRun>[];
  for (final r in runs) {
    if (out.isNotEmpty && out.last.marked == r.marked) {
      out[out.length - 1] = PromptRun(out.last.text + r.text, marked: r.marked);
    } else {
      out.add(r);
    }
  }
  return out;
}

/// A Fill the gap prompt cut at its gap: the text before it and after it.
/// A prompt without a gap is all "before".
({String before, String after}) gapParts(String prompt) {
  final at = prompt.indexOf(gapMarker);
  if (at < 0) return (before: prompt, after: '');
  return (
    before: prompt.substring(0, at),
    after: prompt.substring(at + gapMarker.length),
  );
}

/// Checks a Choose a correction or Fill the gap answer (step P.1). A
/// chosen option is matched as before; a typed gap is checked strictly
/// (step L.9).
bool checkChosenOrTyped(Question question, String answer) => question.hasOptions
    ? isAcceptedAnswer(answer, question.answers)
    : isExactAnswer(answer, question.answers);

/// The sentence a Sentence ordering player has built so far, from the
/// shuffled [words] and the positions in it they have placed, in order.
String orderBuiltSentence(List<String> words, List<int> placed) =>
    [for (final i in placed) words[i]].join(' ');

/// Checks a Sentence ordering answer (step P.1's rule): the words placed,
/// in order, against the accepted orders of the shuffled window.
bool checkOrder(Question question, String built) =>
    isAcceptedAnswer(built, question.answers);

/// The right-hand tiles of a Matching round, shuffled so that they do not
/// start lined up with their partners (unless there is only one way).
List<String> shuffledMatchRights(Question question, Random random) {
  final rights = [for (final pair in question.pairs) pair.right];
  if (rights.toSet().length < 2) return rights;
  final out = [...rights];
  for (var attempt = 0; attempt < 20; attempt++) {
    out.shuffle(random);
    var lined = true;
    for (var i = 0; i < out.length; i++) {
      if (normaliseAnswer(out[i]) != normaliseAnswer(rights[i])) {
        lined = false;
        break;
      }
    }
    if (!lined) return out;
  }
  // Every shuffle came out lined up: move the first tile to the end.
  out.add(out.removeAt(0));
  return out;
}

/// The right answer, shown only after checking:
/// - Choose a correction: the corrected sentence;
/// - Fill the gap: the sentence with the gap filled;
/// - Repair and Spot the error: the first accepted sentence;
/// - Sentence ordering: the whole sentence, fixed start and end included;
/// - Translation: the saved Spanish for the highlighted part;
/// - Matching: every pair, "en → a", one after another.
String correctAnswerText(Question question) {
  final first = question.answers.isEmpty ? '' : question.answers.first;
  return switch (question.game) {
    GameType.chooseCorrection => question.correctedSentence ?? first,
    GameType.fillGap =>
      question.prompt
          .replaceFirst(RegExp(r'^\s*\(new example\)\s*'), '')
          .replaceFirst(gapMarker, first),
    GameType.repair || GameType.spotError => first,
    GameType.order => question.withFixedEnds(first),
    GameType.translate => first,
    GameType.match => [
      for (final pair in question.pairs) '${pair.left} → ${pair.right}',
    ].join(' · '),
  };
}

/// The sentences of [text]: split after . ! ? or a line break, each kept
/// with its own punctuation.
List<String> splitSentences(String text) => [
  for (final s in text.split(RegExp(r'(?<=[.!?…])\s+|\n+')))
    if (s.trim().isNotEmpty) s.trim(),
];

/// Messages up to this many words are shown whole after an answer.
const int contextWholeMaxWords = 60;

/// What the result shows of the message a mistake came from (Andrew, 5 Dec
/// 2026): the whole message when it is short; otherwise the sentence that
/// holds the mistake, with one sentence either side, so a long message
/// does not bury it. [isWhole] says whether that is all of it.
///
/// The sentence is the one sharing most words with [near] (the question's
/// own sentence).
({String excerpt, bool isWhole}) contextExcerpt(String message, String near) {
  final text = message.trim();
  final words = text.split(RegExp(r'\s+')).length;
  final sentences = splitSentences(text);
  if (words <= contextWholeMaxWords || sentences.length <= 3) {
    return (excerpt: text, isWhole: true);
  }
  final nearWords = {
    for (final w in sentenceWords(near.replaceAll(gapMarker, ' ')))
      if (wordKey(w).isNotEmpty) wordKey(w),
  };
  var best = 0;
  var bestScore = -1;
  for (var i = 0; i < sentences.length; i++) {
    final score = sentenceWords(
      sentences[i],
    ).where((w) => nearWords.contains(wordKey(w))).length;
    if (score > bestScore) {
      best = i;
      bestScore = score;
    }
  }
  final from = best == 0 ? 0 : best - 1;
  final to = best == sentences.length - 1 ? best : best + 1;
  final excerpt = [
    if (from > 0) '…',
    ...sentences.sublist(from, to + 1),
    if (to < sentences.length - 1) '…',
  ].join(' ');
  return (excerpt: excerpt, isWhole: false);
}

/// The explanation line for the result: the rule and its meaning when the
/// question has them, and the short explanation when it adds something.
List<String> resultExplanation(Question question) {
  final rule = question.rule?.trim() ?? '';
  final meaning = question.meaning?.trim() ?? '';
  final explanation = question.explanation.trim();
  return [
    if (rule.isNotEmpty && meaning.isNotEmpty)
      '$rule: $meaning'
    else if (rule.isNotEmpty)
      rule
    else if (meaning.isNotEmpty)
      meaning,
    if (explanation.isNotEmpty && explanation != rule && explanation != meaning)
      explanation,
  ];
}

/// Translation (Andrew, 5 Dec 2026): only the English sentence that holds
/// the highlighted part, never a whole long message. [runs] cut to the
/// sentence or sentences around the marked runs, from the end of the
/// sentence before the first mark to the end of the sentence holding the
/// last. Unchanged when nothing is marked.
List<PromptRun> sentenceAroundMarks(List<PromptRun> runs) => _aroundMarks(
  runs,
  RegExp(r'[.!?…](?=\s)|\n'),
  RegExp(r'[.!?…](?=\s|$)|\n'),
);

/// Translation's "Show the paragraph": [runs] cut to the paragraph (text
/// between blank lines) that holds the marked runs.
List<PromptRun> paragraphAroundMarks(List<PromptRun> runs) =>
    _aroundMarks(runs, RegExp(r'\n\s*\n'), RegExp(r'\n\s*\n'));

List<PromptRun> _aroundMarks(
  List<PromptRun> runs,
  RegExp startBoundary,
  RegExp endBoundary,
) {
  final firstMark = runs.indexWhere((r) => r.marked);
  if (firstMark < 0) return runs;
  final lastMark = runs.lastIndexWhere((r) => r.marked);
  // Text before the first mark: keep only what follows its last boundary.
  final before = runs.sublist(0, firstMark).map((r) => r.text).join();
  final startMatches = startBoundary.allMatches(before).toList();
  final head = startMatches.isEmpty
      ? before
      : before.substring(startMatches.last.end).trimLeft();
  // Text after the last mark: keep up to its first boundary.
  final after = runs.sublist(lastMark + 1).map((r) => r.text).join();
  final endMatch = endBoundary.firstMatch(after);
  final tail = endMatch == null
      ? after
      : after.substring(0, endMatch.end).trimRight();
  return [
    if (head.isNotEmpty) PromptRun(head, marked: false),
    ...runs.sublist(firstMark, lastMark + 1),
    if (tail.isNotEmpty) PromptRun(tail, marked: false),
  ];
}

/// The paragraph of [message] (text between blank lines) that shares most
/// words with [near], or null when the message is one paragraph.
String? paragraphAround(String message, String near) {
  final paragraphs = [
    for (final p in message.trim().split(RegExp(r'\n\s*\n')))
      if (p.trim().isNotEmpty) p.trim(),
  ];
  if (paragraphs.length < 2) return null;
  final nearWords = {
    for (final w in sentenceWords(near.replaceAll(gapMarker, ' ')))
      if (wordKey(w).isNotEmpty) wordKey(w),
  };
  var best = paragraphs.first;
  var bestScore = -1;
  for (final p in paragraphs) {
    final score = sentenceWords(
      p,
    ).where((w) => nearWords.contains(wordKey(w))).length;
    if (score > bestScore) {
      best = p;
      bestScore = score;
    }
  }
  return best;
}
