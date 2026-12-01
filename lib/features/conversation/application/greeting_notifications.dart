import 'package:shared_preferences/shared_preferences.dart';

import '../data/partner_settings_store.dart';
import '../domain/greeting_plan.dart';
import '../domain/partner_settings.dart';

/// What the greetings need from the phone's notifications. The app's own
/// is `LocalGreetingNotifier`; tests use a pretend one.
abstract class GreetingNotifier {
  /// Asks the learner to allow notifications. True if they are allowed.
  Future<bool> askPermission();

  /// Whether the phone will show this app's notifications.
  Future<bool> isAllowed();

  /// Sets [greeting] to be shown at its time.
  Future<void> schedule(PlannedGreeting greeting);

  /// Takes back the waiting notification with this number, if there is one.
  Future<void> cancel(int id);
}

/// Keeps the phone's greeting notifications in step with the partner
/// settings (decision B4, part 3; build step 5.2).
///
/// [refresh] is called each time the app starts and [settingsChanged] each
/// time the learner changes the settings. Both take back every greeting
/// notification still waiting and set them up again from the settings, so
/// switching greetings off leaves none. Permission is asked once, the first
/// time greetings are found switched on.
///
/// Nothing here is allowed to stop the app: if the phone refuses, the
/// greetings are simply not shown.
class GreetingNotifications {
  GreetingNotifications({
    required this.notifier,
    this.store = const PartnerSettingsStore(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final GreetingNotifier notifier;
  final PartnerSettingsStore store;
  final DateTime Function() _now;

  /// Remembers that the learner has been asked to allow notifications, so
  /// they are asked only once.
  static const keyPermissionAsked = 'partner_greetings_permission_asked';

  /// Each time the app starts.
  Future<void> refresh() async {
    try {
      await _apply(await store.load());
    } catch (_) {
      // Greetings are not worth stopping the app for.
    }
  }

  /// Each time the learner changes the partner settings.
  Future<void> settingsChanged(PartnerSettings settings) async {
    try {
      await _apply(settings);
    } catch (_) {
      // As above.
    }
  }

  /// Whether greetings are switched on but the phone will not show them,
  /// because notifications are not allowed for this app.
  Future<bool> isBlocked(PartnerSettings settings) async {
    if (!settings.greetingsOn) {
      return false;
    }
    try {
      return !await notifier.isAllowed();
    } catch (_) {
      return false;
    }
  }

  Future<void> _apply(PartnerSettings settings) async {
    final planned = planGreetings(settings, _now());
    if (planned.isNotEmpty) {
      await _askPermissionOnce();
    }
    for (var slot = 0; slot < greetingNotificationSlots; slot++) {
      await notifier.cancel(firstGreetingNotificationId + slot);
    }
    for (final greeting in planned) {
      await notifier.schedule(greeting);
    }
  }

  Future<void> _askPermissionOnce() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(keyPermissionAsked) ?? false) {
      return;
    }
    await prefs.setBool(keyPermissionAsked, true);
    await notifier.askPermission();
  }
}
