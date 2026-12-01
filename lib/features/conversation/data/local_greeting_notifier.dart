import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../application/greeting_notifications.dart';
import '../domain/greeting_plan.dart';

/// The phone's own notifications, through the `flutter_local_notifications`
/// package (build step 5.2). Everything is set up on the phone itself; there
/// is no server (decision B4, part 3).
///
/// The app is built for Android. On anything else every method does
/// nothing, and [isAllowed] answers true so no warning shows.
///
/// Step L.7 (the daily reminder) reuses the package and the permission; it
/// should share [plugin] rather than make a second one.
class LocalGreetingNotifier implements GreetingNotifier {
  LocalGreetingNotifier({FlutterLocalNotificationsPlugin? plugin})
    : plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin plugin;

  /// The group Android files these notifications under in the phone's
  /// settings, where the learner can silence them.
  static const channelId = 'partner_greetings';
  static const channelName = 'Partner greetings';
  static const channelDescription =
      'An invitation to chat at the times you set.';

  Future<bool>? _ready;

  AndroidFlutterLocalNotificationsPlugin? get _android => plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Sets the package up the first time it is needed. False when this is
  /// not an Android phone.
  Future<bool> _start() => _ready ??= () async {
    if (_android == null) {
      return false;
    }
    await plugin.initialize(
      settings: const InitializationSettings(
        // The app's own icon. Tapping a notification just opens the app;
        // step 5.3 makes it open the greeting chat.
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    return true;
  }();

  @override
  Future<bool> askPermission() async {
    if (!await _start()) {
      return false;
    }
    return await _android!.requestNotificationsPermission() ?? false;
  }

  @override
  Future<bool> isAllowed() async {
    if (!await _start()) {
      return true;
    }
    return await _android!.areNotificationsEnabled() ?? true;
  }

  @override
  Future<void> schedule(PlannedGreeting greeting) async {
    if (!await _start()) {
      return;
    }
    await plugin.zonedSchedule(
      id: greeting.id,
      title: greetingNotificationTitle,
      body: greeting.invitation,
      // The exact moment, worked out from the phone's own clock, handed
      // over in universal time so no list of time zones is needed.
      scheduledDate: tz.TZDateTime.from(greeting.when, tz.UTC),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
        ),
      ),
      // Close to the set time rather than exact to the minute, which would
      // need a further permission (the build plan makes exact timing
      // optional). It still arrives when the phone is resting.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (!await _start()) {
      return;
    }
    await plugin.cancel(id: id);
  }
}
