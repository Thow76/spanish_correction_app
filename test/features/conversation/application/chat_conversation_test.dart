import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_conversation.dart';
import 'package:spanish_correction_app/features/conversation/data/file_chat_repository.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_input_mode.dart';

import '../chat_test_support.dart';

// Build step 3.4: what happens when the learner sends a message. These run
// against the real chat file store, in a temporary folder, with a pretend
// partner. No AI is called.
void main() {
  late Directory folder;
  late FileChatRepository repository;
  late FakePartner partner;
  late ChatConversation conversation;
  late DateTime now;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('chat_conversation_test_');
    now = DateTime(2026, 11, 30, 9);
    repository = FileChatRepository(
      file: File('${folder.path}/chat_store.json'),
      now: () => now,
    );
    partner = FakePartner();
    conversation = ChatConversation(
      repository: repository,
      partner: partner.client,
      now: () => now,
    );
  });

  tearDown(() async {
    if (await folder.exists()) await folder.delete(recursive: true);
  });

  /// One whole exchange: the learner's message, then the partner's reply.
  Future<Chat> exchange(Chat chat, String text) async {
    now = now.add(const Duration(minutes: 1));
    final sent = await conversation.addLearnerMessage(
      chat,
      text,
      input: CorrectionInputMode.typed,
    );
    now = now.add(const Duration(seconds: 5));
    return conversation.addPartnerReply(sent);
  }

  test('a new chat is empty, started by the learner, and not stored until '
      'they send something', () async {
    final chat = conversation.newChat(Language.spanish);

    expect(chat.turns, isEmpty);
    expect(chat.startedBy, ChatStarter.learner);
    expect(chat.kind, ChatKind.newChat);
    expect(chat.language, Language.spanish);
    expect(await repository.getChats(), isEmpty);
  });

  test('the learner\'s message is stored at once, marked typed or '
      'spoken, before the partner has replied', () async {
    final chat = conversation.newChat(Language.spanish);

    final sent = await conversation.addLearnerMessage(
      chat,
      '  Hoy hice pan.  ',
      input: CorrectionInputMode.spoken,
    );

    expect(sent.turns.single.text, 'Hoy hice pan.');
    expect(sent.turns.single.isSpoken, isTrue);
    expect(ChatConversation.awaitsReply(sent), isTrue);
    final stored = await repository.getChat(chat.id);
    expect(stored!.turns.single.text, 'Hoy hice pan.');
    expect(partner.replyCalls, isEmpty);
  });

  test('the partner\'s reply is added and stored, and the partner was '
      'sent only this chat', () async {
    partner = FakePartner(replies: ['¡Qué rico! ¿De qué tipo?']);
    conversation = ChatConversation(
      repository: repository,
      partner: partner.client,
      now: () => now,
    );
    final other = await exchange(
      conversation.newChat(Language.spanish),
      'Otro chat.',
    );
    now = now.add(const Duration(minutes: 5));

    final chat = await exchange(
      conversation.newChat(Language.spanish),
      'Hoy hice pan.',
    );

    expect(chat.turns.map((turn) => turn.text), [
      'Hoy hice pan.',
      'Respuesta 2',
    ]);
    expect(chat.turns.last.isLearner, isFalse);
    expect(ChatConversation.awaitsReply(chat), isFalse);
    expect((await repository.getChat(chat.id))!.turns, hasLength(2));
    expect(partner.replyCalls.last.map((m) => m.content), ['Hoy hice pan.']);
    expect(other.id, isNot(chat.id));
  });

  test('when no reply can be had the call fails, the learner\'s message '
      'stays stored, and asking again works', () async {
    final sent = await conversation.addLearnerMessage(
      conversation.newChat(Language.spanish),
      'Hoy hice pan.',
      input: CorrectionInputMode.typed,
    );
    partner.replyFails = true;

    await expectLater(conversation.addPartnerReply(sent), throwsStateError);
    expect((await repository.getChat(sent.id))!.turns, hasLength(1));

    partner.replyFails = false;
    final replied = await conversation.addPartnerReply(sent);
    expect(replied.turns, hasLength(2));
  });

  test('the chat gets its title from the first exchange, once', () async {
    var chat = await exchange(
      conversation.newChat(Language.spanish),
      'Hoy hice pan.',
    );
    expect(chat.title, isEmpty);

    chat = await conversation.addTitleIfMissing(chat);
    expect(chat.title, 'El pan casero');
    expect((await repository.getChat(chat.id))!.title, 'El pan casero');
    expect(partner.labelCalls, 1);

    // A chat that has its title is not given another.
    chat = await exchange(chat, 'Con harina integral.');
    partner.title = 'Otra cosa';
    chat = await conversation.addTitleIfMissing(chat);
    expect(chat.title, 'El pan casero');
    expect(partner.labelCalls, 1);
  });

  test('no title is asked for before the partner has replied', () async {
    final sent = await conversation.addLearnerMessage(
      conversation.newChat(Language.spanish),
      'Hoy hice pan.',
      input: CorrectionInputMode.typed,
    );

    final same = await conversation.addTitleIfMissing(sent);

    expect(same.title, isEmpty);
    expect(partner.labelCalls, 0);
  });

  test('a title that cannot be had is not an error, and the next exchange '
      'tries again', () async {
    partner.labelFails = true;
    var chat = await exchange(
      conversation.newChat(Language.spanish),
      'Hoy hice pan.',
    );
    chat = await conversation.addTitleIfMissing(chat);
    expect(chat.title, isEmpty);

    partner.labelFails = false;
    chat = await exchange(chat, 'Con harina integral.');
    chat = await conversation.addTitleIfMissing(chat);
    expect(chat.title, 'El pan casero');
  });

  test('a sixth chat deletes the oldest without asking, and the partner '
      'writes its summary', () async {
    final ids = <String>[];
    for (var i = 1; i <= 5; i++) {
      now = now.add(const Duration(hours: 1));
      final chat = await exchange(
        conversation.newChat(Language.spanish),
        'Chat $i.',
      );
      ids.add(chat.id);
    }
    expect(await repository.getChats(), hasLength(5));

    now = now.add(const Duration(hours: 1));
    final sixth = await conversation.addLearnerMessage(
      conversation.newChat(Language.spanish),
      'Chat 6.',
      input: CorrectionInputMode.typed,
    );
    await conversation.summaries;

    final stored = await repository.getChats();
    expect(stored, hasLength(5));
    expect(stored.first.id, sixth.id);
    expect(stored.map((chat) => chat.id), isNot(contains(ids.first)));
    final summaries = await repository.getDeletedChatSummaries();
    expect(summaries.single.chatId, ids.first);
    expect(summaries.single.summary, 'They talked about baking bread.');
  });

  test('a summary that cannot be had is left empty', () async {
    for (var i = 1; i <= 5; i++) {
      now = now.add(const Duration(hours: 1));
      await exchange(conversation.newChat(Language.spanish), 'Chat $i.');
    }
    partner.labelFails = true;

    now = now.add(const Duration(hours: 1));
    await conversation.addLearnerMessage(
      conversation.newChat(Language.spanish),
      'Chat 6.',
      input: CorrectionInputMode.typed,
    );
    await conversation.summaries;

    final summaries = await repository.getDeletedChatSummaries();
    expect(summaries.single.hasSummary, isFalse);
  });
}
