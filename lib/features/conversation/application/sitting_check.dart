import 'package:flutter/foundation.dart';

import '../../../core/enums/language.dart';
import '../../../core/services/prompts/partner_prompt.dart';
import '../../corrections/application/correction_repository_controller.dart';
import '../../corrections/data/suggestion_client.dart';
import '../../corrections/domain/correction_response.dart';
import '../domain/chat.dart';
import '../domain/sitting_text.dart';
import 'chat_repository.dart';

/// Checks the text of one sitting and gives back what was found. On the
/// phone this is the app's one Spanish check, the same one the Check a
/// phrase page uses (decision P4). It throws when the check could not be
/// made.
typedef SittingTextCheck = Future<CorrectionResponse> Function(SittingText);

/// [client]'s two-step check as a [SittingTextCheck].
SittingTextCheck sittingTextCheckWith(SuggestionClient client) =>
    (sitting) async => (await client.check(
      sitting.text,
      inputMode: sitting.inputMode,
      spokenParts: sitting.spokenParts,
    )).toCorrectionResponse();

/// The check after each sitting of a chat (decisions B3 point 6 and P4;
/// build step 4.1).
///
/// A sitting ends with the partner's goodbye, at the chat's size limit, or
/// when the learner leaves the chat; a chat is also checked when a sixth
/// chat deletes it. Each check sends only the learner's messages since the
/// last check, joined one per line, and adds what comes back to the chat's
/// one History card. The learner is never interrupted: the check runs
/// behind the chat and nothing is shown if it fails. Messages whose check
/// failed (no connection, say) stay unchecked and go with the next check
/// of that chat.
///
/// One of these is shared by the whole app, so that two checks of the same
/// chat can never run at once and send the same messages twice.
class SittingCheck {
  SittingCheck({
    required ChatRepository chats,
    required CorrectionRepositoryController history,
    required SittingTextCheck check,
    DateTime Function() now = DateTime.now,
  }) : _chats = chats,
       _history = history,
       _check = check,
       _now = now;

  final ChatRepository _chats;
  final CorrectionRepositoryController _history;
  final SittingTextCheck _check;
  final DateTime Function() _now;

  /// How far each chat has been checked since the app started, by chat id.
  /// It covers a chat that has since been deleted, which the chat store no
  /// longer knows about.
  final Map<String, int> _checkedTurns = {};

  /// The checks asked for so far. Each waits for the one before it.
  Future<void> _queue = Future<void>.value();

  /// Whether the partner's newest reply in [chat] ends a sitting: it is
  /// the goodbye (the reply to the learner's eleventh message, after the
  /// partner said at the tenth that it would have to go soon), or the chat
  /// has reached its size limit.
  static bool replyEndsSitting(Chat chat) {
    final last = chat.lastTurn;
    if (last == null || last.isLearner) return false;
    return chat.hasEnded || chat.exchangeCount == farewellExchange;
  }

  /// Checks the learner's messages in [chat] that have not been checked
  /// yet, and adds the result to the chat's History card.
  ///
  /// Gives back what the check found, or null when there was nothing new
  /// to check or the check could not be made. It never throws.
  Future<CorrectionResponse?> run(Chat chat) {
    final result = _queue.then((_) => _run(chat));
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<CorrectionResponse?> _run(Chat chat) async {
    // Chats are Spanish only for now, and so is the two-step check.
    if (chat.language != Language.spanish) return null;
    try {
      final upTo = chat.turns.length;
      final from = await _checkedSoFar(chat);
      if (from >= upTo) return null;
      final sitting = SittingText.of(chat.turns.sublist(from));
      if (sitting.isEmpty) return null;

      final found = await _check(sitting);
      await _history.addChatSitting(
        chatId: chat.id,
        language: chat.language,
        sitting: found,
        at: _now(),
      );
      _checkedTurns[chat.id] = upTo;
      try {
        await _chats.markChecked(chat.id, upTo);
      } catch (error) {
        // The card is written; this run of the app still remembers how far
        // the chat was checked.
        debugPrint('Could not record the check of a sitting: $error');
      }
      return found;
    } catch (error) {
      debugPrint('The check after a sitting could not be made: $error');
      return null;
    }
  }

  /// The number of messages of [chat] already checked: the most that the
  /// chat as handed over, the chat as stored, or this run of the app
  /// knows of.
  Future<int> _checkedSoFar(Chat chat) async {
    var checked = chat.checkedTurnCount;
    final remembered = _checkedTurns[chat.id] ?? 0;
    if (remembered > checked) checked = remembered;
    try {
      final stored = await _chats.getChat(chat.id);
      if (stored != null && stored.checkedTurnCount > checked) {
        checked = stored.checkedTurnCount;
      }
    } catch (_) {
      // The store could not be read; go by what is known.
    }
    return checked;
  }
}
