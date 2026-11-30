import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/enums/language.dart';
import '../application/live_speech.dart';

/// Live speech through the phone's own speech recognition, using the
/// `speech_to_text` package (build step 3.4). Nothing is recorded and no AI
/// is called.
///
/// A phone's recogniser stops by itself after a short pause. So that the
/// learner can pause for breath, listening starts again whenever a stretch
/// ends in which something was heard, and the words carry on from where
/// they were. A stretch of silence ends the listening.
class PhoneLiveSpeech implements LiveSpeech {
  PhoneLiveSpeech({SpeechToText? speech}) : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;

  bool _listening = false;
  bool _heardInThisStretch = false;
  String? _localeId;

  /// The words of the stretches that have finished, and of the one still
  /// being heard.
  String _kept = '';
  String _current = '';

  void Function(String words)? _onWords;
  void Function()? _onStopped;

  @override
  Future<bool> start({
    required Language language,
    required void Function(String words) onWords,
    required void Function() onStopped,
  }) async {
    if (_listening) {
      await stop();
    }
    bool ready;
    try {
      ready = await _speech.initialize(onStatus: _onStatus, onError: _onError);
    } catch (_) {
      ready = false;
    }
    if (!ready) {
      return false;
    }
    _localeId = await _pickLocale(language);
    _onWords = onWords;
    _onStopped = onStopped;
    _kept = '';
    _current = '';
    _listening = true;
    try {
      await _listen();
    } catch (_) {
      _listening = false;
      return false;
    }
    return true;
  }

  @override
  Future<void> stop() async {
    if (!_listening) {
      return;
    }
    _listening = false;
    try {
      await _speech.stop();
    } catch (_) {
      // Already stopped.
    }
    _onStopped?.call();
  }

  Future<void> _listen() {
    _heardInThisStretch = false;
    return _speech.listen(
      onResult: _onResult,
      listenOptions: SpeechListenOptions(
        partialResults: true,
        listenMode: ListenMode.dictation,
        cancelOnError: true,
        localeId: _localeId,
      ),
    );
  }

  void _onResult(SpeechRecognitionResult result) {
    _current = result.recognizedWords.trim();
    if (_current.isNotEmpty) {
      _heardInThisStretch = true;
    }
    final words = _join(_kept, _current);
    if (result.finalResult) {
      _kept = words;
      _current = '';
    }
    // The last words can arrive just after the learner taps to stop, so
    // they are passed on even then.
    _onWords?.call(words);
  }

  void _onStatus(String status) {
    if (status != SpeechToText.doneStatus || !_listening) {
      return;
    }
    _kept = _join(_kept, _current);
    _current = '';
    if (!_heardInThisStretch) {
      _finish();
      return;
    }
    _listen().catchError((Object _) => _finish());
  }

  void _onError(SpeechRecognitionError error) {
    if (_listening) {
      _finish();
    }
  }

  void _finish() {
    if (!_listening) {
      return;
    }
    _listening = false;
    _onStopped?.call();
  }

  /// The recogniser's language: the phone's own when the phone is set to
  /// [language], otherwise Spain's or Portugal's if the phone has it,
  /// otherwise the first it has for the language. None leaves the choice
  /// to the phone.
  Future<String?> _pickLocale(Language language) async {
    final code = language == Language.portuguese ? 'pt' : 'es';
    final preferred = language == Language.portuguese ? 'pt_PT' : 'es_ES';
    try {
      final system = await _speech.systemLocale();
      if (system != null && _isFor(system.localeId, code)) {
        return system.localeId;
      }
      final ids = [
        for (final locale in await _speech.locales()) locale.localeId,
      ];
      for (final id in ids) {
        if (id.replaceAll('-', '_') == preferred) {
          return id;
        }
      }
      for (final id in ids) {
        if (_isFor(id, code)) {
          return id;
        }
      }
    } catch (_) {
      // Fall through to the phone's choice.
    }
    return preferred;
  }

  static bool _isFor(String localeId, String code) {
    final id = localeId.toLowerCase();
    return id == code || id.startsWith('${code}_') || id.startsWith('$code-');
  }

  static String _join(String a, String b) =>
      a.isEmpty ? b : (b.isEmpty ? a : '$a $b');
}
