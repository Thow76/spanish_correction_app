import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_conversation.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_services.dart';
import 'package:spanish_correction_app/features/conversation/application/sitting_check.dart';
import 'package:spanish_correction_app/features/conversation/data/file_chat_repository.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/conversation/domain/sitting_text.dart';
import 'package:spanish_correction_app/features/conversation/presentation/chat_screen.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_repository_controller.dart';
import 'package:spanish_correction_app/features/corrections/data/file_correction_repository.dart';
import 'package:spanish_correction_app/features/corrections/data/suggestion_client.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_input_mode.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_item.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_response.dart';
import 'package:spanish_correction_app/features/corrections/domain/error_category.dart';
import 'package:spanish_correction_app/features/history/domain/correction_submission.dart';

import '../../navigation/in_memory_correction_repository.dart';
import '../chat_test_support.dart';

// Build step 4.1: the check after each sitting. These run against the real
// chat file and the real History file, in a temporary folder, with a
// pretend partner and a pretend check. No AI is called.

/// A pretend check. It records each text it is sent and answers with one
/// Grammar point on the first word of the text, or throws when [fails].
class PretendCheck {
  final List<SittingText> sent = [];
  bool fails = false;

  Future<CorrectionResponse> call(SittingText sitting) async {
    sent.add(sitting);
    if (fails) throw StateError('No connection.');
    final first = sitting.text.split(RegExp(r'\s')).first;
    return CorrectionResponse(
      originalText: sitting.text,
      correctedText: sitting.text.replaceFirst(first, first.toUpperCase()),
      corrections: [
        CorrectionItem(
          originalPhrase: first,
          correctedPhrase: first.toUpperCase(),
          category: ErrorCategory.grammar,
          shortExplanation: 'A reason.',
          startIndex: 0,
          endIndex: first.length,
          correctedStartIndex: 0,
          correctedEndIndex: first.length,
        ),
      ],
    );
  }
}

