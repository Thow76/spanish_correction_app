import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_services.dart';
import 'package:spanish_correction_app/features/conversation/application/greeting_opener.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/conversation/domain/greeting_timing.dart';
import 'package:spanish_correction_app/features/conversation/domain/partner_settings.dart';
import 'package:spanish_correction_app/features/conversation/presentation/chat_screen.dart';
import 'package:spanish_correction_app/features/home/presentation/home_screen.dart';

import '../conversation/chat_test_support.dart';

/// Build step 5.3: the partner's greeting on Home and in the chat.
void main() {
  late InMemoryChatRepository repository;
  late FakePartner partner;
  late DateTime now;
  late ValueNotifier<bool> greetingWanted;

  ChatServices services() => ChatServices(
    repository: repository,
    partner: partner.client,
    speech: FakeLiveSpeech(),
    now: () => now,
    greetings: GreetingOpener(
      repository: repository,
      partner: partner.client,
      loadSettings: () async => PartnerSettings(
        greetingsOn: true,
        times: const [GreetingTime(18, 0)],
      ),
      now: () => now,
    ),
  );

  Future<void> pumpHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeScreen(
            onCheckAPhrase: () {},
            chatServices: services(),
            language: Language.spanish,
            greetingWanted: greetingWanted,
          ),
        ),
      ),
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repository = InMemoryChatRepository()
      ..greetingsHandledUntil = DateTime(2026, 12, 5, 9);
    partner = FakePartner();
    now = DateTime(2026, 12, 5, 18, 5);
    greetingWanted = ValueNotifier(false);
  });

  testWidgets('opening the app after the set time: "Writing…" above the '
      'chats, then the opener', (tester) async {
    partner.holdOpener = Completer<void>();
    await pumpHome(tester);
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const ValueKey('home-greeting')), findsOneWidget);
    expect(find.text('Writing…'), findsOneWidget);

    partner.holdOpener!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Your partner wrote to you'), findsOneWidget);
    expect(find.text(partner.opener), findsOneWidget);
    expect(find.text('Writing…'), findsNothing);
  });

  testWidgets('before the set time there is no greeting', (tester) async {
    now = DateTime(2026, 12, 5, 17);
    await pumpHome(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-greeting')), findsNothing);
    expect(partner.openerRequests, isEmpty);
  });

  testWidgets('tapping the greeting opens the chat with the opener; '
      'answering it puts it in the list', (tester) async {
    await pumpHome(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-greeting')));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text(partner.opener), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('chat-message-field')),
      'Muy bien',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('chat-send')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat-back')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-greeting')), findsNothing);
    expect(repository.chats.single.startedBy, ChatStarter.partner);
    expect(
      find.byKey(ValueKey('home-chat-${repository.chats.single.id}')),
      findsOneWidget,
    );
  });

  testWidgets('leaving the greeting unanswered keeps it waiting, not in the '
      'list', (tester) async {
    await pumpHome(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-greeting')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat-back')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-greeting')), findsOneWidget);
    expect(repository.chats, isEmpty);
  });

  testWidgets('a tap on the notification opens the chat with "Writing…", '
      'then the opener', (tester) async {
    now = DateTime(2026, 12, 5, 17);
    await pumpHome(tester);
    await tester.pumpAndSettle();

    // The notification comes at 6 pm and the learner taps it.
    now = DateTime(2026, 12, 5, 18, 1);
    partner.holdOpener = Completer<void>();
    greetingWanted.value = true;
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-partner-writing')), findsOneWidget);
    expect(greetingWanted.value, isFalse);

    partner.holdOpener!.complete();
    await tester.pumpAndSettle();
    expect(find.text(partner.opener), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-partner-writing')), findsNothing);
  });

  testWidgets('a tap that opened the app shows no chat list on the way to '
      'the chat', (tester) async {
    greetingWanted.value = true;
    partner.holdOpener = Completer<void>();
    await pumpHome(tester);
    // Every frame until the chat is open shows only the background.
    for (var i = 0; i < 6 && find.byType(ChatScreen).evaluate().isEmpty; i++) {
      expect(find.byKey(const ValueKey('home-chat-list')), findsNothing);
      expect(find.text('Chats'), findsNothing);
      await tester.pump();
    }
    expect(find.byType(ChatScreen), findsOneWidget);
    partner.holdOpener!.complete();
    await tester.pumpAndSettle();
    expect(find.text(partner.opener), findsOneWidget);
  });

  testWidgets('offline, the chat opens with the fixed line', (tester) async {
    partner.openerFails = true;
    await pumpHome(tester);
    await tester.pumpAndSettle();
    expect(find.text(greetingFallbackOpener), findsOneWidget);
  });

  testWidgets('a check-in left unanswered has gone the next morning', (
    tester,
  ) async {
    repository.greeting = Chat.greeting(
      id: 'greeting-old',
      language: Language.spanish,
      kind: ChatKind.checkIn,
      opener: '¿Qué tal ayer?',
      now: DateTime(2026, 12, 4, 18),
    );
    repository.greetingsHandledUntil = DateTime(2026, 12, 4, 18);
    now = DateTime(2026, 12, 5, 8);
    await pumpHome(tester);
    await tester.pumpAndSettle();
    expect(find.text('¿Qué tal ayer?'), findsNothing);
    expect(repository.greeting, isNull);
  });
}
