import '../../corrections/domain/correction_response.dart';
import '../../corrections/domain/error_category.dart';

/// What the strip in the chat view says after a sitting's check found
/// something (build step 4.2, decisions B3 step 7 and C1): how many Issues
/// and how many Suggestions, from the chat with [chatId].
class SittingStrip {
  const SittingStrip({
    required this.chatId,
    required this.issues,
    required this.suggestions,
  });

  /// The strip for what the check of a sitting of the chat with [chatId]
  /// found, or null when it found nothing, since then there is no strip.
  static SittingStrip? of(String chatId, CorrectionResponse? found) {
    if (found == null || found.corrections.isEmpty) return null;
    var issues = 0;
    var suggestions = 0;
    for (final point in found.corrections) {
      if (point.category.group == FeedbackGroup.suggestion) {
        suggestions++;
      } else {
        issues++;
      }
    }
    return SittingStrip(
      chatId: chatId,
      issues: issues,
      suggestions: suggestions,
    );
  }

  final String chatId;
  final int issues;
  final int suggestions;

  /// The strip's line, for example "2 issues, 1 suggestion from this chat".
  String get line =>
      '$issues ${issues == 1 ? 'issue' : 'issues'}, '
      '$suggestions ${suggestions == 1 ? 'suggestion' : 'suggestions'} '
      'from this chat';
}
