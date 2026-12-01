import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/features/conversation/application/greeting_notifications.dart';
import 'package:spanish_correction_app/features/conversation/data/partner_settings_store.dart';
import 'package:spanish_correction_app/features/conversation/domain/greeting_plan.dart';
import 'package:spanish_correction_app/features/conversation/domain/partner_settings.dart';

import '../chat_test_support.dart';

void main() {
  final noon = DateTime(2026, 12, 1, 12);
  final sixPm = PartnerSettings(
    greetingsOn: true,
    times: const [GreetingTime(18, 0)],
  );

  late PretendGreetingNotifier notifier;
  late GreetingNotifications notifications;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notifier = PretendGreetingNotifier();
    notifications = GreetingNotifications(notifier: notifier, now: () => noon);
  });

  test('greetings on: one notification waits at each planned time', () async {
    await notifications.settingsChanged(sixPm);

    expect(notifier.waiting, hasLength(greetingDaysAhead));
    expect(
      notifier.waiting.values
          .map((g) => g.when)
          .reduce((a, b) => a.isBefore(b) ? a : b),
      DateTime(2026, 12, 1, 18),
    );
    expect(
      notifier.waiting.values.every(
        (g) => greetingInvitations.contains(g.invitation),
      ),
      isTrue,
    );
  });

  test('switching greetings off takes every notification back', () async {
    await notifications.settingsChanged(sixPm);
    await notifications.settingsChanged(sixPm.withGreetingsOn(false));

    expect(notifier.waiting, isEmpty);
  });

  test('changing the time replaces the old notifications', () async {
    await notifications.settingsChanged(sixPm);
    await notifications.settingsChanged(
      sixPm.withTimeChanged(0, const GreetingTime(20, 30)),
    );

    expect(notifier.waiting, hasLength(greetingDaysAhead));
    expect(
      notifier.waiting.values.every(
        (g) => g.when.hour == 20 && g.when.minute == 30,
      ),
      isTrue,
    );
  });

  test('going from two times to one leaves none of the second', () async {
    final two = sixPm.withTimeAdded(const GreetingTime(8, 0));
    await notifications.settingsChanged(two);
    expect(notifier.waiting, hasLength(greetingDaysAhead * 2));

    await notifications.settingsChanged(
      two.withTimeRemoved(const GreetingTime(8, 0)),
    );

    expect(notifier.waiting, hasLength(greetingDaysAhead));
    expect(notifier.waiting.values.every((g) => g.when.hour == 18), isTrue);
  });

  test('starting the app sets the notifications from what is saved', () async {
    await const PartnerSettingsStore().save(sixPm);

    await notifications.refresh();

    expect(notifier.waiting, hasLength(greetingDaysAhead));
  });

  test('starting the app with greetings off leaves none waiting', () async {
    await notifications.settingsChanged(sixPm);
    await const PartnerSettingsStore().save(sixPm.withGreetingsOn(false));

    await notifications.refresh();

    expect(notifier.waiting, isEmpty);
  });

  test('starting the app with nothing saved asks for nothing', () async {
    await notifications.refresh();

    expect(notifier.waiting, isEmpty);
    expect(notifier.timesAsked, 0);
  });

  test('permission is asked once, the first time greetings are on', () async {
    await notifications.settingsChanged(sixPm.withGreetingsOn(false));
    expect(notifier.timesAsked, 0);

    await notifications.settingsChanged(sixPm);
    await notifications.settingsChanged(
      sixPm.withTimeChanged(0, const GreetingTime(19, 0)),
    );
    await notifications.settingsChanged(sixPm.withGreetingsOn(false));
    await notifications.settingsChanged(sixPm);
    await notifications.refresh();

    expect(notifier.timesAsked, 1);
  });

  test('permission is not asked again after the app is restarted', () async {
    await notifications.settingsChanged(sixPm);

    final afterRestart = PretendGreetingNotifier();
    await GreetingNotifications(
      notifier: afterRestart,
      now: () => noon,
    ).settingsChanged(sixPm);

    expect(afterRestart.timesAsked, 0);
    expect(afterRestart.waiting, hasLength(greetingDaysAhead));
  });

  test('a refused permission still sets the notifications up', () async {
    // So they appear as soon as the learner allows them in the phone's
    // settings, without opening the app again.
    notifier.allowed = false;

    await notifications.settingsChanged(sixPm);

    expect(notifier.waiting, hasLength(greetingDaysAhead));
    expect(await notifications.isBlocked(sixPm), isTrue);
  });

  test('blocked only when greetings are on and not allowed', () async {
    expect(await notifications.isBlocked(sixPm), isFalse);

    notifier.allowed = false;
    expect(await notifications.isBlocked(sixPm), isTrue);
    expect(
      await notifications.isBlocked(sixPm.withGreetingsOn(false)),
      isFalse,
    );
  });

  test('a phone that refuses everything never stops the app', () async {
    final broken = GreetingNotifications(
      notifier: PretendGreetingNotifier()..broken = true,
      now: () => noon,
    );
    await const PartnerSettingsStore().save(sixPm);

    await broken.refresh();
    await broken.settingsChanged(sixPm);
    expect(await broken.isBlocked(sixPm), isFalse);
  });
}