void main() {
  late Directory folder;
  late FileChatRepository chats;
  late FileCorrectionRepository historyFile;
  late CorrectionRepositoryController history;
  late FakePartner partner;
  late PretendCheck check;
  late SittingCheck sittingCheck;
  late ChatConversation conversation;
  late DateTime now;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('sitting_check_test_');
    now = DateTime(2026, 12, 3, 9);
    chats = FileChatRepository(
      file: File('${folder.path}/chat_store.json'),
      now: () => now,
    );
    historyFile = FileCorrectionRepository(
      file: File('${folder.path}/store.json'),
      chatIdsOnHome: () async => {
        for (final chat in await chats.getChats()) chat.id,
      },
    );
    history = CorrectionRepositoryController(historyFile);
    partner = FakePartner();
    check = PretendCheck();
    sittingCheck = SittingCheck(
      chats: chats,
      history: history,
      check: check.call,
      now: () => now,
    );
    conversation = ChatConversation(
      repository: chats,
      partner: partner.client,
      sittingCheck: sittingCheck,
      now: () => now,
    );
  });

  tearDown(() async {
    if (await folder.exists()) await folder.delete(recursive: true);
  });

  /// One whole exchange: the learner's message, then the partner's reply.
  Future<Chat> exchange(
    Chat chat,
    String text, {
    CorrectionInputMode input = CorrectionInputMode.typed,
  }) async {
    now = now.add(const Duration(minutes: 1));
    final sent = await conversation.addLearnerMessage(chat, text, input: input);
    now = now.add(const Duration(seconds: 5));
    return conversation.addPartnerReply(sent);
  }

  Future<List<CorrectionSubmission>> cards() =>
      historyFile.getRecentSubmissions();

  test('leaving a chat checks the learner\'s messages, one per line, and '
      'makes the chat\'s History card', () async {
    var chat = conversation.newChat(Language.spanish);
    chat = await exchange(chat, 'ayer yo fue al mercado');
    chat = await exchange(chat, 'compré pan');

    final found = await sittingCheck.run(chat);

    expect(check.sent.single.text, 'ayer yo fue al mercado\ncompré pan');
    expect(found!.corrections.single.originalPhrase, 'ayer');
    final card = (await cards()).single;
    expect(card.chatId, chat.id);
    expect(card.language, Language.spanish);
    expect(card.sittings, hasLength(1));
    expect(card.response.originalText, 'ayer yo fue al mercado\ncompré pan');
    expect(card.createdAt, now);
    // The chat remembers how far it was checked, and keeps its place.
    final stored = await chats.getChat(chat.id);
    expect(stored!.checkedTurnCount, 4);
    expect(stored.updatedAt, chat.updatedAt);
  });

  test('the next sitting sends only the messages since the last check and '
      'is added to the same card', () async {
    var chat = conversation.newChat(Language.spanish);
    chat = await exchange(chat, 'hola');
    await sittingCheck.run(chat);

    // The chat on screen still has its old count; the store knows better.
    chat = await exchange(chat, 'tengo un perro');
    chat = await exchange(chat, 'se llama Luna');
    now = now.add(const Duration(hours: 1));
    await sittingCheck.run(chat);

    expect(check.sent.map((s) => s.text), [
      'hola',
      'tengo un perro\nse llama Luna',
    ]);
    final card = (await cards()).single;
    expect(card.sittings.map((s) => s.originalText), [
      'hola',
      'tengo un perro\nse llama Luna',
    ]);
    expect(card.response.originalText, 'hola\n\ntengo un perro\nse llama Luna');
    expect(card.response.corrections.map((c) => c.originalPhrase), [
      'hola',
      'tengo',
    ]);
    // The second point sits after the first sitting and the empty line.
    expect(card.response.corrections.last.startIndex, 6);
    expect(card.createdAt, now);
    expect((await chats.getChat(chat.id))!.checkedTurnCount, 6);
  });

  test('nothing new since the last check sends nothing', () async {
    var chat = conversation.newChat(Language.spanish);
    chat = await exchange(chat, 'hola');
    await sittingCheck.run(chat);

    expect(await sittingCheck.run(chat), isNull);

    expect(check.sent, hasLength(1));
    expect((await cards()).single.sittings, hasLength(1));
  });

  test('two checks of the same chat asked for at once send its messages '
      'only once', () async {
    var chat = conversation.newChat(Language.spanish);
    chat = await exchange(chat, 'hola');

    await Future.wait([sittingCheck.run(chat), sittingCheck.run(chat)]);

    expect(check.sent, hasLength(1));
    expect((await cards()).single.sittings, hasLength(1));
  });

  test('a check that fails changes nothing, and the messages go with the '
      'next check', () async {
    var chat = conversation.newChat(Language.spanish);
    chat = await exchange(chat, 'hola');
    check.fails = true;

    expect(await sittingCheck.run(chat), isNull);
    expect(await cards(), isEmpty);
    expect((await chats.getChat(chat.id))!.checkedTurnCount, 0);

    check.fails = false;
    chat = await exchange(chat, 'adiós');
    await sittingCheck.run(chat);

    expect(check.sent.last.text, 'hola\nadiós');
    expect((await cards()).single.sittings, hasLength(1));
  });

  test('spoken messages are marked, so the check shows no Spelling points '
      'in them', () async {
    var chat = conversation.newChat(Language.spanish);
    chat = await exchange(chat, 'hola', input: CorrectionInputMode.spoken);
    chat = await exchange(chat, 'adiós');
    await sittingCheck.run(chat);

    expect(check.sent.single.spokenParts, [(0, 4)]);
    expect(check.sent.single.inputMode, CorrectionInputMode.typed);
  });

  test('the partner\'s goodbye at the eleventh message ends a sitting; the '
      'closing question at the tenth does not', () async {
    var chat = conversation.newChat(Language.spanish);
    for (var i = 1; i <= 10; i++) {
      chat = await exchange(chat, 'mensaje $i');
      expect(SittingCheck.replyEndsSitting(chat), isFalse);
    }
    chat = await exchange(chat, 'mensaje 11');
    expect(SittingCheck.replyEndsSitting(chat), isTrue);

    conversation.checkIfSittingEnded(chat);
    await sittingCheck.run(chat);

    expect(check.sent, hasLength(1));
    expect(check.sent.single.text.split('\n'), hasLength(11));

    // Carrying on after the goodbye does not end a sitting again.
    chat = await exchange(chat, 'mensaje 12');
    expect(SittingCheck.replyEndsSitting(chat), isFalse);
  });

  test('a chat that has reached its size limit ends a sitting', () async {
    var chat = conversation.newChat(Language.spanish);
    chat = await exchange(chat, 'hola');

    expect(SittingCheck.replyEndsSitting(chat.ended(now: now)), isTrue);
  });

  test('a chat deleted by a sixth is checked, and its card stays', () async {
    final first = await exchange(
      conversation.newChat(Language.spanish),
      'el primero',
    );
    for (var i = 2; i <= 6; i++) {
      now = now.add(const Duration(minutes: 10));
      await exchange(conversation.newChat(Language.spanish), 'chat $i');
    }
    await conversation.summaries;
    await sittingCheck.run(first);

    expect(await chats.getChat(first.id), isNull);
    expect(check.sent.single.text, 'el primero');
    final card = (await cards()).single;
    expect(card.chatId, first.id);
    // The deleted chat is not brought back by its check.
    expect(await chats.getChats(), hasLength(5));
  });

  test('a saved copy of the chat with an old count does not undo the '
      'check', () async {
    var chat = conversation.newChat(Language.spanish);
    chat = await exchange(chat, 'hola');
    await sittingCheck.run(chat);

    // The chat view saves its own copy, which still says nothing is checked.
    expect(chat.checkedTurnCount, 0);
    chat = await exchange(chat, 'adiós');

    expect((await chats.getChat(chat.id))!.checkedTurnCount, 2);
  });

  test('the two-step check is told which parts were spoken', () async {
    final replies = [
      jsonEncode({
        'items': [
          {
            'written': 'cafe',
            'suggestion': 'café',
            'category': 'Spelling',
            'reason': 'Needs the accent.',
          },
          {
            'written': 'despues',
            'suggestion': 'después',
            'category': 'Spelling',
            'reason': 'Needs the accent.',
          },
        ],
      }),
      jsonEncode({'items': <Object>[]}),
    ];
    var calls = 0;
    final client = SuggestionClient(
      call:
          ({
            required String model,
            required String systemPrompt,
            required String userText,
            String stageLabel = 'unspecified',
            Map<String, Object?>? responseFormat,
          }) async => replies[calls++],
    );
    final sitting = SittingText.of([
      ChatTurn.learner(
        text: 'quiero un cafe',
        sentAt: now,
        input: CorrectionInputMode.spoken,
      ),
      ChatTurn.partner(text: '¿Con leche?', sentAt: now),
      ChatTurn.learner(
        text: 'despues voy a casa',
        sentAt: now,
        input: CorrectionInputMode.typed,
      ),
    ]);

    final found = await sittingTextCheckWith(client)(sitting);

    // The spoken message keeps its spelling; the typed one is corrected.
    expect(found.corrections.map((c) => c.originalPhrase), ['despues']);
    expect(found.correctedText, 'quiero un cafe\ndespués voy a casa');
  });

  group('in the chat view', () {
    late InMemoryChatRepository memory;

    ChatServices services() => ChatServices(
      repository: memory,
      partner: partner.client,
      speech: FakeLiveSpeech(),
      sittingCheck: SittingCheck(
        chats: memory,
        // Kept in memory: a widget test cannot wait for a real file.
        history: CorrectionRepositoryController(InMemoryCorrectionRepository()),
        check: check.call,
        now: () => now,
      ),
      now: () => now,
    );

    setUp(() => memory = InMemoryChatRepository());

    testWidgets('leaving the chat checks what the learner wrote', (
      tester,
    ) async {
      final chat = Chat.startedByLearner(
        id: 'chat-1',
        language: Language.spanish,
        now: now,
      );
      final chatServices = services();
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(chat: chat, services: chatServices),
        ),
      );

      await tester.enterText(find.byType(TextField), 'ayer yo fue al cine');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pumpAndSettle();
      expect(check.sent, isEmpty);

      // Back to the list.
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpAndSettle();

      expect(check.sent.single.text, 'ayer yo fue al cine');
    });

    testWidgets('an empty chat left without writing is not checked', (
      tester,
    ) async {
      final chat = Chat.startedByLearner(
        id: 'chat-1',
        language: Language.spanish,
        now: now,
      );
      final chatServices = services();
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(chat: chat, services: chatServices),
        ),
      );
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpAndSettle();

      expect(check.sent, isEmpty);
    });
  });
}
