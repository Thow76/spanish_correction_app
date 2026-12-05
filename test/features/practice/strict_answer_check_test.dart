import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/domain/answer_check.dart';
import 'package:spanish_correction_app/features/practice/domain/game_play.dart';
import 'package:spanish_correction_app/features/practice/domain/question_parser.dart';

/// Build step L.9 (decision G14): a typed answer is compared only with the
/// corrected words for the highlighted part, strictly. Capitals, spaces,
/// punctuation and written accents inside that part all count; the words
/// around it are not checked.
void main() {
  final repair = questionFromJson({
    'id': 'r1',
    'phase': 1,
    'game': 'repair',
    'type': 'grammar',
    'category': 'Agreement',
    'prompt': 'Ayer **fuimos al** cine, y luego cenamos.',
    'answers': ['Ayer fuimos, al cine, y luego cenamos.'],
    'explanation': 'x',
  });

  final repairLastWord = questionFromJson({
    'id': 'r2',
    'phase': 1,
    'game': 'repair',
    'type': 'grammar',
    'category': 'Letters',
    'prompt': 'Voy a la **praia**.',
    'answers': ['Voy a la playa.'],
    'explanation': 'x',
  });

  final spot = questionFromJson({
    'id': 's1',
    'phase': 2,
    'game': 'spot_error',
    'type': 'grammar',
    'category': 'Accents',
    'prompt': 'Mi hermano esta en casa.',
    'answers': ['Mi hermano está en casa.'],
    'explanation': 'x',
  });

  final spotLastWord = questionFromJson({
    'id': 's2',
    'phase': 2,
    'game': 'spot_error',
    'type': 'grammar',
    'category': 'Letters',
    'prompt': 'Voy a la praia.',
    'answers': ['Voy a la playa.'],
    'explanation': 'x',
  });

  final fillTyped = questionFromJson({
    'id': 'f1',
    'phase': 2,
    'game': 'fill_gap',
    'type': 'grammar',
    'category': 'Verb forms',
    'prompt': 'Espero que ___ (tener) un buen viaje.',
    'answers': ['tengas'],
    'explanation': 'x',
  });

  group('Repair', () {
    test('the right words for the bold part, alone or in the sentence', () {
      expect(checkRepair(repair, 'fuimos, al'), isTrue);
      expect(
        checkRepair(repair, 'Ayer fuimos, al cine, y luego cenamos.'),
        isTrue,
      );
    });

    test('a missing comma inside the part is not right', () {
      expect(checkRepair(repair, 'fuimos al'), isFalse);
      expect(
        checkRepair(repair, 'Ayer fuimos al cine, y luego cenamos.'),
        isFalse,
      );
    });

    test('a capital or an extra space inside the part is not right', () {
      expect(checkRepair(repair, 'Fuimos, al'), isFalse);
      expect(checkRepair(repair, 'fuimos,  al'), isFalse);
    });

    test('a different word outside the part does not matter', () {
      expect(
        checkRepair(repair, 'Hoy fuimos, al teatro, y luego bebimos'),
        isTrue,
      );
    });

    test('spaces before or after the whole answer do not count', () {
      expect(checkRepair(repair, '  fuimos, al  '), isTrue);
    });

    test('the full stop after a bold last word is outside the part', () {
      expect(checkRepair(repairLastWord, 'playa'), isTrue);
      expect(checkRepair(repairLastWord, 'playa.'), isTrue);
      expect(checkRepair(repairLastWord, 'Voy a la playa'), isTrue);
      expect(checkRepair(repairLastWord, 'Playa'), isFalse);
    });
  });

  group('the fix in Spot the error', () {
    test('a missing accent in the part is not right', () {
      expect(
        checkSpotError(
          spot,
          saidCorrect: false,
          typed: 'Mi hermano esta en casa.',
        ),
        isFalse,
      );
      expect(
        checkSpotError(
          spot,
          saidCorrect: false,
          typed: 'Mi hermano está en casa.',
        ),
        isTrue,
      );
    });

    test('a capital in the part is not right; words around it do not '
        'matter', () {
      expect(
        checkSpotError(
          spot,
          saidCorrect: false,
          typed: 'Mi hermano Está en casa.',
        ),
        isFalse,
      );
      expect(
        checkSpotError(
          spot,
          saidCorrect: false,
          typed: 'mi primo está en casa',
        ),
        isTrue,
      );
      expect(checkSpotError(spot, saidCorrect: false, typed: 'está'), isTrue);
    });

    test('the full stop after a changed last word is not checked', () {
      expect(
        checkSpotError(
          spotLastWord,
          saidCorrect: false,
          typed: 'Voy a la playa',
        ),
        isTrue,
      );
      expect(
        checkSpotError(
          spotLastWord,
          saidCorrect: false,
          typed: 'Voy a la Playa.',
        ),
        isFalse,
      );
    });

    test('saying a wrong sentence is correct is still not right', () {
      expect(checkSpotError(spot, saidCorrect: true), isFalse);
    });
  });

  group('Fill the gap typed', () {
    test('the gap\'s words exactly', () {
      expect(checkChosenOrTyped(fillTyped, 'tengas'), isTrue);
      expect(checkChosenOrTyped(fillTyped, ' tengas '), isTrue);
      expect(checkChosenOrTyped(fillTyped, 'Tengas'), isFalse);
      expect(checkChosenOrTyped(fillTyped, 'tengas.'), isFalse);
    });
  });

  test('choosing an option keeps the original rule', () {
    final choose = questionFromJson({
      'id': 'c1',
      'phase': 1,
      'game': 'choose_correction',
      'type': 'grammar',
      'category': 'Prepositions',
      'prompt': 'Voy **en** la playa.',
      'answers': ['a'],
      'options': ['a', 'de', 'con'],
      'explanation': 'x',
    });
    expect(checkChosenOrTyped(choose, 'a'), isTrue);
  });
}
