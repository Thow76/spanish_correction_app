import 'dart:io';

import '../application/streamed_speech.dart';

/// Where OpenAI's live speech service is reached for transcription only.
/// The model is named in the session's first message, not here.
const openAiLiveSpeechUrl =
    'wss://api.openai.com/v1/realtime?intent=transcription';

/// A connection to OpenAI's live speech service (decision B3a; build step
/// 3.4b), kept open for as long as the learner speaks.
class OpenAiLiveSpeechChannel implements LiveSpeechChannel {
  OpenAiLiveSpeechChannel._(this._socket);

  /// Opens a connection with [apiKey]. Throws when it cannot.
  static Future<OpenAiLiveSpeechChannel> connect({
    required String apiKey,
    String url = openAiLiveSpeechUrl,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const SocketException('No OpenAI key is set.');
    }
    final socket = await WebSocket.connect(
      url,
      headers: {'Authorization': 'Bearer ${apiKey.trim()}'},
    ).timeout(const Duration(seconds: 15));
    return OpenAiLiveSpeechChannel._(socket);
  }

  final WebSocket _socket;

  @override
  Stream<String> get messages =>
      _socket.where((message) => message is String).cast<String>();

  @override
  void send(String message) => _socket.add(message);

  @override
  Future<void> close() => _socket.close();
}
