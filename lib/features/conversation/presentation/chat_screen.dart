import 'package:flutter/material.dart';

import '../../../shared/design/app_colors.dart';
import '../../../shared/design/app_spacing.dart';
import '../../corrections/domain/correction_input_mode.dart';
import '../../corrections/domain/correction_response.dart';
import '../application/chat_conversation.dart';
import '../application/chat_services.dart';
import '../domain/chat.dart';
import '../domain/chat_day.dart';
import '../domain/sitting_strip.dart';

/// The title shown on a chat the partner has not named yet, as drawn in the
/// mock-up (decision B3, step 4a).
const untitledChatTitle = 'Nuevo chat';

/// The chat view (decisions B3 and B5; build step 3.4).
///
/// An opened chat fills the screen: the partner's messages in bubbles on
/// the left, the learner's on the right, a marker wherever the day changes,
/// a back link to the list, and a message field that grows to about five
/// lines and then scrolls inside itself. A single message has no limit.
/// The microphone puts the learner's spoken words in the field, after
/// anything already written there, and they can be changed before sending
/// (decision B3a, build step 3.4b: either after the stop, or while
/// speaking, by the setting "Show my words as I speak"). There is no "New
/// question" control: the learner just asks the partner.
///
/// When a sitting ends (the partner's goodbye, the size limit, or the
/// learner leaving), the learner's messages since the last check go
/// through the check, behind the chat, and the results are added to the
/// chat's History card (build step 4.1).
///
/// If that check finds something while the learner is still in the chat,
/// a one-line strip appears above the message field: "N issues, N
/// suggestions from this chat", See, and a cross (build step 4.2,
/// decision B3 step 7). See opens the chat's History card, and Back
/// returns to the chat. The cross, or leaving the chat, closes the strip
/// for good; what was found stays on the History card. A later sitting
/// that finds more brings a new strip. The learner can keep typing with
/// the strip there.
///
/// A chat has two endings (decisions B3 and E1, build step 3.5). The soft
/// goodbye at about ten exchanges changes nothing here: the learner can
/// carry on. At the size limit the partner signs off, and the message
/// field is replaced by "This chat has ended" and a New chat button.
///
/// A greeting chat the partner is still writing (build step 5.3), given
/// as [openerBeingWritten], opens with "Writing…", the same sign as for a
/// reply; the opener takes its place when it comes.
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    required this.chat,
    required this.services,
    this.openerBeingWritten,
    super.key,
  });

  /// The chat to show: a stored one, a waiting greeting, or an empty one
  /// the learner is about to start.
  final Chat chat;

  /// The greeting chat the partner is writing now, which replaces [chat]
  /// when it comes (build step 5.3). Null for every other chat.
  final Future<Chat>? openerBeingWritten;

  final ChatServices services;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  /// How many lines the message field grows to before it scrolls inside
  /// itself (decision B5, point 3).
  static const _fieldMaxLines = 5;

  late final ChatConversation _conversation = ChatConversation(
    repository: widget.services.repository,
    partner: widget.services.partner,
    sittingCheck: widget.services.sittingCheck,
    now: widget.services.now,
  );
  late Chat _chat = widget.chat;

  final _field = TextEditingController();
  final _scroll = ScrollController();

  /// True while the partner's reply or the chat's title is being fetched.
  /// Nothing can be sent meanwhile.
  bool _busy = false;

  /// True when the last try for a reply failed. A chat reopened with the
  /// learner's message still unanswered starts this way, so Try again is
  /// there.
  late bool _replyFailed = ChatConversation.awaitsReply(widget.chat);

  /// True from the tap on the microphone until listening has begun.
  bool _starting = false;

  bool _listening = false;

  /// True from the learner's stop until their last words are in the field.
  bool _finishing = false;

  /// One plain line about the microphone when something went wrong, or
  /// null. It goes when the microphone is next used or a message is sent.
  String? _speechProblem;

  /// Whether the microphone is in use in any way. The field cannot be
  /// typed in meanwhile, so nothing the learner types can be overwritten
  /// by words still arriving.
  bool get _micBusy => _starting || _listening || _finishing;

  /// Whether any of the words now in the field were spoken.
  bool _spoken = false;

  /// What was in the field when listening started; spoken words are added
  /// after it.
  String _textBeforeSpeech = '';

  /// Goes up each time listening starts, each time it ends and each time
  /// a message is sent. Words belong to one round; once it has moved on,
  /// words that arrive late are ignored, so they can never overwrite what
  /// the learner has typed since.
  int _speechRound = 0;

  /// True while the partner writes a greeting chat's opener (step 5.3).
  bool _writingOpener = false;

  /// What the strip shows (build step 4.2), or null when there is none.
  SittingStrip? _strip;

  /// Goes up each time the learner leaves the chat on the screen for a new
  /// one. A check that finishes after that brings no strip.
  int _stripRound = 0;

  @override
  void initState() {
    super.initState();
    final opener = widget.openerBeingWritten;
    if (opener != null) {
      _busy = true;
      _writingOpener = true;
      opener.then(
        (greeting) {
          _writingOpener = false;
          _busy = false;
          _show(greeting);
        },
        onError: (_) {
          if (!mounted) return;
          setState(() {
            _writingOpener = false;
            _busy = false;
          });
        },
      );
    }
    _field.addListener(_onFieldChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToEnd());
  }

  @override
  void dispose() {
    // Leaving the chat ends a sitting (build step 4.1).
    _conversation.learnerLeft(_chat);
    _speechRound++;
    if (_micBusy) {
      widget.services.speech.stop();
    }
    _field.removeListener(_onFieldChanged);
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    if (_field.text.isEmpty && !_micBusy) {
      _spoken = false;
    }
    // The Send arrow lights up only when there is something to send.
    if (mounted) setState(() {});
  }

  /// A message can be sent once the microphone has finished, so that the
  /// learner's last spoken words are in it. Nothing can be sent in a chat
  /// that has ended.
  bool get _canSend =>
      !_chat.hasEnded && !_busy && !_micBusy && _field.text.trim().isNotEmpty;

  /// Whether the chat is waiting for a reply that is not on its way.
  bool get _needsRetry =>
      !_busy && ChatConversation.awaitsReply(_chat) && _replyFailed;

  Future<void> _send() async {
    if (!_canSend) return;
    _speechRound++;
    final text = _field.text.trim();
    final input = _spoken
        ? CorrectionInputMode.spoken
        : CorrectionInputMode.typed;
    _field.clear();
    _spoken = false;
    setState(() {
      _speechProblem = null;
      _busy = true;
      _replyFailed = false;
    });

    try {
      _show(await _conversation.addLearnerMessage(_chat, text, input: input));
    } catch (_) {
      // The message could not be stored. Put it back so nothing is lost.
      if (mounted) {
        _field.text = text;
        _spoken = input == CorrectionInputMode.spoken;
        setState(() => _busy = false);
      }
      return;
    }
    await _fetchReply();
  }

  /// Asks the partner to reply to the learner's newest message.
  Future<void> _fetchReply() async {
    if (mounted) {
      setState(() {
        _busy = true;
        _replyFailed = false;
      });
    }
    try {
      _show(await _conversation.addPartnerReply(_chat));
      if (_chat.hasEnded) _stopSpeechAtTheEnd();
      // The goodbye, or the sign-off at the size limit, ends a sitting
      // (build step 4.1). The check runs behind the chat; if it finds
      // something, the strip appears (build step 4.2).
      final found = _conversation.checkIfSittingEnded(_chat);
      if (found != null) _showStripWhenChecked(found);
      _show(await _conversation.addTitleIfMissing(_chat));
    } catch (_) {
      _replyFailed = true;
    }
    if (mounted) setState(() => _busy = false);
    _scrollToEnd();
  }

  /// Shows the strip once the check of the sitting just ended has come
  /// back, if it found something and the learner is still in the chat.
  Future<void> _showStripWhenChecked(Future<CorrectionResponse?> found) async {
    final round = _stripRound;
    final chatId = _chat.id;
    final strip = SittingStrip.of(chatId, await found);
    if (strip == null || !mounted || round != _stripRound) return;
    setState(() => _strip = strip);
  }

  /// See on the strip: opens the chat's History card. Back returns here.
  void _openFeedback() {
    final open = widget.services.openFeedback;
    final strip = _strip;
    if (open == null || strip == null) return;
    open(context, strip.chatId);
  }

  void _show(Chat chat) {
    _chat = chat;
    if (mounted) setState(() {});
    _scrollToEnd();
  }

  /// The chat has just ended while the microphone was in use: the
  /// listening is stopped. Words already in the field are kept, and go
  /// with the learner into a new chat.
  void _stopSpeechAtTheEnd() {
    if (!_micBusy) return;
    _speechRound++;
    widget.services.speech.stop();
    if (!mounted) return;
    setState(() {
      _starting = false;
      _listening = false;
      _finishing = false;
    });
  }

  /// New chat, from the end of a chat: an empty chat takes this one's
  /// place on the screen. The ended chat stays in the list on Home.
  /// Anything the learner had written and not sent is still in the field.
  void _startNewChat() {
    // Leaving the ended chat: anything in it not yet checked is checked.
    _conversation.learnerLeft(_chat);
    setState(() {
      // Leaving the chat closes its strip for good (build step 4.2).
      _stripRound++;
      _strip = null;
      _chat = _conversation.newChat(_chat.language);
      _busy = false;
      _replyFailed = false;
      _speechProblem = null;
    });
  }

  /// The line shown when the microphone could not be used at all.
  static const _micUnavailableLine =
      'The microphone is not available. Check in your phone\'s settings '
      'that Corregir may use it.';

  Future<void> _toggleSpeech() async {
    final speech = widget.services.speech;
    if (_starting || _finishing) return;
    if (_listening) {
      // The learner's stop. Their last words may still be on their way;
      // the field stays as it is until they are in.
      setState(() => _finishing = true);
      await speech.stop();
      return;
    }

    final round = ++_speechRound;
    var over = false;
    // Whatever is already in the field is kept; spoken words go after it.
    _textBeforeSpeech = _field.text.trimRight();
    setState(() {
      _starting = true;
      _speechProblem = null;
    });
    bool started;
    try {
      started = await speech.start(
        language: _chat.language,
        onWords: (words) {
          if (round != _speechRound || !mounted) return;
          if (words.trim().isEmpty) return;
          _spoken = true;
          final text = _textBeforeSpeech.isEmpty
              ? words
              : '$_textBeforeSpeech $words';
          _field.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        },
        onStopped: (problem) {
          over = true;
          if (round != _speechRound) return;
          // The round is closed: nothing that arrives from here on can
          // touch the field.
          _speechRound++;
          if (!mounted) return;
          setState(() {
            _starting = false;
            _listening = false;
            _finishing = false;
            _speechProblem = problem;
          });
        },
      );
    } catch (_) {
      started = false;
    }
    if (!mounted || over) return;
    if (round != _speechRound) return;
    setState(() {
      _starting = false;
      _listening = started;
      if (!started) _speechProblem = _micUnavailableLine;
    });
  }

  /// The one line above the message field about the microphone, or null.
  String? get _micLine {
    if (_finishing) return 'Writing out your words…';
    if (_listening) return 'Listening. Tap the microphone when you finish.';
    if (_starting) return 'Starting…';
    return _speechProblem;
  }

  void _jumpToEnd() {
    if (_scroll.hasClients) {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = _chat.title.trim().isEmpty ? untitledChatTitle : _chat.title;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: Column(
              children: [
                _TopBar(
                  title: title,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: AppColors.textPrimary.withValues(alpha: 0.12),
                ),
                Expanded(child: _messages()),
                if (_strip != null)
                  _Strip(
                    line: _strip!.line,
                    onSee: widget.services.openFeedback == null
                        ? null
                        : _openFeedback,
                    onClose: () => setState(() => _strip = null),
                  ),
                if (!_chat.hasEnded && _micLine != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xs,
                      AppSpacing.lg,
                      0,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _micLine!,
                        key: const ValueKey('chat-mic-line'),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                if (_chat.hasEnded)
                  _ChatEnded(onNewChat: _startNewChat)
                else
                  _messageBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _messages() {
    final now = widget.services.now();
    final turns = _chat.turns;
    final children = <Widget>[];
    for (var i = 0; i < turns.length; i++) {
      final turn = turns[i];
      if (needsDayMarker(
        previous: i == 0 ? null : turns[i - 1].sentAt,
        sentAt: turn.sentAt,
      )) {
        children.add(_DayMarker(label: dayMarkerLabel(turn.sentAt, now: now)));
      }
      children.add(_Bubble(turn: turn, key: ValueKey('chat-turn-$i')));
    }
    if (_writingOpener || (_busy && ChatConversation.awaitsReply(_chat))) {
      children.add(const _PartnerWriting());
    }
    if (_needsRetry) {
      children.add(_NoReply(onRetry: _fetchReply));
    }
    if (children.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Text(
            'Say or write something in Spanish to start the chat.',
            key: ValueKey('chat-empty-hint'),
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 15),
          ),
        ),
      );
    }
    return ListView(
      key: const ValueKey('chat-messages'),
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      children: children,
    );
  }

  Widget _messageBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('chat-message-field'),
              controller: _field,
              // Grows with the message to about five lines, then scrolls
              // inside itself. No limit on a single message (B5).
              minLines: 1,
              maxLines: _fieldMaxLines,
              // While the microphone is in use the words come from speech;
              // they can be changed as soon as it has finished.
              readOnly: _micBusy,
              textCapitalization: TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
              ),
              cursorColor: AppColors.cyan,
              decoration: InputDecoration(
                hintText: 'Message',
                hintStyle: const TextStyle(color: AppColors.textDisabled),
                filled: true,
                fillColor: AppColors.surface,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('chat-mic'),
            tooltip: _listening ? 'Stop listening' : 'Speak',
            onPressed: _starting || _finishing ? null : _toggleSpeech,
            icon: Icon(_listening ? Icons.mic : Icons.mic_none),
            color: _listening ? AppColors.coral : AppColors.cyan,
          ),
          IconButton(
            key: const ValueKey('chat-send'),
            tooltip: 'Send',
            onPressed: _canSend ? _send : null,
            icon: const Icon(Icons.arrow_upward),
            color: AppColors.cyan,
            disabledColor: AppColors.textDisabled,
          ),
        ],
      ),
    );
  }
}

