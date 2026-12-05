import 'package:flutter/material.dart';

import '../../../core/enums/language.dart';
import '../../../shared/design/app_colors.dart';
import '../../../shared/design/app_spacing.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/empty_state_panel.dart';
import '../../corrections/application/correction_repository_controller.dart';
import '../../corrections/application/correction_service_exception.dart';
import '../../corrections/domain/error_category.dart';
import '../../corrections/presentation/corrections_screen.dart';
import '../../saved/application/save_correction_use_case.dart';
import '../domain/correction_submission.dart';
import '../domain/history_card_points.dart';
import 'chat_card_screen.dart';

/// History (build step 4.3, decisions B3 and C1): chats and checked texts
/// listed together, newest first, under Today, This Week and Older.
///
/// Each card has a green left edge and one chip per category with its
/// count. Tapping chips chooses them; swiping the card right saves the
/// points in the chosen categories, or, with nothing chosen, asks whether to
/// save everything. Swiping left deletes the card, as before. Opening a
/// chat's card shows each sitting as its own pair; opening a checked text
/// shows the results screen, as before.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    required this.repositoryController,
    required this.saveCorrectionUseCase,
    required this.language,
    super.key,
  });

  final CorrectionRepositoryController repositoryController;
  final SaveCorrectionUseCase saveCorrectionUseCase;
  final Language language;

  /// The short line above the cards saying how saving works.
  static const String saveHint =
      'Tap the coloured squares to choose, then swipe a card right to save.';

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final Set<_HistoryGroup> _collapsedGroups = {};

  /// The chips chosen on each card, by card id.
  final Map<String, Set<ErrorCategory>> _chosenChips = {};

  @override
  void initState() {
    super.initState();
    widget.repositoryController.addListener(_handleRepositoryChanged);
    widget.repositoryController.setActiveLanguage(widget.language);
  }

  @override
  void dispose() {
    widget.repositoryController.removeListener(_handleRepositoryChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final submissions = widget.repositoryController.recentSubmissions;
    final isLoading = widget.repositoryController.isLoadingHistory;

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 390),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
            children: [
              const AppHeader(title: 'History'),
              const SizedBox(height: AppSpacing.xl),
              if (isLoading && submissions.isEmpty)
                const Center(
                  child: CircularProgressIndicator(color: AppColors.cyan),
                )
              else if (submissions.isEmpty)
                EmptyStatePanel(
                  icon: Icons.history,
                  title: switch (widget.language) {
                    Language.spanish => 'No reviewed text yet',
                    Language.portuguese => 'No reviewed text yet',
                  },
                  message: switch (widget.language) {
                    Language.spanish =>
                      'Your chats and checked texts will appear here.',
                    Language.portuguese =>
                      'Recent submissions will appear here after you review Portuguese text.',
                  },
                )
              else ...[
                const Text(
                  HistoryScreen.saveHint,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 18 / 13,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                ..._groupSubmissions(submissions).entries.map(
                  (entry) => _HistoryGroupSection(
                    group: entry.key,
                    submissions: entry.value,
                    isCollapsed: _collapsedGroups.contains(entry.key),
                    chosenChips: _chosenChips,
                    onToggle: () => _toggleGroup(entry.key),
                    onToggleChip: _toggleChip,
                    onOpenSubmission: _openSubmission,
                    onSaveFromCard: _saveFromCard,
                    onConfirmDelete: _confirmDelete,
                    onDeleteSubmission: _deleteSubmission,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _handleRepositoryChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _toggleGroup(_HistoryGroup group) {
    setState(() {
      if (_collapsedGroups.contains(group)) {
        _collapsedGroups.remove(group);
      } else {
        _collapsedGroups.add(group);
      }
    });
  }

  void _toggleChip(CorrectionSubmission submission, ErrorCategory category) {
    setState(() {
      final chosen = _chosenChips.putIfAbsent(submission.id, () => {});
      if (!chosen.remove(category)) {
        chosen.add(category);
      }
    });
  }

  Map<_HistoryGroup, List<CorrectionSubmission>> _groupSubmissions(
    List<CorrectionSubmission> submissions,
  ) {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfWeek = startOfToday.subtract(const Duration(days: 6));

    final grouped = <_HistoryGroup, List<CorrectionSubmission>>{};
    for (final submission in submissions) {
      final group = !submission.createdAt.isBefore(startOfToday)
          ? _HistoryGroup.today
          : !submission.createdAt.isBefore(startOfWeek)
          ? _HistoryGroup.thisWeek
          : _HistoryGroup.older;
      grouped.putIfAbsent(group, () => []).add(submission);
    }

    return {
      for (final group in _HistoryGroup.values)
        if (grouped.containsKey(group)) group: grouped[group]!,
    };
  }

  void _openSubmission(CorrectionSubmission submission) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) {
          // A chat's card shows each sitting as its own pair (step 4.3).
          if (submission.sittings.isNotEmpty) {
            return ChatCardScreen(
              submission: submission,
              onSavePoint: (entry) => _saveOne(submission, entry),
            );
          }
          return CorrectionsScreen(
            response: submission.response,
            onSaveCorrection: (correction) =>
                _saveOne(submission, submission.sourceOf(correction)),
          );
        },
      ),
    );
  }

  /// Saves one point, tapped on an opened card, through the same path as
  /// everywhere else (so the games get their copy too).
  Future<void> _saveOne(
    CorrectionSubmission submission,
    CardPoint entry,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _save(submission, entry);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Saved for later')));
    } catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(_messageFor(error))));
    }
  }

  Future<void> _save(CorrectionSubmission submission, CardPoint entry) {
    // On a chat's card the point is saved with the text of its own
    // sitting, not of the whole chat (step 4.1).
    return widget.saveCorrectionUseCase(
      correction: entry.point,
      originalSentence: entry.check.originalText,
      correctedSentence: entry.check.correctedText,
      language: submission.language,
      chatId: submission.chatId,
    );
  }

  /// A card swiped right: saves the points in the chosen chips, or asks
  /// whether to save everything when no chip is chosen. Points already in
  /// Saved are not saved twice. The card always stays in History.
  Future<bool> _saveFromCard(CorrectionSubmission submission) async {
    final messenger = ScaffoldMessenger.of(context);
    if (submission.points.isEmpty) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Nothing to save on this card.')),
        );
      return false;
    }

    final chosen = {...?_chosenChips[submission.id]};
    if (chosen.isEmpty && !await _confirmSaveAll(submission)) {
      return false;
    }

    final saved = widget.repositoryController.savedCorrections;
    final toSave = submission
        .pointsIn(chosen)
        .where((entry) => !submission.isSaved(entry, saved))
        .toList();
    if (mounted) {
      setState(() => _chosenChips.remove(submission.id));
    }
    if (toSave.isEmpty) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('These are already in Saved.')),
        );
      return false;
    }

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Saving ${_points(toSave.length)}…')),
      );
    var count = 0;
    try {
      for (final entry in toSave) {
        await _save(submission, entry);
        count++;
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Saved ${_points(count)} for later')),
        );
    } catch (error) {
      final message = _messageFor(error);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              count == 0
                  ? message
                  : 'Saved ${_points(count)} of ${toSave.length}. $message',
            ),
          ),
        );
    }
    return false;
  }

  Future<bool> _confirmSaveAll(CorrectionSubmission submission) async {
    final count = submission.points.length;
    final isChat = submission.sittings.isNotEmpty;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            isChat
                ? 'Save everything from this chat?'
                : 'Save everything from this text?',
            style: const TextStyle(color: AppColors.textPrimary),
          ),
          content: Text(
            'No colour was chosen, so all ${_points(count)} on this card '
            'will go into Saved.',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Save everything'),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  static String _points(int count) => count == 1 ? '1 point' : '$count points';

  Future<bool> _confirmDelete() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text(
            'Delete entry?',
            style: TextStyle(color: AppColors.textPrimary),
          ),
          content: const Text(
            'This will remove the card from your history. Anything you saved '
            'stays in Saved. This cannot be undone.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.coral),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  Future<void> _deleteSubmission(CorrectionSubmission submission) async {
    _chosenChips.remove(submission.id);
    try {
      await widget.repositoryController.removeSubmission(submission.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Entry deleted')));
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to delete entry. Please try again.'),
        ),
      );
    }
  }

  String _messageFor(Object error) {
    if (error is! CorrectionServiceException) {
      return 'Something went wrong. Please try again.';
    }
    return switch (error.reason) {
      CorrectionFailureReason.missingConfiguration =>
        'OpenAI API key is missing.',
      CorrectionFailureReason.networkUnavailable =>
        'No internet available. Please check your connection.',
      CorrectionFailureReason.apiFailure ||
      CorrectionFailureReason.invalidResponse =>
        'Something went wrong. Please try again.',
    };
  }
}

