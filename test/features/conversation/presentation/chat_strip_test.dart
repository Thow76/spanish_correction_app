import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/core/services/prompts/partner_prompt.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_services.dart';
import 'package:spanish_correction_app/features/conversation/application/sitting_check.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/conversation/domain/sitting_strip.dart';
import 'package:spanish_correction_app/features/conversation/domain/sitting_text.dart';
import 'package:spanish_correction_app/features/conversation/presentation/chat_screen.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_repository_controller.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_service.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_item.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_response.dart';
import 'package:spanish_correction_app/features/corrections/domain/error_category.dart';
import 'package:spanish_correction_app/features/history/presentation/open_chat_feedback.dart';
import 'package:spanish_correction_app/features/saved/application/save_correction_use_case.dart';

import '../../navigation/in_memory_correction_repository.dart';
import '../chat_test_support.dart';

// Build step 4.2: the strip. A pretend partner and a pretend check stand in
// for the real ones; no AI is called.

/// Nothing in these tests checks a text through the old service.
class _UnusedCorrectionService implements CorrectionService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// A point of [category] on the first [length] letters of [text].
CorrectionItem _point(String text, ErrorCategory category, {int length = 1}) =>
    CorrectionItem(
      originalPhrase: text.substring(0, length),
      correctedPhrase: text.substring(0, length).toUpperCase(),
      category: category,
      shortExplanation: 'A reason.',
      startIndex: 0,
      endIndex: length,
      correctedStartIndex: 0,
      correctedEndIndex: length,
    );

/// A pretend check that finds what the test says: [issues] Grammar points
/// and [suggestions] Natural phrasing points, or throws when [fails]. With
/// [hold] set, the answer waits until the test completes it.
class _PretendCheck {
  int issues = 1;
  int suggestions = 0;
  bool fails = false;
  Completer<void>? hold;
  final List<SittingText> sent = [];

  Future<CorrectionResponse> call(SittingText sitting) async {
    sent.add(sitting);
    await hold?.future;
    if (fails) throw StateError('No connection.');
    final text = sitting.text;
    return CorrectionResponse(
      originalText: text,
      correctedText: text,
      corrections: [
        for (var i = 0; i < issues; i++) _point(text, ErrorCategory.grammar),
        for (var i = 0; i < suggestions; i++)
          _point(text, ErrorCategory.naturalPhrasing),
      ],
    );
  }
}

