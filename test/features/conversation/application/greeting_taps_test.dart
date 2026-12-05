import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/features/conversation/application/greeting_notifications.dart';

import '../chat_test_support.dart';

/// Build step 5.3: a tap on a greeting notification asks for the greeting
/// chat.
void main() {
  late PretendGreetingNotifier notifier;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notifier = PretendGreetingNotifier();
  });

  test('a tap while the app is running asks for the chat', () {
    final notifications = GreetingNotifications(notifier: notifier);
    expect(notifications.chatWanted.value, isFalse);
    notifier.tapGreeting();
    expect(notifications.chatWanted.value, isTrue);
  });

  test(
    'a tap that opened the app asks for the chat when the app starts',
    () async {
      notifier.openedByGreetingTap = true;
      final notifications = GreetingNotifications(notifier: notifier);
      await notifications.refresh();
      expect(notifications.chatWanted.value, isTrue);
    },
  );

  test('how the app was opened is looked at once only', () async {
    notifier.openedByGreetingTap = true;
    final notifications = GreetingNotifications(notifier: notifier);
    await notifications.refresh();
    notifications.chatWanted.value = false;
    await notifications.refresh();
    expect(notifications.chatWanted.value, isFalse);
  });

  test('opened some other way, nothing is asked for', () async {
    final notifications = GreetingNotifications(notifier: notifier);
    await notifications.refresh();
    expect(notifications.chatWanted.value, isFalse);
  });

  test('a broken phone does not stop the app', () async {
    notifier.broken = true;
    final notifications = GreetingNotifications(notifier: notifier);
    await notifications.refresh();
    expect(notifications.chatWanted.value, isFalse);
  });

  test('the app can ask, before it shows anything, whether a greeting tap '
      'opened it, so it can go past the language choice', () async {
    notifier.openedByGreetingTap = true;
    final notifications = GreetingNotifications(notifier: notifier);
    expect(await notifications.greetingTapPending(), isTrue);

    final other = GreetingNotifications(notifier: PretendGreetingNotifier());
    expect(await other.greetingTapPending(), isFalse);
  });
}
