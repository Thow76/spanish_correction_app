import '../data/partner_client.dart';
import 'chat_repository.dart';
import 'greeting_opener.dart';
import 'live_speech.dart';
import 'sitting_check.dart';

/// What a chat needs (build steps 3.4 and 4.1): where chats are kept, the
/// partner who replies, the chat microphone, and the check after each
/// sitting. Handed to Home and the chat view together.
class ChatServices {
  const ChatServices({
    required this.repository,
    required this.partner,
    required this.speech,
    this.sittingCheck,
    this.greetings,
    this.now = DateTime.now,
  });

  final ChatRepository repository;
  final PartnerClient partner;
  final LiveSpeech speech;

  /// The check after each sitting (build step 4.1), or null where chats
  /// are not checked, as in most tests.
  final SittingCheck? sittingCheck;

  /// The partner's greeting chats (build step 5.3), or null where there
  /// are none, as in most tests.
  final GreetingOpener? greetings;

  /// The clock. Tests give a fixed one.
  final DateTime Function() now;
}
