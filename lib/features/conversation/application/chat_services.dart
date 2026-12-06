import 'package:flutter/widgets.dart' show BuildContext;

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
    this.openFeedback,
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

  /// Opens the History card of the chat with the given id, for See on the
  /// strip (build step 4.2); it finishes when the learner comes back to
  /// the chat. Null where History cannot be opened from a chat, as in most
  /// tests: the strip then has no See.
  final OpenChatFeedback? openFeedback;

  /// The clock. Tests give a fixed one.
  final DateTime Function() now;

  /// These services with [open] as the way to a chat's History card.
  ChatServices withFeedback(OpenChatFeedback open) => ChatServices(
    repository: repository,
    partner: partner,
    speech: speech,
    sittingCheck: sittingCheck,
    greetings: greetings,
    openFeedback: open,
    now: now,
  );
}

/// Opens the History card of the chat with [chatId] on top of the chat,
/// and finishes when the learner goes back to the chat.
typedef OpenChatFeedback =
    Future<void> Function(BuildContext context, String chatId);