/// The one-line strip above the message field after a sitting's check
/// found something (build step 4.2, decision B3 screen 7a): the count, See
/// and a cross.
class _Strip extends StatelessWidget {
  const _Strip({
    required this.line,
    required this.onSee,
    required this.onClose,
  });

  final String line;

  /// Null where History cannot be opened from the chat; See is then left
  /// out.
  final VoidCallback? onSee;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('chat-strip'),
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        0,
      ),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              line,
              key: const ValueKey('chat-strip-line'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
              ),
            ),
          ),
          if (onSee != null)
            TextButton(
              key: const ValueKey('chat-strip-see'),
              onPressed: onSee,
              style: TextButton.styleFrom(foregroundColor: AppColors.cyan),
              child: const Text('See'),
            ),
          IconButton(
            key: const ValueKey('chat-strip-close'),
            tooltip: 'Close',
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 18),
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

/// What takes the message field's place once a chat has reached its size
/// limit and the partner has signed off (decision B3, screen 3c).
class _ChatEnded extends StatelessWidget {
  const _ChatEnded({required this.onNewChat});

  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'This chat has ended',
              key: ValueKey('chat-ended'),
              style: TextStyle(color: AppColors.textSecondary, fontSize: 15),
            ),
          ),
          FilledButton(
            key: const ValueKey('chat-ended-new-chat'),
            onPressed: onNewChat,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.cyan,
              foregroundColor: AppColors.background,
            ),
            child: const Text('New chat'),
          ),
        ],
      ),
    );
  }
}

