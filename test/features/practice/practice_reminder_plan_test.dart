// Offline tests for which days get a practice reminder (build step L.7;
// decision G12). Plain dates and times only: nothing is scheduled on a
// phone and nothing is sent anywhere.
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/conversation/domain/greeting_plan.dart';
import 'package:spanish_correction_app/features/conversation/domain/partner_settings.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_reminder_plan.dart';

void main() {
  final noon = DateTime(2026, 12, 1, 12);
  const sixPm = PracticeReminderSettings();
  const openNow = PracticeGroupTimes(anyOpenNow: true);

  List<DateTime> days(List<PlannedPracticeReminder> plan) => [
    for (final reminder in plan) reminder.when,
  ];

  test('the setting starts on, at 6 pm', () {
    expect(sixPm.on, isTrue);
    expect(sixPm.time, const GreetingTime(18, 0));
  });

  test('no groups at all: no reminders', () {
    expect(
      planPracticeReminders(
        settings: sixPm,
        groups: const PracticeGroupTimes(),
        now: noon,
      ),
      isEmpty,
    );
  });

  test('the reminder switched off: no reminders, even with a group open', () {
    expect(
      planPracticeReminders(
        settings: sixPm.withOn(false),
        groups: openNow,
        now: noon,
      ),
      isEmpty,
    );
  });

  test('a group open now: one reminder a day at the set time, from today', () {
    final plan = planPracticeReminders(
      settings: sixPm,
      groups: openNow,
      now: noon,
    );

    expect(plan, hasLength(practiceReminderDaysAhead));
    expect(plan.first.when, DateTime(2026, 12, 1, 18));
    expect(plan.last.when, DateTime(2026, 12, 14, 18));
    expect(plan.every((r) => r.when.hour == 18 && r.when.minute == 0), isTrue);
    // One a day: no two on the same date.
    expect({for (final r in plan) r.when.day}, hasLength(plan.length));
  });

  test('today\'s time already gone: the first reminder is tomorrow\'s', () {
    final plan = planPracticeReminders(
      settings: sixPm,
      groups: openNow,
      now: DateTime(2026, 12, 1, 19),
    );

    expect(plan.first.when, DateTime(2026, 12, 2, 18));
    expect(plan, hasLength(practiceReminderDaysAhead));
  });

  test('a group that opens in three days: nothing until that day', () {
    final plan = planPracticeReminders(
      settings: sixPm,
      groups: PracticeGroupTimes(unlockTimes: [DateTime(2026, 12, 4, 9)]),
      now: noon,
    );

    expect(plan.first.when, DateTime(2026, 12, 4, 18));
    expect(days(plan), isNot(contains(DateTime(2026, 12, 3, 18))));
  });

  test('a group that opens after that day\'s reminder time waits for the '
      'next day', () {
    final plan = planPracticeReminders(
      settings: sixPm,
      groups: PracticeGroupTimes(unlockTimes: [DateTime(2026, 12, 2, 21)]),
      now: noon,
    );

    expect(plan.first.when, DateTime(2026, 12, 3, 18));
  });

  test('a group that opens exactly at the reminder time counts that day', () {
    final plan = planPracticeReminders(
      settings: sixPm,
      groups: PracticeGroupTimes(unlockTimes: [DateTime(2026, 12, 2, 18)]),
      now: noon,
    );

    expect(plan.first.when, DateTime(2026, 12, 2, 18));
  });

  test('with several waiting groups the soonest decides the first day', () {
    final plan = planPracticeReminders(
      settings: sixPm,
      groups: PracticeGroupTimes(
        unlockTimes: [DateTime(2026, 12, 9, 10), DateTime(2026, 12, 5, 10)],
      ),
      now: noon,
    );

    expect(plan.first.when, DateTime(2026, 12, 5, 18));
  });

  test('a group that opens beyond the days planned ahead: no reminders '
      'yet', () {
    expect(
      planPracticeReminders(
        settings: sixPm,
        groups: PracticeGroupTimes(unlockTimes: [DateTime(2027, 1, 20, 10)]),
        now: noon,
      ),
      isEmpty,
    );
  });

  test('the reminder follows the time the learner set', () {
    final plan = planPracticeReminders(
      settings: sixPm.withTime(const GreetingTime(7, 45)),
      groups: openNow,
      now: noon,
    );

    expect(plan.first.when, DateTime(2026, 12, 2, 7, 45));
  });

  test('the reminders\' numbers are their own, clear of the greetings\'', () {
    final plan = planPracticeReminders(
      settings: sixPm,
      groups: openNow,
      now: noon,
    );
    final ids = {for (final reminder in plan) reminder.id};

    expect(ids, hasLength(plan.length));
    for (final id in ids) {
      expect(id, greaterThanOrEqualTo(firstPracticeReminderNotificationId));
      expect(
        id,
        lessThan(firstPracticeReminderNotificationId + practiceReminderSlots),
      );
      expect(
        id < firstGreetingNotificationId ||
            id >= firstGreetingNotificationId + greetingNotificationSlots,
        isTrue,
      );
    }
  });

  test('the reminder is headed Corregir and has its one line', () {
    expect(practiceReminderTitle, 'Corregir');
    expect(practiceReminderLine.trim(), isNotEmpty);
  });
}
