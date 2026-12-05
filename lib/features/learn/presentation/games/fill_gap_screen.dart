import 'package:flutter/material.dart';

import '../../../../shared/design/app_colors.dart';
import '../../../practice/domain/ai_questions.dart' show newExampleLabel;
import '../../../practice/domain/answer_check.dart';
import '../../../practice/domain/game_play.dart';
import 'game_frame.dart';

/// Fill the gap (slice L, build step L.3), ported from the web games'
/// screen of the same name (`docs/games_port_source/screens/
/// fill_gap_screen.dart.txt`).
///
/// A sentence with a gap. The learner types the missing words (or, for a
/// question with options, picks one), then Check. The gap fills with the
/// right words only after checking. Checked with step P.1's answer
/// checking.
class FillGapScreen extends GameScreen {
  const FillGapScreen({
    required super.question,
    required super.current,
    required super.total,
    required super.onNext,
    super.onChecked,
    super.onClose,
    super.key,
  });

  @override
  State<FillGapScreen> createState() => _FillGapState();
}

class _FillGapState extends State<FillGapScreen> {
  final TextEditingController _controller = TextEditingController();
  String? _chosen;
  bool _checked = false;
  bool _correct = false;

  bool get _optionMode => widget.question.hasOptions;

  String get _answer => _optionMode ? (_chosen ?? '') : _controller.text;

  bool get _canCheck => !_checked && normaliseAnswer(_answer).isNotEmpty;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _check() {
    if (!_canCheck) return;
    final answer = _answer;
    final correct = checkChosenOrTyped(widget.question, answer);
    setState(() {
      _checked = true;
      _correct = correct;
    });
    widget.onChecked?.call(
      GameOutcome(question: widget.question, correct: correct, answer: answer),
    );
  }

  OptionState _stateOf(String option) {
    if (!_checked) {
      return option == _chosen ? OptionState.selected : OptionState.resting;
    }
    if (isAcceptedAnswer(option, widget.question.answers)) {
      return OptionState.correct;
    }
    return option == _chosen ? OptionState.wrong : OptionState.dimmed;
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    // The questions the AI writes are new sentences; the label says so on
    // the card, and is taken off the sentence itself.
    final isNewExample = q.prompt.trimLeft().startsWith(newExampleLabel);
    final parts = gapParts(
      isNewExample
          ? q.prompt.trimLeft().substring(newExampleLabel.length).trimLeft()
          : q.prompt,
    );
    // The gap: an empty slot, then the picked option or what is typed,
    // then the right words.
    final String? fill;
    if (_checked) {
      fill = q.answers.isEmpty ? '' : q.answers.first;
    } else if (_optionMode && _chosen != null) {
      fill = _chosen!;
    } else if (!_optionMode && _controller.text.trim().isNotEmpty) {
      fill = _controller.text.trim();
    } else {
      fill = null;
    }
    final gapColour = _checked ? AppColors.mint : AppColors.cyan;
    return GameFrame(
      question: q,
      current: widget.current,
      total: widget.total,
      onClose: widget.onClose,
      buttonLabel: _checked ? nextLabel(isLast: widget.isLast) : 'Check',
      onButton: _checked ? widget.onNext : (_canCheck ? _check : null),
      children: [
        PromptCard(
          label: isNewExample ? 'New example' : null,
          child: Text.rich(
            TextSpan(
              style: promptTextStyle,
              children: [
                TextSpan(text: parts.before),
                // The gap is a slot with its own width, fill and underline
                // (the web games' gap slot), so it shows when it is empty.
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Container(
                    key: const ValueKey('game-gap-slot'),
                    constraints: const BoxConstraints(minWidth: 56),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: gapColour.withValues(alpha: 0.12),
                      border: Border(
                        bottom: BorderSide(color: gapColour, width: 2),
                      ),
                    ),
                    child: Text(
                      fill ?? '\u00A0',
                      textAlign: TextAlign.center,
                      style: promptTextStyle.copyWith(
                        color: gapColour,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                TextSpan(text: parts.after),
              ],
            ),
          ),
        ),
        if (_optionMode)
          OptionGrid(
            children: [
              for (final option in q.options!)
                OptionTile(
                  key: ValueKey('game-option-$option'),
                  label: option,
                  state: _stateOf(option),
                  onTap: _checked
                      ? null
                      : () => setState(() => _chosen = option),
                ),
            ],
          )
        else
          GameAnswerField(
            controller: _controller,
            state: !_checked
                ? AnswerFieldState.editing
                : (_correct
                      ? AnswerFieldState.correct
                      : AnswerFieldState.wrong),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _check(),
            semanticLabel: 'The missing word',
          ),
        if (_checked)
          GameResult(correct: _correct, answer: correctAnswerText(q)),
      ],
    );
  }
}
