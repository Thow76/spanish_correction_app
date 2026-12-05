import 'package:flutter/material.dart';

import '../../../../shared/design/app_colors.dart';
import '../../../practice/domain/answer_check.dart';
import '../../../practice/domain/game_play.dart';
import 'game_frame.dart';

/// Spot the error (slice L, build step L.3), ported from the web games'
/// screen of the same name (`docs/games_port_source/screens/
/// spot_error_screen.dart.txt`).
///
/// A sentence with nothing marked. Inside the card the learner says
/// "It's correct" or "It needs fixing"; if it needs fixing the sentence
/// turns into a field, prefilled, for them to correct. Both steps must be
/// right. Checked with step P.1's `checkSpotError`.
///
/// Nothing is marked, so when the question has a hint the learner can ask
/// for it with "Show a hint" (Andrew, rulebook, 5 Dec 2026). An answer
/// given after the hint is flagged as hinted, as in Repair.
class SpotErrorScreen extends GameScreen {
  const SpotErrorScreen({
    required super.question,
    required super.current,
    required super.total,
    required super.onNext,
    super.onChecked,
    super.onClose,
    super.key,
  });

  @override
  State<SpotErrorScreen> createState() => _SpotErrorState();
}

class _SpotErrorState extends State<SpotErrorScreen> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.question.promptText,
  );

  /// True for "It's correct", false for "It needs fixing", null before.
  bool? _saidCorrect;
  bool _checked = false;
  bool _correct = false;
  bool _hintShown = false;

  bool get _hasHint => (widget.question.hint?.trim() ?? '').isNotEmpty;

  bool get _canCheck =>
      !_checked &&
      spotErrorCanCheck(
        widget.question,
        saidCorrect: _saidCorrect,
        typed: _controller.text,
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _check() {
    if (!_canCheck) return;
    final saidCorrect = _saidCorrect!;
    final typed = _controller.text;
    final correct = checkSpotError(
      widget.question,
      saidCorrect: saidCorrect,
      typed: saidCorrect ? null : typed,
    );
    setState(() {
      _checked = true;
      _correct = correct;
    });
    widget.onChecked?.call(
      GameOutcome(
        question: widget.question,
        correct: correct,
        hinted: correct && _hintShown,
        answer: saidCorrect ? widget.question.promptText : typed,
      ),
    );
  }

  OptionState _stateOf(bool value) {
    if (_saidCorrect == value) return OptionState.selected;
    return _checked ? OptionState.dimmed : OptionState.resting;
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    final fixing = _saidCorrect == false && !_checked;
    return GameFrame(
      question: q,
      current: widget.current,
      total: widget.total,
      onClose: widget.onClose,
      showInstruction: false,
      buttonLabel: _checked ? nextLabel(isLast: widget.isLast) : 'Check',
      onButton: _checked ? widget.onNext : (_canCheck ? _check : null),
      children: [
        PromptCard(
          label: fixing ? 'Fix the sentence' : null,
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                spotErrorQuestion,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OptionTile(
                      key: const ValueKey('game-spot-correct'),
                      label: "It's correct",
                      state: _stateOf(true),
                      onTap: _checked
                          ? null
                          : () => setState(() => _saidCorrect = true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OptionTile(
                      key: const ValueKey('game-spot-needs-fixing'),
                      label: 'It needs fixing',
                      state: _stateOf(false),
                      onTap: _checked
                          ? null
                          : () => setState(() => _saidCorrect = false),
                    ),
                  ),
                ],
              ),
            ],
          ),
          child: fixing
              ? GameAnswerField(
                  controller: _controller,
                  state: AnswerFieldState.editing,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _check(),
                  semanticLabel: 'Fix the sentence',
                  multiline: true,
                )
              : Text(q.promptText, style: promptTextStyle),
        ),
        if (_hasHint && !_checked && !_hintShown)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('game-spot-show-hint'),
              onPressed: () => setState(() => _hintShown = true),
              icon: const Icon(Icons.lightbulb_outline),
              label: const Text('Show a hint'),
            ),
          ),
        if (_hasHint && _hintShown && !_checked)
          GameNote(
            'Hint: ${q.hint!.trim()}',
            icon: Icons.lightbulb_outline,
            key: const ValueKey('game-spot-hint'),
          ),
        if (_checked)
          GameResult(
            correct: _correct,
            hinted: _hintShown,
            answer: correctAnswerText(q),
          ),
      ],
    );
  }
}
