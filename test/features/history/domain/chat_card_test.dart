import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_item.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_response.dart';
import 'package:spanish_correction_app/features/corrections/domain/error_category.dart';
import 'package:spanish_correction_app/features/history/domain/correction_submission.dart';

// Build step 4.1: a chat's History card holds the check of each sitting.

/// A check of [text] with one point: [written] becomes [suggestion].
CorrectionResponse _check(String text, String written, String suggestion) {
  final start = text.indexOf(written);
  final suggested = text.replaceFirst(written, suggestion);
  return CorrectionResponse(
    originalText: text,
    correctedText: suggested,
    corrections: [
      CorrectionItem(
        originalPhrase: written,
        correctedPhrase: suggestion,
        category: ErrorCategory.grammar,
        shortExplanation: 'A reason.',
        startIndex: start,
        endIndex: start + written.length,
        correctedStartIndex: start,
        correctedEndIndex: start + suggestion.length,
      ),
    ],
  );
}

void main() {
  final first = _check('Ayer yo fue al cine. ¡Qué día!', 'fue', 'fui');
  final second = _check('Mañana vamos a ir en la playa.', 'en', 'a');
  final at = DateTime(2026, 12, 3, 9);

  String slice(String text, int? start, int? end) =>
      text.substring(start!, end!);

  test('one sitting is shown as it is', () {
    expect(combineSittings([first]), same(first));
  });

  test('two sittings are shown one after the other, with every point '
      'where its words now are', () {
    final all = combineSittings([first, second]);

    expect(
      all.originalText,
      'Ayer yo fue al cine. ¡Qué día!\n\nMañana vamos a ir en la playa.',
    );
    expect(
      all.correctedText,
      'Ayer yo fui al cine. ¡Qué día!\n\nMañana vamos a ir a la playa.',
    );
    final points = all.corrections;
    expect(points, hasLength(2));
    expect(
      slice(all.originalText, points[0].startIndex, points[0].endIndex),
      'fue',
    );
    expect(
      slice(all.originalText, points[1].startIndex, points[1].endIndex),
      'en',
    );
    expect(
      slice(
        all.correctedText,
        points[1].correctedStartIndex,
        points[1].correctedEndIndex,
      ),
      'a',
    );
  });

  test('a point with no known position keeps none', () {
    const point = CorrectionItem(
      originalPhrase: 'a',
      correctedPhrase: 'b',
      category: ErrorCategory.naturalPhrasing,
      shortExplanation: '',
    );

    final moved = point.movedBy(original: 5, suggested: 7);

    expect(moved.startIndex, isNull);
    expect(moved.correctedStartIndex, isNull);
  });

  test('a chat\'s card gains sittings and takes the time of the newest', () {
    final card = CorrectionSubmission.ofChat(
      chatId: 'chat-1',
      language: Language.spanish,
      sittings: [first],
      createdAt: at,
    );
    final later = at.add(const Duration(hours: 2));

    final next = card.withSitting(second, at: later);

    expect(next.id, card.id);
    expect(next.id, CorrectionSubmission.cardIdForChat('chat-1'));
    expect(next.chatId, 'chat-1');
    expect(next.sittings, [first, second]);
    expect(next.createdAt, later);
    expect(next.response.corrections, hasLength(2));
  });

  test('a point on a chat\'s card is traced back to its own sitting', () {
    final card = CorrectionSubmission.ofChat(
      chatId: 'chat-1',
      language: Language.spanish,
      sittings: [first, second],
      createdAt: at,
    );

    final source = card.sourceOf(card.response.corrections[1]);

    expect(source.check, same(second));
    expect(source.point, same(second.corrections.single));
  });

  test('a point on a checked text\'s card is its own source', () {
    final card = CorrectionSubmission(
      id: 'submission-1',
      response: first,
      createdAt: at,
      language: Language.spanish,
    );

    final source = card.sourceOf(first.corrections.single);

    expect(source.check, same(first));
    expect(source.point, same(first.corrections.single));
  });

  test('a chat\'s card is written and read back with its sittings', () {
    final card = CorrectionSubmission.ofChat(
      chatId: 'chat-1',
      language: Language.spanish,
      sittings: [first, second],
      createdAt: at,
    );

    final read = CorrectionSubmission.fromJson(card.toJson());

    expect(read.chatId, 'chat-1');
    expect(read.sittings.map((s) => s.originalText), [
      first.originalText,
      second.originalText,
    ]);
    expect(read.response.originalText, card.response.originalText);
    final point = read.response.corrections[1];
    expect(
      slice(read.response.originalText, point.startIndex, point.endIndex),
      'en',
    );
    // And a point read back is still traced to its sitting.
    expect(read.sourceOf(point).check.originalText, second.originalText);
  });

  test('a checked text\'s card is written without sittings', () {
    final card = CorrectionSubmission(
      id: 'submission-1',
      response: first,
      createdAt: at,
      language: Language.spanish,
    );

    expect(card.toJson().containsKey('sittings'), isFalse);
    expect(CorrectionSubmission.fromJson(card.toJson()).sittings, isEmpty);
  });
}
