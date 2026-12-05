import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../shared/design/app_colors.dart';
import '../../../../shared/design/app_spacing.dart';
import '../../../practice/domain/game_play.dart';
import '../../../practice/domain/question_builder.dart';
import 'game_frame.dart';

/// Sentence ordering (slice L, build step L.3), ported from the web games'
/// screen of the same name (`docs/games_port_source/screens/
/// order_screen.dart.txt`).
///
/// The words of a corrected sentence, shuffled into tiles (never in the
/// right order, step P.7's `shuffledOrderWords`). Tapping a word adds it to
/// the sentence on the card; tapping a placed word takes it out again.
/// Check comes on once every word is placed. In a long sentence only the
/// window around the change is shuffled (step P.3); the words before and
/// after it stay on the card as fixed text.
class OrderScreen extends GameScreen {
  const OrderScreen({
    required super.question,
    required super.current,
    required super.total,
    required super.onNext,
    super.onChecked,
    super.onClose,
    this.random,
    super.key,
  });

  /// Shuffles the words; tests pass a seeded one.
  final Random? random;

  @override
  State<OrderScreen> createState() => _OrderState();
}

class _OrderState extends State<OrderScreen> {
  late final List<String> _words = shuffledOrderWords(
    widget.question,
    widget.random ?? Random(),
  );

  /// Positions in [_words] of the placed words, in sentence order.
  final List<int> _placed = [];
  bool _checked = false;
  bool _correct = false;

  bool get _allPlaced => _placed.length == _words.length;

  void _tap(int i) {
    if (_checked) return;
    setState(() {
      if (!_placed.remove(i)) _placed.add(i);
    });
  }

  void _check() {
    if (_checked || !_allPlaced) return;
    final built = orderBuiltSentence(_words, _placed);
    final correct = checkOrder(widget.question, built);
    setState(() {
      _checked = true;
      _correct = correct;
    });
    widget.onChecked?.call(
      GameOutcome(question: widget.question, correct: correct, answer: built),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    final built = orderBuiltSentence(_words, _placed);
    const fixedStyle = TextStyle(color: AppColors.textSecondary);
    return GameFrame(
      question: q,
      current: widget.current,
      total: widget.total,
      onClose: widget.onClose,
      buttonLabel: _checked ? nextLabel(isLast: widget.isLast) : 'Check',
      onButton: _checked ? widget.onNext : (_allPlaced ? _check : null),
      children: [
        PromptCard(
          child: Text.rich(
            key: const ValueKey('game-order-built'),
            TextSpan(
              style: promptTextStyle,
              children: [
                if (q.fixedStart?.trim().isNotEmpty ?? false)
                  TextSpan(text: '${q.fixedStart!.trim()} ', style: fixedStyle),
                TextSpan(
                  text: built.isEmpty ? '   ' : built,
                  style: TextStyle(
                    color: _checked
                        ? (_correct ? AppColors.mint : AppColors.coral)
                        : AppColors.cyan,
                    fontWeight: FontWeight.w600,
                    decoration: built.isEmpty
                        ? TextDecoration.underline
                        : TextDecoration.none,
                    decorationColor: AppColors.cyan,
                  ),
                ),
                if (q.fixedEnd?.trim().isNotEmpty ?? false)
                  TextSpan(text: ' ${q.fixedEnd!.trim()}', style: fixedStyle),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (var i = 0; i < _words.length; i++)
              OptionTile(
                key: ValueKey('game-word-$i'),
                label: _words[i],
                compact: true,
                state: _checked
                    ? OptionState.dimmed
                    : (_placed.contains(i)
                          ? OptionState.selected
                          : OptionState.resting),
                onTap: _checked ? null : () => _tap(i),
              ),
          ],
        ),
        if (_checked)
          GameResult(
            correct: _correct,
            answer: correctAnswerText(q),
            question: q,
          ),
      ],
    );
  }
}
