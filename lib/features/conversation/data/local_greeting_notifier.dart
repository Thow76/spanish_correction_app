import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../practice/application/practice_reminders.dart';
import '../../practice/domain/practice_reminder_plan.dart';
import '../application/greeting_notifications.dart';
import '../domain/greeting_plan.dart';

/// The phone's own notifications, through the `flutter_local_notifications`
/// package (build step 5.2). Everything is set up on the phone itself; there
/// is no server (decision B4, part 3).
///
/// The app is built for Android. On anything else every method does
/// nothing, and [isAllowed] answers true so no warning shows.
///
/// The daily practice reminder (build step L.7) uses this same object, so
/// the package is set up once and the one permission covers both.
class LocalGreetingNotifier
    implements GreetingNotifier, PracticeReminderNotifier {
  LocalGreetingNotifier({FlutterLocalNotificationsPlugin? plugin})
    : plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin plugin;

  /// The group Android files these notifications under in the phone's
  /// settings, where the learner can silence them.
  static const channelId = 'partner_greetings';
  static const channelName = 'Partner greetings';
  static const channelDescription =
      'An invitation to chat at the times you set.';

  /// The practice reminder's own group in the phone's settings, so it can
  /// be silenced without silencing the greetings.
  static const reminderChannelId = 'practice_reminder';
  static const reminderChannelName = 'Practice reminder';
  static const reminderChannelDescription =
      'A reminder on days when a practice group is ready to play.';

  /// The note a practice reminder carries, so a tap on it can be told from
  /// a tap on a greeting.
  static const reminderPayload = 'practice_reminder';

  Future<bool>? _ready;

  /// Called when a practice reminder is tapped while the app is running.
  void Function()? _onReminderTap;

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
        // The app's own icon.
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      // A tap on a practice reminder opens Learn (build step L.7). A tap on
      // a greeting just opens the app; step 5.3 makes it open the greeting
      // chat.
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == reminderPayload) {
          _onReminderTap?.call();
        }
      },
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
  Future<void> scheduleReminder(PlannedPracticeReminder reminder) async {
    if (!await _start()) {
      return;
    }
    await plugin.zonedSchedule(
      id: reminder.id,
      title: practiceReminderTitle,
      body: practiceReminderLine,
      payload: reminderPayload,
      // As for the greetings: the phone's own clock, in universal time.
      scheduledDate: tz.TZDateTime.from(reminder.when, tz.UTC),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          reminderChannelId,
          reminderChannelName,
          channelDescription: reminderChannelDescription,
        ),
      ),
      // Close to the set time, as for the greetings.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<bool> openedByReminder() async {
    if (!await _start()) {
      return false;
    }
    final launch = await plugin.getNotificationAppLaunchDetails();
    return launch != null &&
        launch.didNotificationLaunchApp &&
        launch.notificationResponse?.payload == reminderPayload;
  }

  @override
  void listenForReminderTaps(void Function() onTap) {
    _onReminderTap = onTap;
  }

  @override
  Future<void> cancel(int id) async {
    if (!await _start()) {
      return;
    }
    await plugin.cancel(id: id);
  }
}
