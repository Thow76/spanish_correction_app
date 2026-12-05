/// Runs step P.11's one-off import of the Test Review sheet the first time
/// Learn opens (slice L, build step L.1; decision G8).
///
/// The import runs when `secrets/test_review.csv` is bundled with the app
/// and it has not run before. Once it has run, that is remembered with the
/// app's other settings, so it never runs again. Straight after, every
/// imported mistake is given its questions by the fixed rules (step P.8's
/// start-up pass), with no AI call.
///
/// Nothing here is allowed to stop Learn from opening: a failure only
/// means there is no note.
library;

import 'package:shared_preferences/shared_preferences.dart';

import '../data/practice_database.dart';
import '../data/practice_question_store.dart';
import '../data/test_review_importer.dart';

/// Reads one exported file, or returns null when there is none.
typedef CsvLoader = Future<String?> Function();

/// The one-off import of the Test Review sheet, run from Learn.
class TestReviewFirstImport {
  TestReviewFirstImport(
    this._database, {
    CsvLoader? loadTestReview,
    CsvLoader? loadFeedback,
  }) : _loadTestReview = loadTestReview ?? loadTestReviewCsv,
       _loadFeedback = loadFeedback ?? loadFeedbackCsv;

  /// Where it is remembered that the import has run, with the app's other
  /// settings.
  static const keyDone = 'test_review_import_done';

  final PracticeDatabase _database;
  final CsvLoader _loadTestReview;
  final CsvLoader _loadFeedback;

  /// Runs the import if it is due, for [language] (as `Language.name`),
  /// and returns the short note for the learner; or returns null when it
  /// did not run.
  ///
  /// It is due when it has not run before and the Test Review file is
  /// there. When the file is there but cannot be used at all (for example
  /// a header is missing), the note says why and the import is not marked
  /// as done, so a corrected file is read the next time Learn opens. A
  /// second run never adds anything twice (step P.11).
  Future<String?> runIfDue({String language = 'spanish'}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(keyDone) ?? false) return null;
      final csv = await _loadTestReview();
      if (csv == null) return null;
      final result = await TestReviewImporter(
        _database,
      ).import(csv, feedbackCsvText: await _loadFeedback(), language: language);
      if (result.problem == null) {
        await prefs.setBool(keyDone, true);
        try {
          await PracticeQuestionStore(_database).buildMissing();
        } catch (_) {
          // Tried again by the start-up pass each time the app starts.
        }
      }
      return result.note;
    } catch (_) {
      return null;
    }
  }
}