/// The back link to the list of chats, and the chat's title.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, AppSpacing.sm, AppSpacing.lg, 4),
      child: Row(
        children: [
          TextButton.icon(
            key: const ValueKey('chat-back'),
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, size: 20),
            label: const Text('Chats'),
            style: TextButton.styleFrom(foregroundColor: AppColors.cyan),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              title,
              key: const ValueKey('chat-title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One message: the partner's on the left in a light bubble, the learner's
/// on the right in a coloured one (decision B2, point 3).
class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn, super.key});

  final ChatTurn turn;

  @override
  Widget build(BuildContext context) {
    final mine = turn.isLearner;
    const corner = Radius.circular(16);
    const tail = Radius.circular(4);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: 0.8,
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: mine ? AppColors.cyan : AppColors.surface,
              borderRadius: BorderRadius.only(
                topLeft: corner,
                topRight: corner,
                bottomLeft: mine ? corner : tail,
                bottomRight: mine ? tail : corner,
              ),
            ),
            child: Text(
              turn.text,
              style: TextStyle(
                color: mine ? AppColors.background : AppColors.textPrimary,
                fontSize: 16,
                height: 1.35,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The line between two days' messages.
class _DayMarker extends StatelessWidget {
  const _DayMarker({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final line = Expanded(
      child: Divider(
        thickness: 1,
        color: AppColors.textPrimary.withValues(alpha: 0.12),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          line,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              label,
              key: ValueKey('chat-day-$label'),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          line,
        ],
      ),
    );
  }
}

/// Shown on the partner's side while the reply is on its way.
class _PartnerWriting extends StatelessWidget {
  const _PartnerWriting();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: 4),
        child: Text(
          'Writing…',
          key: ValueKey('chat-partner-writing'),
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 14,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }
}

/// Shown when the partner's reply could not be fetched. The learner's
/// message is kept, and Try again asks for the reply once more.
class _NoReply extends StatelessWidget {
  const _NoReply({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'No reply came through. Check your connection.',
              key: ValueKey('chat-no-reply'),
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
          ),
          TextButton(
            key: const ValueKey('chat-try-again'),
            onPressed: onRetry,
            style: TextButton.styleFrom(foregroundColor: AppColors.cyan),
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}
