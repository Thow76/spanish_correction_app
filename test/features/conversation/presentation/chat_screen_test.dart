import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/core/services/prompts/partner_prompt.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_services.dart';
import 'package:spanish_correction_app/features/conversation/application/live_speech.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/conversation/presentation/chat_screen.dart';

import '../chat_test_support.dart';

// Build step 3.4: the chat view. A pretend partner and pretend speech
// recognition stand in for the real ones; no AI is called.
void main() {
  late InMemoryChatRepository repository;
  late FakePartner partner;
  late FakeLiveSpeech speech;
  late DateTime now;

  setUp(() {
    repository = InMemoryChatRepository();
    partner = FakePartner();
    speech = FakeLiveSpeech();
    now = DateTime(2026, 11, 30, 9);
  });

  ChatServices services() => ChatServices(
    repository: repository,
    partner: partner.client,
    speech: speech,
    now: () => now,
  );

  Chat emptyChat() =>
      Chat.startedByLearner(id: 'chat-1', language: Language.spanish, now: now);

  /// A chat begun yesterday evening and carried on this morning.
  Chat twoDayChat() => Chat(
    id: 'chat-1',
    language: Language.spanish,
    title: 'El pan casero',
    createdAt: DateTime(2026, 11, 29, 20),
    turns: [
      ChatTurn.learner(
        text: 'Hoy hice pan.',
        sentAt: DateTime(2026, 11, 29, 20),
      ),
      ChatTurn.partner(
        text: '¡Qué rico! ¿De qué tipo?',
        sentAt: DateTime(2026, 11, 29, 20, 1),
      ),
      ChatTurn.learner(
        text: 'Pan integral.',
        sentAt: DateTime(2026, 11, 30, 8, 30),
      ),
      ChatTurn.partner(
        text: 'Suena muy bien.',
        sentAt: DateTime(2026, 11, 30, 8, 31),
      ),
    ],
  );

  Future<void> pumpChat(WidgetTester tester, Chat chat) async {
    // A phone-sized screen.
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ChatScreen(chat: chat, services: services()),
                  ),
                ),
                child: const Text('The list'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('The list'));
    await tester.pumpAndSettle();
  }

  final field = find.byKey(const ValueKey('chat-message-field'));
  final send = find.byKey(const ValueKey('chat-send'));
  final mic = find.byKey(const ValueKey('chat-mic'));

  Future<void> typeAndSend(WidgetTester tester, String text) async {
    await tester.enterText(field, text);
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
  }

  testWidgets('the partner\'s messages sit on the left and the learner\'s '
      'on the right', (tester) async {
    await pumpChat(tester, twoDayChat());

    final screenMiddle = tester.getSize(find.byType(ChatScreen)).width / 2;
    final mine = tester.getCenter(find.text('Hoy hice pan.'));
    final theirs = tester.getCenter(find.text('¡Qué rico! ¿De qué tipo?'));
    expect(mine.dx, greaterThan(screenMiddle));
    expect(theirs.dx, lessThan(screenMiddle));
    expect(find.text('El pan casero'), findsOneWidget);
  });

  testWidgets('a day marker sits between two days\' messages, and nowhere '
      'else', (tester) async {
    await pumpChat(tester, twoDayChat());

    // Yesterday's messages come first and need no marker; today's get one.
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsNothing);
    final marker = tester.getCenter(find.text('Today')).dy;
    expect(
      tester.getCenter(find.text('¡Qué rico! ¿De qué tipo?')).dy,
      lessThan(marker),
    );
    expect(
      tester.getCenter(find.text('Pan integral.')).dy,
      greaterThan(marker),
    );
  });

  testWidgets('a chat picked up the next day carries on under a marker, '
      'with no new greeting', (tester) async {
    final yesterday = Chat(
      id: 'chat-1',
      language: Language.spanish,
      title: 'El pan casero',
      createdAt: DateTime(2026, 11, 29, 20),
      turns: [
        ChatTurn.learner(
          text: 'Hoy hice pan.',
          sentAt: DateTime(2026, 11, 29, 20),
        ),
        ChatTurn.partner(
          text: '¡Qué rico!',
          sentAt: DateTime(2026, 11, 29, 20, 1),
        ),
      ],
    );
    await pumpChat(tester, yesterday);
    expect(find.text('Today'), findsNothing);

    await typeAndSend(tester, 'Hoy hice más.');

    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Respuesta 1'), findsOneWidget);
    // The partner was sent the whole chat and nothing else.
    expect(partner.replyCalls.single.map((m) => m.content), [
      'Hoy hice pan.',
      '¡Qué rico!',
      'Hoy hice más.',
    ]);
  });

  testWidgets('the back link returns to the list', (tester) async {
    await pumpChat(tester, twoDayChat());
    expect(find.text('Chats'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('chat-back')));
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsNothing);
    expect(find.text('The list'), findsOneWidget);
  });

  testWidgets('the message field grows to five lines and has no limit on '
      'a single message', (tester) async {
    await pumpChat(tester, emptyChat());

    final widget = tester.widget<TextField>(field);
    expect(widget.minLines, 1);
    expect(widget.maxLines, 5);
    expect(widget.maxLength, isNull);

    final oneLine = tester.getSize(field).height;
    await tester.enterText(field, 'uno\ndos\ntres');
    await tester.pump();
    final threeLines = tester.getSize(field).height;
    expect(threeLines, greaterThan(oneLine));

    await tester.enterText(field, 'uno\ndos\ntres\ncuatro\ncinco');
    await tester.pump();
    final fiveLines = tester.getSize(field).height;
    expect(fiveLines, greaterThan(threeLines));

    // Past five lines it stops growing and scrolls inside itself.
    final long = List.filled(40, 'una línea más').join('\n');
    await tester.enterText(field, long);
    await tester.pump();
    expect(tester.getSize(field).height, fiveLines);
    expect(tester.widget<TextField>(field).controller!.text, long);
  });

  testWidgets('there is no "New question" control', (tester) async {
    await pumpChat(tester, twoDayChat());

    expect(find.textContaining('New question'), findsNothing);
    expect(find.textContaining('question'), findsNothing);
  });

  testWidgets('an empty chat waits for the learner, and Send does nothing '
      'until something is written', (tester) async {
    await pumpChat(tester, emptyChat());

    expect(find.text('Nuevo chat'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-empty-hint')), findsOneWidget);
    expect(tester.widget<IconButton>(send).onPressed, isNull);

    await tester.enterText(field, '   ');
    await tester.pump();
    expect(tester.widget<IconButton>(send).onPressed, isNull);

    await tester.enterText(field, 'Hola');
    await tester.pump();
    expect(tester.widget<IconButton>(send).onPressed, isNotNull);
  });

  testWidgets('leaving an empty chat without writing stores nothing', (
    tester,
  ) async {
    await pumpChat(tester, emptyChat());

    await tester.tap(find.byKey(const ValueKey('chat-back')));
    await tester.pumpAndSettle();

    expect(repository.chats, isEmpty);
    expect(partner.replyCalls, isEmpty);
  });

  testWidgets('a typed message is sent, the partner replies, and the chat '
      'gets its title', (tester) async {
    partner = FakePartner(replies: ['¡Qué rico! ¿De qué tipo?']);
    await pumpChat(tester, emptyChat());

    await typeAndSend(tester, 'Hoy hice pan.');

    expect(find.text('Hoy hice pan.'), findsOneWidget);
    expect(find.text('¡Qué rico! ¿De qué tipo?'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-empty-hint')), findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    // The title the partner wrote from the first exchange.
    expect(find.text('El pan casero'), findsOneWidget);
    expect(find.text('Nuevo chat'), findsNothing);

    final stored = repository.chats.single;
    expect(stored.title, 'El pan casero');
    expect(stored.turns, hasLength(2));
    expect(stored.turns.first.isSpoken, isFalse);
  });

  testWidgets('spoken words appear in the field as they are said, can be '
      'changed, and are sent as spoken', (tester) async {
    await pumpChat(tester, emptyChat());

    await tester.tap(mic);
    await tester.pump();
    expect(speech.listening, isTrue);
    expect(speech.language, Language.spanish);
    // The microphone shows that it is listening.
    expect(tester.widget<IconButton>(mic).tooltip, 'Stop listening');

    speech.hear('hoy');
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'hoy');
    speech.hear('hoy hice pam');
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'hoy hice pam');
    // Nothing is sent while the learner is still speaking.
    expect(repository.chats, isEmpty);

    // Tap the microphone again to stop, then fix the misheard word.
    await tester.tap(mic);
    await tester.pump();
    expect(speech.listening, isFalse);
    expect(tester.widget<IconButton>(mic).tooltip, 'Speak');
    expect(tester.widget<TextField>(field).readOnly, isFalse);
    await typeAndSend(tester, 'Hoy hice pan.');

    final sent = repository.chats.single.turns.first;
    expect(sent.text, 'Hoy hice pan.');
    expect(sent.isSpoken, isTrue);
  });

  testWidgets('speaking adds to what was already written', (tester) async {
    await pumpChat(tester, emptyChat());
    await tester.enterText(field, 'Ayer');
    await tester.pump();

    await tester.tap(mic);
    await tester.pump();
    speech.hear('fui al mercado');
    await tester.pump();

    expect(
      tester.widget<TextField>(field).controller!.text,
      'Ayer fui al mercado',
    );
  });

  testWidgets('when the phone stops listening by itself the words stay in '
      'the field, and words that arrive after sending are ignored', (
    tester,
  ) async {
    await pumpChat(tester, emptyChat());
    await tester.tap(mic);
    await tester.pump();
    speech.hear('hola');
    speech.phoneStops();
    await tester.pump();

    expect(tester.widget<IconButton>(mic).tooltip, 'Speak');
    expect(tester.widget<TextField>(field).controller!.text, 'hola');

    await tester.tap(send);
    await tester.pumpAndSettle();
    speech.hear('hola otra vez');
    await tester.pump();

    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(repository.chats.single.turns.first.text, 'hola');
  });

  testWidgets('a message typed after spoken words were cleared is sent as '
      'typed', (tester) async {
    await pumpChat(tester, emptyChat());
    await tester.tap(mic);
    await tester.pump();
    speech.hear('no era esto');
    await tester.pump();
    await tester.tap(mic);
    await tester.pump();

    await tester.enterText(field, '');
    await tester.pump();
    await typeAndSend(tester, 'Escrito a mano.');

    expect(repository.chats.single.turns.first.isSpoken, isFalse);
  });

  testWidgets('when speech cannot be used the learner is told, and can '
      'still type', (tester) async {
    speech.available = false;
    await pumpChat(tester, emptyChat());

    await tester.tap(mic);
    await tester.pump();

    expect(
      find.textContaining('The microphone is not available'),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(field).readOnly, isFalse);
  });

  group('the chat microphone (decision B3a, build step 3.4b)', () {
    final line = find.byKey(const ValueKey('chat-mic-line'));

    String fieldText(WidgetTester tester) =>
        tester.widget<TextField>(field).controller!.text;

    testWidgets('with words written out after the stop: the learner sees '
        'that it is listening, then that the words are being written '
        'out, then the words', (tester) async {
      speech.holdStop = true;
      await pumpChat(tester, emptyChat());

      await tester.tap(mic);
      await tester.pump();
      expect(tester.widget<Text>(line).data, contains('Listening'));
      expect(fieldText(tester), isEmpty);

      await tester.tap(mic);
      await tester.pump();
      expect(tester.widget<Text>(line).data, 'Writing out your words…');
      // Until the words are in, nothing can be typed, sent or restarted.
      expect(tester.widget<TextField>(field).readOnly, isTrue);
      expect(tester.widget<IconButton>(mic).onPressed, isNull);
      expect(tester.widget<IconButton>(send).onPressed, isNull);

      speech.hear('hoy hice pan');
      speech.ends();
      await tester.pump();
      expect(fieldText(tester), 'hoy hice pan');
      expect(line, findsNothing);
      expect(tester.widget<TextField>(field).readOnly, isFalse);
      expect(tester.widget<IconButton>(mic).onPressed, isNotNull);
      expect(tester.widget<IconButton>(send).onPressed, isNotNull);
    });

    testWidgets('text already in the field is kept, and the spoken words '
        'are added after it', (tester) async {
      await pumpChat(tester, emptyChat());
      await tester.enterText(field, 'Ayer por la tarde');
      await tester.pump();

      await tester.tap(mic);
      await tester.pump();
      speech.hear('fui');
      speech.hear('fui al mercado');
      await tester.tap(mic);
      await tester.pump();

      expect(fieldText(tester), 'Ayer por la tarde fui al mercado');
    });

    testWidgets('nothing that arrives after the learner starts editing '
        'overwrites the edits', (tester) async {
      await pumpChat(tester, emptyChat());
      await tester.tap(mic);
      await tester.pump();
      speech.hear('hoy hice pam');
      await tester.tap(mic);
      await tester.pump();

      await tester.enterText(field, 'Hoy hice pan.');
      await tester.pump();
      // A late message from the service, after the stop.
      speech.hear('hoy hice pam con arina');
      speech.ends(problem: 'late');
      await tester.pump();

      expect(fieldText(tester), 'Hoy hice pan.');
      expect(line, findsNothing);
    });

    testWidgets('while the microphone is on the field cannot be typed in, '
        'and nothing can be sent', (tester) async {
      await pumpChat(tester, emptyChat());
      await tester.enterText(field, 'Hola');
      await tester.pump();
      expect(tester.widget<IconButton>(send).onPressed, isNotNull);

      await tester.tap(mic);
      await tester.pump();

      expect(tester.widget<TextField>(field).readOnly, isTrue);
      expect(tester.widget<IconButton>(send).onPressed, isNull);
    });

    testWidgets('stop, edit, and start again straight away: the second '
        'stretch works and adds to the edited text', (tester) async {
      await pumpChat(tester, emptyChat());
      await tester.tap(mic);
      await tester.pump();
      speech.hear('hoy hice pam');
      await tester.tap(mic);
      await tester.pump();
      await tester.enterText(field, 'Hoy hice pan');
      await tester.pump();

      await tester.tap(mic);
      await tester.pump();
      expect(speech.starts, 2);
      expect(speech.listening, isTrue);
      speech.hear('con harina integral');
      await tester.tap(mic);
      await tester.pump();

      expect(fieldText(tester), 'Hoy hice pan con harina integral');
      // Words from the first stretch cannot come back.
      await typeAndSend(tester, 'Hoy hice pan con harina integral.');
      expect(repository.chats.single.turns.first.isSpoken, isTrue);
    });

    testWidgets('if the connection drops, the words already shown are '
        'kept and one plain line says what happened', (tester) async {
      await pumpChat(tester, emptyChat());
      await tester.tap(mic);
      await tester.pump();
      speech.hear('hoy hice pan y luego');

      speech.ends(
        problem:
            'The connection dropped, so listening stopped. Your words '
            'so far are kept.',
      );
      await tester.pump();

      expect(fieldText(tester), 'hoy hice pan y luego');
      expect(
        tester.widget<Text>(line).data,
        startsWith('The connection dropped'),
      );
      expect(tester.widget<TextField>(field).readOnly, isFalse);
      expect(tester.widget<IconButton>(mic).tooltip, 'Speak');

      // The line goes when the microphone is used again.
      await tester.tap(mic);
      await tester.pump();
      expect(tester.widget<Text>(line).data, contains('Listening'));
      expect(speech.starts, 2);
    });

    testWidgets('a problem that ends the listening before it has begun is '
        'still shown, and the microphone is free again', (tester) async {
      await pumpChat(tester, emptyChat());
      final real = speech;
      // A microphone that reports the end while it is still starting, as
      // when the connection cannot be opened.
      final failing = _EndsWhileStarting(real);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            chat: emptyChat(),
            services: ChatServices(
              repository: repository,
              partner: partner.client,
              speech: failing,
              now: () => now,
            ),
          ),
        ),
      );

      await tester.tap(mic);
      await tester.pump();

      expect(tester.widget<Text>(line).data, 'Could not connect.');
      expect(tester.widget<IconButton>(mic).tooltip, 'Speak');
      expect(tester.widget<IconButton>(mic).onPressed, isNotNull);
      expect(tester.widget<TextField>(field).readOnly, isFalse);
    });

    testWidgets('the line about a problem goes when a message is sent', (
      tester,
    ) async {
      await pumpChat(tester, emptyChat());
      await tester.tap(mic);
      await tester.pump();
      speech.hear('hola');
      speech.ends(problem: 'The connection dropped.');
      await tester.pump();
      expect(line, findsOneWidget);

      await tester.tap(send);
      await tester.pumpAndSettle();

      expect(line, findsNothing);
      expect(repository.chats.single.turns.first.text, 'hola');
    });
  });

  testWidgets('when no reply comes through, the message is kept and Try '
      'again fetches the reply', (tester) async {
    partner.replyFails = true;
    await pumpChat(tester, emptyChat());

    await typeAndSend(tester, 'Hoy hice pan.');

    expect(find.text('Hoy hice pan.'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-no-reply')), findsOneWidget);
    expect(repository.chats.single.turns, hasLength(1));

    partner.replyFails = false;
    await tester.tap(find.byKey(const ValueKey('chat-try-again')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('chat-no-reply')), findsNothing);
    expect(find.text('Respuesta 1'), findsOneWidget);
    expect(repository.chats.single.turns, hasLength(2));
  });

  testWidgets('a chat reopened with its last message unanswered offers Try '
      'again', (tester) async {
    final unanswered = Chat(
      id: 'chat-1',
      language: Language.spanish,
      createdAt: DateTime(2026, 11, 30, 8),
      turns: [
        ChatTurn.learner(
          text: 'Hoy hice pan.',
          sentAt: DateTime(2026, 11, 30, 8),
        ),
      ],
    );
    await pumpChat(tester, unanswered);

    expect(find.byKey(const ValueKey('chat-try-again')), findsOneWidget);
  });

  testWidgets('a message that cannot be stored is put back in the field', (
    tester,
  ) async {
    repository.failNextSave = true;
    await pumpChat(tester, emptyChat());

    await typeAndSend(tester, 'Hoy hice pan.');

    expect(tester.widget<TextField>(field).controller!.text, 'Hoy hice pan.');
    expect(repository.chats, isEmpty);
    expect(partner.replyCalls, isEmpty);
  });

  // Build step 3.5: the endings.

  final ended = find.byKey(const ValueKey('chat-ended'));
  final endedNewChat = find.byKey(const ValueKey('chat-ended-new-chat'));

  /// A chat one short message away from its size limit.
  Chat nearlyFullChat() => Chat(
    id: 'chat-1',
    language: Language.spanish,
    title: 'El pan casero',
    createdAt: now,
    turns: [
      ChatTurn.learner(text: 'a' * (chatSizeLimitCharacters - 20), sentAt: now),
      ChatTurn.partner(text: '¡Qué rico!', sentAt: now),
    ],
  );

  testWidgets('after the soft goodbye the message field stays and the '
      'learner can carry on', (tester) async {
    await pumpChat(tester, emptyChat());
    for (var i = 1; i <= softGoodbyeExchange; i++) {
      await typeAndSend(tester, 'Mensaje $i.');
    }

    expect(partner.replyPrompts.last, partnerBasePrompt + softGoodbyeNote);
    expect(ended, findsNothing);
    expect(field, findsOneWidget);

    await typeAndSend(tester, 'Una cosa más.');
    expect(partner.replyPrompts.last, partnerBasePrompt + afterGoodbyeNote);
    expect(ended, findsNothing);
    expect(field, findsOneWidget);
  });

  testWidgets('at the size limit the partner signs off and the message '
      'field is replaced by "This chat has ended" and New chat', (
    tester,
  ) async {
    partner = FakePartner(replies: ['Tengo que irme. ¿Seguimos luego?']);
    await pumpChat(tester, nearlyFullChat());
    expect(ended, findsNothing);

    await typeAndSend(tester, 'Y mañana haré otro pan.');

    expect(partner.replyPrompts.single, partnerBasePrompt + sizeLimitNote);
    expect(find.text('Tengo que irme. ¿Seguimos luego?'), findsOneWidget);
    expect(find.text('This chat has ended'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'New chat'), findsOneWidget);
    expect(field, findsNothing);
    expect(mic, findsNothing);
    expect(send, findsNothing);
    expect(repository.chats.single.hasEnded, isTrue);
  });

  testWidgets('an ended chat opened again from the list still shows its '
      'messages and "This chat has ended"', (tester) async {
    await pumpChat(tester, twoDayChat().ended(now: now));

    expect(find.text('Hoy hice pan.'), findsOneWidget);
    expect(find.text('Suena muy bien.'), findsOneWidget);
    expect(ended, findsOneWidget);
    expect(field, findsNothing);
  });

  testWidgets('New chat on an ended chat opens an empty chat in its place, '
      'and the ended chat stays in the list', (tester) async {
    final old = twoDayChat().ended(now: now);
    repository.chats.add(old);
    await pumpChat(tester, old);
    now = now.add(const Duration(minutes: 5));

    await tester.tap(endedNewChat);
    await tester.pumpAndSettle();

    expect(ended, findsNothing);
    expect(find.text('Hoy hice pan.'), findsNothing);
    expect(find.byKey(const ValueKey('chat-empty-hint')), findsOneWidget);
    expect(find.text(untitledChatTitle), findsOneWidget);
    expect(field, findsOneWidget);

    await typeAndSend(tester, 'Hola otra vez.');

    expect(repository.chats, hasLength(2));
    final fresh = repository.chats.firstWhere((chat) => chat.id != old.id);
    expect(fresh.hasEnded, isFalse);
    expect(fresh.turns.first.text, 'Hola otra vez.');
    expect(
      repository.chats.firstWhere((chat) => chat.id == old.id).hasEnded,
      isTrue,
    );
    expect(partner.replyPrompts.single, partnerBasePrompt);
  });

  testWidgets('if the chat ends while the microphone is on, listening '
      'stops, and words not yet sent go into the new chat', (tester) async {
    partner = FakePartner(replies: ['Tengo que irme.']);
    partner.replyFails = true;
    await pumpChat(tester, nearlyFullChat());
    await typeAndSend(tester, 'Y mañana haré otro pan.');
    // The reply has not come; the learner starts speaking meanwhile.
    await tester.tap(mic);
    await tester.pump();
    speech.hear('Otra cosa');
    await tester.pump();
    expect(speech.listening, isTrue);

    partner.replyFails = false;
    await tester.tap(find.byKey(const ValueKey('chat-try-again')));
    await tester.pumpAndSettle();

    expect(ended, findsOneWidget);
    expect(speech.listening, isFalse);
    expect(find.byKey(const ValueKey('chat-mic-line')), findsNothing);

    await tester.tap(endedNewChat);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'Otra cosa');
  });
}

/// A microphone whose listening ends, with a problem, before `start` has
/// returned.
class _EndsWhileStarting implements LiveSpeech {
  _EndsWhileStarting(this.inner);

  final FakeLiveSpeech inner;

  @override
  Future<bool> start({
    required Language language,
    required void Function(String words) onWords,
    required void Function(String? problem) onStopped,
  }) async {
    onStopped('Could not connect.');
    return true;
  }

  @override
  Future<void> stop() async {}
}
