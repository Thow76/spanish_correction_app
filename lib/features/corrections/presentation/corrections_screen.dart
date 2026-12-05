import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/design/app_colors.dart';
import '../../../shared/design/app_spacing.dart';
import '../../../shared/text/correction_highlight_spans.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/primary_action_button.dart';
import '../domain/correction_item.dart';
import '../domain/correction_note.dart';
import '../domain/correction_response.dart';
import '../domain/error_category.dart';

/// The results screen (build step 2.4, decisions C1 and C5): what the learner
/// wrote, the suggested version, then the points under the headings Issues
/// and Suggestions, with one standing line saying these are AI suggestions.
/// Save is the only action on a point. The screen never says "correction",
/// "corrected" or "error".
class CorrectionsScreen extends StatelessWidget {
  const CorrectionsScreen({
    required this.response,
    required this.onSaveCorrection,
    this.title = 'Feedback',
    this.nextLabel,
    this.onNext,
    super.key,
  });

  final CorrectionResponse response;
  final ValueChanged<CorrectionItem> onSaveCorrection;

  /// The heading at the top of the screen.
  final String title;

  /// A button at the bottom that moves on, for walking through several
  /// answers one after another (the introduction's suggestions, task 1.4).
  /// Shown only when both [nextLabel] and [onNext] are given.
  final String? nextLabel;
  final VoidCallback? onNext;

  /// The one standing line on the screen (decision C1). No per-item hedging.
  static const String standingLine =
      'These are AI suggestions. Check anything that surprises you.';

  /// The heading over the improved text (decision C1: the improved text is
  /// the suggested version, never "Corrected").
  static const String suggestedVersionTitle = 'Suggested version';

  /// Shown in place of the suggested version when the check found nothing.
  static const String nothingToSuggest = 'Nothing to suggest for this text.';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
              children: [
                AppHeader(
                  title: title,
                  leading: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.arrow_back,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                const Text(
                  standingLine,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                    height: 20 / 14,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                _TextPanel(
                  title: 'Original',
                  text: response.originalText,
                  corrections: response.corrections,
                  rangeSelector: (item) => (item.startIndex, item.endIndex),
                  phraseSelector: (item) => item.originalPhrase,
                  onTapCorrection: (item) => showFeedbackPointSheet(
                    context,
                    item,
                    onSave: onSaveCorrection,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (response.hasCorrections)
                  _TextPanel(
                    title: suggestedVersionTitle,
                    text: response.correctedText,
                    corrections: response.corrections,
                    rangeSelector: (item) =>
                        (item.correctedStartIndex, item.correctedEndIndex),
                    phraseSelector: (item) => item.correctedPhrase,
                    // The suggested-side indices are computed by the app
                    // against its own suggested text; trust only an exact
                    // slice match and drop any highlight that does not
                    // validate (never a wrong span).
                    requireExactRange: true,
                    onTapCorrection: (item) => showFeedbackPointSheet(
                      context,
                      item,
                      onSave: onSaveCorrection,
                    ),
                  )
                else
                  const _NothingToSuggestPanel(),
                if (response.hasCorrections)
                  for (final group in FeedbackGroup.values) ...[
                    const SizedBox(height: AppSpacing.lg),
                    FeedbackGroupSection(
                      group: group,
                      items: response.corrections
                          .where((item) => item.category.group == group)
                          .toList(),
                      onTapItem: (item) => showFeedbackPointSheet(
                        context,
                        item,
                        onSave: onSaveCorrection,
                      ),
                    ),
                  ],
                if (response.notes.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _NotesPanel(notes: response.notes),
                ],
                const SizedBox(height: AppSpacing.lg),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: response.correctedText),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Suggested version copied')),
                    );
                  },
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('Copy suggested version'),
                ),
                if (nextLabel != null && onNext != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryActionButton(label: nextLabel!, onPressed: onNext),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the sheet for one point, as the results screen does when a
/// highlighted phrase or a point row is tapped (decision C5): the suggested
/// words, the group and category, the one-line reason, and "Save for Later"
/// as the only action. History's chat cards open the same sheet (build step
/// 4.3).
void showFeedbackPointSheet(
  BuildContext context,
  CorrectionItem item, {
  required ValueChanged<CorrectionItem> onSave,
}) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final mediaQuery = MediaQuery.of(sheetContext);
      final sheetHeight = mediaQuery.size.height - mediaQuery.padding.top;

      return SizedBox(
        height: sheetHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  icon: const Icon(Icons.close, color: AppColors.textPrimary),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                children: [
                  Text(
                    item.correctedPhrase,
                    style: TextStyle(
                      color: item.category.color,
                      fontFamily: 'Sora',
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      _GroupPill(group: item.category.group),
                      _CategoryPill(item: item),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    item.shortExplanation,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 15,
                      height: 24 / 15,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                16,
                24,
                24 + mediaQuery.padding.bottom,
              ),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onSave(item);
                  },
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save for Later'),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _TextPanel extends StatelessWidget {
  const _TextPanel({
    required this.title,
    required this.text,
    required this.corrections,
    required this.rangeSelector,
    required this.phraseSelector,
    required this.onTapCorrection,
    this.requireExactRange = false,
  });

  final String title;
  final String text;
  final List<CorrectionItem> corrections;
  final (int?, int?) Function(CorrectionItem item) rangeSelector;
  final String Function(CorrectionItem item) phraseSelector;
  final ValueChanged<CorrectionItem> onTapCorrection;
  final bool requireExactRange;

  @override
  Widget build(BuildContext context) {
    return _PanelContainer(
      title: title,
      child: Text.rich(
        TextSpan(
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            height: 24 / 15,
          ),
          children: _buildSpans(),
        ),
      ),
    );
  }

  List<InlineSpan> _buildSpans() {
    // Range resolution and span assembly are shared with the Traducir frases
    // walkthrough (buildHighlightedSpans). This screen keeps its two distinct
    // behaviours by passing them in: per-error-category colours and a
    // tap-to-open-detail recognizer.
    return buildHighlightedSpans(
      text: text,
      corrections: corrections,
      color: AppColors.textPrimary,
      rangeSelector: rangeSelector,
      phraseSelector: phraseSelector,
      requireExactRange: requireExactRange,
      colorOf: (item) => item.category.color,
      recognizerOf: (item) =>
          TapGestureRecognizerFactory.build(() => onTapCorrection(item)),
    );
  }
}

class _PanelContainer extends StatelessWidget {
  const _PanelContainer({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cyan.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

class _NothingToSuggestPanel extends StatelessWidget {
  const _NothingToSuggestPanel();

  @override
  Widget build(BuildContext context) {
    return const _PanelContainer(
      title: CorrectionsScreen.suggestedVersionTitle,
      child: Text(
        CorrectionsScreen.nothingToSuggest,
        style: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 15,
          height: 24 / 15,
        ),
      ),
    );
  }
}

class _NotesPanel extends StatelessWidget {
  const _NotesPanel({required this.notes});

  final List<CorrectionNote> notes;

  @override
  Widget build(BuildContext context) {
    return _PanelContainer(
      title: 'Notes',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, note) in notes.indexed) ...[
            if (index > 0) const SizedBox(height: AppSpacing.md),
            _NoteEntry(note: note),
          ],
        ],
      ),
    );
  }
}

class _NoteEntry extends StatelessWidget {
  const _NoteEntry({required this.note});

