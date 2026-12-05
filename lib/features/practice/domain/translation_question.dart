/// The translation stage (practice track, step P.10; decision G7).
///
/// No AI, no storage and no screens. From the English version of a saved
/// sentence and the part of it that is highlighted (a saved point already
/// carries both), this builds one question in step P.1's format: the
/// English sentence with the highlighted part marked, and as its one
/// answer the corrected Spanish for that part, exactly as it was saved.
///
/// The learner types the Spanish for the marked part only. It is marked
/// with the games' own answer checking ([checkTranslation]: trim, ignore
/// capitals and final punctuation, accents must match) against the saved
/// correction. No other wording is accepted.
///
/// A saved point with no English version, no highlight, or no corrected
/// Spanish for the part gets no translation question, and the reason is
/// given. Nothing is guessed. A mistake without one has nothing to answer
/// at this stage.
///
/// Translation is the final round ([LadderStage.consolidation]), straight
/// after Sentence ordering and Matching (Andrew, 5 Dec 2026).
library;

import 'package:characters/characters.dart';

import 'answer_check.dart';
import 'question.dart';
import 'question_parser.dart';

/// What the translation stage needs to know about one saved mistake. Plain
/// values, so the rules do not depend on the practice database.
class TranslationSource {
  const TranslationSource({
    required this.id,
    required this.englishSentence,
    required this.correctedPhrase,
    this.highlightStart,
    this.highlightEnd,
    this.explanation = '',
    this.category = '',
    this.type = QuestionType.grammar,
  });

  /// The id of the practice item. The question's id is made from it.
  final String id;

  /// The English version of the sentence. Empty when there is none.
  final String englishSentence;

  /// Where the highlighted part sits in [englishSentence], counted in
  /// characters as the reader sees them, the end not included. Null when
  /// the saved point has no highlight.
  final int? highlightStart;
  final int? highlightEnd;

  /// The corrected Spanish for the highlighted part: the phrase as
  /// suggested, as the saved point keeps it.
  final String correctedPhrase;

  /// The short explanation of the point, shown after answering.
  final String explanation;

  /// The label shown with the question: the subcategory when the mistake
  /// has one, otherwise the category.
  final String category;

  /// Whether the point is a grammar mistake or a language note.
  final QuestionType type;
}

/// The translation question for one mistake, or why there is none.
class BuiltTranslation {
  const BuiltTranslation.built(Question this.question) : reason = null;

  const BuiltTranslation.skipped(String this.reason) : question = null;

  /// The question, or null when it was not built.
  final Question? question;

  /// Why there is no question, or null when there is one.
  final String? reason;

  /// Whether a question was built.
  bool get isBuilt => question != null;
}

/// Punctuation that is left outside the marks when it sits on the edge of
/// the highlighted part, so that the words are marked and not the comma or
/// full stop beside them.
const String _edgePunctuation = '.,;:!?¡¿…"“”\'‘’()';

/// Builds the translation question for [source], or says why it cannot be
/// built.
///
/// The highlight is widened to whole words, as the other games do with the
/// change in the Spanish sentence, and spaces and punctuation on its outer
/// edges are left outside the marks.
BuiltTranslation buildTranslationQuestion(TranslationSource source) {
  final english = source.englishSentence;
  if (english.trim().isEmpty) {
    return const BuiltTranslation.skipped(
      'the saved point has no English version',
    );
  }
  final start = source.highlightStart;
  final end = source.highlightEnd;
  if (start == null || end == null) {
    return const BuiltTranslation.skipped(
      'the English version has no highlighted part',
    );
  }
  final characters = english.characters.toList();
  if (start < 0 || end <= start || end > characters.length) {
    return const BuiltTranslation.skipped(
      'the highlight does not fit inside the English version',
    );
  }
  if (english.contains(promptMark)) {
    return const BuiltTranslation.skipped(
      'the English version already contains the mark $promptMark, so the '
      'highlighted part could not be told apart',
    );
  }
  final answer = source.correctedPhrase.trim();
  if (normaliseAnswer(answer).isEmpty) {
    return const BuiltTranslation.skipped(
      'there is no corrected Spanish for the highlighted part',
    );
  }

  bool isSpace(String character) => character.trim().isEmpty;
  bool isEdge(String character) =>
      isSpace(character) || _edgePunctuation.contains(character);

  // Pull the edges in past any spaces, then out to the ends of the words
  // they touch, then in again past punctuation.
  var from = start;
  var to = end;
  while (from < to && isSpace(characters[from])) {
    from++;
  }
  while (to > from && isSpace(characters[to - 1])) {
    to--;
  }
  if (from == to) {
    return const BuiltTranslation.skipped(
      'the highlighted part of the English version is empty',
    );
  }
  while (from > 0 && !isSpace(characters[from - 1])) {
    from--;
  }
  while (to < characters.length && !isSpace(characters[to])) {
    to++;
  }
  while (from < to && isEdge(characters[from])) {
    from++;
  }
  while (to > from && isEdge(characters[to - 1])) {
    to--;
  }
  if (from == to) {
    return const BuiltTranslation.skipped(
      'the highlighted part of the English version holds no words',
    );
  }

  final before = characters.sublist(0, from).join();
  final part = characters.sublist(from, to).join();
  final after = characters.sublist(to).join();

  final question = Question(
    id: '${source.id}-s6',
    item: source.id,
    game: GameType.translate,
    category: source.category,
    type: source.type,
    prompt: '$before$promptMark$part$promptMark$after',
    answers: [answer],
    explanation: source.explanation.trim(),
  );
  final problem = builtTranslationProblem(question, source);
  if (problem != null) {
    return BuiltTranslation.skipped('it failed the check: $problem');
  }
  return BuiltTranslation.built(question);
}

/// The check on a translation question built from [source]. Returns null
/// when the question is sound, otherwise why it is not.
///
/// The question must read back through step P.1's parser; taking the marks
/// away must give the English version unchanged; exactly one part is
/// marked; and the saved correction, typed in, is marked right.
String? builtTranslationProblem(Question question, TranslationSource source) {
  try {
    questionFromJson(question.toJson());
  } on FormatException catch (e) {
    return e.message;
  }
  if (question.game != GameType.translate) {
    return 'it is not a translation question';
  }
  if (question.stage != LadderStage.consolidation) {
    return 'a translation question belongs in the final round';
  }
  if (question.promptText != source.englishSentence) {
    return 'without its marks the prompt is not the English version';
  }
  if (question.markedSpans.length != 1) {
    return 'exactly one part of the English version must be marked';
  }
  if (question.answers.length != 1) {
    return 'only the saved correction may be an answer';
  }
  if (!checkTranslation(question, source.correctedPhrase)) {
    return 'the saved correction is not marked right';
  }
  return null;
}
