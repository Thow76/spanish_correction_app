// Chat microphone test program (build step 3.4b, part 1; decision B3a).
//
// Purpose: before anything is built in the app, find out on Andrew's own
// Spanish whether OpenAI's two speech models are good enough for the chat
// microphone, and how the live one behaves across long pauses. No app code
// is changed or called.
//
// What it does, for every recording in the recordings folder:
// - Recorded speech (the setting "Show my words as I speak" switched off):
//   sends the whole recording to the recorded-speech model and prints the
//   words it wrote out.
// - Live speech (the setting switched on): plays the same recording to the
//   live model at speaking pace, with turn detection off, and prints the
//   words. "Turn detection" is the service deciding by itself that the
//   speaker has finished; with it off, a pause never ends the listening.
//   It also notes WHEN the words came back, so we learn whether they
//   appear while speaking or only at the end.
//
// The program MEASURES; it does not judge. Whether the Spanish is right is
// for Andrew to read in the report.
//
// Make the recordings on the Mac (for example with Voice Memos or
// QuickTime Player, "New Audio Recording") and put them in
//   secrets/mic_test/
// which git ignores, so your voice never reaches GitHub. Any of .m4a,
// .wav, .mp3 will do. Record a few, each at least 20 seconds:
//   1. an ordinary message, said at your normal speed;
//   2. a message with two or three long pauses (5 to 10 seconds each);
//   3. a long message of a minute or more.
//
// Run offline (no API calls):
//   flutter test test/chat_microphone_harness.dart --exclude-tags live
//
// Run live deliberately (costs real API calls: two per recording). The key
// comes from OPENAI_API_KEY in your terminal or, failing that, the .env
// file in the project folder:
//   CHAT_MIC_LIVE=true \
//   flutter test test/chat_microphone_harness.dart --tags live --timeout none
//
// Optional controls:
// - CHAT_MIC_DIR: the recordings folder, defaults to secrets/mic_test.
// - CHAT_MIC_OUTPUT: report path, defaults to
//   docs/chat_microphone_results.md.
// - CHAT_MIC_RECORDED_MODEL: defaults to gpt-transcribe.
// - CHAT_MIC_LIVE_MODEL: defaults to gpt-live-transcribe.
// - CHAT_MIC_LANGUAGE: defaults to es.
// - CHAT_MIC_MODE: "both" (default), "recorded" or "live".
// - CHAT_MIC_PACE: "speaking" (default) plays each recording at the speed
//   it was spoken; "fast" sends it all at once, which is quicker but says
//   nothing about words appearing while speaking.
// - CHAT_MIC_COMMIT_EVERY_SECONDS: 0 (default) tells the live model the
//   audio is complete only at the very end. A number tells it every so
//   many seconds as well. Try 5 if the first run shows the words arriving
//   only at the end.
// - CHAT_MIC_LIVE_URL: the live service's address, defaults to
//   wss://api.openai.com/v1/realtime?intent=transcription.
//
// The model names and the way a live session is set up were checked
// against OpenAI's documentation on 30 Nov 2026 as found by web search;
// the documentation site itself could not be opened from the build
// session. Where the documentation left something unsaid (above all,
// whether words come back before the audio is marked complete when turn
// detection is off), this program reports what the service actually did.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'shared/openai_key.dart';

const String defaultRecordedModel = 'gpt-transcribe';
const String defaultLiveModel = 'gpt-live-transcribe';
const String defaultRecordingsDir = 'secrets/mic_test';
const String defaultOutputPath = 'docs/chat_microphone_results.md';
const String defaultLiveUrl =
    'wss://api.openai.com/v1/realtime?intent=transcription';

/// The sound format the live model is sent: plain samples, 24,000 a
/// second, 16 bits each, one channel.
const int liveSampleRate = 24000;
const int liveBytesPerSecond = liveSampleRate * 2;

/// How much sound goes in each message to the live model: a fifth of a
/// second.
const int liveChunkBytes = 9600;

/// The recording types the program picks up from the folder.
const Set<String> recordingExtensions = {
  '.m4a',
  '.wav',
  '.mp3',
  '.mp4',
  '.flac',
  '.ogg',
  '.webm',
  '.aiff',
  '.aif',
  '.caf',
};

// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

class MicSettings {
  const MicSettings({
    this.recordingsDir = defaultRecordingsDir,
    this.outputPath = defaultOutputPath,
    this.recordedModel = defaultRecordedModel,
    this.liveModel = defaultLiveModel,
    this.language = 'es',
    this.runRecorded = true,
    this.runLive = true,
    this.speakingPace = true,
    this.commitEverySeconds = 0,
    this.liveUrl = defaultLiveUrl,
  });

  factory MicSettings.fromEnvironment(Map<String, String> env) {
    String read(String key, String fallback) {
      final value = env[key]?.trim() ?? '';
      return value.isEmpty ? fallback : value;
    }

    final mode = read('CHAT_MIC_MODE', 'both').toLowerCase();
    return MicSettings(
      recordingsDir: read('CHAT_MIC_DIR', defaultRecordingsDir),
      outputPath: read('CHAT_MIC_OUTPUT', defaultOutputPath),
      recordedModel: read('CHAT_MIC_RECORDED_MODEL', defaultRecordedModel),
      liveModel: read('CHAT_MIC_LIVE_MODEL', defaultLiveModel),
      language: read('CHAT_MIC_LANGUAGE', 'es'),
      runRecorded: mode != 'live',
      runLive: mode != 'recorded',
      speakingPace: read('CHAT_MIC_PACE', 'speaking').toLowerCase() != 'fast',
      commitEverySeconds:
          double.tryParse(read('CHAT_MIC_COMMIT_EVERY_SECONDS', '0')) ?? 0,
      liveUrl: read('CHAT_MIC_LIVE_URL', defaultLiveUrl),
    );
  }

  final String recordingsDir;
  final String outputPath;
  final String recordedModel;
  final String liveModel;
  final String language;
  final bool runRecorded;
  final bool runLive;

