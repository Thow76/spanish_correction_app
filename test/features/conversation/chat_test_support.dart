import 'dart:convert';

import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_repository.dart';
import 'package:spanish_correction_app/features/conversation/application/live_speech.dart';
import 'package:spanish_correction_app/features/conversation/data/partner_client.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/corrections/data/openai_chat_completions_client.dart';

/// A chat store held in memory, with the same rules as the one on the
/// phone: five chats, the one longest without a change goes first, and a
/// chat the learner has not written in is not stored.
class InMemoryChatRepository implements ChatRepository {
  final List<Chat> chats = [];
  final List<DeletedChatSummary> deleted = [];

  /// Set to make the next save fail, as a full or broken phone would.
  bool failNextSave = false;

  @override
  Future<List<Chat>> getChats({Language? language}) async => [
    for (final chat in chats)
      if (language == null || chat.language == language) chat,
  ];

  @override
  Future<Chat?> getChat(String id) async {
    for (final chat in chats) {
      if (chat.id == id) return chat;
    }
    return null;
  }

  @override
  Future<ChatSaveResult> saveChat(Chat chat) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('The chat could not be stored.');
    }
    if (!chat.hasLearnerTurn) {
      return const ChatSaveResult(stored: false);
    }
    chats
      ..removeWhere((stored) => stored.id == chat.id)
      ..add(chat)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final removed = <Chat>[];
    while (chats.length > ChatRepository.maxChats) {
      final oldest = chats.removeLast();
      removed.add(oldest);
      deleted.insert(
        0,
        DeletedChatSummary.of(oldest, deletedAt: chat.updatedAt),
      );
    }
    return ChatSaveResult(stored: true, removed: removed);
  }

  @override
  Future<List<DeletedChatSummary>> getDeletedChatSummaries({
    Language? language,
  }) async => List.of(deleted);

  @override
  Future<void> setDeletedChatSummary(String chatId, String summary) async {
    for (var i = 0; i < deleted.length; i++) {
      if (deleted[i].chatId == chatId) {
        deleted[i] = deleted[i].withSummary(summary);
      }
    }
  }

  @override
  Future<void> clear() async {
    chats.clear();
    deleted.clear();
  }
}

/// A pretend partner. It answers each reply with the next line of
/// [replies] (or "Respuesta N" when they run out), and writes [title] and
/// [summary] when asked for a title or a summary. Nothing leaves the test.
class FakePartner {
  FakePartner({
    List<String> replies = const [],
    this.title = 'El pan casero',
    this.summary = 'They talked about baking bread.',
  }) : _replies = List.of(replies);

  final List<String> _replies;
  String title;
  String summary;

  /// Set to make replies fail, as with no connection.
  bool replyFails = false;

  /// Set to make titles and summaries fail.
  bool labelFails = false;

  /// What the learner's side of each reply call held, newest call last.
  final List<List<ChatCompletionsMessage>> replyCalls = [];
  int labelCalls = 0;

  late final PartnerClient client = PartnerClient(call: _call);

  Future<String> _call({
    required String model,
    required String systemPrompt,
    required List<ChatCompletionsMessage> messages,
    String stageLabel = 'unspecified',
    Map<String, Object?>? responseFormat,
  }) async {
    if (stageLabel == 'partner_title_summary') {
      labelCalls++;
      if (labelFails) throw StateError('No connection.');
      return jsonEncode({'title': title, 'summary': summary});
    }
    if (replyFails) throw StateError('No connection.');
    replyCalls.add(messages);
    return _replies.isEmpty
        ? 'Respuesta ${replyCalls.length}'
        : _replies.removeAt(0);
  }
}

/// Pretend speech recognition. A test says what is heard with [hear] and
/// ends the listening with [phoneStops].
class FakeLiveSpeech implements LiveSpeech {
  /// False makes [start] fail, as when the microphone is not allowed.
  bool available = true;

  bool listening = false;
  Language? language;
  int starts = 0;
  int stops = 0;

  void Function(String words)? _onWords;
  void Function()? _onStopped;

  @override
  Future<bool> start({
    required Language language,
    required void Function(String words) onWords,
    required void Function() onStopped,
  }) async {
    if (!available) return false;
    starts++;
    this.language = language;
    _onWords = onWords;
    _onStopped = onStopped;
    listening = true;
    return true;
  }

  @override
  Future<void> stop() async {
    if (!listening) return;
    stops++;
    listening = false;
    _onStopped?.call();
  }

  /// Everything heard since listening started.
  void hear(String words) => _onWords?.call(words);

  /// The phone ends the listening by itself, after a silence.
  void phoneStops() {
    listening = false;
    _onStopped?.call();
  }
}
