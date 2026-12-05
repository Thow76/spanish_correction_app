import 'package:flutter/material.dart';

import '../../../core/enums/language.dart';
import '../../../shared/design/app_colors.dart';
import '../../../shared/design/app_spacing.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/empty_state_panel.dart';
import '../../conversation/application/chat_conversation.dart';
import '../../conversation/application/chat_services.dart';
import '../../conversation/domain/chat.dart';
import '../../conversation/domain/chat_day.dart';
import '../../conversation/presentation/chat_screen.dart';

/// Home: the first place in the bottom bar and what the app opens on
/// (decision B1; build steps 3.1 and 3.4).
///
/// Under the header sits a band of labelled icons (B2). It holds Check a
/// phrase only: Scrapbook and Goals are hidden until they are built (F1).
/// Under the band is the list of chats (B3), newest first, each with its
/// short title, and a "+ New chat" control. Tapping a chat opens it; the
/// opened chat fills the screen without the icons.
///
/// A partner greeting waits above the chats (B3; build step 5.3). Each time
/// Home opens or the app comes back to the front after a set greeting
/// time, the partner writes one, with "Writing…" on it until it comes. A
/// tap on a greeting notification ([greetingWanted]) opens the greeting
/// chat straight away.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.onCheckAPhrase,
    this.chatServices,
    this.language = Language.spanish,
    this.greetingWanted,
    this.onGreetingOpened,
    super.key,
  });

  /// Opens the Check a phrase page, today's Write page as it is (B5).
  final VoidCallback onCheckAPhrase;

  /// What chats need. Without it the list stays empty and there is no New
  /// chat control.
  final ChatServices? chatServices;

  /// The language chats are held in.
  final Language language;

  /// True after a tap on a greeting notification, until Home has opened
  /// the greeting chat and set it back to false (build step 5.3).
  final ValueNotifier<bool>? greetingWanted;

  /// Called once a tapped greeting's chat is open over Home, or no
  /// greeting was found to open (step 5.3).
  final VoidCallback? onGreetingOpened;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  List<Chat> _chats = const [];

  /// The partner's greeting waiting for an answer, or null (step 5.3).
  Chat? _greeting;

  /// True while the partner writes a greeting (step 5.3).
  bool _writingGreeting = false;

  /// True from a tap on a greeting until its chat is open: Home shows only
  /// its background meanwhile, so nothing flashes before the chat.
  bool _openingGreeting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.greetingWanted?.addListener(_onGreetingWanted);
    _loadChats();
    if (widget.greetingWanted?.value ?? false) {
      _openingGreeting = true;
      _onGreetingWanted();
    } else {
      _checkGreeting();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.greetingWanted?.removeListener(_onGreetingWanted);
    super.dispose();
  }

  /// Coming back to the app after a set time brings a greeting too.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkGreeting();
    }
  }

  Future<void> _loadChats() async {
    final services = widget.chatServices;
    if (services == null) return;
    List<Chat> chats;
    Chat? greeting;
    try {
      chats = await services.repository.getChats(language: widget.language);
      greeting = await services.greetings?.waitingGreeting(widget.language);
    } catch (_) {
      return;
    }
    if (mounted) {
      setState(() {
        _chats = chats;
        _greeting = greeting;
      });
    }
  }

  /// Has the partner write a greeting if one is due, shows "Writing…"
  /// above the chats meanwhile, and shows the greeting when it comes. Does
  /// nothing when no greeting is due.
  Future<void> _checkGreeting() async {
    final greetings = widget.chatServices?.greetings;
    if (greetings == null) return;
    if (!await greetings.startIfDue(widget.language)) return;
    final writing = greetings.writing;
    if (writing == null) {
      await _loadChats();
      return;
    }
    if (mounted) setState(() => _writingGreeting = true);
    await writing;
    if (mounted) setState(() => _writingGreeting = false);
    await _loadChats();
  }

  /// A greeting notification was tapped: the greeting chat opens, with
  /// "Writing…" while the partner writes it. If there is no greeting (it
  /// has already been answered, say), Home is simply shown.
  void _onGreetingWanted() {
    final wanted = widget.greetingWanted;
    if (wanted == null || !wanted.value) return;
    wanted.value = false;
    if (mounted && !_openingGreeting) {
      setState(() => _openingGreeting = true);
    }
    // After this frame, so the bottom bar has finished bringing Home to
    // the front.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _openGreeting())
      ..ensureVisualUpdate();
  }

  Future<void> _openGreeting() async {
    final greetings = widget.chatServices?.greetings;
    if (greetings == null || !mounted) {
      _greetingShown();
      return;
    }
    await greetings.startIfDue(widget.language);
    final writing = greetings.writing;
    if (writing != null) {
      final checking = _checkGreeting();
      await _openChat(null, writing, true);
      await checking;
      return;
    }
    final waiting = await greetings.waitingGreeting(widget.language);
    if (waiting != null && mounted) {
      await _openChat(waiting, null, true);
    } else {
      _greetingShown();
    }
  }

  /// The tapped greeting's chat is open (or there was none): Home and the
  /// bar may show again underneath.
  void _greetingShown() {
    if (mounted && _openingGreeting) {
      setState(() => _openingGreeting = false);
    }
    widget.onGreetingOpened?.call();
  }

  /// Opens [chat], or an empty chat for the learner to start when there is
  /// none, or, with [openerBeingWritten], the greeting the partner is
  /// writing. The list is read again when they come back.
  Future<void> _openChat([
    Chat? chat,
    Future<Chat>? openerBeingWritten,
    bool instant = false,
  ]) async {
    final services = widget.chatServices;
    if (services == null) return;
    final opened =
        chat ??
        ChatConversation(
          repository: services.repository,
          partner: services.partner,
          sittingCheck: services.sittingCheck,
          now: services.now,
        ).newChat(widget.language);
    Widget page(BuildContext _) => ChatScreen(
      chat: opened,
      services: services,
      openerBeingWritten: openerBeingWritten,
    );
    // A tapped greeting opens with no slide, straight onto the chat.
    final pushed = Navigator.of(context).push(
      instant
          ? PageRouteBuilder<void>(
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              pageBuilder: (context, _, _) => page(context),
            )
          : MaterialPageRoute<void>(builder: page),
    );
    if (instant) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _greetingShown());
    }
    await pushed;
    await _loadChats();
  }

  /// Opens the waiting greeting, or the one being written.
  void _openWaitingGreeting() {
    final writing = widget.chatServices?.greetings?.writing;
    if (_writingGreeting && writing != null) {
      _openChat(null, writing);
    } else if (_greeting != null) {
      _openChat(_greeting);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_openingGreeting) {
      return const SizedBox.expand(
        key: ValueKey('home-opening-greeting'),
        child: ColoredBox(color: AppColors.background),
      );
    }
    final services = widget.chatServices;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 390),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 48, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppHeader(title: 'Corregir'),
                const SizedBox(height: AppSpacing.sm),
                const _Line(),
                const SizedBox(height: AppSpacing.md),
                _IconBand(
                  items: [
                    _BandItem(
                      key: const ValueKey('home-check-a-phrase'),
                      icon: Icons.edit_outlined,
                      label: 'Check a phrase',
                      onTap: widget.onCheckAPhrase,
                    ),
                    // Scrapbook and Goals take the other two slots once they
                    // are built (F1).
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                const _Line(),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Chats',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (services != null)
                      TextButton(
                        key: const ValueKey('home-new-chat'),
                        onPressed: _openChat,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.cyan,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('+ New chat'),
                      )
                    else
                      const SizedBox(height: 40),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                if (_writingGreeting || _greeting != null) ...[
                  _GreetingCard(
                    line: _writingGreeting ? null : _greeting!.lastTurn?.text,
                    onOpen: _openWaitingGreeting,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                Expanded(
                  child: _chats.isEmpty
                      ? const _EmptyChatList()
                      : _ChatList(
                          chats: _chats,
                          now: (services?.now ?? DateTime.now)(),
                          onOpen: _openChat,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The chats, newest first, as the store hands them over.
class _ChatList extends StatelessWidget {
  const _ChatList({
    required this.chats,
    required this.now,
    required this.onOpen,
  });

  final List<Chat> chats;
  final DateTime now;
  final void Function(Chat chat) onOpen;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const ValueKey('home-chat-list'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      itemCount: chats.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final chat = chats[index];
        final radius = BorderRadius.circular(14);
        final title = chat.title.trim().isEmpty
            ? untitledChatTitle
            : chat.title;
        return Material(
          color: AppColors.surface,
          borderRadius: radius,
          child: InkWell(
            key: ValueKey('home-chat-${chat.id}'),
            borderRadius: radius,
            onTap: () => onOpen(chat),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        dayMarkerLabel(chat.updatedAt, now: now),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  if (chat.lastTurn != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      chat.lastTurn!.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The partner's greeting, waiting above the chats for an answer (B3;
/// build step 5.3). [line] is its opener, or null while it is being
/// written.
class _GreetingCard extends StatelessWidget {
  const _GreetingCard({required this.line, required this.onOpen});

  final String? line;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Material(
      color: AppColors.surface,
      borderRadius: radius,
      child: InkWell(
        key: const ValueKey('home-greeting'),
        borderRadius: radius,
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: AppColors.cyan.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Your partner wrote to you',
                style: TextStyle(
                  color: AppColors.cyan,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                line ?? 'Writing…',
                key: const ValueKey('home-greeting-line'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: line == null
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
                  fontSize: 15,
                  fontStyle: line == null ? FontStyle.italic : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The divider between the header, the band and the chats, as drawn.
class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      color: AppColors.textPrimary.withValues(alpha: 0.12),
    );
  }
}

/// Three equal slots across the band, so the icons keep their drawn places
/// while some are still hidden.
class _IconBand extends StatelessWidget {
  const _IconBand({required this.items});

  static const _slots = 3;

  final List<_BandItem> items;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < _slots; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: i < items.length ? items[i] : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }
}

class _BandItem extends StatelessWidget {
  const _BandItem({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Material(
      color: AppColors.surface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: AppColors.cyan.withValues(alpha: 0.18)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppColors.cyan, size: 22),
              const SizedBox(height: 5),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the chat area shows until there are chats.
class _EmptyChatList extends StatelessWidget {
  const _EmptyChatList();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: const [
        EmptyStatePanel(
          icon: Icons.chat_bubble_outline,
          title: 'No chats yet',
          message:
              'Your chats with your partner will appear here, newest first.',
        ),
      ],
    );
  }
}
