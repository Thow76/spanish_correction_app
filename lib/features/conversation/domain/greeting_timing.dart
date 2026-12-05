import 'chat.dart';
import 'partner_settings.dart';

/// The line a greeting chat opens with when the partner's opener cannot be
/// had: no connection, no key, or a failed call (decision B4, part 4;
/// build step 5.3).
const greetingFallbackOpener = '¡Hola! ¿Qué tal?';

/// How long an unanswered follow-up waits before it is cleared (decision
/// B3; build step 5.3).
const followUpLifetime = Duration(hours: 48);

/// The most recent greeting time at or before [now], looking back no more
/// than a day. Null when greetings are off or no time is set.
///
/// A learner who has not opened the app for three days gets one greeting
/// when they do, for the latest time that has passed, not one for each.
DateTime? latestGreetingTimeBefore(PartnerSettings settings, DateTime now) {
  DateTime? latest;
  for (final day in const [0, -1]) {
    for (final time in settings.activeTimes) {
      // Built from the calendar date, as the notification plan is, so a
      // change of the clocks does not move it by an hour.
      final when = DateTime(
        now.year,
        now.month,
        now.day + day,
        time.hour,
        time.minute,
      );
      if (!when.isAfter(now) && (latest == null || when.isAfter(latest))) {
        latest = when;
      }
    }
  }
  return latest;
}

/// Whether a greeting is due at [now]: a set greeting time has passed since
/// [handledUntil], the moment greeting times were last dealt with.
///
/// With nothing dealt with yet ([handledUntil] null, the first start after
/// this step arrives), nothing is due: the next set time brings the first
/// greeting.
bool greetingDue(
  PartnerSettings settings,
  DateTime now, {
  required DateTime? handledUntil,
}) {
  if (handledUntil == null) {
    return false;
  }
  final latest = latestGreetingTimeBefore(settings, now);
  return latest != null && latest.isAfter(handledUntil);
}

/// Whether an unanswered greeting has gone by [now] and is to be cleared
/// (decision B3; build step 5.3).
///
/// A check-in is cleared at the next daily refresh: once the date has
/// changed since it was written. A follow-up is cleared [followUpLifetime]
/// after it was written. Both are checked when the app opens, as there is
/// no server to do it at the moment itself.
bool greetingExpired(Chat greeting, DateTime now) {
  final written = greeting.createdAt;
  if (greeting.kind == ChatKind.followUp) {
    return !now.isBefore(written.add(followUpLifetime));
  }
  final today = DateTime(now.year, now.month, now.day);
  final writtenOn = DateTime(written.year, written.month, written.day);
  return today.isAfter(writtenOn);
}
