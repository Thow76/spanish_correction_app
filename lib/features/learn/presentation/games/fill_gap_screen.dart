import 'package:flutter/material.dart';

import '../../../../shared/design/app_colors.dart';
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
    final parts = gapParts(q.prompt);
    // The gap: empty, then the picked option, then the right words.
    final String fill;
    if (_checked) {
      fill = q.answers.isEmpty ? '' : q.answers.first;
    } else if (_optionMode && _chosen != null) {
      fill = _chosen!;
    } else {
      fill = '   ';
    }
    return GameFrame(
      question: q,
      current: widget.current,
      total: widget.total,
      onClose: widget.onClose,
      buttonLabel: _checked ? nextLabel(isLast: widget.isLast) : 'Check',
      onButton: _checked ? widget.onNext : (_canCheck ? _check : null),
      children: [
        PromptCard(
          child: Text.rich(
            TextSpan(
              style: promptTextStyle,
              children: [
                TextSpan(text: parts.before),
                TextSpan(
                  text: fill,
                  style: TextStyle(
                    color: _checked ? AppColors.mint : AppColors.cyan,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: _checked ? AppColors.mint : AppColors.cyan,
                    decorationThickness: 2,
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
