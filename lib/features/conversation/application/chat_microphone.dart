import '../../../core/enums/language.dart';
import 'live_speech.dart';

/// The chat microphone (decision B3a; build step 3.4b): one microphone for
/// the chat view, which works in the way the learner's setting "Show my
/// words as I speak" asks for.
///
/// The setting is read each time listening starts, so switching it in
/// settings takes effect at the next tap of the microphone.
class ChatMicrophone implements LiveSpeech {
  ChatMicrophone({
    required LiveSpeech recorded,
    required LiveSpeech asYouSpeak,
    required Future<bool> Function() showWordsAsISpeak,
  }) : _recorded = recorded,
       _asYouSpeak = asYouSpeak,
       _showWordsAsISpeak = showWordsAsISpeak;

  /// The setting off: record, then write out the words on stop.
  final LiveSpeech _recorded;

  /// The setting on: words appear while the learner speaks.
  final LiveSpeech _asYouSpeak;

  final Future<bool> Function() _showWordsAsISpeak;

  LiveSpeech? _inUse;

  @override
  Future<bool> start({
    required Language language,
    required void Function(String words) onWords,
    required void Function(String? problem) onStopped,
  }) async {
    await stop();
    bool asYouSpeak;
    try {
      asYouSpeak = await _showWordsAsISpeak();
    } catch (_) {
      // A setting that cannot be read counts as off, its starting value.
      asYouSpeak = false;
    }
    final speech = asYouSpeak ? _asYouSpeak : _recorded;
    final started = await speech.start(
      language: language,
      onWords: onWords,
      onStopped: (problem) {
        if (identical(_inUse, speech)) _inUse = null;
        onStopped(problem);
      },
    );
    if (started) _inUse = speech;
    return started;
  }

  @override
  Future<void> stop() async {
    final speech = _inUse;
    if (speech == null) return;
    await speech.stop();
  }
}
