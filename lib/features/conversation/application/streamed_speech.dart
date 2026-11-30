import 'dart:async';
import 'dart:convert';

import '../../../core/enums/language.dart';
import '../domain/chat_speech_prompt.dart';
import '../domain/live_words.dart';
import 'live_speech.dart';
import 'mic_recorder.dart';

/// An open connection to the live speech service. Tests stand in for it.
abstract interface class LiveSpeechChannel {
  /// The messages the service sends, as text. The stream ends, or fails,
  /// when the connection closes or drops.
  Stream<String> get messages;

  void send(String message);

  Future<void> close();
}

/// Opens a connection to the live speech service. Throws when it cannot.
typedef LiveSpeechConnector = Future<LiveSpeechChannel> Function();

/// What the learner is told when the connection could not be opened.
const liveSpeechNoConnectionLine =
    'Could not connect. Check your connection and try again.';

/// What the learner is told when the connection drops while they speak.
const liveSpeechDroppedLine =
    'The connection dropped, so listening stopped. Your words so far are '
    'kept.';

/// What the learner is told when the service refuses to start.
const liveSpeechRefusedLine =
    'Your words could not be shown as you speak just now. Try again, or '
    'switch off "Show my words as I speak" in settings.';

/// What the learner is told when nothing was heard.
const liveSpeechNothingHeardLine = 'Nothing was heard.';

/// The rate of the sound sent to the live model, in samples a second.
const liveSpeechSampleRate = 24000;

/// The first message of a live session: transcription only, in
/// [languageCode], guided by [prompt], with the service's noise reduction
/// set for a microphone held close, and with turn detection off. Turn detection is the service
/// deciding by itself that the speaker has finished; with it off, a pause
/// never ends the listening (decision B3a).
Map<String, Object?> liveSpeechSessionUpdate({
  required String model,
  required String languageCode,
  required String prompt,
}) => {
  'type': 'session.update',
  'session': {
    'type': 'transcription',
    'audio': {
      'input': {
        'format': {'type': 'audio/pcm', 'rate': liveSpeechSampleRate},
        'transcription': {
          'model': model,
          'language': languageCode,
          'prompt': prompt,
        },
        // A phone held near the mouth: quieter, further-off sound, such as
        // a television across the room, is turned down before the model
        // hears it.
        'noise_reduction': {'type': 'near_field'},
        'turn_detection': null,
      },
    },
  },
};

/// The message that carries one piece of sound.
Map<String, Object?> liveSpeechAppend(List<int> sound) => {
  'type': 'input_audio_buffer.append',
  'audio': base64Encode(sound),
};

/// The message that says the learner has finished speaking.
const Map<String, Object?> liveSpeechCommit = {
  'type': 'input_audio_buffer.commit',
};

/// The chat microphone with "Show my words as I speak" switched on
/// (decision B3a): the sound goes to OpenAI's live speech model as the
/// learner speaks, and the words come back while they are still speaking.
///
/// Only the learner's stop ends the listening: turn detection is off, and
/// there is no time limit here. If the connection drops, the words already
/// shown are kept and the learner is told in one line.
///
/// Each stretch of listening has its own recorder and its own connection,
/// so starting again straight after a stop does not depend on the stretch
/// before.
class StreamedSpeech implements LiveSpeech {
  StreamedSpeech({
    required MicRecorderFactory newRecorder,
    required LiveSpeechConnector connect,
    required this.model,
    this.quietWait = const Duration(seconds: 8),
    this.longestWait = const Duration(seconds: 90),
  }) : _newRecorder = newRecorder,
       _connect = connect;

  final MicRecorderFactory _newRecorder;
  final LiveSpeechConnector _connect;

  /// The live speech model.
  final String model;

  /// After the learner's stop, how long to wait with nothing arriving
  /// before the words so far are taken as final.
  final Duration quietWait;

  /// After the learner's stop, the longest wait of all for the last words.
  final Duration longestWait;

  _LiveStretch? _current;

  @override
  Future<bool> start({
    required Language language,
    required void Function(String words) onWords,
    required void Function(String? problem) onStopped,
  }) async {
    await stop();
    final recorder = _newRecorder();
    try {
      if (!await recorder.hasPermission()) {
        await recorder.dispose();
        return false;
      }
    } catch (_) {
      await _LiveStretch.letGo(recorder);
      return false;
    }

    final stretch = _LiveStretch(
      recorder: recorder,
      onWords: onWords,
      onStopped: onStopped,
      quietWait: quietWait,
      longestWait: longestWait,
      onOver: (stretch) {
        if (identical(_current, stretch)) _current = null;
      },
    );
    _current = stretch;
    await stretch.begin(
      connect: _connect,
      model: model,
      languageCode: language == Language.portuguese ? 'pt' : 'es',
      prompt: chatSpeechPrompt(language),
    );
    return true;
  }

  @override
  Future<void> stop() async {
    final stretch = _current;
    if (stretch == null) return;
    _current = null;
    await stretch.learnerStops();
  }
}

