// Build step 5.3: a tap on a greeting notification brings Home to the
// front and opens the greeting chat. Offline.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/core/services/walkthrough_service.dart';
import 'package:spanish_correction_app/features/conversation/application/chat_services.dart';
import 'package:spanish_correction_app/features/conversation/application/greeting_notifications.dart';
import 'package:spanish_correction_app/features/conversation/application/greeting_opener.dart';
import 'package:spanish_correction_app/features/conversation/domain/partner_settings.dart';
import 'package:spanish_correction_app/features/conversation/presentation/chat_screen.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_repository_controller.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_service.dart';
import 'package:spanish_correction_app/features/home/presentation/home_screen.dart';
import 'package:spanish_correction_app/features/navigation/application/new_items_marker.dart';
import 'package:spanish_correction_app/features/navigation/presentation/app_shell.dart';
import 'package:spanish_correction_app/features/write/application/transcription_service.dart';

import '../conversation/chat_test_support.dart';
import '../introduction/fake_profile_repository.dart';
import 'in_memory_correction_repository.dart';

class _UnusedCorrectionService implements CorrectionService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _UnusedTranscriptionService implements TranscriptionService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  testWidgets('from another tab, a tap on a greeting shows Home and opens '
      'the greeting chat', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = CorrectionRepositoryController(
      InMemoryCorrectionRepository(),
    );
    final marker = NewItemsMarker(repositoryController: controller);
    await tester.runAsync(marker.load);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    var now = DateTime(2026, 12, 5, 17);
    final repository = InMemoryChatRepository()
      ..greetingsHandledUntil = DateTime(2026, 12, 5, 9);
    final partner = FakePartner();
    final notifier = PretendGreetingNotifier();
    final notifications = GreetingNotifications(notifier: notifier);

    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          correctionService: _UnusedCorrectionService(),
          repositoryController: controller,
          transcriptionService: _UnusedTranscriptionService(),
          walkthroughService: WalkthroughService(apiKey: '', model: 'test'),
          newItemsMarker: marker,
          profileRepository: FakeProfileRepository(),
          greetingNotifications: notifications,
          chatServices: ChatServices(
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
          ),
          language: Language.spanish,
          onChangeLanguage: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsNothing);

    now = DateTime(2026, 12, 5, 18, 1);
    notifier.tapGreeting();
    await tester.pump();
    // On the way to the chat, the bar is hidden.
    expect(find.byType(NavigationBar), findsNothing);
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text(partner.opener), findsOneWidget);
    expect(notifications.chatWanted.value, isFalse);

    await tester.tap(find.byKey(const ValueKey('chat-back')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const ValueKey('home-greeting')), findsOneWidget);
  });
}
