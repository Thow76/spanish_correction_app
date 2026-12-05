import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_repository.dart';
import 'package:spanish_correction_app/features/conversation/application/greeting_notifications.dart';
import 'package:spanish_correction_app/features/conversation/application/live_speech.dart';
import 'package:spanish_correction_app/features/conversation/application/mic_recorder.dart';
import 'package:spanish_correction_app/features/conversation/application/streamed_speech.dart';
import 'package:spanish_correction_app/features/conversation/data/partner_client.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/conversation/domain/greeting_plan.dart';
import 'package:spanish_correction_app/features/corrections/data/openai_chat_completions_client.dart';

/// A chat store held in memory, with the same rules as the one on the
/// phone: five chats, the one longest without a change goes first, and a
/// chat the learner has not written in is not stored.
class InMemoryChatRepository implements ChatRepository {
  final List<Chat> chats = [];
  final List<DeletedChatSummary> deleted = [];

  /// The partner's greeting waiting for an answer (step 5.3).
  Chat? greeting;

  /// When the greeting times were last dealt with (step 5.3).
  DateTime? greetingsHandledUntil;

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
    var saved = chat;
    for (final stored in chats) {
      if (stored.id == chat.id &&
          stored.checkedTurnCount > chat.checkedTurnCount) {
        saved = chat.copyWith(checkedTurnCount: stored.checkedTurnCount);
      }
    }
    chats
      ..removeWhere((stored) => stored.id == chat.id)
      ..add(saved)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (greeting?.id == chat.id) {
      greeting = null;
    }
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
  Future<void> markChecked(String chatId, int turnCount) async {
    for (var i = 0; i < chats.length; i++) {
      if (chats[i].id == chatId && turnCount > chats[i].checkedTurnCount) {
        chats[i] = chats[i].copyWith(checkedTurnCount: turnCount);
      }
    }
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
  Future<Chat?> getWaitingGreeting() async => greeting;

  @override
  Future<void> setWaitingGreeting(Chat? greeting) async {
    this.greeting = greeting;
  }

  @override
  Future<DateTime?> getGreetingsHandledUntil() async => greetingsHandledUntil;

  @override
  Future<void> setGreetingsHandledUntil(DateTime when) async {
    greetingsHandledUntil = when;
  }

  @override
  Future<void> clear() async {
    chats.clear();
    deleted.clear();
    greeting = null;
    greetingsHandledUntil = null;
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

  /// What the partner answers when asked for a greeting's opener (step
  /// 5.3): its kind and its message.
  String openerKind = 'check_in';
  String opener = '¡Buenas tardes! ¿Qué tal tu día?';

  /// Set to make openers fail, as with no connection.
  bool openerFails = false;

  /// Holds each opener call until the test completes it, so "Writing…" can
  /// be seen. Null answers at once.
  Completer<void>? holdOpener;

  /// What each opener call was told, newest call last.
  final List<String> openerRequests = [];

  /// What the learner's side of each reply call held, newest call last.
  final List<List<ChatCompletionsMessage>> replyCalls = [];

  /// The instructions each reply call was given, newest call last.
  final List<String> replyPrompts = [];
  int labelCalls = 0;

  late final PartnerClient client = PartnerClient(call: _call);

  Future<String> _call({
    required String model,
    required String systemPrompt,
    required List<ChatCompletionsMessage> messages,
    String stageLabel = 'unspecified',
    Map<String, Object?>? responseFormat,
  }) async {
    if (stageLabel == 'partner_opener') {
      openerRequests.add(messages.single.content);
      await holdOpener?.future;
      if (openerFails) throw StateError('No connection.');
      return jsonEncode({'kind': openerKind, 'opener': opener});
    }
    if (stageLabel == 'partner_title_summary') {
      labelCalls++;
      if (labelFails) throw StateError('No connection.');
      return jsonEncode({'title': title, 'summary': summary});
    }
    if (replyFails) throw StateError('No connection.');
    replyCalls.add(messages);
    replyPrompts.add(systemPrompt);
    return _replies.isEmpty
        ? 'Respuesta ${replyCalls.length}'
        : _replies.removeAt(0);
  }
}

/// A pretend chat microphone. A test says what is heard with [hear] and
/// ends the listening with [ends]. The learner's own stop ends it at once,
/// unless [holdStop] is set, in which case the test ends it with [ends],
/// as when the last words are still on their way.
class FakeLiveSpeech implements LiveSpeech {
  /// False makes [start] fail, as when the microphone is not allowed.
  bool available = true;

  /// True keeps the listening open after the learner's stop until [ends].
  bool holdStop = false;

  bool listening = false;
  Language? language;
  int starts = 0;
  int stops = 0;

  void Function(String words)? _onWords;
  void Function(String? problem)? _onStopped;

  @override
  Future<bool> start({
    required Language language,
    required void Function(String words) onWords,
    required void Function(String? problem) onStopped,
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
    if (holdStop) return;
    ends();
  }

  /// Everything heard since listening started. Can be called at any time,
  /// even after the end, as a late message from the service would be.
  void hear(String words) => _onWords?.call(words);

  /// The listening is over, with [problem] as the line for the learner
  /// when something went wrong.
  void ends({String? problem}) {
    listening = false;
    _onStopped?.call(problem);
  }

  /// The listening ends by itself.
  void phoneStops() => ends();
}

/// A pretend microphone. A test feeds it sound with [feed].
class FakeMicRecorder implements MicRecorder {
  FakeMicRecorder({this.allowed = true});

  /// False is the learner not having allowed the microphone.
  bool allowed;

  /// Set to make starting fail.
  bool startFails = false;

  String? filePath;
  bool recording = false;
  bool disposed = false;
  int stops = 0;
  StreamController<Uint8List>? _sound;

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  Future<void> startToFile(String path) async {
    if (startFails) throw StateError('The microphone is busy.');
    filePath = path;
    recording = true;
  }

  @override
  Future<Stream<Uint8List>> startStream() async {
    if (startFails) throw StateError('The microphone is busy.');
    recording = true;
    return (_sound = StreamController<Uint8List>()).stream;
  }

  /// A piece of captured sound.
  void feed(List<int> bytes) => _sound?.add(Uint8List.fromList(bytes));

  @override
  Future<String?> stop() async {
    stops++;
    recording = false;
    await _sound?.close();
    return filePath;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

/// A pretend connection to the live speech service. A test sends messages
/// from the service with [serviceSends] and breaks it with [drop].
class FakeLiveChannel implements LiveSpeechChannel {
  final _messages = StreamController<String>();

  /// Everything the app sent, decoded.
  final List<Map<String, Object?>> sent = [];
  bool closed = false;

  @override
  Stream<String> get messages => _messages.stream;

  @override
  void send(String message) =>
      sent.add(jsonDecode(message) as Map<String, Object?>);

  @override
  Future<void> close() async {
    closed = true;
    if (!_messages.isClosed) await _messages.close();
  }

  /// The kinds of message the app sent, in order.
  List<String> get sentTypes => [for (final m in sent) m['type']! as String];

  void serviceSends(Map<String, Object?> message) =>
      _messages.add(jsonEncode(message));

  /// A piece of text for the stretch [item].
  void piece(String text, {String item = 'a'}) => serviceSends({
    'type': 'conversation.item.input_audio_transcription.delta',
    'item_id': item,
    'delta': text,
  });

  /// The finished text of the stretch [item].
  void finished(String text, {String item = 'a'}) => serviceSends({
    'type': 'conversation.item.input_audio_transcription.completed',
    'item_id': item,
    'transcript': text,
  });

  /// The connection drops.
  void drop() => _messages.addError(StateError('Connection lost.'));

  /// The service closes the connection.
  void serviceCloses() => _messages.close();
}

/// A pretend phone for the greeting notifications (build step 5.2): it
/// keeps what is waiting to be shown and counts how often permission was
/// asked.
class PretendGreetingNotifier implements GreetingNotifier {
  /// The notifications waiting to be shown, by their number.
  final Map<int, PlannedGreeting> waiting = {};

  /// What the learner answers, and what the phone's settings say.
  bool allowed = true;

  /// Makes every call fail, as a phone without the notifications part would.
  bool broken = false;

  int timesAsked = 0;

  void _check() {
    if (broken) {
      throw StateError('No notifications on this phone');
    }
  }

  @override
  Future<bool> askPermission() async {
    _check();
    timesAsked++;
    return allowed;
  }

  @override
  Future<bool> isAllowed() async {
    _check();
    return allowed;
  }

  @override
  Future<void> schedule(PlannedGreeting greeting) async {
    _check();
    waiting[greeting.id] = greeting;
  }

  @override
  Future<void> cancel(int id) async {
    _check();
    waiting.remove(id);
  }

  /// Whether a tap on a greeting is what opened the app (step 5.3).
  bool openedByGreetingTap = false;

  void Function()? _onGreetingTap;

  @override
  Future<bool> openedByGreeting() async {
    _check();
    return openedByGreetingTap;
  }

  @override
  void listenForGreetingTaps(void Function() onTap) {
    _onGreetingTap = onTap;
  }

  /// The learner taps a greeting while the app is running.
  void tapGreeting() => _onGreetingTap?.call();
}