void main() {
  group('the strip\'s line', () {
    CorrectionResponse found(int issues, int suggestions) => CorrectionResponse(
      originalText: 'ayer yo fue',
      correctedText: 'ayer yo fui',
      corrections: [
        for (var i = 0; i < issues; i++)
          _point('ayer yo fue', ErrorCategory.grammar),
        for (var i = 0; i < suggestions; i++)
          _point('ayer yo fue', ErrorCategory.naturalPhrasing),
      ],
    );

    test('counts Issues and Suggestions apart', () {
      expect(
        SittingStrip.of('chat-1', found(2, 3))!.line,
        '2 issues, 3 suggestions from this chat',
      );
    });

    test('says "issue" and "suggestion" for one of each', () {
      expect(
        SittingStrip.of('chat-1', found(1, 1))!.line,
        '1 issue, 1 suggestion from this chat',
      );
    });

    test('shows both counts when one of them is nothing', () {
      expect(
        SittingStrip.of('chat-1', found(0, 2))!.line,
        '0 issues, 2 suggestions from this chat',
      );
    });

    test('Spelling and Word meaning points are Issues too', () {
      final strip = SittingStrip.of(
        'chat-1',
        CorrectionResponse(
          originalText: 'ayer',
          correctedText: 'Ayer',
          corrections: [
            _point('ayer', ErrorCategory.spelling),
            _point('ayer', ErrorCategory.wordChoice),
          ],
        ),
      )!;
      expect(strip.issues, 2);
      expect(strip.suggestions, 0);
      expect(strip.chatId, 'chat-1');
    });

    test('there is no strip when nothing was found, or the check could not '
        'be made', () {
      expect(SittingStrip.of('chat-1', found(0, 0)), isNull);
      expect(SittingStrip.of('chat-1', null), isNull);
    });
  });

  group('in the chat view', () {
    late InMemoryChatRepository chats;
    late CorrectionRepositoryController history;
    late FakePartner partner;
    late _PretendCheck check;
    late DateTime now;

    /// The chat ids See was tapped for, when the test gives no real
    /// History card.
    late List<String> opened;

    setUp(() {
      chats = InMemoryChatRepository();
      history = CorrectionRepositoryController(InMemoryCorrectionRepository());
      partner = FakePartner();
      check = _PretendCheck();
      now = DateTime(2026, 12, 6, 9);
      opened = [];
    });

    ChatServices services({bool withSee = true, bool realCard = false}) =>
        ChatServices(
          repository: chats,
          partner: partner.client,
          speech: FakeLiveSpeech(),
          sittingCheck: SittingCheck(
            chats: chats,
            history: history,
            check: check.call,
            now: () => now,
          ),
          openFeedback: !withSee
              ? null
              : realCard
              ? (context, chatId) => openChatFeedback(
                  context,
                  chatId: chatId,
                  repositoryController: history,
                  saveCorrectionUseCase: SaveCorrectionUseCase(
                    correctionService: _UnusedCorrectionService(),
                    repositoryController: history,
                  ),
                )
              : (context, chatId) async => opened.add(chatId),
          now: () => now,
        );

    /// A chat one short message away from its size limit.
    Chat nearlyFullChat() => Chat(
      id: 'chat-1',
      language: Language.spanish,
      title: 'El pan casero',
      createdAt: now,
      turns: [
        ChatTurn.learner(
          text: 'a' * (chatSizeLimitCharacters - 20),
          sentAt: now,
        ),
        ChatTurn.partner(text: '¡Qué rico!', sentAt: now),
      ],
    );

    /// A chat of nine exchanges: the next message brings the soft goodbye.
    Chat nineExchanges() => Chat(
      id: 'chat-1',
      language: Language.spanish,
      title: 'El pan casero',
      createdAt: now,
      turns: [
        for (var i = 1; i < softGoodbyeExchange; i++) ...[
          ChatTurn.learner(text: 'mensaje $i', sentAt: now),
          ChatTurn.partner(text: 'respuesta $i', sentAt: now),
        ],
      ],
    );

    final strip = find.byKey(const ValueKey('chat-strip'));
    final stripLine = find.byKey(const ValueKey('chat-strip-line'));
    final see = find.byKey(const ValueKey('chat-strip-see'));
    final close = find.byKey(const ValueKey('chat-strip-close'));
    final field = find.byKey(const ValueKey('chat-message-field'));

    Future<void> pumpChat(
      WidgetTester tester,
      Chat chat,
      ChatServices s,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      chats.chats.add(chat);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ChatScreen(chat: chat, services: s),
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

    Future<void> typeAndSend(WidgetTester tester, String text) async {
      await tester.enterText(field, text);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pumpAndSettle();
    }

    testWidgets('the size limit\'s sign-off ends a sitting, and what the '
        'check found shows in the strip', (tester) async {
      check
        ..issues = 2
        ..suggestions = 1;
      await pumpChat(tester, nearlyFullChat(), services());
      expect(strip, findsNothing);

      await typeAndSend(tester, 'Y mañana haré otro pan.');

      expect(find.text('This chat has ended'), findsOneWidget);
      expect(strip, findsOneWidget);
      expect(
        tester.widget<Text>(stripLine).data,
        '2 issues, 1 suggestion from this chat',
      );
      expect(see, findsOneWidget);
      expect(close, findsOneWidget);
    });

    testWidgets('the soft goodbye ends a sitting: the strip shows, and the '
        'learner can keep typing with it there', (tester) async {
      await pumpChat(tester, nineExchanges(), services());

      await typeAndSend(tester, 'mensaje 10');

      expect(strip, findsOneWidget);
      expect(
        tester.widget<Text>(stripLine).data,
        '1 issue, 0 suggestions from this chat',
      );
      expect(field, findsOneWidget);

      await typeAndSend(tester, 'una cosa más');
      expect(find.text('una cosa más'), findsOneWidget);
      expect(strip, findsOneWidget);
    });

    testWidgets('no strip when the check found nothing', (tester) async {
      check.issues = 0;
      await pumpChat(tester, nearlyFullChat(), services());

      await typeAndSend(tester, 'Y mañana haré otro pan.');

      expect(check.sent, hasLength(1));
      expect(strip, findsNothing);
    });

    testWidgets('no strip when the check could not be made', (tester) async {
      check.fails = true;
      await pumpChat(tester, nearlyFullChat(), services());

      await typeAndSend(tester, 'Y mañana haré otro pan.');

      expect(check.sent, hasLength(1));
      expect(strip, findsNothing);
    });

    testWidgets('no strip before a sitting ends', (tester) async {
      await pumpChat(tester, nineExchanges().ended(now: now), services());
      // An ended chat opened again shows no strip from before.
      expect(strip, findsNothing);
    });

    testWidgets('the cross closes the strip for good', (tester) async {
      await pumpChat(tester, nineExchanges(), services());
      await typeAndSend(tester, 'mensaje 10');
      expect(strip, findsOneWidget);

      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(strip, findsNothing);

      // Carrying on does not bring it back: no sitting has ended.
      await typeAndSend(tester, 'mensaje 11');
      expect(strip, findsNothing);
    });

    testWidgets('a later sitting that finds more brings a new strip', (
      tester,
    ) async {
      await pumpChat(tester, nineExchanges(), services());
      await typeAndSend(tester, 'mensaje 10');
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(strip, findsNothing);

      // A message long enough to reach the size limit: the partner signs
      // off, which ends the next sitting.
      check
        ..issues = 0
        ..suggestions = 2;
      await typeAndSend(tester, 'b' * chatSizeLimitCharacters);

      expect(find.text('This chat has ended'), findsOneWidget);
      expect(check.sent, hasLength(2));
      expect(check.sent.last.text, 'b' * chatSizeLimitCharacters);
      expect(
        tester.widget<Text>(stripLine).data,
        '0 issues, 2 suggestions from this chat',
      );
    });

    testWidgets('See opens the chat\'s History card for this chat', (
      tester,
    ) async {
      await pumpChat(tester, nineExchanges(), services());
      await typeAndSend(tester, 'mensaje 10');

      await tester.tap(see);
      await tester.pumpAndSettle();

      expect(opened, ['chat-1']);
    });

    testWidgets('See opens the History card, and Back returns to the chat', (
      tester,
    ) async {
      await pumpChat(tester, nineExchanges(), services(realCard: true));
      await typeAndSend(tester, 'mensaje 10');

      await tester.tap(see);
      await tester.pumpAndSettle();

      // The chat's card, as History opens it.
      expect(find.text('Feedback'), findsOneWidget);
      expect(field, findsNothing);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text('Feedback'), findsNothing);
      expect(find.text('mensaje 10'), findsOneWidget);
      expect(field, findsOneWidget);
      // Going to the card is not leaving the chat.
      expect(strip, findsOneWidget);
    });

    testWidgets('without a way to History, the strip has no See', (
      tester,
    ) async {
      await pumpChat(tester, nineExchanges(), services(withSee: false));
      await typeAndSend(tester, 'mensaje 10');

      expect(strip, findsOneWidget);
      expect(see, findsNothing);
      expect(close, findsOneWidget);
    });

    testWidgets('New chat at the end leaves the chat, and its strip goes', (
      tester,
    ) async {
      await pumpChat(tester, nearlyFullChat(), services());
      await typeAndSend(tester, 'Y mañana haré otro pan.');
      expect(strip, findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('chat-ended-new-chat')));
      await tester.pumpAndSettle();

      expect(strip, findsNothing);
    });

    testWidgets('a check that comes back after the learner has left brings '
        'no strip, and nothing goes wrong', (tester) async {
      check.hold = Completer<void>();
      await pumpChat(tester, nineExchanges(), services());
      await typeAndSend(tester, 'mensaje 10');
      expect(strip, findsNothing);

      // Back to the list while the check is still running.
      await tester.tap(find.byKey(const ValueKey('chat-back')));
      await tester.pumpAndSettle();
      check.hold!.complete();
      await tester.pumpAndSettle();

      expect(find.text('The list'), findsOneWidget);
      expect(strip, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a check that comes back after New chat brings no strip to '
        'the new chat', (tester) async {
      check.hold = Completer<void>();
      await pumpChat(tester, nearlyFullChat(), services());
      await typeAndSend(tester, 'Y mañana haré otro pan.');
      await tester.tap(find.byKey(const ValueKey('chat-ended-new-chat')));
      await tester.pumpAndSettle();

      check.hold!.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('chat-empty-hint')), findsOneWidget);
      expect(strip, findsNothing);
    });
  });
}