/// One stretch of listening, from the tap that starts it to its end.
class _LiveStretch {
  _LiveStretch({
    required this.recorder,
    required this.onWords,
    required this.onStopped,
    required this.quietWait,
    required this.longestWait,
    required this.onOver,
  });

  final MicRecorder recorder;
  final void Function(String words) onWords;
  final void Function(String? problem) onStopped;
  final Duration quietWait;
  final Duration longestWait;
  final void Function(_LiveStretch stretch) onOver;

  final _words = LiveWords();
  final _halver = SampleHalver();
  final _ended = Completer<void>();

  LiveSpeechChannel? _channel;
  StreamSubscription<String>? _messages;
  StreamSubscription<List<int>>? _sound;
  Timer? _quiet;
  Timer? _longest;

  /// True once the learner has tapped stop and the last words are awaited.
  bool _stopping = false;

  /// True once the stretch is over and `onStopped` has been called.
  bool _over = false;

  bool _sentSound = false;
  String _shown = '';

  Future<void> begin({
    required LiveSpeechConnector connect,
    required String model,
    required String languageCode,
    required String prompt,
  }) async {
    try {
      final channel = await connect();
      _channel = channel;
      _messages = channel.messages.listen(
        _onMessage,
        onError: (Object _) => _connectionGone(),
        onDone: _connectionGone,
      );
      _send(
        liveSpeechSessionUpdate(
          model: model,
          languageCode: languageCode,
          prompt: prompt,
        ),
      );
    } catch (_) {
      await _finish(liveSpeechNoConnectionLine);
      return;
    }
    if (_over) return;
    try {
      final sound = await recorder.startStream();
      _sound = sound.listen((piece) {
        if (_over || _stopping) return;
        final halved = _halver.add(piece);
        if (halved.isEmpty) return;
        _send(liveSpeechAppend(halved));
        _sentSound = true;
      }, onError: (Object _) {});
    } catch (_) {
      await _finish(liveSpeechRefusedLine);
    }
  }

  /// The learner tapped stop: no more sound is sent, the service is told
  /// the speech is complete, and the last words are waited for.
  Future<void> learnerStops() async {
    if (_over) return;
    if (_stopping) return _ended.future;
    _stopping = true;
    await _stopRecorder();
    if (_over) return;
    if (!_sentSound) {
      await _finish(null);
      return;
    }
    _send(liveSpeechCommit);
    _longest = Timer(longestWait, () => _finish(null));
    _restartQuiet();
    return _ended.future;
  }

  void _restartQuiet() {
    _quiet?.cancel();
    _quiet = Timer(quietWait, () => _finish(null));
  }

  void _onMessage(String message) {
    if (_over) return;
    Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, Object?>) return;
    if (_stopping) _restartQuiet();

    final type = decoded['type'] as String? ?? '';
    final item = decoded['item_id'] as String? ?? '';
    if (type.endsWith('input_audio_transcription.delta')) {
      _words.addPiece(item, decoded['delta'] as String? ?? '');
      _showWords();
    } else if (type.endsWith('input_audio_transcription.completed')) {
      _words.finish(item, decoded['transcript'] as String? ?? '');
      _showWords();
      // The finished text after the learner's stop is the last of it.
      if (_stopping) _finish(null);
    } else if (type.endsWith('input_audio_transcription.failed')) {
      if (_stopping) _finish(null);
    } else if (type == 'error') {
      if (_stopping) {
        _finish(null);
      } else if (_words.isEmpty) {
        // Refused before a single word: the session did not start.
        _finish(liveSpeechRefusedLine);
      }
      // An error after words have begun to arrive is not treated as the
      // end: the learner carries on, and a real break shows as the
      // connection going.
    }
  }

  void _showWords() {
    final text = _words.text;
    if (text == _shown) return;
    _shown = text;
    onWords(text);
  }

  void _connectionGone() {
    if (_over) return;
    // After the learner's stop the service closing is not a problem: the
    // words so far stand.
    _finish(_stopping ? null : liveSpeechDroppedLine);
  }

  void _send(Map<String, Object?> message) {
    try {
      _channel?.send(jsonEncode(message));
    } catch (_) {
      // A send on a closing connection; the close itself is handled.
    }
  }

  Future<void> _stopRecorder() async {
    await _sound?.cancel();
    _sound = null;
    try {
      await recorder.stop();
    } catch (_) {
      // Already stopped.
    }
  }

  /// Ends the stretch. [problem] is the line for the learner, or null.
  Future<void> _finish(String? problem) async {
    if (_over) return;
    _over = true;
    _quiet?.cancel();
    _longest?.cancel();
    onOver(this);
    await _stopRecorder();
    await letGo(recorder);
    await _messages?.cancel();
    try {
      await _channel?.close();
    } catch (_) {
      // Already closed.
    }
    onStopped(problem ?? (_words.isEmpty ? liveSpeechNothingHeardLine : null));
    if (!_ended.isCompleted) _ended.complete();
  }

  static Future<void> letGo(MicRecorder recorder) async {
    try {
      await recorder.dispose();
    } catch (_) {
      // Nothing more to let go of.
    }
  }
}
