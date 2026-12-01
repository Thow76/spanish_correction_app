import 'partner_settings.dart';

/// The three fixed invitations a greeting notification can show (decision
/// B4, part 4; build step 5.2), used one after another in turn.
///
/// PLACEHOLDERS: Andrew writes the final three phrases. Change the wording
/// here and nowhere else; keep exactly three.
const greetingInvitations = <String>[
  '¡Hola! ¿Tienes un momento para charlar?',
  '¿Qué tal va tu día? Cuéntame.',
  '¿Hablamos un rato en español?',
];

/// The heading every greeting notification carries.
const greetingNotificationTitle = 'Corregir';

/// How many days of greetings are set up in advance each time the plan is
/// made. The plan is made again whenever the settings change and each time
/// the app starts, so in normal use it never runs out. If the app is not
/// opened for this many days, the greetings stop until it is opened again.
const greetingDaysAhead = 14;

/// The numbers the phone knows greeting notifications by:
/// [firstGreetingNotificationId] up to, but not including,
/// [firstGreetingNotificationId] + [greetingNotificationSlots]. Nothing else
/// in the app may use a number in this range (the daily reminder of step
/// L.7 takes its own).
const firstGreetingNotificationId = 5200;
const greetingNotificationSlots = greetingDaysAhead * PartnerSettings.maxTimes;

/// One greeting notification waiting to be shown.
class PlannedGreeting {
  const PlannedGreeting({
    required this.id,
    required this.when,
    required this.invitation,
  });

  /// The number the phone knows this notification by.
  final int id;

  /// When it is shown, on the phone's own clock.
  final DateTime when;

  /// The line it shows, one of [greetingInvitations].
  final String invitation;

  @override
  String toString() => 'PlannedGreeting($id, $when, $invitation)';
}

/// The greeting notifications due after [now]: one at each greeting time
/// that is switched on, for the next [daysAhead] days, earliest first.
///
/// A time that has already passed today is left out, so the plan made at
/// 7 pm for a 6 pm greeting starts tomorrow. With greetings off, or no time
/// set, the plan is empty.
///
/// The invitations go round in turn, [greetingInvitations] one after the
/// other across the greetings. Which one a greeting gets depends only on
/// its date and its place in the day, so making the plan again (each time
/// the app starts) never restarts the turn or changes a greeting already
/// planned.
List<PlannedGreeting> planGreetings(
  PartnerSettings settings,
  DateTime now, {
  int daysAhead = greetingDaysAhead,
}) {
  final times = settings.activeTimes;
  if (times.isEmpty) {
    return const [];
  }
  final planned = <PlannedGreeting>[];
  for (var day = 0; day <= daysAhead; day++) {
    for (var place = 0; place < times.length; place++) {
      if (planned.length >= daysAhead * times.length) {
        break;
      }
      // Built from the calendar date, not by adding 24 hours, so a change
      // of the clocks does not move the greeting by an hour.
      final when = DateTime(
        now.year,
        now.month,
        now.day + day,
        times[place].hour,
        times[place].minute,
      );
      if (!when.isAfter(now)) {
        continue;
      }
      final turn = _dayNumber(when) * times.length + place;
      planned.add(
        PlannedGreeting(
          id: firstGreetingNotificationId + planned.length,
          when: when,
          invitation: greetingInvitations[turn % greetingInvitations.length],
        ),
      );
    }
  }
  return planned;
}

/// The whole days from 1 January 2000 to the date of [when].
int _dayNumber(DateTime when) => DateTime.utc(
  when.year,
  when.month,
  when.day,
).difference(DateTime.utc(2000)).inDays;
