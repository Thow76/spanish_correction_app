import 'dart:typed_data';

import 'package:record/record.dart';

import '../application/mic_recorder.dart';

/// The phone's microphone through the `record` package, which the Check a
/// phrase page already uses (build step 3.4b).
///
/// The phone's own noise suppression and level control are switched on,
/// so that sound from further away, such as a television, is quieter than
/// the learner's voice before it is sent anywhere.
class PhoneMicRecorder implements MicRecorder {
  PhoneMicRecorder() : _recorder = AudioRecorder();

  final AudioRecorder _recorder;

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  /// A small sound file (about a third of a megabyte a minute), so that
  /// even a very long message stays far below the service's size limit.
  @override
  Future<void> startToFile(String path) => _recorder.start(
    const RecordConfig(
      encoder: AudioEncoder.aacLc,
      numChannels: 1,
      sampleRate: 44100,
      bitRate: 48000,
      noiseSuppress: true,
      autoGain: true,
    ),
    path: path,
  );

  @override
  Future<Stream<Uint8List>> startStream() => _recorder.startStream(
    const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      numChannels: 1,
      sampleRate: MicRecorder.streamSampleRate,
      noiseSuppress: true,
      autoGain: true,
    ),
  );

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> dispose() => _recorder.dispose();
}
