import '../../corrections/domain/correction_item.dart';
import '../../corrections/domain/correction_response.dart';
import '../../corrections/domain/error_category.dart';
import '../../saved/domain/saved_correction.dart';
import 'correction_submission.dart';

/// One point on a History card, with the check it was found in: for a chat's
/// card that is its own sitting, so that saving it keeps the text of that
/// sitting (step 4.1); for a checked text it is the one check.
typedef CardPoint = ({CorrectionResponse check, CorrectionItem point});

/// What History's cards need to count and save their points (build step
/// 4.3, decisions B3 and C1).
extension HistoryCardPoints on CorrectionSubmission {
  /// The card's checks: one per sitting for a chat, or the one check of a
  /// checked text.
  List<CorrectionResponse> get checks =>
      sittings.isEmpty ? [response] : sittings;

  /// Every point on the card, oldest sitting first.
  List<CardPoint> get points => [
    for (final check in checks)
      for (final point in check.corrections) (check: check, point: point),
  ];

  /// How many points the card has in each category, in the order the
  /// categories are shown everywhere else. Categories with no point are
  /// left out.
  Map<ErrorCategory, int> get categoryCounts {
    final counts = <ErrorCategory, int>{};
    for (final (check: _, :point) in points) {
      counts.update(point.category, (count) => count + 1, ifAbsent: () => 1);
    }
    return {
      for (final category in ErrorCategory.values)
        if (counts.containsKey(category)) category: counts[category]!,
    };
  }

  /// The card's points in [categories], or every point when [categories]
  /// is empty.
  List<CardPoint> pointsIn(Set<ErrorCategory> categories) => [
    for (final entry in points)
      if (categories.isEmpty || categories.contains(entry.point.category))
        entry,
  ];

  /// Whether [entry] is already in [saved]. A saved point keeps no link back
  /// to its card, so they are matched the way History's trimming matches
  /// them (step 4.4): the same language, the same checked text, and the same
  /// words as written and as suggested.
  bool isSaved(CardPoint entry, List<SavedCorrection> saved) {
    final text = entry.check.originalText.trim();
    return saved.any(
      (item) =>
          item.language == language &&
          item.originalSentence.trim() == text &&
          item.originalPhrase == entry.point.originalPhrase &&
          item.correctedPhrase == entry.point.correctedPhrase,
    );
  }
}
