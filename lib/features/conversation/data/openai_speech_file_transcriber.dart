import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../../core/enums/language.dart';
import '../domain/chat_speech_prompt.dart';

/// Thrown when a recording could not be written out.
class SpeechFileTranscriptionException implements Exception {
  const SpeechFileTranscriptionException(this.message);

  final String message;

  @override
  String toString() => 'SpeechFileTranscriptionException: $message';
}

/// Writes out the words of a finished recording with OpenAI's
/// recorded-speech model (decision B3a; build step 3.4b). The model name
/// is one setting, `AppConfig.openAiChatRecordedSpeechModel`.
///
/// One call per recording, with no re-runs. Used by the chat microphone
/// only; the Check a phrase page keeps its own service for now.
class OpenAiSpeechFileTranscriber {
  OpenAiSpeechFileTranscriber({
    required String apiKey,
    required this.model,
    HttpClient? httpClient,
  }) : _apiKey = apiKey.trim(),
       _httpClient = httpClient ?? HttpClient();

  final String _apiKey;
  final HttpClient _httpClient;

  /// The recorded-speech model.
  final String model;

  Future<String> transcribe(String audioPath, Language language) async {
    if (_apiKey.isEmpty) {
      throw const SpeechFileTranscriptionException('No OpenAI key is set.');
    }
    final file = File(audioPath);
    final boundary = 'corregir-chat-mic-${Random().nextInt(1 << 32)}';
    final body = speechFileRequestBody(
      boundary: boundary,
      model: model,
      languageCode: language == Language.portuguese ? 'pt' : 'es',
      prompt: chatSpeechPrompt(language),
      fileName: audioPath.split(Platform.pathSeparator).last,
      fileBytes: await file.readAsBytes(),
    );
    final request = await _httpClient
        .postUrl(Uri.https('api.openai.com', '/v1/audio/transcriptions'))
        .timeout(const Duration(seconds: 15));
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $_apiKey')
      ..set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
    request.contentLength = body.length;
    request.add(body);
    // A long message takes longer to write out, so the wait is generous.
    final response = await request.close().timeout(const Duration(minutes: 3));
    final text = await utf8.decodeStream(response);
    return parseSpeechFileReply(response.statusCode, text);
  }
}

/// The body of the request that sends a whole recording to be written out.
List<int> speechFileRequestBody({
  required String boundary,
  required String model,
  required String languageCode,
  required String prompt,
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
  field('language', languageCode);
  field('prompt', prompt);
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

/// Reads the words out of the service's reply. Throws
/// [SpeechFileTranscriptionException] when the reply is an error or holds
/// no text field.
String parseSpeechFileReply(int status, String body) {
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
    throw SpeechFileTranscriptionException(
      'The service answered $status${message == null ? '' : ': $message'}',
    );
  }
  if (decoded is! Map || decoded['text'] is! String) {
    throw const SpeechFileTranscriptionException('The reply has no text.');
  }
  return (decoded['text'] as String).trim();
}