  /// True plays each recording to the live model at the speed it was
  /// spoken.
  final bool speakingPace;

  /// How often the live model is told "the audio so far is complete", in
  /// seconds of sound. 0 means only at the very end.
  final double commitEverySeconds;
  final String liveUrl;
}

// ---------------------------------------------------------------------------
// Sound files
// ---------------------------------------------------------------------------

/// The plain samples inside a WAV file, with what the file says about
/// them.
class WavSound {
  const WavSound({
    required this.sampleRate,
    required this.channels,
    required this.bitsPerSample,
    required this.samples,
  });

  final int sampleRate;
  final int channels;
  final int bitsPerSample;
  final Uint8List samples;

  /// Whether the samples are already in the format the live model takes.
  bool get isLiveFormat =>
      sampleRate == liveSampleRate && channels == 1 && bitsPerSample == 16;

  double get seconds =>
      samples.length / (sampleRate * channels * (bitsPerSample / 8));
}

/// Reads a WAV file. Throws [FormatException] when the bytes are not a
/// plain (uncompressed) WAV file.
WavSound parseWav(Uint8List bytes) {
  String tag(int at) => ascii.decode(bytes.sublist(at, at + 4));
  if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const FormatException('Not a WAV file.');
  }
  final data = ByteData.sublistView(bytes);
  int? sampleRate;
  int? channels;
  int? bits;
  var at = 12;
  while (at + 8 <= bytes.length) {
    final name = tag(at);
    final size = data.getUint32(at + 4, Endian.little);
    final start = at + 8;
    if (name == 'fmt ') {
      if (start + 16 > bytes.length) {
        throw const FormatException('The WAV file is cut short.');
      }
      final format = data.getUint16(start, Endian.little);
      // 1 is plain samples; 0xFFFE is the long form of the same thing.
      if (format != 1 && format != 0xFFFE) {
        throw const FormatException(
          'The WAV file is compressed; plain samples are needed.',
        );
      }
      channels = data.getUint16(start + 2, Endian.little);
      sampleRate = data.getUint32(start + 4, Endian.little);
      bits = data.getUint16(start + 14, Endian.little);
    } else if (name == 'data') {
      if (sampleRate == null || channels == null || bits == null) {
        throw const FormatException(
          'The WAV file has sound before its format.',
        );
      }
      final end = min(start + size, bytes.length);
      return WavSound(
        sampleRate: sampleRate,
        channels: channels,
        bitsPerSample: bits,
        samples: Uint8List.sublistView(bytes, start, end),
      );
    }
    // Parts are padded to an even length.
    at = start + size + (size.isOdd ? 1 : 0);
  }
  throw const FormatException('The WAV file holds no sound.');
}

/// Cuts [samples] into pieces of [chunkBytes] for sending. The last piece
/// may be shorter; a stray odd byte at the very end is dropped, because a
/// sample is two bytes.
List<Uint8List> chunkSamples(
  Uint8List samples, {
  int chunkBytes = liveChunkBytes,
}) {
  final usable = samples.length - (samples.length.isOdd ? 1 : 0);
  return [
    for (var at = 0; at < usable; at += chunkBytes)
      Uint8List.sublistView(samples, at, min(at + chunkBytes, usable)),
  ];
}

/// The recordings in [dir], in name order. Hidden files and files of other
/// types are left out.
List<File> findRecordings(Directory dir) {
  if (!dir.existsSync()) return const [];
  final files = [
    for (final entry in dir.listSync())
      if (entry is File &&
          !_baseName(entry.path).startsWith('.') &&
          recordingExtensions.contains(_extension(entry.path)))
        entry,
  ]..sort((a, b) => a.path.compareTo(b.path));
  return files;
}

String _baseName(String path) => path.split(Platform.pathSeparator).last;

String _extension(String path) {
  final name = _baseName(path);
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot).toLowerCase();
}

/// The command that turns any recording into the WAV format the live
/// model takes, using `afconvert`, which every Mac has.
List<String> afconvertCommand(String from, String to) => [
  'afconvert',
  '-f',
  'WAVE',
  '-d',
  'LEI16@$liveSampleRate',
  '-c',
  '1',
  from,
  to,
];

/// The samples of [recording] in the live model's format. A WAV file
/// already in that format is read as it is; anything else is converted
/// with the Mac's own `afconvert` first.
Future<WavSound> loadLiveSound(File recording) async {
  if (_extension(recording.path) == '.wav') {
    try {
      final sound = parseWav(await recording.readAsBytes());
      if (sound.isLiveFormat) return sound;
    } on FormatException {
      // Converted below.
    }
  }
  final folder = await Directory.systemTemp.createTemp('chat_mic_');
  try {
    final converted = '${folder.path}/converted.wav';
    final command = afconvertCommand(recording.path, converted);
    ProcessResult result;
    try {
      result = await Process.run(command.first, command.sublist(1));
    } on ProcessException {
      throw StateError(
        'This recording needs converting, and the Mac tool "afconvert" was '
        'not found. Run the program on a Mac, or supply a WAV file at '
        '24,000 samples a second, 16 bits, one channel.',
      );
    }
    if (result.exitCode != 0) {
      throw StateError('afconvert could not read it: ${result.stderr}'.trim());
    }
    final sound = parseWav(await File(converted).readAsBytes());
    if (!sound.isLiveFormat) {
      throw StateError('The converted sound is not in the expected format.');
    }
    // Copied, so it outlives the temporary folder.
    return WavSound(
      sampleRate: sound.sampleRate,
      channels: sound.channels,
      bitsPerSample: sound.bitsPerSample,
      samples: Uint8List.fromList(sound.samples),
    );
  } finally {
    await folder.delete(recursive: true);
  }
}

// ---------------------------------------------------------------------------
// Recorded speech: one request with the whole recording
// ---------------------------------------------------------------------------

