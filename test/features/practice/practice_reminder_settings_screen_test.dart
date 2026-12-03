// Offline tests for the practice reminder's setting (build step L.7;
// decision G12) and for a tap on a reminder opening Learn. The phone is a
// pretend one.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/core/services/walkthrough_service.dart';
import 'package:spanish_correction_app/features/conversation/domain/partner_settings.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_repository_controller.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_service.dart';
import 'package:spanish_correction_app/features/navigation/application/new_items_marker.dart';
import 'package:spanish_correction_app/features/navigation/presentation/app_shell.dart';
import 'package:spanish_correction_app/features/practice/application/practice_reminders.dart';
import 'package:spanish_correction_app/features/practice/data/practice_reminder_settings_store.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_reminder_plan.dart';
import 'package:spanish_correction_app/features/practice/presentation/practice_reminder_settings_screen.dart';
import 'package:spanish_correction_app/features/write/application/transcription_service.dart';

import '../introduction/fake_profile_repository.dart';
import '../navigation/in_memory_correction_repository.dart';
import 'practice_reminder_test_support.dart';

/// Nothing in these tests checks a text or transcribes speech.
class _UnusedCorrectionService implements CorrectionService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _UnusedTranscriptionService implements TranscriptionService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  const store = PracticeReminderSettingsStore();
  final noon = DateTime(2026, 12, 1, 12);

  late PretendPracticeReminderNotifier notifier;
  late PracticeReminders reminders;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notifier = PretendPracticeReminderNotifier();
    reminders = PracticeReminders(
      notifier: notifier,
      readGroups: () async => const PracticeGroupTimes(anyOpenNow: true),
      now: () => noon,
    );
  });

  /// Shows the setting's screen. The clock dialog is answered with [picks]
  /// in turn; a null pick is the learner cancelling.
  Future<void> pumpScreen(
    WidgetTester tester, {
    List<GreetingTime?> picks = const [],
    bool withReminders = true,
  }) async {
    final remaining = [...picks];
    await tester.pumpWidget(
      MaterialApp(
        home: PracticeReminderSettingsScreen(
          pickTime: (context, initial) async => remaining.removeAt(0),
          reminders: withReminders ? reminders : null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('the setting', () {
    testWidgets('starts on, at 6 pm', (tester) async {
      await pumpScreen(tester);

      final reminder = tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('practice-reminder-switch')),
      );
      expect(reminder.value, isTrue);
      expect(find.text('6:00 pm'), findsOne);
      expect(
        find.byKey(const ValueKey('practice-reminder-blocked')),
        findsNothing,
      );
    });

    testWidgets('changing the time shows it, saves it and moves the '
        'reminders', (tester) async {
      await pumpScreen(tester, picks: const [GreetingTime(7, 30)]);

      await tester.tap(find.byKey(const ValueKey('practice-reminder-time')));
      await tester.pumpAndSettle();

      expect(find.text('7:30 am'), findsOne);
      expect((await store.load()).time, const GreetingTime(7, 30));
      expect(notifier.waiting, isNotEmpty);
      expect(
        notifier.waiting.values.every(
          (r) => r.when.hour == 7 && r.when.minute == 30,
        ),
        isTrue,
      );
    });

    testWidgets('cancelling the clock changes nothing', (tester) async {
      await pumpScreen(tester, picks: const [null]);

      await tester.tap(find.byKey(const ValueKey('practice-reminder-time')));
      await tester.pumpAndSettle();

      expect(find.text('6:00 pm'), findsOne);
      expect((await store.load()).time, const GreetingTime(18, 0));
    });

    testWidgets('switching off hides the time, saves, and takes the '
        'reminders back; switching on brings the time back', (tester) async {
      await store.save(
        const PracticeReminderSettings(time: GreetingTime(20, 15)),
      );
      await reminders.refresh();
      expect(notifier.waiting, isNotEmpty);
      await pumpScreen(tester);

      await tester.tap(find.byKey(const ValueKey('practice-reminder-switch')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('practice-reminder-time')),
        findsNothing,
      );
      expect((await store.load()).on, isFalse);
      expect(notifier.waiting, isEmpty);

      await tester.tap(find.byKey(const ValueKey('practice-reminder-switch')));
      await tester.pumpAndSettle();

      expect(find.text('8:15 pm'), findsOne);
      expect((await store.load()).on, isTrue);
      expect(notifier.waiting, isNotEmpty);
    });

    testWidgets('says so when the phone does not allow notifications', (
      tester,
    ) async {
      notifier.allowed = false;
      await pumpScreen(tester);

      expect(find.byKey(const ValueKey('practice-reminder-blocked')), findsOne);
    });

    testWidgets('with no phone part, the setting is still saved', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        picks: const [GreetingTime(9, 0)],
        withReminders: false,
      );

      await tester.tap(find.byKey(const ValueKey('practice-reminder-time')));
      await tester.pumpAndSettle();

      expect((await store.load()).time, const GreetingTime(9, 0));
      expect(notifier.waiting, isEmpty);
    });
  });

  group('in the app', () {
    Future<void> pumpShell(
      WidgetTester tester, {
      Language language = Language.spanish,
    }) async {
      // A phone-sized screen.
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final controller = CorrectionRepositoryController(
        InMemoryCorrectionRepository(),
      );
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
            practiceReminders: reminders,
            language: language,
            onChangeLanguage: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    int selectedPlace(WidgetTester tester) =>
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

    testWidgets('the settings sheet opens the practice reminder', (
      tester,
    ) async {
      await pumpShell(tester);

      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('settings-practice-reminder')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PracticeReminderSettingsScreen), findsOne);
      expect(find.text('6:00 pm'), findsOne);
    });

    testWidgets('Portuguese has no practice reminder in settings', (
      tester,
    ) async {
      await pumpShell(tester, language: Language.portuguese);

      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('settings-practice-reminder')),
        findsNothing,
      );
    });

    testWidgets('a tap on a reminder shows Learn, closing a page opened '
        'over the bar', (tester) async {
      await pumpShell(tester);
      expect(selectedPlace(tester), 0);
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('settings-practice-reminder')),
      );
      await tester.pumpAndSettle();

      notifier.tapReminder();
      await tester.pumpAndSettle();

      expect(find.byType(PracticeReminderSettingsScreen), findsNothing);
      expect(selectedPlace(tester), 3);
      expect(reminders.learnWanted.value, isFalse);
    });

    testWidgets('the app opened by a tap on a reminder starts on Learn', (
      tester,
    ) async {
      notifier.appOpenedByReminder = true;
      await reminders.refresh();

      await pumpShell(tester);

      expect(selectedPlace(tester), 3);
      expect(reminders.learnWanted.value, isFalse);
    });
  });
}
