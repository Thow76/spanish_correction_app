import '../../../core/enums/language.dart';

/// Speech turned into words as the learner speaks (decision B3, point 3;
/// build step 3.4).
///
/// In a chat the learner's words appear in the message field while they
/// are still speaking. Nothing is recorded and no AI is called: the phone's
/// own speech recognition does the work. The chat view talks to this
/// interface, so tests can stand in for the phone.
abstract interface class LiveSpeech {
  /// Starts listening in [language].
  ///
  /// [onWords] is called each time more is heard, with everything heard
  /// since listening started. [onStopped] is called once when listening
  /// ends, whether the learner stopped it or the phone did.
  ///
  /// Returns false, having called neither, when speech cannot be used: the
  /// phone has no speech recognition, or the learner has not allowed the
  /// microphone.
  Future<bool> start({
    required Language language,
    required void Function(String words) onWords,
    required void Function() onStopped,
  });

  /// Stops listening. Does nothing when not listening.
  Future<void> stop();
}
