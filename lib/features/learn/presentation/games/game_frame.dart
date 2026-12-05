import 'package:flutter/material.dart';

import '../../../../shared/design/app_colors.dart';
import '../../../../shared/design/app_spacing.dart';
import '../../../../shared/widgets/app_header.dart';
import '../../../../shared/widgets/category_pill.dart';
import '../../../../shared/widgets/primary_action_button.dart';
import '../../../corrections/domain/error_category.dart';
import '../../../practice/domain/game_play.dart';
import '../../../practice/domain/question.dart';
import '../../../practice/domain/sentence_diff.dart';

/// The parts every game screen shares (slice L, build step L.3; decision
/// G10).
///
/// Ported from the web games' frame (`docs/games_port_source/widgets/`):
/// a top bar with the game's name and a way out, then the category chip
/// with the round count beside it, the instruction, the prompt card, the
/// answer area, the result once checked, and one main button at the bottom
/// (Check, then Next). There is no progress bar. Drawn in Corregir's own
/// colours, fonts and buttons, not the web app's.
class GameFrame extends StatelessWidget {
  const GameFrame({
    required this.question,
    required this.current,
    required this.total,
    required this.children,
    required this.buttonLabel,
    required this.onButton,
    this.onClose,
    this.showInstruction = true,
    super.key,
  });

  final Question question;

  /// 1-based number of this question in the round, and the round's size.
  final int current;
  final int total;

  /// The prompt card, the answer area and the result, top to bottom.
  final List<Widget> children;

  /// The main button: "Check" before checking, then "Next question".
  final String buttonLabel;
  final VoidCallback? onButton;

  /// Leaves the round. Defaults to going back a screen.
  final VoidCallback? onClose;

