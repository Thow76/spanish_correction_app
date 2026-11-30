import 'dart:io';

import '../../../core/enums/language.dart';
import 'live_speech.dart';
import 'mic_recorder.dart';

/// Writes out the words of a finished recording. Throws when it cannot.
typedef SpeechFileTranscriber =
    Future<String> Function(String audioPath, Language language);

/// What the learner is told when a recording could not be written out.
const recordedSpeechFailedLine =
    'Your words could not be written out. Check your connection and try '
    'again.';

/// What the learner is told when a recording held no words.
const nothingHeardLine = 'Nothing was heard.';

/// The chat microphone with "Show my words as I speak" switched off
/// (decision B3a): the app records while the learner speaks, and writes
/// out the words when they tap stop, as the Check a phrase page does.
///
/// There is no time limit on speaking. A pause changes nothing, because
/// nothing is sent until the stop.
class RecordedSpeech implements LiveSpeech {
  RecordedSpeech({
    required MicRecorderFactory newRecorder,
    required SpeechFileTranscriber transcribe,
    required Future<String> Function() newRecordingPath,
    DateTime Function() now = DateTime.now,
  }) : _newRecorder = newRecorder,
       _transcribe = transcribe,
       _newRecordingPath = newRecordingPath,
       _now = now;

  /// A recording shorter than this holds no words, and is not sent.
  static const shortestRecording = Duration(milliseconds: 500);

  final MicRecorderFactory _newRecorder;
  final SpeechFileTranscriber _transcribe;
  final Future<String> Function() _newRecordingPath;
  final DateTime Function() _now;

  _Recording? _current;

  @override
  Future<bool> start({
    required Language language,
    required void Function(String words) onWords,
    required void Function(String? problem) onStopped,
  }) async {
    // A stretch still open is closed first, so its words are not lost.
    await stop();
    final recorder = _newRecorder();
    try {
      if (!await recorder.hasPermission()) {
        await recorder.dispose();
        return false;
      }
      await recorder.startToFile(await _newRecordingPath());
    } catch (_) {
      await _dispose(recorder);
      return false;
    }
    _current = _Recording(
      recorder: recorder,
      language: language,
      startedAt: _now(),
      onWords: onWords,
      onStopped: onStopped,
    );
    return true;
  }

  @override
  Future<void> stop() async {
    final recording = _current;
    if (recording == null) return;
    // Cleared first: from here a new start is free to begin.
    _current = null;

    String? path;
    String? problem;
    try {
      path = await recording.recorder.stop();
    } catch (_) {
      problem = recordedSpeechFailedLine;
    }
    await _dispose(recording.recorder);

    if (problem == null) {
      if (path == null ||
          _now().difference(recording.startedAt) < shortestRecording) {
        problem = nothingHeardLine;
      } else {
        try {
          final words = (await _transcribe(path, recording.language)).trim();
          if (words.isEmpty) {
            problem = nothingHeardLine;
          } else {
            recording.onWords(words);
          }
        } catch (_) {
          problem = recordedSpeechFailedLine;
        }
      }
    }
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {
        // Already gone, or never written.
      }
    }
    recording.onStopped(problem);
  }

  static Future<void> _dispose(MicRecorder recorder) async {
    try {
      await recorder.dispose();
    } catch (_) {
      // Nothing more to let go of.
    }
  }
}

class _Recording {
  _Recording({
    required this.recorder,
    required this.language,
    required this.startedAt,
    required this.onWords,
    required this.onStopped,
  });

  final MicRecorder recorder;
  final Language language;
  final DateTime startedAt;
  final void Function(String words) onWords;
  final void Function(String? problem) onStopped;
}