/// The colour of every History card's left edge (decision B3).
const Color historyCardEdgeColor = AppColors.success;

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.submission,
    required this.chosen,
    required this.onTap,
    required this.onToggleChip,
  });

  final CorrectionSubmission submission;
  final Set<ErrorCategory> chosen;
  final VoidCallback onTap;
  final ValueChanged<ErrorCategory> onToggleChip;

  @override
  Widget build(BuildContext context) {
    final counts = submission.categoryCounts;
    final isChat = submission.sittings.isNotEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Material(
        color: AppColors.surface,
        child: InkWell(
          onTap: onTap,
          child: Container(
            key: ValueKey('history-card-edge-${submission.id}'),
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: const BoxDecoration(
              border: Border(
                left: BorderSide(color: historyCardEdgeColor, width: 5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      isChat
                          ? Icons.chat_bubble_outline
                          : Icons.edit_note_outlined,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        isChat ? 'Chat' : 'Checked text',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        _formatDate(submission.createdAt),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  submission.response.correctedText,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    height: 24 / 15,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  submission.response.originalText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 18 / 13,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (counts.isEmpty)
                  const Text(
                    'Nothing to suggest',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final MapEntry(key: category, value: count)
                          in counts.entries)
                        _CountChip(
                          key: ValueKey(
                            'history-chip-${submission.id}-${category.name}',
                          ),
                          category: category,
                          count: count,
                          isSelected: chosen.contains(category),
                          onTap: () => onToggleChip(category),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime value) {
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '$day/$month/${value.year} $hour:$minute';
  }
}

/// A category chip on a History card: the category's colour, the number of
/// points the card has in it, and a white border with a soft glow when
/// chosen, as the Saved screen's filter squares.
class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.category,
    required this.count,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final ErrorCategory category;
  final int count;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${category.label}: $count',
      child: Tooltip(
        message: category.label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            constraints: const BoxConstraints(minWidth: 44),
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: category.color,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected ? AppColors.textPrimary : category.color,
                width: isSelected ? 3 : 2,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: category.color.withValues(alpha: 0.35),
                        blurRadius: 14,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSelected) ...[
                  const Icon(
                    Icons.check,
                    size: 16,
                    color: AppColors.background,
                  ),
                  const SizedBox(width: 2),
                ],
                Text(
                  '$count',
                  style: const TextStyle(
                    color: AppColors.background,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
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

enum _HistoryGroup {
  today('Today'),
  thisWeek('This Week'),
  older('Older');

  const _HistoryGroup(this.label);

  final String label;
}

class _HistoryGroupSection extends StatelessWidget {
  const _HistoryGroupSection({
    required this.group,
    required this.submissions,
    required this.isCollapsed,
    required this.chosenChips,
    required this.onToggle,
    required this.onToggleChip,
    required this.onOpenSubmission,
    required this.onSaveFromCard,
    required this.onConfirmDelete,
    required this.onDeleteSubmission,
  });

  final _HistoryGroup group;
  final List<CorrectionSubmission> submissions;
  final bool isCollapsed;
  final Map<String, Set<ErrorCategory>> chosenChips;
  final VoidCallback onToggle;
  final void Function(CorrectionSubmission, ErrorCategory) onToggleChip;
  final ValueChanged<CorrectionSubmission> onOpenSubmission;
  final Future<bool> Function(CorrectionSubmission) onSaveFromCard;
  final Future<bool> Function() onConfirmDelete;
  final ValueChanged<CorrectionSubmission> onDeleteSubmission;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      group.label,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontFamily: 'Sora',
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    submissions.length.toString(),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AnimatedRotation(
                    turns: isCollapsed ? 0 : 0.5,
                    duration: const Duration(milliseconds: 160),
                    child: const Icon(
                      Icons.keyboard_arrow_down,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              children: submissions
                  .map(
                    (submission) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Dismissible(
                        key: ValueKey(submission.id),
                        background: const _SaveBackground(),
                        secondaryBackground: const _DismissBackground(),
                        confirmDismiss: (direction) =>
                            direction == DismissDirection.startToEnd
                            ? onSaveFromCard(submission)
                            : onConfirmDelete(),
                        onDismissed: (_) => onDeleteSubmission(submission),
                        child: _HistoryCard(
                          submission: submission,
                          chosen: chosenChips[submission.id] ?? const {},
                          onTap: () => onOpenSubmission(submission),
                          onToggleChip: (category) =>
                              onToggleChip(submission, category),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            crossFadeState: isCollapsed
                ? CrossFadeState.showFirst
                : CrossFadeState.showSecond,
            duration: const Duration(milliseconds: 160),
          ),
        ],
      ),
    );
  }
}

/// Behind a card swiped right: saving.
class _SaveBackground extends StatelessWidget {
  const _SaveBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: historyCardEdgeColor.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: historyCardEdgeColor.withValues(alpha: 0.5)),
      ),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bookmark_add_outlined, color: historyCardEdgeColor),
          SizedBox(width: AppSpacing.sm),
          Text(
            'Save',
            style: TextStyle(
              color: historyCardEdgeColor,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _DismissBackground extends StatelessWidget {
  const _DismissBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.coral.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.coral.withValues(alpha: 0.5)),
      ),
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Delete',
            style: TextStyle(
              color: AppColors.coral,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(width: AppSpacing.sm),
          Icon(Icons.delete_outline, color: AppColors.coral),
        ],
      ),
    );
  }
}
