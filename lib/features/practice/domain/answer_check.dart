/// Answer checking shared by the practice games (practice track, step P.1;
/// decision G1).
///
/// Ported from the Spanish Games app
/// (`docs/games_port_source/answer_check.dart.txt`), whose rule was: trim,
/// ignore case, ignore final punctuation, accents must match. That rule
/// still holds for choosing an option, building a sentence and matching
/// ([isAcceptedAnswer]).
///
/// Typed answers are checked strictly, and only on the highlighted part
/// (decision G14, Andrew, 5 Dec 2026; build step L.9): the part the learner
/// had to fix or recall is compared exactly with the corrected words, so
/// capitals, spaces, punctuation and written accents inside it all count.
/// The words around it are not checked. A space the keyboard adds before
/// or after the whole answer does not count (Claude's reading). This
/// applies to Repair, Fill the gap typed, the fix in Spot the error and the
/// translation stage. Every listed answer is accepted. Nothing here is
/// language-specific.
///
/// Per game:
/// - `choose_correction`, `fill_gap` with options, `order`: the learner's
///   answer against `answers` ([isAcceptedAnswer]).
/// - `fill_gap` typed: the gap's words, strictly ([isExactAnswer]).
/// - `repair`: the learner may type the whole sentence or only the
///   replacement for the marked words ([checkRepair]).
/// - `spot_error`: first "It's correct" or "It needs fixing", then, if it
///   needs fixing, the corrected sentence; both steps must be right
///   ([checkSpotError]).
/// - `match`: pairs are checked one at a time ([isMatchingPair]).
/// - `translate`: the Spanish the learner types for the marked part of the
///   English sentence, against the saved correction ([checkTranslation]).
library;

import 'question.dart';

/// Characters treated as "final punctuation" and ignored at the end of an
/// answer. Includes the Spanish inverted marks so a stray `¿` or `¡` at the
/// start is also ignored.
const String _punctuation = '.,;:!?¡¿…';

/// Normalises an answer for comparison: trims whitespace, lowercases, and
/// removes punctuation from the start and end. Interior punctuation (commas
/// inside a sentence, for example) is kept.
String normaliseAnswer(String text) {
  var s = text.trim().toLowerCase();
  while (s.isNotEmpty && _punctuation.contains(s[s.length - 1])) {
    s = s.substring(0, s.length - 1).trimRight();
  }
  while (s.isNotEmpty && _punctuation.contains(s[0])) {
    s = s.substring(1).trimLeft();
  }
  // Collapse runs of whitespace so "pensar  en" matches "pensar en".
  return s.replaceAll(RegExp(r'\s+'), ' ');
}

/// True if [given] matches any of [accepted] under [normaliseAnswer]: the
/// rule for choosing an option, building a sentence and matching.
bool isAcceptedAnswer(String given, Iterable<String> accepted) {
  final normalised = normaliseAnswer(given);
  if (normalised.isEmpty) return false;
  return accepted.any((a) => normaliseAnswer(a) == normalised);
}

/// True if [typed] is exactly one of [accepted], apart from spaces before
/// or after the whole answer (step L.9). Capitals, spaces, punctuation and
/// written accents all count.
bool isExactAnswer(String typed, Iterable<String> accepted) {
  final given = typed.trim();
  if (given.isEmpty) return false;
  return accepted.any((a) => a.trim() == given);
}

/// The words of [text] from the [before]-th to the [after]-th from the end,
/// exactly as written between them (inner spaces and punctuation kept). Words
/// are runs of characters between spaces. Empty when nothing is left between
/// them.
String middleWords(String text, int before, int after) {
  final words = RegExp(r'\S+').allMatches(text).toList();
  if (before + after >= words.length) return '';
  return text.substring(
    words[before].start,
    words[words.length - after - 1].end,
  );
}

/// How many words [text] has.
int wordCount(String text) => RegExp(r'\S+').allMatches(text).length;

/// Repair the sentence (step L.9): only the part standing where the bold
/// words were is compared, strictly, with the corrected words for that part.
///
/// The learner may type only the replacement for the bold words, or the
/// whole sentence. In a whole sentence, the part is found by its place: the
/// same number of words before it and after it as around the bold words.
/// The words around it are not checked, nor is punctuation that only
/// touches the bold words, such as the full stop after a bold last word.
/// With several bold stretches, the part runs from the first bold word to
/// the last.
bool checkRepair(Question question, String typed) {
  if (typed.trim().isEmpty) return false;
  if (!question.hasMarks) return isExactAnswer(typed, question.answers);
  final runs = question.promptRuns;
  final first = runs.indexWhere((r) => r.marked);
  final last = runs.lastIndexWhere((r) => r.marked);
  final textBefore = [for (final r in runs.take(first)) r.text].join();
  final textAfter = [for (final r in runs.skip(last + 1)) r.text].join();
  // Text glued to the bold words without a space ("." in "**casa**.")
  // shares their word, so it is not a word of its own around the part.
  final gluedBefore = RegExp(r'\S*$').firstMatch(textBefore)![0]!;
  final gluedAfter = RegExp(r'^\S*').firstMatch(textAfter)![0]!;
  final before = wordCount(textBefore) - (gluedBefore.isEmpty ? 0 : 1);
  final after = wordCount(textAfter) - (gluedAfter.isEmpty ? 0 : 1);
  String partOf(String text) =>
      _unglue(middleWords(text, before, after), gluedBefore, gluedAfter);
  final parts = {for (final answer in question.answers) partOf(answer)};
  // Only the replacement for the bold words (with or without the
  // punctuation glued to them, which is not checked).
  if (parts.contains(_unglue(typed.trim(), gluedBefore, gluedAfter))) {
    return true;
  }
  // The whole sentence: the part at the bold words' place.
  if (wordCount(typed) < before + after) return false;
  return parts.contains(partOf(typed));
}

