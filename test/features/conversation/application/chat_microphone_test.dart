import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_microphone.dart';

import '../chat_test_support.dart';

// Build step 3.4b: one microphone for the chat view, working in the way
// the setting "Show my words as I speak" asks for.
void main() {
  late FakeLiveSpeech recorded;
  late FakeLiveSpeech asYouSpeak;
  late bool setting;
  late List<String> words;
  late List<String?> stops;

  ChatMicrophone microphone({bool settingFails = false}) => ChatMicrophone(
    recorded: recorded,
    asYouSpeak: asYouSpeak,
    showWordsAsISpeak: () async {
      if (settingFails) throw StateError('unreadable');
      return setting;
    },
  );

  Future<bool> start(ChatMicrophone mic) => mic.start(
    language: Language.spanish,
    onWords: words.add,
    onStopped: stops.add,
  );

  setUp(() {
    recorded = FakeLiveSpeech();
    asYouSpeak = FakeLiveSpeech();
    setting = false;
    words = [];
    stops = [];
  });

  test('with the setting off it records and writes out on stop', () async {
    final mic = microphone();

    expect(await start(mic), isTrue);

    expect(recorded.listening, isTrue);
    expect(asYouSpeak.starts, 0);
  });

  test('with the setting on it shows the words while speaking', () async {
    setting = true;
    final mic = microphone();

    expect(await start(mic), isTrue);

    expect(asYouSpeak.listening, isTrue);
    expect(recorded.starts, 0);
  });

  test('a setting that cannot be read counts as off', () async {
    final mic = microphone(settingFails: true);

    await start(mic);

    expect(recorded.listening, isTrue);
  });

  test('switching the setting takes effect at the next tap of the '
      'microphone, in both directions', () async {
    final mic = microphone();
    await start(mic);
    await mic.stop();

    setting = true;
    await start(mic);
    expect(asYouSpeak.listening, isTrue);
    asYouSpeak.hear('hola');
    await mic.stop();

    setting = false;
    await start(mic);
    expect(recorded.listening, isTrue);
    expect(asYouSpeak.listening, isFalse);
    expect(recorded.starts, 2);
    expect(asYouSpeak.starts, 1);
    expect(words, ['hola']);
    expect(stops, [null, null]);
  });

  test('words, the end and any problem are passed straight through', () async {
    setting = true;
    final mic = microphone();
    await start(mic);

    asYouSpeak.hear('hoy hice pan');
    asYouSpeak.ends(problem: 'The connection dropped.');

    expect(words, ['hoy hice pan']);
    expect(stops, ['The connection dropped.']);
    // Over: a stop now reaches nothing.
    await mic.stop();
    expect(asYouSpeak.stops, 0);
  });

  test('when the microphone is not allowed it does not start', () async {
    recorded.available = false;
    final mic = microphone();

    expect(await start(mic), isFalse);
  });
}
