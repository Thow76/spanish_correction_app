import 'package:flutter/material.dart';

import '../../../core/enums/language.dart';
import '../../../shared/design/app_colors.dart';
import '../../../shared/design/app_spacing.dart';
import '../../../shared/widgets/app_header.dart';
import '../../practice/application/guided_practice.dart';
import '../../practice/application/learn_start.dart';
import '../../practice/application/practice_reminders.dart';
import '../../practice/application/test_review_first_import.dart';
import '../../practice/data/practice_database.dart';
import '../../practice/domain/guided_rules.dart';
import 'games/games_preview_screen.dart';
import 'make_group_screen.dart';
import 'widgets/game_tile.dart';

/// Opens a Guided group, or a revision group, to play.
typedef PlayGroup = void Function(BuildContext context, PracticeGroup group);

/// Opens Free play.
typedef OpenFreePlay = void Function(BuildContext context);

/// What a tap on Free play says while it is not built yet (step L.5).
const String playingComesLaterMessage =
    'Playing arrives in a coming step of the build. For now you can see '
    'your groups here and make new ones.';

/// The games' start screen: what Learn opens on for Spanish (slice L,
/// build step L.1; decision G9).
///
/// It shows the open Guided groups, each with its stage, size and kind;
/// when nothing is open, when the next group opens; the revision group of
/// each stage, with how many it holds and whether it can be played; and
/// the entries for making a group and for Free play. With no saved
/// mistakes yet, it says how to save some.
///
/// The first time it opens, step P.11's one-off import of the Test Review
/// sheet runs if the file is bundled with the app, and a short note says
/// what came across.
///
/// The screen has no rules of its own: everything it shows comes from
/// `loadLearnStart` and step P.9's `GuidedPractice`.
///
/// Playing is not built yet. [onPlayGroup] and [onFreePlay] are where the
/// game screens plug in; while they are left out, a tap says that playing
/// arrives in a coming step.
class LearnScreen extends StatefulWidget {
  const LearnScreen({
    required this.database,
    this.language = Language.spanish,
    this.practiceReminders,
    this.firstImport,
    this.onPlayGroup,
    this.onFreePlay,
    super.key,
  });

  /// The games' database (step P.5). None means the games cannot be
  /// reached, and Learn says how to save mistakes.
  final PracticeDatabase? database;

  final Language language;

  /// The daily reminder (step L.7), set again whenever a group is made.
  final PracticeReminders? practiceReminders;

  /// The one-off import of the Test Review sheet. None uses the files
  /// bundled with the app.
  final TestReviewFirstImport? firstImport;

  final PlayGroup? onPlayGroup;
  final OpenFreePlay? onFreePlay;

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  LearnStart? _start;