  final CorrectionNote note;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          note.phrase,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            height: 24 / 15,
          ),
        ),
        Text(
          note.note,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 15,
            height: 24 / 15,
          ),
        ),
      ],
    );
  }
}

class TapGestureRecognizerFactory {
  static TapGestureRecognizer build(VoidCallback onTap) {
    return TapGestureRecognizer()..onTap = onTap;
  }
}

/// One group's points under its heading ("Issues" or "Suggestions"). Both
/// headings show whenever the check found anything, so an empty group says
/// "None": for spoken text that tells the learner no clear mistake was
/// found, and a typed text with Issues only says the second step had nothing
/// to add.
class FeedbackGroupSection extends StatelessWidget {
  const FeedbackGroupSection({
    required this.group,
    required this.items,
    required this.onTapItem,
    super.key,
  });

  final FeedbackGroup group;
  final List<CorrectionItem> items;
  final ValueChanged<CorrectionItem> onTapItem;

  @override
  Widget build(BuildContext context) {
    return _PanelContainer(
      title: group.heading,
      child: items.isEmpty
          ? const Text(
              'None',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 15,
                height: 24 / 15,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (index, item) in items.indexed) ...[
                  if (index > 0) const SizedBox(height: AppSpacing.md),
                  _PointRow(item: item, onTap: () => onTapItem(item)),
                ],
              ],
            ),
    );
  }
}

/// One point as a row: what was written, what is suggested in the
/// category's colour, the category, and the one-line reason (decision C1).
/// Tapping it opens the same sheet as tapping the highlighted phrase.
class _PointRow extends StatelessWidget {
  const _PointRow({required this.item, required this.onTap});

  final CorrectionItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final written = item.originalPhrase.isEmpty
        ? '(nothing here)'
        : item.originalPhrase;
    final suggested = item.correctedPhrase.isEmpty
        ? '(leave this out)'
        : item.correctedPhrase;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: 15, height: 24 / 15),
                children: [
                  TextSpan(
                    text: written,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  const WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        Icons.arrow_forward,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  TextSpan(
                    text: suggested,
                    style: TextStyle(
                      color: item.category.color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              item.category.label,
              style: TextStyle(
                color: item.category.color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (item.shortExplanation.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                item.shortExplanation,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                  height: 20 / 14,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The point's group on the sheet, beside its category ("Issue" or
/// "Suggestion"), in a plain pill so the category keeps its colour.
class _GroupPill extends StatelessWidget {
  const _GroupPill({required this.group});

  final FeedbackGroup group;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.textSecondary.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Text(
          group.label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({required this.item});

  final CorrectionItem item;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: item.category.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: item.category.color.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Text(
          item.category.label,
          style: TextStyle(
            color: item.category.color,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
