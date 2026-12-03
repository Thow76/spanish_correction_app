import 'package:spanish_correction_app/features/practice/application/practice_reminders.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_reminder_plan.dart';

/// A pretend phone for the practice reminder (build step L.7): it keeps
/// what is waiting to be shown, counts how often permission was asked, and
/// lets a test tap a reminder.
class PretendPracticeReminderNotifier implements PracticeReminderNotifier {
  /// The reminders waiting to be shown, by their number.
  final Map<int, PlannedPracticeReminder> waiting = {};

  /// Every number that was taken back, in order.
  final List<int> cancelled = [];

  /// What the learner answers, and what the phone's settings say.
  bool allowed = true;

  /// Makes every call fail, as a phone without the notifications part would.
  bool broken = false;

  /// Whether a tap on a reminder is what opened the app.
  bool appOpenedByReminder = false;

  int timesAsked = 0;

  void Function()? _onTap;

  /// The learner taps a reminder while the app is running.
  void tapReminder() => _onTap?.call();

  void _check() {
    if (broken) {
      throw StateError('No notifications on this phone');
    }
  }

  @override
  Future<bool> askPermission() async {
    _check();
    timesAsked++;
    return allowed;
  }

  @override
  Future<bool> isAllowed() async {
    _check();
    return allowed;
  }

  @override
  Future<void> scheduleReminder(PlannedPracticeReminder reminder) async {
    _check();
    waiting[reminder.id] = reminder;
  }

  @override
  Future<void> cancel(int id) async {
    _check();
    cancelled.add(id);
    waiting.remove(id);
  }

  @override
  Future<bool> openedByReminder() async {
    _check();
    return appOpenedByReminder;
  }

  @override
  void listenForReminderTaps(void Function() onTap) => _onTap = onTap;
}
