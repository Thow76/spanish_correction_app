import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/conversation/domain/live_words.dart';

// Build step 3.4b: putting the live model's words together, and halving
// the phone's sound to the rate the model takes.
void main() {
  group('the words so far', () {
    test('pieces build up in the order they come', () {
      final words = LiveWords()
        ..addPiece('a', 'Hoy ')
        ..addPiece('a', 'hice pan');
      expect(words.text, 'Hoy hice pan');
      expect(words.isEmpty, isFalse);
    });

    test('the finished text replaces the pieces of its stretch, and '
        'stretches stay in the order they were first heard', () {
      final words = LiveWords()
        ..addPiece('a', 'hoy ise')
        ..addPiece('b', 'y luego')
        ..finish('b', 'Y luego salí.')
        ..finish('a', 'Hoy hice pan.');
      expect(words.text, 'Hoy hice pan. Y luego salí.');
    });

    test('nothing heard is empty, and empty pieces add nothing', () {
      final words = LiveWords()..addPiece('a', '');
      expect(words.text, '');
      expect(words.isEmpty, isTrue);
    });
  });

  group('halving the sound', () {
    test('each pair of samples becomes their average', () {
      // 100 and 300 average to 200; -100 and -300 to -200.
      final out = SampleHalver().add([100, 0, 44, 1, 156, 255, 212, 254]);
      expect(out, [200, 0, 56, 255]);
    });

    test('bytes that do not make a whole pair are held for the next '
        'piece, so nothing is lost or shifted', () {
      final halver = SampleHalver();
      expect(halver.add([100, 0, 44]), isEmpty);
      expect(halver.add([1, 156, 255, 212]), [200, 0]);
      expect(halver.add([254]), [56, 255]);
    });

    test('an empty piece gives nothing', () {
      expect(SampleHalver().add(const []), isEmpty);
    });
  });
}
