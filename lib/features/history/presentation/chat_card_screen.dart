import 'package:flutter/material.dart';

import '../../../shared/design/app_colors.dart';
import '../../../shared/design/app_spacing.dart';
import '../../../shared/text/correction_highlight_spans.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/category_filter_row.dart';
import '../../corrections/domain/correction_item.dart';
import '../../corrections/domain/correction_response.dart';
import '../../corrections/domain/error_category.dart';
import '../../corrections/presentation/corrections_screen.dart';
import '../domain/correction_submission.dart';
import '../domain/history_card_points.dart';

/// An opened chat card in History (build step 4.3, decisions B3 and C1).
///
/// Each sitting of the chat is drawn as its own outlined pair: the Original,
/// with the points found highlighted, and the suggested version. The pairs
/// sit under the Saved screen's filter row, which narrows them to one
/// category. Below come the points under the headings Issues and
/// Suggestions, as on the results screen. Tapping a highlighted phrase or a
/// point opens the results screen's sheet, with "Save for Later".
class ChatCardScreen extends StatefulWidget {
  const ChatCardScreen({
    required this.submission,
    required this.onSavePoint,
    super.key,
  });

  final CorrectionSubmission submission;

  /// Saves one point, with the text of the sitting it was found in.
  final ValueChanged<CardPoint> onSavePoint;

  @override
  State<ChatCardScreen> createState() => _ChatCardScreenState();
}

class _ChatCardScreenState extends State<ChatCardScreen> {
  ErrorCategory? _selectedCategory;

  @override
  Widget build(BuildContext context) {
    final submission = widget.submission;
    final checks = submission.checks;
    final categories = submission.categoryCounts.keys.toList();
    final shown = <(int, CorrectionResponse)>[
      for (final (index, check) in checks.indexed)
        if (_selectedCategory == null ||
            check.corrections.any((p) => p.category == _selectedCategory))
          (index, check),
    ];
    final points = submission.points
        .where(
          (entry) =>
              _selectedCategory == null ||
              entry.point.category == _selectedCategory,
        )
        .toList();

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
              children: [
                AppHeader(
                  title: 'Feedback',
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
                  CorrectionsScreen.standingLine,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                    height: 20 / 14,
                  ),
                ),
                if (categories.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  CategoryFilterRow(
                    selectedCategory: _selectedCategory,
                    categories: categories,
                    onSelected: (category) =>
                        setState(() => _selectedCategory = category),
                    onClear: () => setState(() => _selectedCategory = null),
                  ),
                ],
                for (final (index, check) in shown) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _SittingPair(
                    key: ValueKey('sitting-pair-$index'),
                    label: checks.length > 1 ? 'Sitting ${index + 1}' : null,
                    check: check,
                    category: _selectedCategory,
                    onTapPoint: (point) =>
                        _openSheet((check: check, point: point)),
                  ),
                ],
                if (submission.points.isNotEmpty)
                  for (final group in FeedbackGroup.values) ...[
                    const SizedBox(height: AppSpacing.lg),
                    FeedbackGroupSection(
                      group: group,
                      items: [
                        for (final entry in points)
                          if (entry.point.category.group == group) entry.point,
                      ],
                      onTapItem: (item) => _openSheet(
                        points.firstWhere(
                          (entry) => identical(entry.point, item),
                        ),
                      ),
                    ),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openSheet(CardPoint entry) {
    showFeedbackPointSheet(
      context,
      entry.point,
      onSave: (_) => widget.onSavePoint(entry),
    );
  }
}

/// One sitting as an outlined pair: the Original with its points
/// highlighted, and the suggested version.
class _SittingPair extends StatelessWidget {
  const _SittingPair({
    required this.label,
    required this.check,
    required this.category,
    required this.onTapPoint,
    super.key,
  });

  final String? label;
  final CorrectionResponse check;

  /// The category chosen in the filter row, or none for every point.
  final ErrorCategory? category;
  final ValueChanged<CorrectionItem> onTapPoint;

  @override
  Widget build(BuildContext context) {
    final points = [
      for (final point in check.corrections)
        if (category == null || point.category == category) point,
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.cyan.withValues(alpha: 0.5),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Text(
              label!,
              style: const TextStyle(
                color: AppColors.cyan,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          const _PairHeading('Original'),
          const SizedBox(height: AppSpacing.sm),
          Text.rich(
            TextSpan(
              style: _bodyStyle,
              children: buildHighlightedSpans(
                text: check.originalText,
                corrections: points,
                color: AppColors.textPrimary,
                colorOf: (item) => item.category.color,
                recognizerOf: (item) =>
                    TapGestureRecognizerFactory.build(() => onTapPoint(item)),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Divider(color: AppColors.cyan.withValues(alpha: 0.16), height: 1),
          const SizedBox(height: AppSpacing.md),
          const _PairHeading(CorrectionsScreen.suggestedVersionTitle),
          const SizedBox(height: AppSpacing.sm),
          if (check.hasCorrections)
            Text.rich(
              TextSpan(
                style: _bodyStyle,
                children: buildHighlightedSpans(
                  text: check.correctedText,
                  corrections: points,
                  color: AppColors.textPrimary,
                  rangeSelector: (item) =>
                      (item.correctedStartIndex, item.correctedEndIndex),
                  phraseSelector: (item) => item.correctedPhrase,
                  // As on the results screen: only an exact match is
                  // highlighted on the suggested side, never a wrong span.
                  requireExactRange: true,
                  colorOf: (item) => item.category.color,
                  recognizerOf: (item) =>
                      TapGestureRecognizerFactory.build(() => onTapPoint(item)),
                ),
              ),
            )
          else
            const Text(CorrectionsScreen.nothingToSuggest, style: _bodyStyle),
        ],
      ),
    );
  }

  static const _bodyStyle = TextStyle(
    color: AppColors.textPrimary,
    fontSize: 15,
    height: 24 / 15,
  );
}

class _PairHeading extends StatelessWidget {
  const _PairHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
