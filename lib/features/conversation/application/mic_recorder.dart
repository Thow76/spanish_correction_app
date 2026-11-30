import 'dart:typed_data';

/// The phone's microphone, as the chat microphone uses it (build step
/// 3.4b). Tests stand in for it.
abstract interface class MicRecorder {
  /// Whether the learner has allowed the microphone, asking them if they
  /// have not been asked yet.
  Future<bool> hasPermission();

  /// Starts recording into a file at [path].
  Future<void> startToFile(String path);

  /// Starts recording and hands the sound over as it is captured: plain
  /// samples, 16 bits each, one channel, [streamSampleRate] a second.
  Future<Stream<Uint8List>> startStream();

  /// Stops recording. Returns the file's path after [startToFile], or null.
  Future<String?> stop();

  /// Lets go of the microphone for good.
  Future<void> dispose();

  /// The rate [startStream] captures at. Phones reliably offer 48,000
  /// samples a second; the live model takes 24,000, so the sound is halved
  /// on its way out.
  static const streamSampleRate = 48000;
}

/// Makes a recorder. Each stretch of listening gets its own, so one stretch
/// can never get in the way of the next.
typedef MicRecorderFactory = MicRecorder Function();
