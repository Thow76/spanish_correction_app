import '../../../core/enums/language.dart';
import '../data/partner_client.dart';
import '../data/partner_settings_store.dart';
import '../domain/chat.dart';
import '../domain/greeting_timing.dart';
import '../domain/partner_settings.dart';
import 'chat_repository.dart';

/// The partner's greeting chats (decisions B3 and B4; build step 5.3).
///
/// When the learner taps a greeting notification, or opens the app (or
/// comes back to it) after a set greeting time, [startIfDue] has the
/// partner write the opener: one call that chooses an everyday check-in or
/// a follow-up to an earlier chat, from the chats on Home and the
/// summaries of recently deleted ones. With no connection or a failed call
/// the chat opens with [greetingFallbackOpener] instead.
///
/// The greeting waits above the Home list. It becomes one of the five
/// chats only once the learner answers it; until then it takes no place
/// and pushes nothing off Home. An unanswered check-in is cleared at the
/// next daily refresh, an unanswered follow-up after 48 hours, both looked
/// at when the app opens ([waitingGreeting]).
///
/// One greeting waits at a time: if a set time passes while one is still
/// waiting, no second one is written. Spanish only, as chats are for now.
class GreetingOpener {
  GreetingOpener({
    required ChatRepository repository,
    required PartnerClient partner,
    Future<PartnerSettings> Function()? loadSettings,
    DateTime Function() now = DateTime.now,
  }) : _repository = repository,
       _partner = partner,
       _loadSettings = loadSettings ?? const PartnerSettingsStore().load,
       _now = now;

  final ChatRepository _repository;
  final PartnerClient _partner;
  final Future<PartnerSettings> Function() _loadSettings;
  final DateTime Function() _now;

  Future<bool>? _checking;
  Future<Chat>? _writing;

  /// The greeting being written now, or null. It completes with the
  /// greeting, already kept as the waiting one, and never fails.
  Future<Chat>? get writing => _writing;

  /// The waiting greeting in [language], or null. One whose time has gone
  /// is cleared first.
  Future<Chat?> waitingGreeting(Language language) async {
    final waiting = await _repository.getWaitingGreeting();
    if (waiting == null) {
      return null;
    }
    if (greetingExpired(waiting, _now())) {
      await _repository.setWaitingGreeting(null);
      return null;
    }
    return waiting.language == language ? waiting : null;
  }

  /// Starts writing a greeting if one is due: a set time has passed since
  /// the last was dealt with, and no greeting is waiting. True if a
  /// greeting is being written, now or already; [writing] then holds it.
  ///
  /// Called each time Home opens or the app comes back to the front, and
  /// when a greeting notification is tapped. Two calls at once start one
  /// greeting.
  Future<bool> startIfDue(Language language) {
    if (_writing != null) {
      return Future.value(true);
    }
    return _checking ??= _check(language).whenComplete(() => _checking = null);
  }

  Future<bool> _check(Language language) async {
    if (language != Language.spanish) {
      return false;
    }
    try {
      final now = _now();
      final handled = await _repository.getGreetingsHandledUntil();
      if (handled == null) {
        // The first start with greeting chats: the next set time brings
        // the first one.
        await _repository.setGreetingsHandledUntil(now);
        return false;
      }
      final settings = await _loadSettings();
      if (!greetingDue(settings, now, handledUntil: handled)) {
        return false;
      }
      await _repository.setGreetingsHandledUntil(now);
      if (await waitingGreeting(language) != null) {
        return false;
      }
      final writing = _write(language);
      _writing = writing;
      writing.whenComplete(() => _writing = null);
      return true;
    } catch (_) {
      // A greeting is not worth stopping Home for.
      return false;
    }
  }

  Future<Chat> _write(Language language) async {
    GreetingOpenerReply reply;
    try {
      final request = openerRequest(
        now: _now(),
        chats: await _repository.getChats(language: language),
        deleted: await _repository.getDeletedChatSummaries(language: language),
      );
      reply = await _partner.writeOpener(request);
    } catch (_) {
      reply = const GreetingOpenerReply(
        followUp: false,
        text: greetingFallbackOpener,
      );
    }
    final now = _now();
    final greeting = Chat.greeting(
      id: 'greeting-${now.microsecondsSinceEpoch}',
      language: language,
      kind: reply.followUp ? ChatKind.followUp : ChatKind.checkIn,
      opener: reply.text,
      now: now,
    );
    try {
      await _repository.setWaitingGreeting(greeting);
    } catch (_) {
      // The learner still sees it this time.
    }
    return greeting;
  }
}

/// How many of a chat's newest messages the opener call is shown.
const openerMessagesPerChat = 6;

/// What the opener call is told (build step 5.3): the day and time now,
/// each chat on Home with its newest few messages, and the summary of each
/// recently deleted chat. Nothing from History, Saved or the profile.
String openerRequest({
  required DateTime now,
  required List<Chat> chats,
  required List<DeletedChatSummary> deleted,
}) {
  final lines = <String>['Now: ${_dateTime(now)}.', '', 'Chats still open:'];
  final open = chats.where((chat) => chat.turns.isNotEmpty).toList();
  if (open.isEmpty) {
    lines.add('(none)');
  }
  for (final chat in open) {
    final title = chat.title.trim().isEmpty ? 'Untitled' : chat.title.trim();
    lines.add(
      '- "$title", last active ${_dateTime(chat.updatedAt)}. '
      'Newest messages:',
    );
    final turns = chat.turns;
    final from = turns.length > openerMessagesPerChat
        ? turns.length - openerMessagesPerChat
        : 0;
    for (final turn in turns.sublist(from)) {
      lines.add('  ${turn.isLearner ? 'Learner' : 'Partner'}: ${turn.text}');
    }
  }
  lines
    ..add('')
    ..add('Recently deleted chats:');
  final summarised = deleted.where((record) => record.hasSummary).toList();
  if (summarised.isEmpty) {
    lines.add('(none)');
  }
  for (final record in summarised) {
    final title = record.title.trim().isEmpty
        ? 'Untitled'
        : record.title.trim();
    lines.add(
      '- "$title", last active ${_dateTime(record.lastActiveAt)}: '
      '${record.summary}',
    );
  }
  return lines.join('\n');
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// For example "Saturday 5 December 2026, 18:02", on the phone's own clock.
String _dateTime(DateTime when) {
  final local = when.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${_weekdays[local.weekday - 1]} ${local.day} '
      '${_months[local.month - 1]} ${local.year}, $hour:$minute';
}