/// The body of the request that sends a whole recording to be written out.
Uint8List recordedRequestBody({
  required String boundary,
  required String model,
  required String language,
  required String fileName,
  required List<int> fileBytes,
}) {
  final body = BytesBuilder();
  void field(String name, String value) {
    body.add(
      utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="$name"\r\n\r\n'
        '$value\r\n',
      ),
    );
  }

  field('model', model);
  field('language', language);
  field('response_format', 'json');
  body.add(
    utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="file"; filename="$fileName"\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    ),
  );
  body.add(fileBytes);
  body.add(utf8.encode('\r\n--$boundary--\r\n'));
  return body.toBytes();
}

/// Reads the words out of the recorded-speech reply. Throws
/// [FormatException] with the service's own message when it is an error.
String parseRecordedReply(int status, String body) {
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    decoded = null;
  }
  if (status < 200 || status >= 300) {
    final message = decoded is Map && decoded['error'] is Map
        ? (decoded['error'] as Map)['message']
        : null;
    throw FormatException(
      'The service answered $status: ${message ?? _clip(body)}',
    );
  }
  if (decoded is! Map || decoded['text'] is! String) {
    throw FormatException('The reply has no text: ${_clip(body)}');
  }
  return (decoded['text'] as String).trim();
}

String _clip(String text, [int length = 300]) {
  final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return flat.length <= length ? flat : '${flat.substring(0, length)}…';
}

// ---------------------------------------------------------------------------
// Live speech: one connection, sound sent a piece at a time
// ---------------------------------------------------------------------------

/// The first message of a live session: transcription only, in
/// [language], with turn detection off.
Map<String, Object?> liveSessionUpdate({
  required String model,
  required String language,
}) => {
  'type': 'session.update',
  'session': {
    'type': 'transcription',
    'audio': {
      'input': {
        'format': {'type': 'audio/pcm', 'rate': liveSampleRate},
        'transcription': {'model': model, 'language': language},
        // Off: only the app decides when the speaker has finished.
        'turn_detection': null,
      },
    },
  },
};

/// The message that carries one piece of sound.
Map<String, Object?> liveAppend(Uint8List chunk) => {
  'type': 'input_audio_buffer.append',
  'audio': base64Encode(chunk),
};

/// The message that says "the audio so far is complete".
const Map<String, Object?> liveCommit = {'type': 'input_audio_buffer.commit'};

/// One piece of text from the live model, with when it came.
class LiveArrival {
  const LiveArrival({
    required this.atSeconds,
    required this.soundSentSeconds,
    required this.text,
    required this.beforeFirstCommit,
  });

  /// Seconds since the first sound was sent.
  final double atSeconds;

  /// How much of the recording had been sent by then.
  final double soundSentSeconds;
  final String text;

  /// Whether it came before the model had been told any audio was
  /// complete.
  final bool beforeFirstCommit;
}

/// Puts together what the live model sends back.
///
/// The model sends words a little at a time for each stretch of audio (an
/// "item"), then the finished text of that stretch. The transcript is the
/// stretches in the order they were first heard from, each as its finished
/// text when there is one and otherwise as the pieces so far.
class LiveTranscript {
  final List<String> _order = [];
  final Map<String, StringBuffer> _pieces = {};
  final Map<String, String> _finished = {};

  /// Every piece of text, in the order it came.
  final List<LiveArrival> arrivals = [];

  /// Errors the service reported, in its own words.
  final List<String> errors = [];

  /// How many messages of each kind came back.
  final Map<String, int> eventCounts = {};

  bool get hasFinishedText => _finished.isNotEmpty;

  /// How many stretches have their finished text.
  int get finishedCount => _finished.length;

  /// Takes one message from the service. [atSeconds], [soundSentSeconds]
  /// and [beforeFirstCommit] say when it came.
  void add(
    Map<String, Object?> event, {
    double atSeconds = 0,
    double soundSentSeconds = 0,
    bool beforeFirstCommit = false,
  }) {
    final type = event['type'] as String? ?? 'unknown';
    eventCounts[type] = (eventCounts[type] ?? 0) + 1;
    final item = event['item_id'] as String? ?? '';

    void arrived(String text) {
      if (text.isEmpty) return;
      arrivals.add(
        LiveArrival(
          atSeconds: atSeconds,
          soundSentSeconds: soundSentSeconds,
          text: text,
          beforeFirstCommit: beforeFirstCommit,
        ),
      );
    }

    if (type.endsWith('input_audio_transcription.delta')) {
      final delta = event['delta'] as String? ?? '';
      if (!_order.contains(item)) _order.add(item);
      (_pieces[item] ??= StringBuffer()).write(delta);
      arrived(delta);
    } else if (type.endsWith('input_audio_transcription.completed')) {
      final transcript = event['transcript'] as String? ?? '';
      if (!_order.contains(item)) _order.add(item);
      // Counted as an arrival only when no pieces came first, so the
      // timing shows text the learner would not already have seen.
      if (!_pieces.containsKey(item)) arrived(transcript);
      _finished[item] = transcript;
    } else if (type.endsWith('input_audio_transcription.failed') ||
        type == 'error') {
      final error = event['error'];
      final message = error is Map ? error['message'] : null;
      errors.add('$type: ${message ?? _clip(jsonEncode(event))}');
    }
  }

  /// The words so far.
  String get text => [
    for (final item in _order)
      (_finished[item] ?? _pieces[item]?.toString() ?? '').trim(),
  ].where((part) => part.isNotEmpty).join(' ');

  /// The longest wait between two pieces of text, in seconds, or 0 with
  /// fewer than two.
  double get longestWaitSeconds {
    var longest = 0.0;
    for (var i = 1; i < arrivals.length; i++) {
      longest = max(longest, arrivals[i].atSeconds - arrivals[i - 1].atSeconds);
    }
    return longest;
  }

