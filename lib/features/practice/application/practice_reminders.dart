import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/enums/language.dart';
import '../../conversation/application/greeting_notifications.dart';
import '../data/practice_reminder_settings_store.dart';
import '../domain/practice_reminder_plan.dart';
import 'guided_practice.dart';

/// What the practice reminder needs from the phone's notifications. The
/// app's own is `LocalGreetingNotifier`, shared with the partner's
/// greetings (build step 5.2); tests use a pretend one.
abstract class PracticeReminderNotifier {
  /// Asks the learner to allow notifications. True if they are allowed.
  Future<bool> askPermission();

  /// Whether the phone will show this app's notifications.
  Future<bool> isAllowed();

  /// Sets [reminder] to be shown at its time.
  Future<void> scheduleReminder(PlannedPracticeReminder reminder);

  /// Takes back the waiting notification with this number, if there is one.
  Future<void> cancel(int id);

  /// Whether the app was opened, from closed, by a tap on a practice
  /// reminder.
  Future<bool> openedByReminder();

  /// Calls [onTap] each time a practice reminder is tapped while the app
  /// is running.
  void listenForReminderTaps(void Function() onTap);
}

/// Reads what the plan needs about the Guided groups.
typedef PracticeGroupTimesReader = Future<PracticeGroupTimes> Function();

/// The Guided groups of the games as the reminder sees them: whether any
/// can be played now, and when each waiting one opens. A revision group
/// counts as open once it holds enough to be played. Spanish only, as the
/// games are for now.
Future<PracticeGroupTimes> readPracticeGroupTimes(
  GuidedPractice practice,
) async {
  final language = Language.spanish.name;
  final open = await practice.openGroups(language: language);
  final waiting = await practice.waitingGroups(language: language);
  final revision = await practice.revisionGroups(language: language);
  return PracticeGroupTimes(
    anyOpenNow: open.isNotEmpty || revision.any((group) => group.isPlayable),
    unlockTimes: [for (final group in waiting) group.unlocksAt!],
  );
}

/// Keeps the phone's daily practice reminder in step with the setting and
/// with the Guided groups (decision G12; build step L.7).
///
/// One reminder a day at the set time, only on days when at least one
/// group is open. [refresh] is called each time the app starts,
/// [settingsChanged] each time the learner changes the setting, and
/// [groupsChanged] each time a group is made, played through or passes.
/// Each takes back every practice reminder still waiting and sets them up
/// again. The partner's greetings are never touched.
///
/// Permission is asked once, the first time there is a reminder to set,
/// and not at all if the greetings have already asked.
///
/// Nothing here is allowed to stop the app: if the phone refuses, the
/// reminders are simply not shown.
class PracticeReminders {
  PracticeReminders({
    required this.notifier,
    required PracticeGroupTimesReader readGroups,
    this.store = const PracticeReminderSettingsStore(),
    DateTime Function()? now,
  }) : _readGroups = readGroups,
       _now = now ?? DateTime.now {
    try {
      notifier.listenForReminderTaps(_askForLearn);
    } catch (_) {
      // Taps then only open the app.
    }
  }

  final PracticeReminderNotifier notifier;
  final PracticeReminderSettingsStore store;
  final PracticeGroupTimesReader _readGroups;
  final DateTime Function() _now;

  /// True from a tap on a practice reminder until the app has shown Learn.
  /// The bottom bar listens, switches to Learn and sets it back to false.
  final ValueNotifier<bool> learnWanted = ValueNotifier(false);

  bool _checkedHowAppOpened = false;

  void _askForLearn() => learnWanted.value = true;

  /// Each time the app starts.
  Future<void> refresh() async {
    await _noteHowAppOpened();
    try {
      await _apply(await store.load());
    } catch (_) {
      // A reminder is not worth stopping the app for.
    }
  }

  /// Each time the learner changes the setting.
  Future<void> settingsChanged(PracticeReminderSettings settings) async {
    try {
      await _apply(settings);
    } catch (_) {
      // As above.
    }
  }

  /// Each time a Guided group is made, a round is finished or a group
  /// passes: which days get a reminder may have changed. The games'
  /// screens call this (steps L.2 and L.4).
  Future<void> groupsChanged() async {
    try {
      await _apply(await store.load());
    } catch (_) {
      // As above.
    }
  }

  /// Whether the reminder is switched on but the phone will not show it,
  /// because notifications are not allowed for this app.
  Future<bool> isBlocked(PracticeReminderSettings settings) async {
    if (!settings.on) {
      return false;
    }
    try {
      return !await notifier.isAllowed();
    } catch (_) {
      return false;
    }
  }

  /// If a tap on a reminder is what opened the app, Learn is asked for.
  /// Looked at once, the first time the app starts.
  Future<void> _noteHowAppOpened() async {
    if (_checkedHowAppOpened) {
      return;
    }
    _checkedHowAppOpened = true;
    try {
      if (await notifier.openedByReminder()) {
        _askForLearn();
      }
    } catch (_) {
      // The app then opens where it always does.
    }
  }

  Future<void> _apply(PracticeReminderSettings settings) async {
    final planned = planPracticeReminders(
      settings: settings,
      groups: settings.on ? await _readGroups() : const PracticeGroupTimes(),
      now: _now(),
    );
    if (planned.isNotEmpty) {
      await _askPermissionOnce();
    }
    for (var slot = 0; slot < practiceReminderSlots; slot++) {
      await notifier.cancel(firstPracticeReminderNotificationId + slot);
    }
    for (final reminder in planned) {
      await notifier.scheduleReminder(reminder);
    }
  }

  /// The greetings and the reminder share the one question, so the learner
  /// is asked to allow notifications only once in all.
  Future<void> _askPermissionOnce() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(GreetingNotifications.keyPermissionAsked) ?? false) {
      return;
    }
    await prefs.setBool(GreetingNotifications.keyPermissionAsked, true);
    await notifier.askPermission();
  }
}
