import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_conversation.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_repository.dart';
import 'package:spanish_correction_app/features/conversation/application/greeting_opener.dart';
import 'package:spanish_correction_app/features/conversation/data/partner_client.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/conversation/domain/greeting_timing.dart';
import 'package:spanish_correction_app/features/conversation/domain/partner_settings.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_input_mode.dart';

import '../chat_test_support.dart';

/// Build step 5.3: the opener of a greeting chat.
void main() {
  final sixPm = PartnerSettings(
    greetingsOn: true,
    times: const [GreetingTime(18, 0)],
  );

  late InMemoryChatRepository repository;
  late FakePartner partner;
  late PartnerSettings settings;
  late DateTime clock;
  late GreetingOpener opener;

  setUp(() {
    repository = InMemoryChatRepository();
    partner = FakePartner();
    settings = sixPm;
    clock = DateTime(2026, 12, 5, 18, 5);
    // Greeting times were last dealt with this morning.
    repository.greetingsHandledUntil = DateTime(2026, 12, 5, 9);
    opener = GreetingOpener(
      repository: repository,
      partner: partner.client,
      loadSettings: () async => settings,
      now: () => clock,
    );
  });

  Chat storedChat(String id, String title, DateTime at, String line) => Chat(
    id: id,
    title: title,
    language: Language.spanish,
    createdAt: at,
  ).withTurn(ChatTurn.learner(text: line, sentAt: at));

  test('after a set time, one call writes the opener, and the greeting '
      'waits', () async {
    expect(await opener.startIfDue(Language.spanish), isTrue);
    final greeting = await opener.writing!;

    expect(partner.openerRequests, hasLength(1));
    expect(greeting.startedBy, ChatStarter.partner);
    expect(greeting.kind, ChatKind.checkIn);
    expect(greeting.turns.single.text, partner.opener);
    expect(repository.greeting?.id, greeting.id);
    expect(await opener.waitingGreeting(Language.spanish), isNotNull);
    // It is not one of the five chats yet.
    expect(repository.chats, isEmpty);
    expect(repository.greetingsHandledUntil, clock);
  });

  test('the partner can choose a follow-up', () async {
    partner.openerKind = 'follow_up';
    partner.opener = 'El otro día me contaste que ibas a Toledo. ¿Qué tal?';
    await opener.startIfDue(Language.spanish);
    final greeting = await opener.writing!;
    expect(greeting.kind, ChatKind.followUp);
  });

  test('no greeting before the set time, or twice for the same time', () async {
    clock = DateTime(2026, 12, 5, 17);
    expect(await opener.startIfDue(Language.spanish), isFalse);

    clock = DateTime(2026, 12, 5, 18, 5);
    expect(await opener.startIfDue(Language.spanish), isTrue);
    final first = await opener.writing!;
    // The learner answers it, so none is waiting.
    await ChatConversation(
      repository: repository,
      partner: partner.client,
      now: () => clock,
    ).addLearnerMessage(first, 'Bien', input: CorrectionInputMode.typed);

    clock = DateTime(2026, 12, 5, 21);
    expect(await opener.startIfDue(Language.spanish), isFalse);
    expect(partner.openerRequests, hasLength(1));
  });

  test('two calls at once start one greeting', () async {
    final results = await Future.wait([
      opener.startIfDue(Language.spanish),
      opener.startIfDue(Language.spanish),
    ]);
    expect(results, [isTrue, isTrue]);
    await opener.writing;
    expect(partner.openerRequests, hasLength(1));
  });

  test('the first start with greeting chats writes none', () async {
    repository.greetingsHandledUntil = null;
    expect(await opener.startIfDue(Language.spanish), isFalse);
    expect(repository.greetingsHandledUntil, clock);
    expect(partner.openerRequests, isEmpty);
  });

  test('with greetings off, none is written', () async {
    settings = sixPm.withGreetingsOn(false);
    expect(await opener.startIfDue(Language.spanish), isFalse);
    expect(partner.openerRequests, isEmpty);
  });

  test('Portuguese has no greetings, as it has no chats', () async {
    expect(await opener.startIfDue(Language.portuguese), isFalse);
  });

  test('with no connection the chat opens with the fixed line', () async {
    partner.openerFails = true;
    await opener.startIfDue(Language.spanish);
    final greeting = await opener.writing!;
    expect(greeting.turns.single.text, greetingFallbackOpener);
    expect(greeting.turns.single.text, '¡Hola! ¿Qué tal?');
    expect(greeting.kind, ChatKind.checkIn);
    expect(repository.greeting, isNotNull);
  });

  test('while one waits, a later set time brings no second one', () async {
    settings = PartnerSettings(
      greetingsOn: true,
      times: const [GreetingTime(13, 0), GreetingTime(18, 0)],
    );
    clock = DateTime(2026, 12, 5, 13, 5);
    await opener.startIfDue(Language.spanish);
    final first = await opener.writing!;

    clock = DateTime(2026, 12, 5, 18, 5);
    expect(await opener.startIfDue(Language.spanish), isFalse);
    expect(repository.greeting?.id, first.id);
    expect(partner.openerRequests, hasLength(1));
  });

  test('an unanswered check-in is cleared the next day, and the next set '
      'time brings a new one', () async {
    await opener.startIfDue(Language.spanish);
    final first = await opener.writing!;

    clock = DateTime(2026, 12, 6, 8);
    expect(await opener.waitingGreeting(Language.spanish), isNull);
    expect(repository.greeting, isNull);

    clock = DateTime(2026, 12, 6, 18, 1);
    expect(await opener.startIfDue(Language.spanish), isTrue);
    expect((await opener.writing!).id, isNot(first.id));
  });

  test('an unanswered follow-up waits 48 hours', () async {
    partner.openerKind = 'follow_up';
    await opener.startIfDue(Language.spanish);
    await opener.writing;

    clock = DateTime(2026, 12, 7, 9);
    expect(await opener.waitingGreeting(Language.spanish), isNotNull);
    clock = DateTime(2026, 12, 7, 18, 5);
    expect(await opener.waitingGreeting(Language.spanish), isNull);
  });

  test('once answered it becomes one of the five chats, and only then can '
      'it push the oldest off Home', () async {
    for (var i = 0; i < ChatRepository.maxChats; i++) {
      repository.chats.add(
        storedChat('c$i', 'Chat $i', DateTime(2026, 12, 1 + i, 10), 'Hola $i'),
      );
    }
    await opener.startIfDue(Language.spanish);
    final greeting = await opener.writing!;
    // Waiting: still five chats.
    expect(repository.chats, hasLength(ChatRepository.maxChats));

    final conversation = ChatConversation(
      repository: repository,
      partner: partner.client,
      now: () => clock,
    );
    final answered = await conversation.addLearnerMessage(
      greeting,
      'Muy bien, gracias',
      input: CorrectionInputMode.typed,
    );
    expect(repository.greeting, isNull);
    expect(repository.chats.first.id, greeting.id);
    expect(repository.chats.map((c) => c.id), isNot(contains('c0')));

    // The partner replies with the opener and the answer in front of it.
    await conversation.addPartnerReply(answered);
    expect(partner.replyCalls.last.first.role, 'assistant');
    expect(partner.replyCalls.last.first.content, partner.opener);
  });

  test('the call is told the time, the chats on Home and the deleted '
      'chats\' summaries, and nothing else', () async {
    repository.chats.add(
      storedChat(
        'c1',
        'El viaje a Toledo',
        DateTime(2026, 12, 3, 20),
        'Este fin de semana voy a Toledo',
      ),
    );
    repository.deleted.add(
      DeletedChatSummary(
        chatId: 'old',
        title: 'La paella',
        language: Language.spanish,
        createdAt: DateTime(2026, 11, 20),
        lastActiveAt: DateTime(2026, 11, 21),
        deletedAt: DateTime(2026, 11, 30),
        summary: 'They talked about cooking paella for friends.',
      ),
    );
    await opener.startIfDue(Language.spanish);
    await opener.writing;

    final request = partner.openerRequests.single;
    expect(request, contains('Now: Saturday 5 December 2026, 18:05.'));
    expect(request, contains('"El viaje a Toledo", last active Thursday'));
    expect(request, contains('Learner: Este fin de semana voy a Toledo'));
    expect(
      request,
      contains(
        '"La paella", last active Saturday 21 November 2026, 00:00: '
        'They talked about cooking paella for friends.',
      ),
    );
  });

  test('with no earlier chats the request says so', () {
    final request = openerRequest(
      now: DateTime(2026, 12, 5, 9, 30),
      chats: const [],
      deleted: const [],
    );
    expect(request, contains('Now: Saturday 5 December 2026, 09:30.'));
    expect('(none)'.allMatches(request), hasLength(2));
  });

  test('only the newest six messages of a chat are sent', () {
    var chat = Chat(
      id: 'long',
      title: 'Largo',
      language: Language.spanish,
      createdAt: DateTime(2026, 12, 1),
    );
    for (var i = 1; i <= 10; i++) {
      chat = chat.withTurn(
        ChatTurn.learner(text: 'Mensaje $i', sentAt: DateTime(2026, 12, 1, i)),
      );
    }
    final request = openerRequest(
      now: DateTime(2026, 12, 5),
      chats: [chat],
      deleted: const [],
    );
    expect(request, isNot(contains('Mensaje 4\n')));
    expect(request, contains('Mensaje 5'));
    expect(request, contains('Mensaje 10'));
  });

  group('reading the opener reply', () {
    test('a check-in and a follow-up', () {
      expect(
        parseGreetingOpener('{"kind":"check_in","opener":" ¿Qué tal? "}').text,
        '¿Qué tal?',
      );
      expect(
        parseGreetingOpener(
          '{"kind":"follow_up","opener":"¿Qué tal Toledo?"}',
        ).followUp,
        isTrue,
      );
      expect(
        parseGreetingOpener('{"kind":"other","opener":"Hola"}').followUp,
        isFalse,
      );
    });

    test('a reply with no message, or not JSON, cannot be read', () {
      expect(
        () => parseGreetingOpener('{"kind":"check_in","opener":"  "}'),
        throwsFormatException,
      );
      expect(() => parseGreetingOpener('Hola'), throwsFormatException);
    });
  });
}