  /// Whether any words came back before the model was told any audio was
  /// complete: the sign that words can appear while the learner speaks.
  bool get wordsCameBeforeFirstCommit =>
      arrivals.any((arrival) => arrival.beforeFirstCommit);
}

/// After how many pieces of sound the model is told "complete so far":
/// every [everySeconds] of sound, or never (0) when [everySeconds] is 0.
int chunksPerCommit(double everySeconds, {int chunkBytes = liveChunkBytes}) {
  if (everySeconds <= 0) return 0;
  final chunkSeconds = chunkBytes / liveBytesPerSecond;
  return max(1, (everySeconds / chunkSeconds).round());
}

// ---------------------------------------------------------------------------
// Results and the report
// ---------------------------------------------------------------------------

class RecordedResult {
  const RecordedResult({this.text = '', this.seconds = 0, this.error});

  final String text;

  /// How long the service took to answer.
  final double seconds;
  final String? error;
}

class LiveResult {
  const LiveResult({
    required this.transcript,
    this.soundSeconds = 0,
    this.secondsAfterEnd = 0,
    this.commits = 0,
    this.error,
  });

  final LiveTranscript transcript;

  /// The length of the recording.
  final double soundSeconds;

  /// How long after the last sound the finished text was complete.
  final double secondsAfterEnd;

  /// How many times the model was told "complete so far", the end
  /// included.
  final int commits;

  /// Why the run stopped early, if it did.
  final String? error;
}

class RecordingResult {
  const RecordingResult({required this.name, this.recorded, this.live});

  final String name;
  final RecordedResult? recorded;
  final LiveResult? live;
}

String _seconds(double value) => '${value.toStringAsFixed(1)} s';

/// The report, in Markdown, for Andrew to read.
String renderReport({
  required MicSettings settings,
  required List<RecordingResult> results,
  required DateTime generatedAt,
}) {
  final out = StringBuffer()
    ..writeln('# Chat microphone: test on Andrew\'s recordings')
    ..writeln()
    ..writeln(
      'Build step 3.4b, part 1 (decision B3a). Generated '
      '${generatedAt.toUtc().toIso8601String()} (UTC).',
    )
    ..writeln()
    ..writeln(
      '- Recorded speech model (the setting off): '
      '`${settings.recordedModel}`'
      '${settings.runRecorded ? '' : ' (not run)'}',
    )
    ..writeln(
      '- Live speech model (the setting on): `${settings.liveModel}`'
      '${settings.runLive ? '' : ' (not run)'}',
    )
    ..writeln('- Language asked for: `${settings.language}`')
    ..writeln(
      '- Live pace: ${settings.speakingPace ? 'the speed it was spoken' : 'all at once'}; '
      'turn detection off; audio marked complete '
      '${settings.commitEverySeconds > 0 ? 'every ${settings.commitEverySeconds} seconds of sound and at the end' : 'only at the end'}.',
    )
    ..writeln()
    ..writeln(
      'Read each pair of results against what you actually said. The '
      'program does not judge the Spanish.',
    );

  if (results.isEmpty) {
    out
      ..writeln()
      ..writeln(
        'No recordings were found in `${settings.recordingsDir}`. Put a '
        'few Spanish recordings there and run it again.',
      );
    return out.toString();
  }

  final live = [
    for (final result in results)
      if (result.live != null && result.live!.error == null) result.live!,
  ];
  if (live.isNotEmpty) {
    final early = live
        .where((r) => r.transcript.wordsCameBeforeFirstCommit)
        .length;
    out
      ..writeln()
      ..writeln('## Do words appear while speaking?')
      ..writeln()
      ..writeln(
        early == live.length
            ? 'Yes: in every live run, words came back while the recording '
                  'was still being played.'
            : early == 0
            ? 'No: in no live run did words come back before the audio was '
                  'marked complete. With these settings the words would '
                  'appear only after tapping stop'
                  '${settings.commitEverySeconds > 0 ? ' or at each mark' : '. Try again with CHAT_MIC_COMMIT_EVERY_SECONDS=5'}.'
            : 'Mixed: words came back while the recording was still being '
                  'played in $early of ${live.length} live runs.',
      );
  }

  for (final result in results) {
    out
      ..writeln()
      ..writeln('## ${result.name}')
      ..writeln();
    final recorded = result.recorded;
    if (recorded != null) {
      out.writeln('**Recorded speech (`${settings.recordedModel}`)**');
      out.writeln();
      if (recorded.error != null) {
        out.writeln('It failed: ${recorded.error}');
      } else {
        out
          ..writeln('> ${recorded.text.isEmpty ? '(no words)' : recorded.text}')
          ..writeln()
          ..writeln('Answered in ${_seconds(recorded.seconds)}.');
      }
      out.writeln();
    }
    final liveResult = result.live;
    if (liveResult != null) {
      final transcript = liveResult.transcript;
      out.writeln('**Live speech (`${settings.liveModel}`)**');
      out.writeln();
      out.writeln(
        '> ${transcript.text.isEmpty ? '(no words)' : transcript.text}',
      );
      out.writeln();
      if (liveResult.error != null) {
        out.writeln('It stopped early: ${liveResult.error}');
        out.writeln();
      }
      for (final error in transcript.errors) {
        out.writeln('- The service reported: $error');
      }
      out
        ..writeln('- Recording length: ${_seconds(liveResult.soundSeconds)}.')
        ..writeln(
          '- Pieces of text received: ${transcript.arrivals.length}'
          '${transcript.arrivals.isEmpty ? '' : ', the first ${_seconds(transcript.arrivals.first.atSeconds)} after the start'}.',
        )
        ..writeln(
          '- Words before the audio was first marked complete: '
          '${transcript.wordsCameBeforeFirstCommit ? 'yes' : 'no'}.',
        )
        ..writeln(
          '- Longest wait between two pieces of text: '
          '${_seconds(transcript.longestWaitSeconds)} (a long pause in '
          'your speech shows up here; the question is whether words '
          'carried on after it).',
        )
        ..writeln(
          '- Finished text complete ${_seconds(liveResult.secondsAfterEnd)} '
          'after the last sound; audio marked complete '
          '${liveResult.commits} time(s).',
        );
      if (transcript.arrivals.isNotEmpty) {
        out
          ..writeln()
          ..writeln('When the words came (seconds from the start):')
          ..writeln();
        for (final arrival in transcript.arrivals) {
          out.writeln(
            '- ${arrival.atSeconds.toStringAsFixed(1)} '
            '(${arrival.soundSentSeconds.toStringAsFixed(1)} s of sound '
            'sent): ${_clip(arrival.text, 120)}',
          );
        }
      }
      if (transcript.eventCounts.isNotEmpty) {
        final counts = transcript.eventCounts.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key));
        out
          ..writeln()
          ..writeln(
            'Messages from the service, by kind (for Claude, when building '
            'part 2): '
            '${counts.map((e) => '`${e.key}` × ${e.value}').join(', ')}.',
          );
      }
    }
  }
  return out.toString();
}

