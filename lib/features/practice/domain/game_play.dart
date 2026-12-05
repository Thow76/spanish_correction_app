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

/// Checks a Choose a correction or Fill the gap answer (step P.1).
bool checkChosenOrTyped(Question question, String answer) =>
    isAcceptedAnswer(answer, question.answers);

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
    GameType.fillGap => question.prompt.replaceFirst(gapMarker, first),
    GameType.repair || GameType.spotError => first,
    GameType.order => question.withFixedEnds(first),
    GameType.translate => first,
    GameType.match => [
      for (final pair in question.pairs) '${pair.left} → ${pair.right}',
    ].join(' · '),
  };
}