  /// The note from the one-off import, until the learner closes it.
  String? _importNote;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final database = widget.database;
    if (database != null) {
      final firstImport = widget.firstImport ?? TestReviewFirstImport(database);
      final note = await firstImport.runIfDue(language: widget.language.name);
      if (mounted && note != null) setState(() => _importNote = note);
    }
    await _load();
  }

  Future<void> _load() async {
    final database = widget.database;
    LearnStart start;
    if (database == null) {
      start = const LearnStart(
        mistakeCount: 0,
        openGroups: [],
        waitingGroups: [],
        revisionGroups: [],
      );
    } else {
      try {
        start = await loadLearnStart(
          GuidedPractice(database),
          language: widget.language.name,
        );
      } catch (_) {
        start = const LearnStart(
          mistakeCount: 0,
          openGroups: [],
          waitingGroups: [],
          revisionGroups: [],
        );
      }
    }
    if (mounted) setState(() => _start = start);
  }

  void _playGroup(PracticeGroup group) {
    final play = widget.onPlayGroup;
    final database = widget.database;
    if (play != null) {
      play(context, group);
    } else if (database != null) {
      // Until step L.4 builds the round, a tap opens the games preview
      // for the group, one stage at a time.
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) =>
              GamesPreviewScreen(database: database, groupId: group.id),
        ),
      );
    } else {
      _sayPlayingComesLater();
    }
  }

  void _openFreePlay() {
    final open = widget.onFreePlay;
    if (open != null) {
      open(context);
    } else {
      _sayPlayingComesLater();
    }
  }

  void _sayPlayingComesLater() {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          key: ValueKey('learn-playing-comes-later'),
          content: Text(playingComesLaterMessage),
        ),
      );
  }

  Future<void> _openMakeGroup() async {
    final database = widget.database;
    if (database == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MakeGroupScreen(
          database: database,
          language: widget.language,
          // A new group may open on a day that had no reminder (step L.7).
          onGroupsMade: () => widget.practiceReminders?.groupsChanged(),
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final start = _start;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 390),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
            children: [
              const AppHeader(title: 'Aprender'),
              const SizedBox(height: AppSpacing.lg),
              if (_importNote != null) ...[
                _ImportNote(
                  note: _importNote!,
                  onClose: () => setState(() => _importNote = null),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              if (start == null)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.xxl),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.cyan),
                  ),
                )
              else if (!start.hasMistakes)
                const _Body(
                  'You have no saved mistakes yet. Save some from History, '
                  'or from the results on the Check a phrase page, and '
                  'they will appear here to practise.',
                  key: ValueKey('learn-no-mistakes'),
                )
              else
                ..._games(start),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _games(LearnStart start) {
    final localizations = MaterialLocalizations.of(context);
    String when(DateTime time) =>
        '${localizations.formatMediumDate(time)} at '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(time))}';
    final next = start.nextUnlockTime;
    return [
      const _Heading('Guided'),
      for (final summary in start.openGroups)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: _GroupCard(
            key: ValueKey('learn-group-${summary.group.id}'),
            title:
                '${practiceStageName(summary.group.stage)} · '
                '${summary.size} mistakes',
            subtitle: summary.toRetry > 0
                ? '${practiceGroupKindName(summary.group)} · '
                      '${summary.toRetry} to retry'
                : practiceGroupKindName(summary.group),
            onTap: () => _playGroup(summary.group),
          ),
        ),
      if (!start.anythingOpen)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: _Body(
            next == null
                ? 'No group is open. Make a group to start practising.'
                : 'Nothing is open just now. The next group opens on '
                      '${when(next)}.',
            key: const ValueKey('learn-nothing-open'),
          ),
        ),
      const SizedBox(height: AppSpacing.xs),
      GameTile(
        key: const ValueKey('learn-make-group'),
        title: 'Make a group',
        description: 'Choose saved mistakes to practise together.',
        icon: Icons.playlist_add,
        onTap: _openMakeGroup,
      ),
      if (start.revisionGroups.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.xl),
        const _Heading('Revision'),
        const _Body(
          'Mistakes still wrong after two retries wait here. A revision '
          'group can be played once it holds $revisionGroupPlayableAt.',
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final revision in start.revisionGroups)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _GroupCard(
              key: ValueKey('learn-revision-${revision.stage}'),
              title: 'Revision · ${practiceStageName(revision.stage)}',
              subtitle: revision.isPlayable
                  ? '${revision.count} mistakes · ready to play'
                  : '${revision.count} of $revisionGroupPlayableAt · '
                        'not ready yet',
              onTap: revision.isPlayable
                  ? () => _playGroup(revision.group)
                  : null,
            ),
          ),
      ],
      const SizedBox(height: AppSpacing.xl),
      const _Heading('Free play'),
      GameTile(
        key: const ValueKey('learn-free-play'),
        title: 'Free play',
        description: 'Any mistakes, any game. Stages do not change.',
        icon: Icons.sports_esports_outlined,
        onTap: _openFreePlay,
      ),
    ];
  }
}

/// The note from the one-off import, with a cross to close it.
class _ImportNote extends StatelessWidget {
  const _ImportNote({required this.note, required this.onClose});

  final String note;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('learn-import-note'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.mint.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Test Review import',
                  style: TextStyle(
                    color: AppColors.mint,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  note,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 18 / 13,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('learn-import-note-close'),
            tooltip: 'Close',
            icon: const Icon(
              Icons.close,
              color: AppColors.textSecondary,
              size: 20,
            ),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

/// One group on the start screen. With no [onTap] it is shown dimmed.
class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.58,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.cyan.withValues(alpha: enabled ? 0.32 : 0.1),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (enabled)
                  const Icon(
                    Icons.play_arrow_rounded,
                    color: AppColors.cyan,
                    size: 26,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      text,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontFamily: 'Sora',
        fontSize: 19,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
  );
}
