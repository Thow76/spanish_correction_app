/// The one-off import of the old Spanish Games sheet into the practice
/// database (practice track, step P.11; decision G8).
///
/// Every mistake in the Test Review file becomes one practice item, with
/// the stage, locked stage and retired state it had in the sheet, so the
/// learner carries on where they left off. No old question comes across:
/// each mistake's questions are built by the fixed rules of step P.7, as
/// for a newly saved point. No AI is called.
///
/// Logic only. The games' start screen (step L.1) runs it, once, the first
/// time Learn opens.
library;

import 'package:drift/drift.dart';
import 'package:flutter/services.dart';

import '../domain/test_review_csv.dart';
import 'practice_database.dart';

/// Where the exported file is kept. The `secrets/` folder is ignored by
/// git and bundled with the app, so the file travels with the app onto the
/// phone and never reaches GitHub.
const String testReviewCsvAsset = 'secrets/test_review.csv';

/// Where the optional export of the Feedback tab is kept, beside the Test
/// Review file. It supplies each mistake's explanation, which the Test
/// Review tab does not hold.
const String feedbackCsvAsset = 'secrets/feedback.csv';

/// What one run of the import did.
class TestReviewImportResult {
  const TestReviewImportResult({
    required this.imported,
    required this.alreadyThere,
    required this.unreadable,
    required this.labelsNotInTable,
    this.keyLanguageSkipped = 0,
    this.mistakesRead = 0,
    this.explanationsFound = 0,
    this.feedbackGiven = false,
    this.feedbackProblem,
    this.problem,
  });

  /// How many mistakes were written this time.
  final int imported;

  /// How many mistakes in the file were already in the database, from an
  /// earlier run, and were left exactly as they are.
  final int alreadyThere;

  /// The rows that could not be read, each with its reason.
  final List<UnreadableRow> unreadable;

  /// The sheet's category labels that are not in the table; their
  /// mistakes came across with no subcategory.
  final List<String> labelsNotInTable;

  /// How many rows were passed over because their Source Type is "Key
  /// Language": a phrase with an example sentence, not a mistake.
  final int keyLanguageSkipped;

  /// How many mistakes the Test Review file held that could be read,
  /// whether written this time or already there.
  final int mistakesRead;

  /// For how many of those the Feedback file had an explanation.
  final int explanationsFound;

  /// Whether a Feedback file was handed to the import at all.
  final bool feedbackGiven;

  /// Why the Feedback file could not be used, or null when it could or
  /// when there was none.
  final String? feedbackProblem;

  /// Why the whole file could not be used, or null when it could.
  final String? problem;

  /// A short note for the learner: how many mistakes came across and any
  /// rows that could not be read.
  String get note {
    if (problem != null) return 'Nothing was imported. $problem';
    final lines = <String>[
      '$imported ${imported == 1 ? 'mistake' : 'mistakes'} imported from '
          'Test Review.',
      if (alreadyThere > 0)
        '$alreadyThere already imported and left as they are.',
      if (keyLanguageSkipped > 0)
        '$keyLanguageSkipped Key Language '
            '${keyLanguageSkipped == 1 ? 'row' : 'rows'} skipped (phrases, '
            'not mistakes).',
      if (!feedbackGiven)
        'No Feedback file was found, so no explanations were added.'
      else if (feedbackProblem != null)
        'No explanations were added. $feedbackProblem'
      else
        'Explanations found in Feedback for $explanationsFound of '
            '$mistakesRead ${mistakesRead == 1 ? 'mistake' : 'mistakes'}.',
      if (unreadable.isNotEmpty)
        '${unreadable.length} ${unreadable.length == 1 ? 'row' : 'rows'} '
            'could not be read:',
      for (final row in unreadable) '$row.',
    ];
    return lines.join('\n');
  }
}

/// Reads the exported file bundled with the app, or returns null when
/// there is none.
Future<String?> loadTestReviewCsv({AssetBundle? bundle}) async {
  try {
    return await (bundle ?? rootBundle).loadString(
      testReviewCsvAsset,
      cache: false,
    );
  } catch (_) {
    return null;
  }
}