/// [text] without [prefix] at its start and [suffix] at its end, where
/// they are there.
String _unglue(String text, String prefix, String suffix) {
  var out = text;
  if (prefix.isNotEmpty && out.startsWith(prefix)) {
    out = out.substring(prefix.length);
  }
  if (suffix.isNotEmpty && out.endsWith(suffix)) {
    out = out.substring(0, out.length - suffix.length);
  }
  return out;
}

/// Spot the error: true when the sentence shown is already correct, that
/// is, when it is exactly one of the accepted answers.
bool spotErrorSentenceIsCorrect(Question question) =>
    isExactAnswer(question.promptText, question.answers);

/// Spot the error: the learner first says whether the sentence is correct
/// ([saidCorrect]) and, if they said it needs fixing, types the corrected
/// sentence ([typed]). Both steps must be right.
///
/// - Sentence correct: right only if [saidCorrect] is true.
/// - Sentence wrong: right only if [saidCorrect] is false and the part of
///   [typed] that had to change is exactly the corrected words (step L.9).
bool checkSpotError(
  Question question, {
  required bool saidCorrect,
  String? typed,
}) {
  final sentenceIsCorrect = spotErrorSentenceIsCorrect(question);
  if (saidCorrect) return sentenceIsCorrect;
  if (sentenceIsCorrect || typed == null) return false;
  return _checkSpotErrorFix(question, typed);
}

/// Spot the error's fix (step L.9): only the part that differs between the
/// sentence shown and the corrected sentence is compared, strictly. The
/// part is found by its place: the words the two sentences share at the
/// start and at the end are around it and are not checked in what the
/// learner typed, nor is punctuation both sentences share at the edges of
/// the part (the full stop after a changed last word, say).
bool _checkSpotErrorFix(Question question, String typed) {
  if (typed.trim().isEmpty) return false;
  final shown = _words(question.promptText);
  for (final answer in question.answers) {
    final right = _words(answer);
    var before = 0;
    while (before < shown.length &&
        before < right.length &&
        shown[before] == right[before]) {
      before++;
    }
    var after = 0;
    while (after < shown.length - before &&
        after < right.length - before &&
        shown[shown.length - 1 - after] == right[right.length - 1 - after]) {
      after++;
    }
    final shownPart = middleWords(question.promptText, before, after);
    final rightPart = middleWords(answer, before, after);
    final edges = _sharedEdges(shownPart, rightPart);
    final part = _unglue(rightPart, edges.start, edges.end);
    if (part == typed.trim()) return true;
    if (wordCount(typed) >= before + after &&
        _unglue(middleWords(typed, before, after), edges.start, edges.end) ==
            part) {
      return true;
    }
  }
  return false;
}

List<String> _words(String text) =>
    RegExp(r'\S+').allMatches(text).map((m) => m[0]!).toList();

/// The punctuation [a] and [b] share at their start and at their end.
({String start, String end}) _sharedEdges(String a, String b) {
  bool isMark(String c) => _punctuation.contains(c) || c == '"' || c == "'";
  var start = 0;
  while (start < a.length &&
      start < b.length &&
      a[start] == b[start] &&
      isMark(a[start])) {
    start++;
  }
  var end = 0;
  while (end < a.length - start &&
      end < b.length - start &&
      a[a.length - 1 - end] == b[b.length - 1 - end] &&
      isMark(a[a.length - 1 - end])) {
    end++;
  }
  return (start: a.substring(0, start), end: a.substring(a.length - end));
}

/// Translation (step P.10, decision G7): true if [typed] is the corrected
/// Spanish for the marked part of the English sentence, as it was saved.
///
/// Strictly (step L.9): capitals, spaces, punctuation and written accents
/// all count. Only the saved correction is right; another way of saying
/// the same thing is not accepted, and no AI is asked.
///
/// He may translate only the highlighted part or the whole sentence
/// (Andrew, 5 Dec 2026): a longer answer is right when it holds the saved
/// correction, exactly as saved, as whole words. Only the highlighted part
/// is checked; the rest of the sentence is not.
bool checkTranslation(Question question, String typed) {
  if (isExactAnswer(typed, question.answers)) return true;
  final typedWords = typed.trim().split(RegExp(r'\s+')).length;
  for (final answer in question.answers) {
    final a = answer.trim();
    // Only a longer answer (a sentence) is looked through; the phrase on
    // its own must be exact.
    if (typedWords <= a.split(RegExp(r'\s+')).length) continue;
    // A one-letter answer ("a") is found in almost any sentence, so it
    // must be typed on its own.
    if (a.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '').length < 2) {
      continue;
    }
    final pattern = RegExp(
      '(^|[^\\p{L}])${RegExp.escape(a)}(\$|[^\\p{L}])',
      unicode: true,
    );
    if (pattern.hasMatch(typed)) return true;
  }
  return false;
}

/// Matching: true if [left] and [right] form one of the question's pairs.
bool isMatchingPair(Question question, String left, String right) {
  final l = normaliseAnswer(left);
  final r = normaliseAnswer(right);
  return question.pairs.any(
    (p) => normaliseAnswer(p.left) == l && normaliseAnswer(p.right) == r,
  );
}
