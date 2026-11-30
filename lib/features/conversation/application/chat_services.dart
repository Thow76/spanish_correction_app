import '../data/partner_client.dart';
import 'chat_repository.dart';
import 'live_speech.dart';

/// The three things a chat needs (build step 3.4): where chats are kept,
/// the partner who replies, and the phone's speech recognition. Handed to
/// Home and the chat view together.
class ChatServices {
  const ChatServices({
    required this.repository,
    required this.partner,
    required this.speech,
    this.now = DateTime.now,
  });

  final ChatRepository repository;
  final PartnerClient partner;
  final LiveSpeech speech;

  /// The clock. Tests give a fixed one.
  final DateTime Function() now;
}
