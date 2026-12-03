// Offline tests for keeping the phone's practice reminders in step with
// the setting and the Guided groups (build step L.7; decision G12). The
// phone is a pretend one and the database is held in memory: nothing is
// scheduled and nothing is sent anywhere.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/features/conversation/application/greeting_notifications.dart';
import 'package:spanish_correction_app/features/conversation/domain/greeting_plan.dart';
import 'package:spanish_correction_app/features/conversation/domain/partner_settings.dart';
import 'package:spanish_correction_app/features/practice/application/guided_practice.dart';
import 'package:spanish_correction_app/features/practice/application/practice_reminders.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/data/practice_reminder_settings_store.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_reminder_plan.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';

import '../conversation/chat_test_support.dart';
import 'practice_reminder_test_support.dart';

void main() {
  final noon = DateTime(2026, 12, 1, 12);
  const sixPm = PracticeReminderSettings();

  late PretendPracticeReminderNotifier notifier;
  late PracticeGroupTimes groups;
  late PracticeReminders reminders;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notifier = PretendPracticeReminderNotifier();
    groups = const PracticeGroupTimes(anyOpenNow: true);
    reminders = PracticeReminders(
      notifier: notifier,
      readGroups: () async => groups,
      now: () => noon,
    );
  });

  test('starting the app with a group open sets a reminder a day at '
      '6 pm', () async {
    await reminders.refresh();

    expect(notifier.waiting, hasLength(practiceReminderDaysAhead));
    expect(notifier.waiting.values.every((r) => r.when.hour == 18), isTrue);
  });

  test('starting the app with no groups sets nothing and asks '
      'nothing', () async {
    groups = const PracticeGroupTimes();

    await reminders.refresh();

    expect(notifier.waiting, isEmpty);
    expect(notifier.timesAsked, 0);
  });

  test('starting the app sets the reminders from the saved setting', () async {
    await const PracticeReminderSettingsStore().save(
      sixPm.withTime(const GreetingTime(20, 30)),
    );

    await reminders.refresh();

    expect(
      notifier.waiting.values.every(
        (r) => r.when.hour == 20 && r.when.minute == 30,
      ),
      isTrue,
    );
  });

  test('switching the reminder off takes every one back', () async {
    await reminders.refresh();
    await reminders.settingsChanged(sixPm.withOn(false));

    expect(notifier.waiting, isEmpty);
  });

  test('changing the time replaces the old reminders', () async {
    await reminders.refresh();
    await reminders.settingsChanged(sixPm.withTime(const GreetingTime(8, 0)));

    expect(notifier.waiting, hasLength(practiceReminderDaysAhead));
    expect(notifier.waiting.values.every((r) => r.when.hour == 8), isTrue);
  });

  test('when the open group passes, the reminders wait for the day it '
      'opens again', () async {
    await reminders.refresh();
    expect(
      notifier.waiting.values.map((r) => r.when),
      contains(DateTime(2026, 12, 1, 18)),
    );

    groups = PracticeGroupTimes(unlockTimes: [DateTime(2026, 12, 3, 12)]);
    await reminders.groupsChanged();

    final days = notifier.waiting.values.map((r) => r.when).toList()..sort();
    expect(days.first, DateTime(2026, 12, 3, 18));
  });

  test('only the reminders\' own numbers are ever taken back, never a '
      'greeting\'s', () async {
    await reminders.refresh();
    await reminders.settingsChanged(sixPm.withOn(false));

    expect(notifier.cancelled, isNotEmpty);
    for (final id in notifier.cancelled) {
      expect(
        id < firstGreetingNotificationId ||
            id >= firstGreetingNotificationId + greetingNotificationSlots,
        isTrue,
      );
    }
  });

  test('permission is asked once, the first time there is a reminder to '
      'set', () async {
    await reminders.refresh();
    await reminders.groupsChanged();
    await reminders.settingsChanged(sixPm.withTime(const GreetingTime(9, 0)));

    expect(notifier.timesAsked, 1);
  });

  test('permission is not asked again if the greetings already '
      'asked', () async {
    final greetings = PretendGreetingNotifier();
    await GreetingNotifications(
      notifier: greetings,
      now: () => noon,
    ).settingsChanged(
      PartnerSettings(greetingsOn: true, times: const [GreetingTime(18, 0)]),
    );
    expect(greetings.timesAsked, 1);

    await reminders.refresh();

    expect(notifier.timesAsked, 0);
    expect(notifier.waiting, hasLength(practiceReminderDaysAhead));
  });

  test('a phone that refuses does not stop the app', () async {
    notifier.broken = true;

    await reminders.refresh();
    await reminders.settingsChanged(sixPm);
    await reminders.groupsChanged();

    expect(await reminders.isBlocked(sixPm), isFalse);
  });

  test('the reminder on but notifications not allowed counts as '
      'blocked', () async {
    notifier.allowed = false;

    expect(await reminders.isBlocked(sixPm), isTrue);
    expect(await reminders.isBlocked(sixPm.withOn(false)), isFalse);
  });

  test('a tap on a reminder while the app is running asks for Learn', () {
    expect(reminders.learnWanted.value, isFalse);

    notifier.tapReminder();

    expect(reminders.learnWanted.value, isTrue);
  });

  test('the app opened by a tap on a reminder asks for Learn, once', () async {
    notifier.appOpenedByReminder = true;

    await reminders.refresh();
    expect(reminders.learnWanted.value, isTrue);

    // Learn has been shown; a later refresh does not ask for it again.
    reminders.learnWanted.value = false;
    await reminders.refresh();
    expect(reminders.learnWanted.value, isFalse);
  });

  test('the app opened in the ordinary way does not ask for Learn', () async {
    await reminders.refresh();

    expect(reminders.learnWanted.value, isFalse);
  });

  group('read from the practice database', () {
    late PracticeDatabase database;
    late GuidedPractice practice;
    late DateTime now;

    setUp(() {
      now = noon;
      database = PracticeDatabase(NativeDatabase.memory(), clock: () => now);
      practice = GuidedPractice(database);
      reminders = PracticeReminders(
        notifier: notifier,
        readGroups: () => readPracticeGroupTimes(practice),
        now: () => now,
      );
    });

    tearDown(() => database.close());

    Future<List<String>> addMistakes(int count) async {
      final ids = [for (var i = 1; i <= count; i++) 'm$i'];
      for (final id in ids) {
        await database
            .into(database.practiceItems)
            .insert(
              PracticeItemsCompanion.insert(
                id: Value(id),
                language: 'spanish',
                originalSentence: 'Estoy pensando de cambiar de trabajo.',
                correctedSentence: 'Estoy pensando en cambiar de trabajo.',
                originalPhrase: 'de',
                correctedPhrase: 'en',
                category: PracticeCategory.grammar,
                subcategory: const Value(PracticeSubcategory.prepositions),
                inputMode: PracticeInputMode.typed,
              ),
            );
      }
      return ids;
    }

    test('no groups: no reminders', () async {
      await addMistakes(5);

      await reminders.refresh();

      expect(notifier.waiting, isEmpty);
    });

    test('a new group is open, so the reminders start today; once it '
        'passes they wait for the day its next stage opens', () async {
      final ids = await addMistakes(5);
      final group = (await practice.makeHandPickedGroups(
        language: 'spanish',
        itemIds: ids,
      )).single;

      await reminders.groupsChanged();
      var days = notifier.waiting.values.map((r) => r.when).toList()..sort();
      expect(days.first, DateTime(2026, 12, 1, 18));

      final result = await practice.finishRound(
        groupId: group.id,
        rightByItem: {for (final id in ids) id: true},
      );
      final opens = result.unlocksAt!;
      await reminders.groupsChanged();

      days = notifier.waiting.values.map((r) => r.when).toList()..sort();
      expect(days, isNotEmpty);
      expect(days.first.isBefore(opens), isFalse);
      expect(days.first.difference(opens) < const Duration(days: 1), isTrue);
      expect(days.first.hour, 18);
    });
  });
}
