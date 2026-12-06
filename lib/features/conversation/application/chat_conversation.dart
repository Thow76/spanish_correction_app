import '../../../core/enums/language.dart';
import '../../../core/services/prompts/partner_prompt.dart';
import '../../corrections/domain/correction_input_mode.dart';
import '../../corrections/domain/correction_response.dart';
import '../data/partner_client.dart';
import '../domain/chat.dart';
import 'chat_repository.dart';
import 'sitting_check.dart';

/// What happens in a chat when the learner sends a message (build step
/// 3.4): the message is stored, the partner replies, the chat gets its
/// title from the first exchange, and a chat pushed off Home by a sixth
/// gets its short summary (decision B3). It also brings a chat to its end
/// at the size limit (decisions B3 and E1, build step 3.5).
///
/// No screen code. Each step returns the chat as it now stands, already
/// stored. The partner sees only the chat it is given.
class ChatConversation {
  ChatConversation({
    required ChatRepository repository,
    required PartnerClient partner,
    SittingCheck? sittingCheck,
    DateTime Function() now = DateTime.now,
  }) : _repository = repository,
       _partner = partner,
       _sittingCheck = sittingCheck,
       _now = now;

  final ChatRepository _repository;
  final PartnerClient _partner;

  /// The check after each sitting (build step 4.1), or null where chats
  /// are not checked.
  final SittingCheck? _sittingCheck;
  final DateTime Function() _now;

  /// The summaries still being written for chats that were pushed off
  /// Home. Tests wait for it; the app does not.
  Future<void> summaries = Future<void>.value();

  /// An empty chat for the learner to start. It is not stored until they
  /// send something.
  Chat newChat(Language language) {
    final now = _now();
    return Chat.startedByLearner(
      id: 'chat-${now.microsecondsSinceEpoch}',
      language: language,
      now: now,
    );
  }

  /// Adds the learner's message to [chat] and stores the chat.
  ///
  /// If this is a sixth chat, the oldest is deleted without asking. In the
  /// background, any of its messages not yet checked go through the check
  /// after a sitting (its History card stays), and the partner is asked
  /// for its summary.
  Future<Chat> addLearnerMessage(
    Chat chat,
    String text, {
    required CorrectionInputMode input,
  }) async {
    if (chat.hasEnded) {
      throw StateError('Nothing more can be sent in a chat that has ended.');
    }
    final next = chat.withTurn(
      ChatTurn.learner(text: text.trim(), sentAt: _now(), input: input),
    );
    final result = await _repository.saveChat(next);
    if (result.removed.isNotEmpty) {
      for (final gone in result.removed) {
        _sittingCheck?.run(gone);
      }
      summaries = _summarise(result.removed);
    }
    return next;
  }

  /// Whether [chat] is waiting for the partner: its newest message is the
  /// learner's.
  static bool awaitsReply(Chat chat) => chat.lastTurn?.isLearner ?? false;

  /// Whether [chat] has reached its size limit: all its characters, the
  /// learner's and the partner's together, add up to
  /// [chatSizeLimitCharacters] or more (decision E1).
  static bool atSizeLimit(Chat chat) =>
      chat.characterCount >= chatSizeLimitCharacters;

  /// Whether [chat] is nearing its size limit: at
  /// [chatWindDownCharacters] or more, but short of the limit.
  static bool nearingEnd(Chat chat) =>
      chat.characterCount >= chatWindDownCharacters && !atSizeLimit(chat);

  /// Asks the partner to reply to the learner's newest message, adds the
  /// reply to [chat] and stores the chat.
  ///
  /// Before the reply is asked for, the characters in the whole chat are
  /// added up. At the size limit the partner is asked to sign off instead,
  /// and the chat comes back ended: nothing more can be sent in it. From
  /// [chatWindDownCharacters] up to the limit the partner is told the chat
  /// is nearing its end. Short of the limit, the partner client itself says the soft goodbye at the
  /// learner's tenth message and asks nothing after it.
  ///
  /// Throws when no reply could be had (no connection, no key, the service
  /// failed). The chat is then unchanged, with the learner's message still
  /// stored, and this can be called again.
  Future<Chat> addPartnerReply(Chat chat) async {
    final signingOff = atSizeLimit(chat);
    final reply = await _partner.reply(
      messagesOf(chat),
      atSizeLimit: signingOff,
      nearingEnd: nearingEnd(chat),
    );
    if (reply.isEmpty) {
      throw const FormatException('The partner sent an empty reply.');
    }
    final now = _now();
    var next = chat.withTurn(ChatTurn.partner(text: reply, sentAt: now));
    if (signingOff) {
      next = next.ended(now: now);
    }
    await _repository.saveChat(next);
    return next;
  }

  /// Starts the check after a sitting if the partner's newest reply in
  /// [chat] ended one: the soft goodbye, or the sign-off at the size
  /// limit. The chat does not wait for it.
  ///
  /// Gives back what the check will find, for the strip in the chat view
  /// (build step 4.2), or null when no check was started. The result is
  /// itself null when there was nothing new to check or the check could
  /// not be made; it never throws.
  Future<CorrectionResponse?>? checkIfSittingEnded(Chat chat) {
    if (SittingCheck.replyEndsSitting(chat)) {
      return _sittingCheck?.run(chat);
    }
    return null;
  }

  /// The learner has left [chat], which ends a sitting: starts the check
  /// of anything not yet checked. Nothing waits for it.
  void learnerLeft(Chat chat) {
    if (chat.hasLearnerTurn) {
      _sittingCheck?.run(chat);
    }
  }

  /// Gives [chat] its title, written by the partner from the first
  /// exchange, if it has none yet and the partner has replied.
  ///
  /// A title that cannot be had is not an error: the chat is returned as
  /// it was, and the next exchange tries again.
  Future<Chat> addTitleIfMissing(Chat chat) async {
    if (chat.title.trim().isNotEmpty ||
        !chat.hasLearnerTurn ||
        awaitsReply(chat)) {
      return chat;
    }
    try {
      final title = await _partner.writeTitle(messagesOf(chat));
      if (title.trim().isEmpty) {
        return chat;
      }
      final next = chat.withTitle(title);
      await _repository.saveChat(next);
      return next;
    } catch (_) {
      return chat;
    }
  }

  /// [chat] as the partner client reads it.
  static List<PartnerMessage> messagesOf(Chat chat) => [
    for (final turn in chat.turns)
      turn.isLearner
          ? PartnerMessage.learner(turn.text)
          : PartnerMessage.partner(turn.text),
  ];

  /// Asks the partner for a short summary of each deleted chat. One that
  /// cannot be had stays empty, as the store allows.
  Future<void> _summarise(List<Chat> removed) async {
    for (final chat in removed) {
      try {
        final summary = await _partner.writeSummary(messagesOf(chat));
        await _repository.setDeletedChatSummary(chat.id, summary);
      } catch (_) {
        // Left empty.
      }
    }
  }
}