/// Reads the export of the Feedback tab bundled with the app, or returns
/// null when there is none.
Future<String?> loadFeedbackCsv({AssetBundle? bundle}) async {
  try {
    return await (bundle ?? rootBundle).loadString(
      feedbackCsvAsset,
      cache: false,
    );
  } catch (_) {
    return null;
  }
}

/// Writes the mistakes of a Test Review file into the practice database.
class TestReviewImporter {
  const TestReviewImporter(this._database);

  final PracticeDatabase _database;

  /// Imports the file whose text is [csvText], for [language] (as
  /// `Language.name`).
  ///
  /// A mistake is recognised by its Item ID, which becomes the practice
  /// item's own id, so running the import again adds nothing twice and
  /// changes nothing already imported: progress made in Corregir since the
  /// first run is never overwritten.
  ///
  /// [feedbackCsvText] is the text of the Feedback file, or null when there
  /// is none. A mistake takes its explanation from the Feedback row with
  /// the same Item ID or, where the Feedback file has no Item ID for it,
  /// from the row whose wording is the same, letter for letter, as the
  /// mistake's original text; unless the Test Review file already gave an
  /// explanation. A mistake with no match keeps an empty explanation;
  /// nothing is guessed.
  Future<TestReviewImportResult> import(
    String csvText, {
    String? feedbackCsvText,
    String language = 'spanish',
  }) async {
    final file = readTestReview(csvText);
    final feedback = feedbackCsvText == null
        ? null
        : readFeedbackExplanations(feedbackCsvText);
    // Each mistake's explanation from the Feedback file, by Item ID or,
    // failing that, by the very same wording; null when there is none.
    String? fromFeedback(TestReviewRow row) {
      final found = feedback?.explanationFor(
        itemId: row.itemId,
        original: row.original,
      );
      return found == null
          ? null
          : explanationWithoutCorrection(found, row.corrected);
    }

    if (file.problem != null) {
      return TestReviewImportResult(
        imported: 0,
        alreadyThere: 0,
        unreadable: const [],
        labelsNotInTable: const [],
        problem: file.problem,
      );
    }

    var imported = 0;
    var alreadyThere = 0;
    final explanationsFound = file.rows
        .where((row) => fromFeedback(row) != null)
        .length;
    await _database.transaction(() async {
      final existing = {
        for (final row in await (_database.selectOnly(
          _database.practiceItems,
        )..addColumns([_database.practiceItems.id])).get())
          row.read(_database.practiceItems.id),
      };
      for (final row in file.rows) {
        if (existing.contains(row.itemId)) {
          alreadyThere++;
          continue;
        }
        await _database
            .into(_database.practiceItems)
            .insert(
              PracticeItemsCompanion.insert(
                id: Value(row.itemId),
                language: language,
                originalSentence: row.original,
                correctedSentence: row.corrected,
                originalPhrase: row.originalPhrase,
                correctedPhrase: row.correctedPhrase,
                explanation: Value(
                  row.explanation.isNotEmpty
                      ? row.explanation
                      : fromFeedback(row) ?? '',
                ),
                category: row.category,
                subcategory: Value(row.subcategory),
                contextText: Value(row.original),
                inputMode: PracticeInputMode.typed,
                ladderStage: Value(row.ladderStage),
                lockedStage: Value(row.lockedStage),
                retired: Value(row.retired),
                createdAt: Value(_database.now()),
                changedAt: Value(_database.now()),
              ),
            );
        imported++;
      }
    });

    return TestReviewImportResult(
      imported: imported,
      alreadyThere: alreadyThere,
      unreadable: file.unreadable,
      labelsNotInTable: file.labelsNotInTable,
      keyLanguageSkipped: file.keyLanguageSkipped,
      mistakesRead: file.rows.length,
      explanationsFound: explanationsFound,
      feedbackGiven: feedback != null,
      feedbackProblem: feedback?.problem,
    );
  }
}