  /// Spot the error asks its question inside the card instead.
  final bool showInstruction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: AppHeader(
                    title: question.game.label,
                    leading: IconButton(
                      key: const ValueKey('game-close'),
                      tooltip: 'Close',
                      icon: const Icon(
                        Icons.close,
                        color: AppColors.textPrimary,
                      ),
                      onPressed:
                          onClose ?? () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    children: [
                      Row(
                        children: [
                          Expanded(child: GameCategoryChip(question)),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            roundCountText(current, total),
                            key: const ValueKey('game-round-count'),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      if (showInstruction) ...[
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          gameInstruction(question),
                          key: const ValueKey('game-instruction'),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      for (final child in children) ...[
                        child,
                        const SizedBox(height: AppSpacing.lg),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: PrimaryActionButton(
                    key: const ValueKey('game-button'),
                    label: buttonLabel,
                    onPressed: onButton,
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

/// The main button's label after checking.
String nextLabel({required bool isLast}) => isLast ? 'Finish' : 'Next question';

/// The question's kind and label, "Grammar error · Prepositions", in the
/// colour of its main category (Corregir's category colours).
class GameCategoryChip extends StatelessWidget {
  const GameCategoryChip(this.question, {super.key});

  final Question question;

  @override
  Widget build(BuildContext context) {
    final category = mainCategoryOf(question);
    return KeyedSubtree(
      key: const ValueKey('game-category-chip'),
      child: CategoryPill(
        label: categoryChipText(question),
        color: category == null
            ? AppColors.cyan
            : ErrorCategory.fromLabel(category).color,
      ),
    );
  }
}

/// The card the sentence sits on, with an optional small label above the
/// sentence ("Original version", "Corrected version", "In English").
class PromptCard extends StatelessWidget {
  const PromptCard({required this.child, this.label, this.footer, super.key});

  final String? label;
  final Widget child;

  /// Under the sentence, after a hairline: Spot the error's choice.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('game-prompt-card'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xl,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cyan.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null) ...[
            Text(
              label!,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          child,
          if (footer != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Divider(
              height: 1,
              color: AppColors.textPrimary.withValues(alpha: 0.12),
            ),
            const SizedBox(height: AppSpacing.lg),
            footer!,
          ],
        ],
      ),
    );
  }
}

/// The style of a sentence on the prompt card.
const TextStyle promptTextStyle = TextStyle(
  color: AppColors.textPrimary,
  fontSize: 18,
  height: 28 / 18,
);

/// A sentence with its marked runs underlined in the accent colour. A
/// marked run that is only the gap ("___") is drawn as an empty slot, or
/// as [replacement] once an option has been picked.
class MarkedSentence extends StatelessWidget {
  const MarkedSentence({required this.runs, this.replacement, super.key});

  final List<PromptRun> runs;

  /// Choose a correction: the option picked, shown in the marked place.
  final String? replacement;

  @override
  Widget build(BuildContext context) {
    final plain = runs.map((r) => r.text).join();
    return Semantics(
      label: plain,
      child: ExcludeSemantics(
        child: Text.rich(
          TextSpan(
            style: promptTextStyle,
            children: [
              for (final run in runs)
                if (!run.marked)
                  TextSpan(text: run.text)
                else
                  TextSpan(
                    text:
                        replacement ??
                        (run.text.trim() == gapMarker ? '   ' : run.text),
                    style: const TextStyle(
                      color: AppColors.cyan,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.cyan,
                      decorationThickness: 2,
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How an answer tile looks.
enum OptionState { resting, selected, correct, wrong, dimmed }

/// One answer to tap: an option in Choose a correction or Fill the gap, a
/// tile in Matching, a word in Sentence ordering.
class OptionTile extends StatelessWidget {
  const OptionTile({
    required this.label,
    required this.state,
    required this.onTap,
    this.compact = false,
    super.key,
  });

  final String label;
  final OptionState state;
  final VoidCallback? onTap;

  /// True for a word chip in Sentence ordering: as wide as its word, so
  /// the chips sit side by side and wrap onto the next line, instead of
  /// each filling the width (Andrew, 5 Dec 2026).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (Color border, Color fill, Color text) = switch (state) {
      OptionState.resting => (
        AppColors.textPrimary.withValues(alpha: 0.24),
        Colors.transparent,
        AppColors.textPrimary,
      ),
      OptionState.selected => (
        AppColors.cyan,
        AppColors.cyan.withValues(alpha: 0.16),
        AppColors.textPrimary,
      ),
      OptionState.correct => (
        AppColors.mint,
        AppColors.mint.withValues(alpha: 0.14),
        AppColors.mint,
      ),
      OptionState.wrong => (
        AppColors.coral,
        AppColors.coral.withValues(alpha: 0.14),
        AppColors.coral,
      ),
      OptionState.dimmed => (
        AppColors.textPrimary.withValues(alpha: 0.12),
        Colors.transparent,
        AppColors.textDisabled,
      ),
    };
    return Semantics(
      button: true,
      selected: state == OptionState.selected,
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: BoxConstraints(minHeight: compact ? 0 : 48),
            alignment: compact ? null : Alignment.center,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? AppSpacing.md : AppSpacing.lg,
              vertical: compact ? AppSpacing.sm : AppSpacing.md,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: border,
                width: state == OptionState.resting ? 1 : 2,
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: text,
                fontSize: 16,
                fontWeight: state == OptionState.resting
                    ? FontWeight.w400
                    : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The options of Choose a correction and Fill the gap, two to a row.
class OptionGrid extends StatelessWidget {
  const OptionGrid({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - AppSpacing.sm) / 2;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}

/// How the answer field looks: editing, or after checking.
enum AnswerFieldState { editing, tryAgain, correct, wrong }

/// The field the learner types into (Fill the gap, Repair, Spot the error,
/// the translation question).
class GameAnswerField extends StatelessWidget {
  const GameAnswerField({
    required this.controller,
    required this.state,
    required this.onChanged,
    required this.onSubmitted,
    this.label,
    this.semanticLabel = 'Your answer',
    this.multiline = false,
    super.key,
  });

  final TextEditingController controller;
  final AnswerFieldState state;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  /// A small caption above the field ("Change the marked words").
  final String? label;
  final String semanticLabel;

  /// Whole sentences wrap onto more lines.
  final bool multiline;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      AnswerFieldState.editing => AppColors.cyan,
      AnswerFieldState.correct => AppColors.mint,
      AnswerFieldState.wrong || AnswerFieldState.tryAgain => AppColors.coral,
    };
    final done =
        state == AnswerFieldState.correct || state == AnswerFieldState.wrong;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        TextField(
          key: const ValueKey('game-answer-field'),
          controller: controller,
          enabled: !done,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          minLines: 1,
          maxLines: multiline ? 4 : 1,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          style: promptTextStyle,
          cursorColor: AppColors.cyan,
          decoration: InputDecoration(
            hintText: semanticLabel,
            hintStyle: TextStyle(
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            filled: true,
            fillColor: AppColors.surface,
            suffixIcon: switch (state) {
              AnswerFieldState.correct => const Icon(
                Icons.check,
                color: AppColors.mint,
              ),
              AnswerFieldState.wrong || AnswerFieldState.tryAgain => const Icon(
                Icons.close,
                color: AppColors.coral,
              ),
              AnswerFieldState.editing => null,
            },
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: state == AnswerFieldState.editing
                    ? AppColors.textPrimary.withValues(alpha: 0.24)
                    : color,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: color, width: 2),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: color, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}

/// The result once a question is checked: whether it was right, and the
/// right answer. Step L.4 adds the explanation and Show context.
class GameResult extends StatefulWidget {
  const GameResult({
    required this.correct,
    required this.answer,
    this.hinted = false,
    this.question,
    super.key,
  });

  final bool correct;
  final bool hinted;

  /// The right answer ([correctAnswerText]).
  final String answer;

  /// The question answered. When given, the result also shows why (the
  /// rule, its meaning and the explanation) and where the mistake came
  /// from (the message, or the part of a long one around the mistake),
  /// as the rulebook asks (Andrew, 5 Dec 2026).
  final Question? question;

  @override
  State<GameResult> createState() => _GameResultState();
}

class _GameResultState extends State<GameResult> {
  bool _wholeMessage = false;

  static const _labelStyle = TextStyle(
    color: AppColors.textSecondary,
    fontSize: 12,
  );

  @override
  Widget build(BuildContext context) {
    final correct = widget.correct;
    final q = widget.question;
    final color = correct ? AppColors.mint : AppColors.coral;
    final heading = !correct
        ? 'Not quite'
        : widget.hinted
        ? 'Right with a hint'
        : 'Correct';
    final why = q == null ? const <String>[] : resultExplanation(q);
    final message = q?.context?.trim() ?? '';
    final excerpt = message.isEmpty
        ? null
        : contextExcerpt(message, q!.promptRuns.map((r) => r.text).join());
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('game-result'),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.7)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(correct ? Icons.check : Icons.close, color: color),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    heading,
                    style: TextStyle(
                      color: color,
                      fontFamily: 'Sora',
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text('Right answer', style: _labelStyle),
            const SizedBox(height: AppSpacing.xs),
            Text(
              widget.answer,
              key: const ValueKey('game-right-answer'),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (why.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              const Text('Why', style: _labelStyle),
              const SizedBox(height: AppSpacing.xs),
              for (final line in why)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    line,
                    key: ValueKey('game-result-why-${why.indexOf(line)}'),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                    ),
                  ),
                ),
            ],
            if (excerpt != null) ...[
              const SizedBox(height: AppSpacing.md),
              const Text('From your message', style: _labelStyle),
              const SizedBox(height: AppSpacing.xs),
              Text(
                _wholeMessage ? message : excerpt.excerpt,
                key: const ValueKey('game-result-context'),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontStyle: FontStyle.italic,
                ),
              ),
              if (!excerpt.isWhole)
                TextButton(
                  key: const ValueKey('game-result-whole-message'),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () =>
                      setState(() => _wholeMessage = !_wholeMessage),
                  child: Text(
                    _wholeMessage ? 'Show less' : 'Show the whole message',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// More context for the games without options on screen (Andrew, 5 Dec
/// 2026): buttons that show the paragraph and the whole message the
/// mistake came from, when they say more than the sentence shown. For
/// Translation they show the English, with the part still highlighted;
/// for the other games, his message as he sent it.
class MoreContext extends StatefulWidget {
  const MoreContext({required this.question, super.key});

  final Question question;

  @override
  State<MoreContext> createState() => _MoreContextState();
}

enum _ContextShown { none, paragraph, message }

class _MoreContextState extends State<MoreContext> {
  _ContextShown _shown = _ContextShown.none;

  String _plain(List<PromptRun> runs) => runs.map((r) => r.text).join().trim();

  void _toggle(_ContextShown which) =>
      setState(() => _shown = _shown == which ? _ContextShown.none : which);

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    final isTranslation = q.game == GameType.translate;
    final shownText = isTranslation
        ? _plain(sentenceAroundMarks(q.promptRuns))
        : q.promptRuns.map((r) => r.text).join().trim();

    // What each button would show, or null when it says nothing more.
    Widget? paragraph;
    Widget? message;
    if (isTranslation) {
      final all = q.promptRuns;
      final para = paragraphAroundMarks(all);
      if (_plain(para) != _plain(all) && _plain(para) != shownText) {
        paragraph = MarkedSentence(runs: para);
      }
      if (_plain(all) != shownText) message = MarkedSentence(runs: all);
    } else {
      final text = q.context?.trim() ?? '';
      if (text.isNotEmpty) {
        final para = paragraphAround(text, shownText);
        const style = TextStyle(
          color: AppColors.textPrimary,
          fontSize: 15,
          height: 1.4,
        );
        if (para != null) paragraph = Text(para, style: style);
        if (sentenceWords(text).length >
            sentenceWords(shownText.replaceAll(gapMarker, ' ')).length) {
          message = Text(text, style: style);
        }
      }
    }
    if (paragraph == null && message == null) return const SizedBox.shrink();

    final showing = switch (_shown) {
      _ContextShown.paragraph => paragraph,
      _ContextShown.message => message,
      _ContextShown.none => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            if (paragraph != null)
              TextButton.icon(
                key: const ValueKey('game-more-paragraph'),
                onPressed: () => _toggle(_ContextShown.paragraph),
                icon: const Icon(Icons.notes_outlined),
                label: Text(
                  _shown == _ContextShown.paragraph
                      ? 'Hide the paragraph'
                      : 'Show the paragraph',
                ),
              ),
            if (message != null)
              TextButton.icon(
                key: const ValueKey('game-more-message'),
                onPressed: () => _toggle(_ContextShown.message),
                icon: const Icon(Icons.article_outlined),
                label: Text(
                  _shown == _ContextShown.message
                      ? 'Hide the whole message'
                      : 'Show the whole message',
                ),
              ),
          ],
        ),
        if (showing != null)
          Container(
            key: const ValueKey('game-more-context'),
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.textSecondary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: showing,
          ),
      ],
    );
  }
}

/// A short line under the sentence: a word is missing, Repair's focus, or
/// its hint.
class GameNote extends StatelessWidget {
  const GameNote(this.text, {this.icon, super.key});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: AppColors.textSecondary),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }
}

/// What every game screen is given by whoever plays the round: the
/// question, where it sits in the round, what to do when it is checked
/// (step L.4 stores the answer; the preview does nothing) and what Next
/// does.
abstract class GameScreen extends StatefulWidget {
  const GameScreen({
    required this.question,
    required this.current,
    required this.total,
    required this.onNext,
    this.onChecked,
    this.onClose,
    super.key,
  });

  final Question question;
  final int current;
  final int total;
  final VoidCallback onNext;
  final ValueChanged<GameOutcome>? onChecked;
  final VoidCallback? onClose;

  bool get isLast => current >= total;
}
