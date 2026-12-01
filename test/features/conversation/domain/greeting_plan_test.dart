import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/conversation/domain/greeting_plan.dart';
import 'package:spanish_correction_app/features/conversation/domain/partner_settings.dart';

void main() {
  PartnerSettings on(List<GreetingTime> times) =>
      PartnerSettings(greetingsOn: true, times: times);

  final noon = DateTime(2026, 12, 1, 12);

  test('there are exactly three invitations, all different', () {
    expect(greetingInvitations, hasLength(3));
    expect(greetingInvitations.toSet(), hasLength(3));
    expect(greetingInvitations.every((line) => line.trim().isNotEmpty), isTrue);
  });

  test('greetings off plans nothing, even with times set', () {
    final settings = PartnerSettings(times: const [GreetingTime(18, 0)]);
    expect(planGreetings(settings, noon), isEmpty);
  });

  test('one time a day plans one greeting a day for fourteen days', () {
    final plan = planGreetings(on(const [GreetingTime(18, 0)]), noon);

    expect(plan, hasLength(greetingDaysAhead));
    expect(plan.first.when, DateTime(2026, 12, 1, 18));
    expect(plan.last.when, DateTime(2026, 12, 14, 18));
  });

  test('a time already passed today starts tomorrow', () {
    final plan = planGreetings(on(const [GreetingTime(9, 30)]), noon);

    expect(plan.first.when, DateTime(2026, 12, 2, 9, 30));
    expect(plan, hasLength(greetingDaysAhead));
  });

  test('a greeting due this very minute is not planned for today', () {
    final plan = planGreetings(on(const [GreetingTime(12, 0)]), noon);
    expect(plan.first.when, DateTime(2026, 12, 2, 12));
  });

  test('two times a day plans both, earliest first', () {
    final plan = planGreetings(
      on(const [GreetingTime(18, 0), GreetingTime(8, 0)]),
      noon,
    );

    expect(plan, hasLength(greetingDaysAhead * 2));
    expect(plan[0].when, DateTime(2026, 12, 1, 18));
    expect(plan[1].when, DateTime(2026, 12, 2, 8));
    expect(plan[2].when, DateTime(2026, 12, 2, 18));
    for (var i = 1; i < plan.length; i++) {
      expect(plan[i].when.isAfter(plan[i - 1].when), isTrue);
    }
  });

  test('every greeting has its own number inside the reserved range', () {
    final plan = planGreetings(
      on(const [GreetingTime(8, 0), GreetingTime(18, 0)]),
      noon,
    );

    final ids = [for (final greeting in plan) greeting.id];
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids.every((id) => id >= firstGreetingNotificationId), isTrue);
    expect(
      ids.every(
        (id) => id < firstGreetingNotificationId + greetingNotificationSlots,
      ),
      isTrue,
    );
  });

  test('the three invitations go round in turn, one time a day', () {
    final plan = planGreetings(on(const [GreetingTime(18, 0)]), noon);

    for (var i = 0; i + 3 < plan.length; i++) {
      expect({
        plan[i].invitation,
        plan[i + 1].invitation,
        plan[i + 2].invitation,
      }, hasLength(3));
      expect(plan[i + 3].invitation, plan[i].invitation);
    }
  });

  test('the three invitations go round in turn, two times a day', () {
    final plan = planGreetings(
      on(const [GreetingTime(8, 0), GreetingTime(18, 0)]),
      noon,
    );

    for (var i = 0; i + 3 < plan.length; i++) {
      expect({
        plan[i].invitation,
        plan[i + 1].invitation,
        plan[i + 2].invitation,
      }, hasLength(3));
      expect(plan[i + 3].invitation, plan[i].invitation);
    }
  });

  test('planning again later keeps each greeting its invitation', () {
    final settings = on(const [GreetingTime(8, 0), GreetingTime(18, 0)]);
    final first = planGreetings(settings, noon);
    final later = planGreetings(settings, DateTime(2026, 12, 4, 21, 15));

    final byTime = {
      for (final greeting in first) greeting.when: greeting.invitation,
    };
    var compared = 0;
    for (final greeting in later) {
      final before = byTime[greeting.when];
      if (before != null) {
        expect(greeting.invitation, before);
        compared++;
      }
    }
    expect(compared, greaterThan(10));
  });

  test('a change of the clocks does not move the greeting', () {
    // The clocks go forward in most of Europe and America in March.
    // Whatever the test machine's own time zone, the hour asked for is the
    // hour planned on every day.
    final plan = planGreetings(
      on(const [GreetingTime(18, 0)]),
      DateTime(2027, 3, 5, 12),
      daysAhead: 30,
    );

    expect(plan, hasLength(30));
    expect(plan.every((g) => g.when.hour == 18 && g.when.minute == 0), isTrue);
    expect({
      for (final g in plan) g.when.day + g.when.month * 100,
    }, hasLength(30));
  });

  test('the plan crosses the end of the year', () {
    final plan = planGreetings(
      on(const [GreetingTime(18, 0)]),
      DateTime(2026, 12, 28, 12),
    );
    expect(plan.last.when, DateTime(2027, 1, 10, 18));
  });
}
