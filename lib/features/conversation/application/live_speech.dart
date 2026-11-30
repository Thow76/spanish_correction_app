import '../../../core/enums/language.dart';

/// The chat microphone, as the chat view sees it (decisions B3 and B3a;
/// build steps 3.4 and 3.4b).
///
/// The learner taps the microphone, speaks, and taps again to stop. Their
/// words go into the message field, where they can be corrected before
/// sending. There are two ways of doing this, chosen by the setting "Show
/// my words as I speak", and both sit behind this one interface:
///
/// - off: the app records, and the words are written out after the stop;
/// - on: the words appear while the learner is still speaking.
///
/// The chat view talks only to this interface, so tests can stand in for
/// the phone and for the AI service.
abstract interface class LiveSpeech {
  /// Starts listening in [language].
  ///
  /// [onWords] is called with everything heard since listening started,
  /// each time there is more (in the "off" way, once, after the stop).
  ///
  /// [onStopped] is called exactly once when this stretch of listening is
  /// over and every word of it has been handed to [onWords]: after the
  /// learner's stop, or because something went wrong. [problem] is then
  /// one plain line for the learner saying what happened, or null when
  /// nothing went wrong. Nothing is called after [onStopped].
  ///
  /// Returns false, having called neither, when the microphone cannot be
  /// used, for example because the learner has not allowed it.
  ///
  /// Each call is a fresh start: starting again straight after a stop
  /// works, and does not depend on how the last stretch ended.
  Future<bool> start({
    required Language language,
    required void Function(String words) onWords,
    required void Function(String? problem) onStopped,
  });

  /// The learner's stop. Listening ends; any last words are handed over
  /// and then [start]'s `onStopped` is called. Does nothing when not
  /// listening.
  Future<void> stop();
}
