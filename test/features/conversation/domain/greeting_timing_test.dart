import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';
import 'package:spanish_correction_app/features/conversation/domain/greeting_timing.dart';
import 'package:spanish_correction_app/features/conversation/domain/partner_settings.dart';

/// Build step 5.3: when a greeting is due, and when an unanswered one goes.
void main() {
  final oneAndSix = PartnerSettings(
    greetingsOn: true,
    times: const [GreetingTime(13, 0), GreetingTime(18, 0)],
  );

  Chat greeting(ChatKind kind, DateTime at) => Chat.greeting(
    id: 'greeting-1',
    language: Language.spanish,
    kind: kind,
    opener: '¡Hola! ¿Qué tal?',
    now: at,
  );

  group('the latest greeting time', () {
    test('is the most recent set time that has passed today', () {
      expect(
        latestGreetingTimeBefore(oneAndSix, DateTime(2026, 12, 5, 19, 30)),
        DateTime(2026, 12, 5, 18),
      );
      expect(
        latestGreetingTimeBefore(oneAndSix, DateTime(2026, 12, 5, 14)),
        DateTime(2026, 12, 5, 13),
      );
    });

    test('before the first time today, is yesterday\'s last time', () {
      expect(
        latestGreetingTimeBefore(oneAndSix, DateTime(2026, 12, 5, 9)),
        DateTime(2026, 12, 4, 18),
      );
    });

    test('a time this very minute counts as passed', () {
      expect(
        latestGreetingTimeBefore(oneAndSix, DateTime(2026, 12, 5, 13)),
        DateTime(2026, 12, 5, 13),
      );
    });

    test('with greetings off there is none', () {
      expect(
        latestGreetingTimeBefore(
          oneAndSix.withGreetingsOn(false),
          DateTime(2026, 12, 5, 19),
        ),
        isNull,
      );
    });
  });

  group('a greeting is due', () {
    test('when a set time has passed since the last was dealt with', () {
      expect(
        greetingDue(
          oneAndSix,
          DateTime(2026, 12, 5, 18, 5),
          handledUntil: DateTime(2026, 12, 5, 14),
        ),
        isTrue,
      );
    });

    test('not when nothing has passed since', () {
      expect(
        greetingDue(
          oneAndSix,
          DateTime(2026, 12, 5, 17),
          handledUntil: DateTime(2026, 12, 5, 14),
        ),
        isFalse,
      );
    });

    test('not on the very first start, before anything was dealt with', () {
      expect(
        greetingDue(oneAndSix, DateTime(2026, 12, 5, 19), handledUntil: null),
        isFalse,
      );
    });

    test('after days away, once (only the latest time counts)', () {
      final now = DateTime(2026, 12, 8, 19);
      expect(
        greetingDue(oneAndSix, now, handledUntil: DateTime(2026, 12, 5, 9)),
        isTrue,
      );
      expect(greetingDue(oneAndSix, now, handledUntil: now), isFalse);
    });
  });

  group('an unanswered greeting', () {
    test('a check-in stays all day and goes at the next daily refresh', () {
      final at = DateTime(2026, 12, 5, 18);
      final checkIn = greeting(ChatKind.checkIn, at);
      expect(greetingExpired(checkIn, DateTime(2026, 12, 5, 23, 59)), isFalse);
      expect(greetingExpired(checkIn, DateTime(2026, 12, 6, 0, 1)), isTrue);
    });

    test('a follow-up stays for 48 hours', () {
      final at = DateTime(2026, 12, 5, 18);
      final followUp = greeting(ChatKind.followUp, at);
      expect(greetingExpired(followUp, DateTime(2026, 12, 6, 9)), isFalse);
      expect(greetingExpired(followUp, DateTime(2026, 12, 7, 17, 59)), isFalse);
      expect(greetingExpired(followUp, DateTime(2026, 12, 7, 18)), isTrue);
    });

    test('a greeting chat is started by the partner with its opener', () {
      final g = greeting(ChatKind.followUp, DateTime(2026, 12, 5, 18));
      expect(g.startedBy, ChatStarter.partner);
      expect(g.kind, ChatKind.followUp);
      expect(g.turns.single.isLearner, isFalse);
      expect(g.isUnansweredGreeting, isTrue);
      expect(
        g
            .withTurn(
              ChatTurn.learner(
                text: 'Bien',
                sentAt: DateTime(2026, 12, 5, 18, 1),
              ),
            )
            .isUnansweredGreeting,
        isFalse,
      );
    });
  });
}