// ---------------------------------------------------------------------------
// The live calls
// ---------------------------------------------------------------------------

Future<RecordedResult> runRecorded(
  File recording, {
  required String apiKey,
  required MicSettings settings,
}) async {
  final client = HttpClient();
  final clock = Stopwatch()..start();
  try {
    final boundary = 'corregir-mic-${Random().nextInt(1 << 32)}';
    final body = recordedRequestBody(
      boundary: boundary,
      model: settings.recordedModel,
      language: settings.language,
      fileName: _baseName(recording.path),
      fileBytes: await recording.readAsBytes(),
    );
    final request = await client.postUrl(
      Uri.parse('https://api.openai.com/v1/audio/transcriptions'),
    );
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $apiKey')
      ..set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
    request.contentLength = body.length;
    request.add(body);
    final response = await request.close();
    final text = await utf8.decodeStream(response);
    return RecordedResult(
      text: parseRecordedReply(response.statusCode, text),
      seconds: clock.elapsedMilliseconds / 1000,
    );
  } catch (error) {
    return RecordedResult(
      error: error is FormatException ? error.message : '$error',
      seconds: clock.elapsedMilliseconds / 1000,
    );
  } finally {
    client.close(force: true);
  }
}

Future<LiveResult> runLive(
  File recording, {
  required String apiKey,
  required MicSettings settings,
}) async {
  final transcript = LiveTranscript();
  WavSound sound;
  try {
    sound = await loadLiveSound(recording);
  } catch (error) {
    return LiveResult(
      transcript: transcript,
      error: error is StateError ? error.message : '$error',
    );
  }
  final chunks = chunkSamples(sound.samples);
  final everyChunks = chunksPerCommit(settings.commitEverySeconds);

  WebSocket socket;
  try {
    socket = await WebSocket.connect(
      settings.liveUrl,
      headers: {'Authorization': 'Bearer $apiKey'},
    );
  } catch (error) {
    return LiveResult(
      transcript: transcript,
      soundSeconds: sound.seconds,
      error: 'Could not connect to the live service: $error',
    );
  }

  final clock = Stopwatch();
  var sentBytes = 0;
  var commits = 0;
  var expectedFinished = 0;
  String? stopped;
  final done = Completer<void>();
  DateTime? lastTextAt;

  final listening = socket.listen(
    (message) {
      if (message is! String) return;
      Object? decoded;
      try {
        decoded = jsonDecode(message);
      } on FormatException {
        return;
      }
      if (decoded is! Map<String, Object?>) return;
      final before = transcript.arrivals.length;
      transcript.add(
        decoded,
        atSeconds: clock.elapsedMilliseconds / 1000,
        soundSentSeconds: sentBytes / liveBytesPerSecond,
        beforeFirstCommit: commits == 0,
      );
      if (transcript.arrivals.length > before) lastTextAt = DateTime.now();
      if (expectedFinished > 0 &&
          transcript.finishedCount >= expectedFinished &&
          !done.isCompleted) {
        done.complete();
      }
    },
    onError: (Object error) {
      stopped ??= 'The connection failed: $error';
      if (!done.isCompleted) done.complete();
    },
    onDone: () {
      if (expectedFinished == 0 || !done.isCompleted) {
        stopped ??=
            'The service closed the connection'
            '${socket.closeCode == null ? '' : ' (code ${socket.closeCode}'
                      '${(socket.closeReason ?? '').isEmpty ? '' : ', ${socket.closeReason}'})'}.';
      }
      if (!done.isCompleted) done.complete();
    },
  );

  void send(Map<String, Object?> message) => socket.add(jsonEncode(message));

  try {
    send(
      liveSessionUpdate(model: settings.liveModel, language: settings.language),
    );
    clock.start();
    for (var i = 0; i < chunks.length && stopped == null; i++) {
      send(liveAppend(chunks[i]));
      sentBytes += chunks[i].length;
      if (everyChunks > 0 &&
          (i + 1) % everyChunks == 0 &&
          i + 1 < chunks.length) {
        send(liveCommit);
        commits++;
      }
      if (settings.speakingPace) {
        // Keep to the speed the recording was spoken at.
        final due = (sentBytes * 1000 / liveBytesPerSecond).round();
        final wait = due - clock.elapsedMilliseconds;
        if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
      }
    }
    final endedAt = clock.elapsedMilliseconds;
    if (stopped == null) {
      send(liveCommit);
      commits++;
      expectedFinished = commits;
      if (transcript.finishedCount >= expectedFinished && !done.isCompleted) {
        done.complete();
      }
      // Wait for the finished text. If the count of stretches is not what
      // was expected, stop once nothing new has come for a while.
      final limit = Duration(seconds: 60 + sound.seconds.round());
      final waitClock = Stopwatch()..start();
      while (!done.isCompleted && waitClock.elapsed < limit) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        final last = lastTextAt;
        if (transcript.hasFinishedText &&
            last != null &&
            DateTime.now().difference(last) > const Duration(seconds: 15)) {
          break;
        }
      }
      if (!done.isCompleted && !transcript.hasFinishedText) {
        stopped ??= 'No finished text came back within ${limit.inSeconds} s.';
      }
    }
    return LiveResult(
      transcript: transcript,
      soundSeconds: sound.seconds,
      secondsAfterEnd: (clock.elapsedMilliseconds - endedAt) / 1000,
      commits: commits,
      error: stopped,
    );
  } catch (error) {
    return LiveResult(
      transcript: transcript,
      soundSeconds: sound.seconds,
      commits: commits,
      error: stopped ?? '$error',
    );
  } finally {
    await listening.cancel();
    await socket.close();
  }
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

