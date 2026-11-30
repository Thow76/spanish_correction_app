/// Hands a practice item from the practice database to the question rules
/// (practice track, steps P.7 and P.10).
///
/// The rules in `domain/question_builder.dart` take plain values so that
/// they do not depend on the database. This is the one place that copies a
/// stored item into those values. Nothing is written to the database here;
/// storing the questions is step P.8.
library;

import '../domain/question_builder.dart';
import '../domain/translation_question.dart';
import 'practice_database.dart';

extension PracticeItemQuestionSource on PracticeItem {
  /// This item as the question rules read it. The label on its questions
  /// is the subcategory when it has one, otherwise the category.
  QuestionSource toQuestionSource() => QuestionSource(
    id: id,
    originalSentence: originalSentence,
    correctedSentence: correctedSentence,
    originalStart: originalStart,
    originalEnd: originalEnd,
    correctedStart: correctedStart,
    correctedEnd: correctedEnd,
    explanation: explanation,
    category: subcategory?.label ?? category,
    type: questionTypeForCategory(category),
  );

  /// This item as the translation stage reads it (step P.10): its English
  /// version and highlight, and the corrected Spanish for that part.
  TranslationSource toTranslationSource() => TranslationSource(
    id: id,
    englishSentence: englishSentence,
    highlightStart: englishHighlightStart,
    highlightEnd: englishHighlightEnd,
    correctedPhrase: correctedPhrase,
    explanation: explanation,
    category: subcategory?.label ?? category,
    type: questionTypeForCategory(category),
  );
}
