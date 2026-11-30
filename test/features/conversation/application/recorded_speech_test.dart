import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/application/recorded_speech.dart';

import '../chat_test_support.dart';

// Build step 3.4b: the chat microphone with "Show my words as I speak"
// off. A pretend microphone and a pretend service; no AI is called.
void main() {
  late List<FakeMicRecorder> recorders;
  late DateTime now;
  late List<String> words;
  late List<String?> stops;
  late List<(String, Language)> sentToService;
  String reply = 'hoy hice pan';
  bool serviceFails = false;

  RecordedSpeech speech({bool allowed = true, bool startFails = false}) =>
      RecordedSpeech(
        newRecorder: () {
          final recorder = FakeMicRecorder(allowed: allowed)
            ..startFails = startFails;
          recorders.add(recorder);
          return recorder;
        },
        transcribe: (path, language) async {
          sentToService.add((path, language));
          if (serviceFails) throw StateError('No connection.');
          return reply;
        },
        newRecordingPath: () async => '/tmp/recording-${recorders.length}.m4a',
        now: () => now,
      );

  Future<bool> start(RecordedSpeech speech) => speech.start(
    language: Language.spanish,
    onWords: words.add,
    onStopped: stops.add,
  );

  setUp(() {
    recorders = [];
    now = DateTime(2026, 11, 30, 21);
    words = [];
    stops = [];
    sentToService = [];
    reply = 'hoy hice pan';
    serviceFails = false;
  });

  test('it records while the learner speaks and sends nothing until the '
      'stop', () async {
    final mic = speech();

    expect(await start(mic), isTrue);
    now = now.add(const Duration(minutes: 3));

    expect(recorders.single.recording, isTrue);
    expect(sentToService, isEmpty);
    expect(words, isEmpty);
    expect(stops, isEmpty);
  });

  test('on stop the whole recording is written out, the words are handed '
      'over, and then the end is reported with no problem', () async {
    final mic = speech();
    await start(mic);
    now = now.add(const Duration(seconds: 40));

    await mic.stop();

    expect(sentToService.single, ('/tmp/recording-1.m4a', Language.spanish));
    expect(words, ['hoy hice pan']);
    expect(stops, [null]);
    expect(recorders.single.disposed, isTrue);
  });

  test('there is no time limit: a recording of twenty minutes with long '
      'silences is one recording, sent once', () async {
    final mic = speech();
    await start(mic);
    now = now.add(const Duration(minutes: 20));

    await mic.stop();

    expect(recorders.single.stops, 1);
    expect(sentToService, hasLength(1));
    expect(stops, [null]);
  });

  test('when the words cannot be written out, the learner is told in one '
      'plain line', () async {
    serviceFails = true;
    final mic = speech();
    await start(mic);
    now = now.add(const Duration(seconds: 10));

    await mic.stop();

    expect(words, isEmpty);
    expect(stops, [recordedSpeechFailedLine]);
  });

  test('a recording with no words in it says so', () async {
    reply = '   ';
    final mic = speech();
    await start(mic);
    now = now.add(const Duration(seconds: 10));

    await mic.stop();

    expect(words, isEmpty);
    expect(stops, [nothingHeardLine]);
  });

  test('a tap on and straight off again is not sent to the service', () async {
    final mic = speech();
    await start(mic);
    now = now.add(const Duration(milliseconds: 200));

    await mic.stop();

    expect(sentToService, isEmpty);
    expect(stops, [nothingHeardLine]);
  });

  test('without permission for the microphone it does not start', () async {
    final mic = speech(allowed: false);

    expect(await start(mic), isFalse);

    expect(recorders.single.recording, isFalse);
    expect(recorders.single.disposed, isTrue);
    expect(stops, isEmpty);
  });

  test('a microphone that will not start does not start it either', () async {
    final mic = speech(startFails: true);

    expect(await start(mic), isFalse);
    expect(stops, isEmpty);
  });

  test('starting again straight after a stop works, with a recorder of '
      'its own', () async {
    final mic = speech();
    await start(mic);
    now = now.add(const Duration(seconds: 5));
    await mic.stop();

    reply = 'con harina integral';
    expect(await start(mic), isTrue);
    now = now.add(const Duration(seconds: 5));
    await mic.stop();

    expect(recorders, hasLength(2));
    expect(recorders.every((r) => r.disposed), isTrue);
    expect(words, ['hoy hice pan', 'con harina integral']);
    expect(stops, [null, null]);
  });

  test('starting again even after a failure works', () async {
    serviceFails = true;
    final mic = speech();
    await start(mic);
    now = now.add(const Duration(seconds: 5));
    await mic.stop();

    serviceFails = false;
    expect(await start(mic), isTrue);
    now = now.add(const Duration(seconds: 5));
    await mic.stop();

    expect(words, ['hoy hice pan']);
    expect(stops, [recordedSpeechFailedLine, null]);
  });

  test('stop with nothing started does nothing', () async {
    await speech().stop();
    expect(stops, isEmpty);
  });
}
