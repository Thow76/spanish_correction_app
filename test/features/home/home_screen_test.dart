import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/core/services/walkthrough_service.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_services.dart';
import 'package:spanish_correction_app/features/conversation/data/chat_microphone_settings_store.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/conversation/presentation/chat_screen.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_repository_controller.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_service.dart';
import 'package:spanish_correction_app/features/home/presentation/home_screen.dart';
import 'package:spanish_correction_app/features/navigation/application/new_items_marker.dart';
import 'package:spanish_correction_app/features/navigation/presentation/app_shell.dart';
import 'package:spanish_correction_app/features/write/application/transcription_service.dart';
import 'package:spanish_correction_app/features/write/presentation/write_screen.dart';

import '../conversation/chat_test_support.dart';
import '../introduction/fake_profile_repository.dart';
import '../navigation/in_memory_correction_repository.dart';

/// Nothing in these tests checks a text or transcribes speech.
class _UnusedCorrectionService implements CorrectionService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _UnusedTranscriptionService implements TranscriptionService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// Build step 3.1: Home is the first place in the bottom bar (decision B1),
/// with Check a phrase in the band under the header (B2, B5) and no
/// Scrapbook or Goals yet (F1). Portuguese keeps today's Write page (F1).
void main() {
  late CorrectionRepositoryController controller;

  Future<void> pumpShell(
    WidgetTester tester,
    Language language, {
    ChatServices? chatServices,
  }) async {
    // A phone-sized screen, so the pages lay out as on a phone.
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final marker = NewItemsMarker(repositoryController: controller);
    await tester.runAsync(marker.load);
    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          correctionService: _UnusedCorrectionService(),
          repositoryController: controller,
          transcriptionService: _UnusedTranscriptionService(),
          walkthroughService: WalkthroughService(apiKey: '', model: 'test'),
          newItemsMarker: marker,
          profileRepository: FakeProfileRepository(),
          chatServices: chatServices,
          language: language,
          onChangeLanguage: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    controller = CorrectionRepositoryController(InMemoryCorrectionRepository());
  });

  testWidgets('Spanish opens on Home, with Check a phrase in the band', (
    tester,
  ) async {
    await pumpShell(tester, Language.spanish);

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(WriteScreen), findsNothing);

    // The bar still has four places; the first is Home, not Write.
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Write'), findsNothing);

    expect(find.text('Check a phrase'), findsOneWidget);
    expect(find.text('Scrapbook'), findsNothing);
    expect(find.text('Goals'), findsNothing);
    expect(find.text('No chats yet'), findsOneWidget);
  });

  testWidgets('Check a phrase opens the Write page, and back returns to Home', (
    tester,
  ) async {
    await pumpShell(tester, Language.spanish);

    await tester.tap(find.byKey(const ValueKey('home-check-a-phrase')));
    await tester.pumpAndSettle();
    expect(find.byType(WriteScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    // The page is today's Write page as it is.
    expect(
      find.text("Write or record - we'll handle the rest."),
      findsOneWidget,
    );

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(WriteScreen), findsNothing);
  });

  group('the chats on Home (build step 3.4)', () {
    late InMemoryChatRepository repository;
    late FakePartner partner;
    final now = DateTime(2026, 11, 30, 9);

    ChatServices services() => ChatServices(
      repository: repository,
      partner: partner.client,
      speech: FakeLiveSpeech(),
      now: () => now,
    );

    Chat chat(String id, String title, DateTime at) => Chat(
      id: id,
      language: Language.spanish,
      title: title,
      createdAt: at,
      turns: [
        ChatTurn.learner(text: 'Hola desde $id.', sentAt: at),
        ChatTurn.partner(text: 'Respuesta en $id.', sentAt: at),
      ],
    );

    setUp(() {
      repository = InMemoryChatRepository();
      partner = FakePartner();
    });

    testWidgets('with no chats, Home says so and offers New chat', (
      tester,
    ) async {
      await pumpShell(tester, Language.spanish, chatServices: services());

      expect(find.text('No chats yet'), findsOneWidget);
      expect(find.text('+ New chat'), findsOneWidget);
    });

    testWidgets('the chats are listed newest first, each with its title', (
      tester,
    ) async {
      await repository.saveChat(
        chat('a', 'Planes para el verano', DateTime(2026, 11, 28, 10)),
      );
      await repository.saveChat(
        chat('b', 'El pan casero', DateTime(2026, 11, 30, 8)),
      );
      await pumpShell(tester, Language.spanish, chatServices: services());

      expect(find.text('No chats yet'), findsNothing);
      final newer = tester.getCenter(find.text('El pan casero')).dy;
      final older = tester.getCenter(find.text('Planes para el verano')).dy;
      expect(newer, lessThan(older));
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Saturday 28 November'), findsOneWidget);
    });

    testWidgets('tapping a chat opens it without the icons or the bottom '
        'bar, and the back link returns to the list', (tester) async {
      await repository.saveChat(
        chat('b', 'El pan casero', DateTime(2026, 11, 30, 8)),
      );
      await pumpShell(tester, Language.spanish, chatServices: services());

      await tester.tap(find.byKey(const ValueKey('home-chat-b')));
      await tester.pumpAndSettle();

      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.text('Respuesta en b.'), findsOneWidget);
      expect(find.text('Check a phrase'), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.byKey(const ValueKey('chat-back')));
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Check a phrase'), findsOneWidget);
    });

    testWidgets('New chat opens an empty chat; leaving it without writing '
        'adds nothing to the list', (tester) async {
      await pumpShell(tester, Language.spanish, chatServices: services());

      await tester.tap(find.byKey(const ValueKey('home-new-chat')));
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.text('Nuevo chat'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('chat-back')));
      await tester.pumpAndSettle();
      expect(find.text('No chats yet'), findsOneWidget);
      expect(repository.chats, isEmpty);
    });

    testWidgets('a chat the learner starts joins the list with the title '
        'the partner gave it', (tester) async {
      await pumpShell(tester, Language.spanish, chatServices: services());

      await tester.tap(find.byKey(const ValueKey('home-new-chat')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('chat-message-field')),
        'Hoy hice pan.',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('chat-send')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-back')));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('No chats yet'), findsNothing);
      expect(find.text('El pan casero'), findsOneWidget);
      expect(find.text('Respuesta 1'), findsOneWidget);
    });

    testWidgets('without the chat services Home shows no New chat', (
      tester,
    ) async {
      await pumpShell(tester, Language.spanish);

      expect(find.text('+ New chat'), findsNothing);
      expect(find.text('No chats yet'), findsOneWidget);
    });
  });

  group('the setting "Show my words as I speak" (decision B3a)', () {
    final theSwitch = find.byKey(
      const ValueKey('settings-show-words-as-i-speak'),
    );

    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
    }

    testWidgets('is on the settings page, off to start with', (tester) async {
      await pumpShell(tester, Language.spanish);
      await openSettings(tester);

      expect(find.text('Show my words as I speak'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(theSwitch).value, isFalse);
      expect(
        await const ChatMicrophoneSettingsStore().showWordsAsISpeak(),
        isFalse,
      );
    });

    testWidgets('switching it on is remembered, and so is switching it '
        'off again', (tester) async {
      await pumpShell(tester, Language.spanish);
      await openSettings(tester);

      await tester.tap(theSwitch);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(theSwitch).value, isTrue);
      expect(
        await const ChatMicrophoneSettingsStore().showWordsAsISpeak(),
        isTrue,
      );

      await tester.tap(theSwitch);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(theSwitch).value, isFalse);
      expect(
        await const ChatMicrophoneSettingsStore().showWordsAsISpeak(),
        isFalse,
      );
    });

    testWidgets('a stored "on" shows as on when the app opens', (tester) async {
      SharedPreferences.setMockInitialValues({
        ChatMicrophoneSettingsStore.keyShowWordsAsISpeak: true,
      });
      await pumpShell(tester, Language.spanish);
      await openSettings(tester);

      expect(tester.widget<SwitchListTile>(theSwitch).value, isTrue);
    });

    testWidgets('is not shown for Portuguese, which has no chats', (
      tester,
    ) async {
      await pumpShell(tester, Language.portuguese);
      await openSettings(tester);

      expect(theSwitch, findsNothing);
    });
  });

  testWidgets('Portuguese keeps the Write tab', (tester) async {
    await pumpShell(tester, Language.portuguese);

    expect(find.byType(WriteScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.text('Write'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
  });
}
