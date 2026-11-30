import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/application/streamed_speech.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat_speech_prompt.dart';

import '../chat_test_support.dart';

// Build step 3.4b: the chat microphone with "Show my words as I speak" on.
// A pretend microphone and a pretend connection; no AI is called.
void main() {
  late List<FakeMicRecorder> recorders;
  late List<FakeLiveChannel> channels;
  late List<String> words;
  late List<String?> stops;
  bool connectFails = false;

  StreamedSpeech speech({bool allowed = true}) => StreamedSpeech(
    newRecorder: () {
      final recorder = FakeMicRecorder(allowed: allowed);
      recorders.add(recorder);
      return recorder;
    },
    connect: () async {
      if (connectFails) throw StateError('No connection.');
      final channel = FakeLiveChannel();
      channels.add(channel);
      return channel;
    },
    model: 'gpt-live-transcribe',
    // Short waits, so the tests do not have to sit through real ones.
    quietWait: const Duration(milliseconds: 80),
    longestWait: const Duration(milliseconds: 400),
  );

  setUp(() {
    recorders = [];
    channels = [];
    words = [];
    stops = [];
    connectFails = false;
  });

  /// Lets everything that is waiting to happen, happen.
  Future<void> settle() => pumpEventQueue();

  Future<bool> start(StreamedSpeech mic) async {
    final started = await mic.start(
      language: Language.spanish,
      onWords: words.add,
      onStopped: stops.add,
    );
    await settle();
    return started;
  }

  /// Four bytes of captured sound: two samples, which halve to one.
  const sound = [10, 0, 30, 0];

  test('the session asks for transcription only, in Spanish, with turn '
      'detection off, on the model in the setting', () async {
    final mic = speech();
    {
      expect(await start(mic), isTrue);

      final first = channels.single.sent.first;
      expect(first['type'], 'session.update');
      final session = first['session']! as Map;
      expect(session['type'], 'transcription');
      final input = (session['audio'] as Map)['input'] as Map;
      expect(input['transcription'], {
        'model': 'gpt-live-transcribe',
        'language': 'es',
        'prompt': chatSpeechPrompt(Language.spanish),
      });
      // Set for a phone held close, so a television across the room is
      // turned down.
      expect(input['noise_reduction'], {'type': 'near_field'});
      expect(input['format'], {'type': 'audio/pcm', 'rate': 24000});
      expect(input.containsKey('turn_detection'), isTrue);
      expect(input['turn_detection'], isNull);
    }
  });

  test('sound goes out as it is captured, halved to the rate the model '
      'takes', () async {
    final mic = speech();
    {
      await start(mic);

      recorders.single.feed(sound);
      await settle();

      final append = channels.single.sent.last;
      expect(append['type'], 'input_audio_buffer.append');
      // (10 + 30) / 2 = 20, as one 16-bit sample.
      expect(append['audio'], 'FAA=');
    }
  });

  test('words appear while the learner is still speaking, each time with '
      'everything heard so far', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      channels.single.piece('Hoy ');
      await settle();
      channels.single.piece('hice pan');
      await settle();

      expect(words, ['Hoy', 'Hoy hice pan']);
      expect(stops, isEmpty);
      expect(recorders.single.recording, isTrue);
    }
  });

  test('a pause never ends the listening: after a silence it is still '
      'listening, nothing was marked complete, and words carry on', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      channels.single.piece('Hoy hice pan');
      await settle();

      // Longer than every wait the app has: none of them runs while
      // the learner is still speaking.
      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(stops, isEmpty);
      expect(recorders.single.recording, isTrue);
      expect(
        channels.single.sentTypes,
        isNot(contains('input_audio_buffer.commit')),
      );

      recorders.single.feed(sound);
      channels.single.piece(' y luego salí');
      await settle();
      expect(words.last, 'Hoy hice pan y luego salí');
    }
  });

  test('there is no time limit: no clock runs while the learner speaks, '
      'and only their stop ends it', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(stops, isEmpty);

      unawaited(mic.stop());
      await settle();
      channels.single.finished('Hoy hice pan.');
      await settle();

      expect(stops, [null]);
    }
  });

  test('on the learner\'s stop the service is told the speech is '
      'complete, the finished text replaces the pieces, and then the end '
      'is reported', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      channels.single.piece('hoy ise pan');
      await settle();

      unawaited(mic.stop());
      await settle();
      expect(channels.single.sentTypes.last, 'input_audio_buffer.commit');
      expect(recorders.single.recording, isFalse);
      // Not over yet: the last words are still awaited.
      expect(stops, isEmpty);

      channels.single.finished('Hoy hice pan.');
      await settle();

      expect(words.last, 'Hoy hice pan.');
      expect(stops, [null]);
      expect(channels.single.closed, isTrue);
      expect(recorders.single.disposed, isTrue);
    }
  });

  test('nothing is handed over after the end has been reported', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      channels.single.piece('hoy hice pan');
      await settle();
      unawaited(mic.stop());
      await settle();
      channels.single.finished('Hoy hice pan.');
      await settle();
      final handed = words.length;

      await Future<void>.delayed(const Duration(milliseconds: 600));

      expect(words, hasLength(handed));
      expect(stops, hasLength(1));
    }
  });

  test('if the finished text never comes, the words so far stand after a '
      'short wait', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      channels.single.piece('hoy hice pan');
      await settle();
      unawaited(mic.stop());
      await settle();

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(stops, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(words.last, 'hoy hice pan');
      expect(stops, [null]);
    }
  });

  test('if the connection drops while speaking, the words so far are '
      'kept, the microphone is let go, and one plain line says what '
      'happened', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      channels.single.piece('hoy hice pan y');
      await settle();

      channels.single.drop();
      await settle();

      expect(words.last, 'hoy hice pan y');
      expect(stops, [liveSpeechDroppedLine]);
      expect(recorders.single.recording, isFalse);
      expect(recorders.single.disposed, isTrue);
    }
  });

  test('the service closing the connection while speaking is reported '
      'the same way', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      channels.single.piece('hoy');
      await settle();

      channels.single.serviceCloses();
      await settle();

      expect(stops, [liveSpeechDroppedLine]);
    }
  });

  test('a connection that closes after the learner\'s stop is not a '
      'problem', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      channels.single.piece('hoy hice pan');
      await settle();
      unawaited(mic.stop());
      await settle();

      channels.single.serviceCloses();
      await settle();

      expect(stops, [null]);
    }
  });

  test('when the connection cannot be opened, the learner is told and the '
      'microphone is not left on', () async {
    connectFails = true;
    final mic = speech();
    {
      expect(await start(mic), isTrue);

      expect(stops, [liveSpeechNoConnectionLine]);
      expect(recorders.single.recording, isFalse);
      expect(recorders.single.disposed, isTrue);
    }
  });

  test('when the service refuses the session before any word, the learner '
      'is told, with the way out', () async {
    final mic = speech();
    {
      await start(mic);
      channels.single.serviceSends({
        'type': 'error',
        'error': {'message': 'Unknown parameter'},
      });
      await settle();

      expect(stops, [liveSpeechRefusedLine]);
      expect(liveSpeechRefusedLine, contains('Show my words as I speak'));
    }
  });

  test(
    'an error once words are flowing does not cut the learner off',
    () async {
      final mic = speech();
      {
        await start(mic);
        recorders.single.feed(sound);
        channels.single.piece('hoy hice pan');
        await settle();

        channels.single.serviceSends({
          'type': 'error',
          'error': {'message': 'A passing complaint'},
        });
        await settle();

        expect(stops, isEmpty);
        expect(recorders.single.recording, isTrue);
      }
    },
  );

  test('a stop with nothing said ends at once and says nothing was '
      'heard', () async {
    final mic = speech();
    {
      await start(mic);

      unawaited(mic.stop());
      await settle();

      expect(
        channels.single.sentTypes,
        isNot(contains('input_audio_buffer.commit')),
      );
      expect(stops, [liveSpeechNothingHeardLine]);
    }
  });

  test('without permission for the microphone it does not start, and no '
      'connection is opened', () async {
    final mic = speech(allowed: false);
    {
      expect(await start(mic), isFalse);

      expect(channels, isEmpty);
      expect(stops, isEmpty);
    }
  });

  test('starting again straight after a stop works: a new recorder and a '
      'new connection, and the old stretch cannot add words', () async {
    final mic = speech();
    {
      await start(mic);
      recorders.single.feed(sound);
      channels.single.piece('hoy hice pan');
      await settle();
      unawaited(mic.stop());
      await settle();
      channels.first.finished('Hoy hice pan.');
      await settle();
      expect(stops, [null]);

      expect(await start(mic), isTrue);
      expect(recorders, hasLength(2));
      expect(channels, hasLength(2));
      recorders.last.feed(sound);
      channels.last.piece('con harina integral');
      await settle();

      expect(words.last, 'con harina integral');
      expect(recorders.last.recording, isTrue);
      expect(stops, hasLength(1));
    }
  });

  test('starting again after a dropped connection works', () async {
    final mic = speech();
    {
      await start(mic);
      channels.single.drop();
      await settle();
      expect(stops, [liveSpeechDroppedLine]);

      expect(await start(mic), isTrue);
      recorders.last.feed(sound);
      channels.last.piece('otra vez');
      await settle();

      expect(words.last, 'otra vez');
    }
  });
}
