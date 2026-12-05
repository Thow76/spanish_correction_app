import 'package:flutter/material.dart';

import '../../../../shared/design/app_colors.dart';
import '../../../practice/domain/answer_check.dart';
import '../../../practice/domain/game_play.dart';
import 'game_frame.dart';

/// Spot the error (slice L, build step L.3), ported from the web games'
/// screen of the same name (`docs/games_port_source/screens/
/// spot_error_screen.dart.txt`).
///
/// The flow is Andrew's (5 Dec 2026): his sentence with nothing marked;
/// he says "It's correct" or "It needs fixing", and the choice is final.
/// "It's correct" is checked straight away. "It needs fixing" on a
/// sentence that has the mistake marks the wrong words and gives him a
/// field, prefilled, to correct it; on a sentence that is already correct
/// it is checked straight away as not right. Checked with step P.1's
/// `checkSpotError`.
///
/// Nothing is marked at first, so when the question has a hint the
/// learner can ask for it with "Show a hint" (Andrew, rulebook, 5 Dec
/// 2026). A right answer given after the hint is flagged as hinted, as in
/// Repair.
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

  /// He said it needs fixing, it does, and he is correcting it.
  bool get _fixing => _saidCorrect == false && !_checked;

  bool get _canCheck =>
      _fixing &&
      spotErrorCanCheck(
        widget.question,
        saidCorrect: false,
        typed: _controller.text,
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _choose(bool saidCorrect) {
    if (_checked || _saidCorrect != null) return;
    final sentenceIsCorrect = spotErrorSentenceIsCorrect(widget.question);
    if (saidCorrect || sentenceIsCorrect) {
      // Nothing to correct: checked straight away.
      setState(() => _saidCorrect = saidCorrect);
      _finish(
        checkSpotError(widget.question, saidCorrect: saidCorrect),
        answer: widget.question.promptText,
      );
      return;
    }
    setState(() => _saidCorrect = false);
  }

  void _check() {
    if (!_canCheck) return;
    final typed = _controller.text;
    _finish(
      checkSpotError(widget.question, saidCorrect: false, typed: typed),
      answer: typed,
    );
  }

  void _finish(bool correct, {required String answer}) {
    setState(() {
      _checked = true;
      _correct = correct;
    });
    widget.onChecked?.call(
      GameOutcome(
        question: widget.question,
        correct: correct,
        hinted: correct && _hintShown,
        answer: answer,
      ),
    );
  }

  OptionState _stateOf(bool value) {
    if (_saidCorrect == value) return OptionState.selected;
    return _saidCorrect != null ? OptionState.dimmed : OptionState.resting;
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    final marked = _saidCorrect == false ? spotErrorMarkedRuns(q) : null;
    final choosing = _saidCorrect == null && !_checked;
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
          label: _fixing ? 'Fix the marked words' : null,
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
                      onTap: choosing ? () => _choose(true) : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OptionTile(
                      key: const ValueKey('game-spot-needs-fixing'),
                      label: 'It needs fixing',
                      state: _stateOf(false),
                      onTap: choosing ? () => _choose(false) : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
          child: marked != null && marked.isNotEmpty
              ? MarkedSentence(
                  key: const ValueKey('game-spot-marked'),
                  runs: marked,
                )
              : Text(q.promptText, style: promptTextStyle),
        ),
        if (_fixing && spotErrorWordLeftOut(q)) const GameNote(missingWordNote),
        if (_fixing)
          GameAnswerField(
            controller: _controller,
            state: AnswerFieldState.editing,
            label: 'Change the marked words',
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _check(),
            semanticLabel: 'Fix the sentence',
            multiline: true,
          ),
        // Only once he has said it needs fixing: his message shows the
        // sentence as he wrote it, so earlier it would give the answer away.
        if (_fixing) MoreContext(question: q),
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
            question: q,
          ),
      ],
    );
  }
}
