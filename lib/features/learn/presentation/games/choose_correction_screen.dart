import 'package:flutter/material.dart';

import '../../../practice/domain/answer_check.dart';
import '../../../practice/domain/game_play.dart';
import 'game_frame.dart';

/// Choose a correction (slice L, build step L.3), ported from the web
/// games' screen of the same name (`docs/games_port_source/screens/
/// choose_correction_screen.dart.txt`).
///
/// The learner's own sentence with the place of the mistake marked; they
/// pick the right words from the options, then Check. Before checking the
/// picked option shows in the marked place; after it the card shows the
/// corrected version, the options turn right or wrong, and the result
/// says whether it was right and gives the right answer. Checked with step
/// P.1's answer checking.
class ChooseCorrectionScreen extends GameScreen {
  const ChooseCorrectionScreen({
    required super.question,
    required super.current,
    required super.total,
    required super.onNext,
    super.onChecked,
    super.onClose,
    super.key,
  });

  @override
  State<ChooseCorrectionScreen> createState() => _ChooseCorrectionState();
}

class _ChooseCorrectionState extends State<ChooseCorrectionScreen> {
  String? _chosen;
  bool _checked = false;
  bool _correct = false;

  void _check() {
    final chosen = _chosen;
    if (chosen == null || _checked) return;
    final correct = checkChosenOrTyped(widget.question, chosen);
    setState(() {
      _checked = true;
      _correct = correct;
    });
    widget.onChecked?.call(
      GameOutcome(question: widget.question, correct: correct, answer: chosen),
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
    return GameFrame(
      question: q,
      current: widget.current,
      total: widget.total,
      onClose: widget.onClose,
      buttonLabel: _checked ? nextLabel(isLast: widget.isLast) : 'Check',
      onButton: _checked ? widget.onNext : (_chosen == null ? null : _check),
      children: [
        PromptCard(
          label: _checked ? 'Corrected version' : 'Original version',
          child: _checked
              ? Text(correctAnswerText(q), style: promptTextStyle)
              : MarkedSentence(runs: q.promptRuns, replacement: _chosen),
        ),
        if (q.missingWord && !_checked) const GameNote(missingWordNote),
        OptionGrid(
          children: [
            for (final option in q.options ?? const <String>[])
              OptionTile(
                key: ValueKey('game-option-$option'),
                label: option,
                state: _stateOf(option),
                onTap: _checked ? null : () => setState(() => _chosen = option),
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