/// A plain WAV file holding [samples].
Uint8List _wav(
  List<int> samples, {
  int sampleRate = liveSampleRate,
  int channels = 1,
  int bits = 16,
  int format = 1,
  List<int> extraChunk = const [],
}) {
  final out = BytesBuilder();
  void text(String value) => out.add(ascii.encode(value));
  void u32(int value) => out.add(
    (ByteData(4)..setUint32(0, value, Endian.little)).buffer.asUint8List(),
  );
  void u16(int value) => out.add(
    (ByteData(2)..setUint16(0, value, Endian.little)).buffer.asUint8List(),
  );
  text('RIFF');
  u32(0);
  text('WAVE');
  if (extraChunk.isNotEmpty) {
    text('LIST');
    u32(extraChunk.length);
    out.add(extraChunk);
    if (extraChunk.length.isOdd) out.addByte(0);
  }
  text('fmt ');
  u32(16);
  u16(format);
  u16(channels);
  u32(sampleRate);
  u32(sampleRate * channels * bits ~/ 8);
  u16(channels * bits ~/ 8);
  u16(bits);
  text('data');
  u32(samples.length);
  out.add(samples);
  return out.toBytes();
}

void main() {
  group('settings', () {
    test('the defaults are the two models of decision B3a, in Spanish, at '
        'speaking pace', () {
      final settings = MicSettings.fromEnvironment(const {});
      expect(settings.recordedModel, 'gpt-transcribe');
      expect(settings.liveModel, 'gpt-live-transcribe');
      expect(settings.language, 'es');
      expect(settings.recordingsDir, 'secrets/mic_test');
      expect(settings.runRecorded, isTrue);
      expect(settings.runLive, isTrue);
      expect(settings.speakingPace, isTrue);
      expect(settings.commitEverySeconds, 0);
      expect(settings.liveUrl, contains('intent=transcription'));
      expect(settings.liveUrl, isNot(contains('model=')));
    });

    test('each can be changed from the terminal', () {
      final settings = MicSettings.fromEnvironment(const {
        'CHAT_MIC_RECORDED_MODEL': 'another-model',
        'CHAT_MIC_LIVE_MODEL': 'another-live-model',
        'CHAT_MIC_MODE': 'live',
        'CHAT_MIC_PACE': 'fast',
        'CHAT_MIC_COMMIT_EVERY_SECONDS': '5',
        'CHAT_MIC_DIR': 'elsewhere',
      });
      expect(settings.recordedModel, 'another-model');
      expect(settings.liveModel, 'another-live-model');
      expect(settings.runRecorded, isFalse);
      expect(settings.runLive, isTrue);
      expect(settings.speakingPace, isFalse);
      expect(settings.commitEverySeconds, 5);
      expect(settings.recordingsDir, 'elsewhere');
    });
  });

  group('sound files', () {
    test('a WAV file in the live format is read as it is', () {
      final sound = parseWav(_wav(List.filled(48000, 7)));
      expect(sound.sampleRate, 24000);
      expect(sound.channels, 1);
      expect(sound.bitsPerSample, 16);
      expect(sound.isLiveFormat, isTrue);
      expect(sound.samples.length, 48000);
      expect(sound.seconds, 1.0);
    });

    test('other parts of the file before the sound are stepped over', () {
      final sound = parseWav(_wav([1, 2, 3, 4], extraChunk: [9, 9, 9]));
      expect(sound.samples, [1, 2, 3, 4]);
    });

    test('a WAV file at another rate or in stereo is not the live '
        'format', () {
      expect(parseWav(_wav([0, 0], sampleRate: 44100)).isLiveFormat, isFalse);
      expect(parseWav(_wav([0, 0, 0, 0], channels: 2)).isLiveFormat, isFalse);
    });

    test('bytes that are not a plain WAV file are refused', () {
      expect(
        () => parseWav(Uint8List.fromList(utf8.encode('not a sound file'))),
        throwsFormatException,
      );
      expect(() => parseWav(_wav([0, 0], format: 85)), throwsFormatException);
      expect(() => parseWav(Uint8List(4)), throwsFormatException);
    });

    test('sound is cut into fifth-of-a-second pieces, nothing lost', () {
      final samples = Uint8List.fromList(
        List.generate(9600 * 2 + 100, (i) => i % 256),
      );
      final chunks = chunkSamples(samples);
      expect(chunks.map((c) => c.length), [9600, 9600, 100]);
      expect([for (final c in chunks) ...c], samples);
      expect(liveChunkBytes / liveBytesPerSecond, 0.2);
    });

    test('a stray odd byte at the end is dropped', () {
      final chunks = chunkSamples(Uint8List(7), chunkBytes: 4);
      expect(chunks.map((c) => c.length), [4, 2]);
      expect(chunkSamples(Uint8List(0)), isEmpty);
    });

    test('recordings are found in name order; hidden and other files are '
        'left out', () async {
      final dir = await Directory.systemTemp.createTemp('chat_mic_test_');
      addTearDown(() => dir.delete(recursive: true));
      for (final name in [
        'b.m4a',
        'a.WAV',
        '.DS_Store',
        'notes.txt',
        '.x.m4a',
      ]) {
        await File('${dir.path}/$name').writeAsBytes([0]);
      }
      expect(findRecordings(dir).map((f) => _baseName(f.path)), [
        'a.WAV',
        'b.m4a',
      ]);
      expect(findRecordings(Directory('${dir.path}/missing')), isEmpty);
    });

    test('other recordings are converted with the Mac\'s own tool to the '
        'live format', () {
      expect(afconvertCommand('in.m4a', 'out.wav'), [
        'afconvert',
        '-f',
        'WAVE',
        '-d',
        'LEI16@24000',
        '-c',
        '1',
        'in.m4a',
        'out.wav',
      ]);
    });

    test('a WAV file already in the live format needs no converting', () async {
      final dir = await Directory.systemTemp.createTemp('chat_mic_test_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/ready.wav');
      await file.writeAsBytes(_wav([1, 2, 3, 4]));
      final sound = await loadLiveSound(file);
      expect(sound.samples, [1, 2, 3, 4]);
    });
  });

  group('recorded speech', () {
    test('the request carries the model, the language and the recording, '
        'and never a key', () {
      final body = recordedRequestBody(
        boundary: 'B',
        model: 'gpt-transcribe',
        language: 'es',
        fileName: 'uno.m4a',
        fileBytes: [65, 66, 67],
      );
      final text = latin1.decode(body);
      expect(text, contains('name="model"\r\n\r\ngpt-transcribe\r\n'));
      expect(text, contains('name="language"\r\n\r\nes\r\n'));
      expect(text, contains('name="response_format"\r\n\r\njson\r\n'));
      expect(text, contains('name="file"; filename="uno.m4a"'));
      expect(text, contains('\r\n\r\nABC\r\n--B--\r\n'));
      expect(text, isNot(contains('Bearer')));
    });

    test('the words are read from the reply', () {
      expect(
        parseRecordedReply(200, '{"text":" Hoy hice pan. "}'),
        'Hoy hice pan.',
      );
    });

    test('an error is reported in the service\'s own words', () {
      expect(
        () => parseRecordedReply(
          404,
          '{"error":{"message":"The model does not exist"}}',
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('404'), contains('The model does not exist')),
          ),
        ),
      );
      expect(
        () => parseRecordedReply(200, '{"other":1}'),
        throwsFormatException,
      );
      expect(() => parseRecordedReply(500, 'not json'), throwsFormatException);
    });
  });

  group('live speech: what is sent', () {
    test('the session asks for transcription only, in Spanish, with turn '
        'detection off', () {
      final update = liveSessionUpdate(
        model: 'gpt-live-transcribe',
        language: 'es',
      );
      expect(update['type'], 'session.update');
      final session = update['session']! as Map;
      expect(session['type'], 'transcription');
      final input = (session['audio'] as Map)['input'] as Map;
      expect(input['format'], {'type': 'audio/pcm', 'rate': 24000});
      expect(input['transcription'], {
        'model': 'gpt-live-transcribe',
        'language': 'es',
      });
      // Present and null: a pause must never end the listening.
      expect(input.containsKey('turn_detection'), isTrue);
      expect(input['turn_detection'], isNull);
      expect(jsonEncode(update), contains('"turn_detection":null'));
    });

    test('sound goes as text-safe pieces, and the end is marked', () {
      final append = liveAppend(Uint8List.fromList([1, 2, 3, 4]));
      expect(append['type'], 'input_audio_buffer.append');
      expect(base64Decode(append['audio']! as String), [1, 2, 3, 4]);
      expect(liveCommit, {'type': 'input_audio_buffer.commit'});
    });

    test('marking the audio complete every few seconds counts in '
        'pieces', () {
      expect(chunksPerCommit(0), 0);
      expect(chunksPerCommit(5), 25);
      expect(chunksPerCommit(0.05), 1);
    });
  });

  group('live speech: what comes back', () {
    Map<String, Object?> delta(String item, String text) => {
      'type': 'conversation.item.input_audio_transcription.delta',
      'item_id': item,
      'delta': text,
    };
    Map<String, Object?> completed(String item, String text) => {
      'type': 'conversation.item.input_audio_transcription.completed',
      'item_id': item,
      'transcript': text,
    };

    test('pieces build the words as they come', () {
      final transcript = LiveTranscript()
        ..add(delta('a', 'Hoy '), atSeconds: 1, beforeFirstCommit: true)
        ..add(delta('a', 'hice pan'), atSeconds: 2, beforeFirstCommit: true);
      expect(transcript.text, 'Hoy hice pan');
      expect(transcript.arrivals, hasLength(2));
      expect(transcript.wordsCameBeforeFirstCommit, isTrue);
      expect(transcript.hasFinishedText, isFalse);
    });

    test('the finished text replaces the pieces of its stretch, and '
        'stretches stay in the order they were heard', () {
      final transcript = LiveTranscript()
        ..add(delta('a', 'Hoy ise'))
        ..add(delta('b', 'y luego'))
        ..add(completed('b', 'Y luego salí.'))
        ..add(completed('a', 'Hoy hice pan.'));
      expect(transcript.text, 'Hoy hice pan. Y luego salí.');
      expect(transcript.finishedCount, 2);
      // The finished texts are not new arrivals: pieces had come first.
      expect(transcript.arrivals, hasLength(2));
    });

    test('finished text with no pieces before it counts as arriving '
        'then, after the audio was marked complete', () {
      final transcript = LiveTranscript()
        ..add(completed('a', 'Hoy hice pan.'), atSeconds: 31);
      expect(transcript.text, 'Hoy hice pan.');
      expect(transcript.arrivals.single.atSeconds, 31);
      expect(transcript.wordsCameBeforeFirstCommit, isFalse);
    });

    test('the longest wait between pieces is measured', () {
      final transcript = LiveTranscript()
        ..add(delta('a', 'uno '), atSeconds: 1)
        ..add(delta('a', 'dos '), atSeconds: 2)
        ..add(delta('a', 'tres'), atSeconds: 11.5);
      expect(transcript.longestWaitSeconds, 9.5);
      expect(LiveTranscript().longestWaitSeconds, 0);
    });

    test('errors are kept in the service\'s own words, and every kind of '
        'message is counted', () {
      final transcript = LiveTranscript()
        ..add({
          'type': 'error',
          'error': {'message': 'Unknown parameter'},
        })
        ..add({
          'type': 'conversation.item.input_audio_transcription.failed',
          'item_id': 'a',
          'error': {'message': 'Audio too short'},
        })
        ..add({'type': 'session.updated'})
        ..add(delta('a', 'hola'));
      expect(transcript.errors, [
        'error: Unknown parameter',
        'conversation.item.input_audio_transcription.failed: Audio too short',
      ]);
      expect(transcript.eventCounts['session.updated'], 1);
      expect(transcript.eventCounts['error'], 1);
      expect(transcript.text, 'hola');
    });
  });

  group('the report', () {
    LiveTranscript heard({required bool early}) => LiveTranscript()
      ..add(
        {
          'type': 'conversation.item.input_audio_transcription.delta',
          'item_id': 'a',
          'delta': 'Hoy hice pan',
        },
        atSeconds: early ? 2 : 31,
        soundSentSeconds: early ? 2 : 30,
        beforeFirstCommit: early,
      );

    test('shows both results for each recording and says the words '
        'appeared while speaking', () {
      final report = renderReport(
        settings: const MicSettings(),
        generatedAt: DateTime.utc(2026, 11, 30, 21),
        results: [
          RecordingResult(
            name: 'pausas.m4a',
            recorded: const RecordedResult(text: 'Hoy hice pan.', seconds: 1.2),
            live: LiveResult(
              transcript: heard(early: true),
              soundSeconds: 30,
              secondsAfterEnd: 0.8,
              commits: 1,
            ),
          ),
        ],
      );
      expect(report, contains('## pausas.m4a'));
      expect(report, contains('`gpt-transcribe`'));
      expect(report, contains('`gpt-live-transcribe`'));
      expect(report, contains('> Hoy hice pan.'));
      expect(report, contains('> Hoy hice pan\n'));
      expect(report, contains('Yes: in every live run'));
      expect(report, contains('Recording length: 30.0 s'));
      expect(report, isNot(contains('sk-')));
    });

    test('says so plainly when words came only at the end, and suggests '
        'the next thing to try', () {
      final report = renderReport(
        settings: const MicSettings(),
        generatedAt: DateTime.utc(2026, 11, 30, 21),
        results: [
          RecordingResult(
            name: 'uno.m4a',
            live: LiveResult(transcript: heard(early: false), commits: 1),
          ),
        ],
      );
      expect(report, contains('No: in no live run'));
      expect(report, contains('CHAT_MIC_COMMIT_EVERY_SECONDS=5'));
    });

    test('a failure is reported, not hidden', () {
      final report = renderReport(
        settings: const MicSettings(),
        generatedAt: DateTime.utc(2026, 11, 30, 21),
        results: [
          RecordingResult(
            name: 'uno.m4a',
            recorded: const RecordedResult(error: 'The service answered 404'),
            live: LiveResult(
              transcript: LiveTranscript(),
              error: 'Could not connect to the live service',
            ),
          ),
        ],
      );
      expect(report, contains('It failed: The service answered 404'));
      expect(report, contains('It stopped early: Could not connect'));
      expect(report, contains('(no words)'));
    });

    test('with no recordings it says where to put them', () {
      final report = renderReport(
        settings: const MicSettings(),
        generatedAt: DateTime.utc(2026, 11, 30, 21),
        results: const [],
      );
      expect(
        report,
        contains('No recordings were found in `secrets/mic_test`'),
      );
    });
  });

  test(
    'live: transcribe Andrew\'s recordings with both models',
    tags: 'live',
    () async {
      final env = Platform.environment;
      if (env['CHAT_MIC_LIVE'] != 'true') {
        // ignore: avoid_print
        print('Skipping the live run. Set CHAT_MIC_LIVE=true to opt in.');
        return;
      }
      final apiKey = openAiApiKeyFor(env);
      if (apiKey.isEmpty) fail(noApiKeyMessage);

      final settings = MicSettings.fromEnvironment(env);
      final recordings = findRecordings(Directory(settings.recordingsDir));
      final results = <RecordingResult>[];
      for (final recording in recordings) {
        final name = _baseName(recording.path);
        // ignore: avoid_print
        print('\n=== $name ===');
        RecordedResult? recorded;
        if (settings.runRecorded) {
          recorded = await runRecorded(
            recording,
            apiKey: apiKey,
            settings: settings,
          );
          // ignore: avoid_print
          print(
            'Recorded (${settings.recordedModel}): '
            '${recorded.error ?? recorded.text}',
          );
        }
        LiveResult? live;
        if (settings.runLive) {
          // ignore: avoid_print
          print(
            'Live (${settings.liveModel}): playing the recording'
            '${settings.speakingPace ? ' at speaking pace; this takes as long as the recording' : ''}…',
          );
          live = await runLive(recording, apiKey: apiKey, settings: settings);
          // ignore: avoid_print
          print(
            'Live (${settings.liveModel}): ${live.transcript.text}'
            '${live.error == null ? '' : '\n  Stopped early: ${live.error}'}',
          );
        }
        results.add(
          RecordingResult(name: name, recorded: recorded, live: live),
        );
      }

      final report = renderReport(
        settings: settings,
        results: results,
        generatedAt: DateTime.now(),
      );
      final output = File(settings.outputPath);
      await output.parent.create(recursive: true);
      await output.writeAsString(report);
      // ignore: avoid_print
      print('\nReport written to ${settings.outputPath}');
      if (recordings.isEmpty) {
        fail('No recordings were found in ${settings.recordingsDir}.');
      }
    },
  );
}
