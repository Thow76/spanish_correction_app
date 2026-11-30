import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat_day.dart';

// Build step 3.4: where a day marker goes in a chat and what it says.
void main() {
  final now = DateTime(2026, 11, 30, 9, 30);

  group('where a marker goes', () {
    test('the first message of a chat has none', () {
      expect(needsDayMarker(previous: null, sentAt: now), isFalse);
    });

    test('two messages on the same day have none between them', () {
      expect(
        needsDayMarker(
          previous: DateTime(2026, 11, 30, 0, 1),
          sentAt: DateTime(2026, 11, 30, 23, 59),
        ),
        isFalse,
      );
    });

    test('a message on a later day has one above it, even a minute past '
        'midnight', () {
      expect(
        needsDayMarker(
          previous: DateTime(2026, 11, 29, 23, 59),
          sentAt: DateTime(2026, 11, 30, 0, 0),
        ),
        isTrue,
      );
      expect(
        needsDayMarker(previous: DateTime(2026, 11, 20, 12), sentAt: now),
        isTrue,
      );
    });
  });

  group('what a marker says', () {
    test('Today and Yesterday', () {
      expect(dayMarkerLabel(DateTime(2026, 11, 30, 0, 5), now: now), 'Today');
      expect(
        dayMarkerLabel(DateTime(2026, 11, 29, 23, 50), now: now),
        'Yesterday',
      );
    });

    test('yesterday across the start of a month', () {
      expect(
        dayMarkerLabel(DateTime(2026, 11, 30, 8), now: DateTime(2026, 12, 1)),
        'Yesterday',
      );
    });

    test('an earlier day this year is the date in words', () {
      expect(
        dayMarkerLabel(DateTime(2026, 11, 28, 18), now: now),
        'Saturday 28 November',
      );
      expect(
        dayMarkerLabel(DateTime(2026, 1, 5), now: now),
        'Monday 5 January',
      );
    });

    test('a day in another year carries the year', () {
      expect(
        dayMarkerLabel(DateTime(2025, 12, 31), now: now),
        'Wednesday 31 December 2025',
      );
    });
  });
}
