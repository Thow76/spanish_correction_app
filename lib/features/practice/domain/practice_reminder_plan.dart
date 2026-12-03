import '../../conversation/domain/partner_settings.dart' show GreetingTime;

/// The learner's setting for the daily practice reminder (decision G12;
/// build step L.7): whether there is one, and at what time of day.
///
/// The time is kept while the reminder is switched off, so switching back
/// on brings it back.
class PracticeReminderSettings {
  const PracticeReminderSettings({this.on = true, this.time = firstTime});

  /// The time the reminder starts at: 6 pm (decision G12).
  static const firstTime = GreetingTime(18, 0);

  /// Whether the reminder is sent at all. On to start with.
  final bool on;

  /// The time of day it is sent at, on the days that get one.
  final GreetingTime time;

  PracticeReminderSettings withOn(bool on) =>
      PracticeReminderSettings(on: on, time: time);

  PracticeReminderSettings withTime(GreetingTime time) =>
      PracticeReminderSettings(on: on, time: time);

  @override
  bool operator ==(Object other) =>
      other is PracticeReminderSettings && other.on == on && other.time == time;

  @override
  int get hashCode => Object.hash(on, time);

  @override
  String toString() => 'PracticeReminderSettings($on, ${time.toStored()})';
}

/// The heading the practice reminder carries.
const practiceReminderTitle = 'Corregir';

/// The line the practice reminder shows.
///
/// PLACEHOLDER: Andrew writes the final wording. Change it here and
/// nowhere else.
const practiceReminderLine = 'You have a practice group ready to play.';

/// How many days of reminders are set up in advance each time the plan is
/// made. The plan is made again whenever the setting changes, whenever a
/// group changes and each time the app starts, so in normal use it never
/// runs out. If the app is not opened for this many days, the reminders
/// stop until it is opened again.
const practiceReminderDaysAhead = 14;

/// The numbers the phone knows practice reminders by:
/// [firstPracticeReminderNotificationId] up to, but not including,
/// [firstPracticeReminderNotificationId] + [practiceReminderSlots]. They
/// sit well clear of the greetings' numbers (5200 onwards, build step 5.2),
/// and nothing else in the app may use a number in this range.
const firstPracticeReminderNotificationId = 5700;
const practiceReminderSlots = practiceReminderDaysAhead;

/// What the plan needs to know about the Guided groups, read from the
/// practice database (the unlock times step P.9 stores).
class PracticeGroupTimes {
  const PracticeGroupTimes({
    this.anyOpenNow = false,
    this.unlockTimes = const [],
  });

  /// Whether at least one group can be played now and has not been played
  /// through yet.
  final bool anyOpenNow;

  /// When each waiting group's next stage opens.
  final List<DateTime> unlockTimes;
}

/// One practice reminder waiting to be shown.
class PlannedPracticeReminder {
  const PlannedPracticeReminder({required this.id, required this.when});

  /// The number the phone knows this notification by.
  final int id;

  /// When it is shown, on the phone's own clock.
  final DateTime when;

  @override
  String toString() => 'PlannedPracticeReminder($id, $when)';
}

/// The practice reminders due after [now]: at most one a day, at the set
/// time, for the next [daysAhead] days, earliest first.
///
/// A day gets a reminder only if at least one group is open at the
/// reminder's time on that day (decision G12): a group that is open now is
/// taken to be still open, since the plan is made again as soon as a group
/// is played through; a waiting group counts from the day its stage opens.
/// So with a group opening tomorrow at noon, the first reminder is
/// tomorrow's; with one opening tomorrow at 9 pm and the reminder at 6 pm,
/// it is the day after.
///
/// A time that has already passed today is left out. With the reminder
/// off, or no group open on any of the days, the plan is empty.
List<PlannedPracticeReminder> planPracticeReminders({
  required PracticeReminderSettings settings,
  required PracticeGroupTimes groups,
  required DateTime now,
  int daysAhead = practiceReminderDaysAhead,
}) {
  if (!settings.on) {
    return const [];
  }
  if (!groups.anyOpenNow && groups.unlockTimes.isEmpty) {
    return const [];
  }
  final planned = <PlannedPracticeReminder>[];
  for (var day = 0; day <= daysAhead; day++) {
    if (planned.length >= daysAhead) {
      break;
    }
    // Built from the calendar date, not by adding 24 hours, so a change of
    // the clocks does not move the reminder by an hour.
    final when = DateTime(
      now.year,
      now.month,
      now.day + day,
      settings.time.hour,
      settings.time.minute,
    );
    if (!when.isAfter(now)) {
      continue;
    }
    final openThen =
        groups.anyOpenNow ||
        groups.unlockTimes.any((opens) => !opens.isAfter(when));
    if (!openThen) {
      continue;
    }
    planned.add(
      PlannedPracticeReminder(
        id: firstPracticeReminderNotificationId + planned.length,
        when: when,
      ),
    );
  }
  return planned;
}
