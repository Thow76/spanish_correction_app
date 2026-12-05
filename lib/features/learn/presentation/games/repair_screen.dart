import 'package:flutter/material.dart';

import '../../../practice/domain/answer_check.dart';
import '../../../practice/domain/game_play.dart';
import 'game_frame.dart';

/// Repair the sentence (slice L, build step L.3), ported from the web
/// games' screen of the same name (`docs/games_port_source/screens/
/// repair_screen.dart.txt`).
///
/// The learner's own sentence with the problem words marked, a focus line
/// naming the point (never the answer), and a field holding the sentence
/// to correct. They may edit the whole sentence or type only the words for
/// the marked part. A wrong first Check does not end the question: the
/// hint appears under the field and they get a second try, which must
/// differ from the first. Right on the second try is "Right with a hint".
/// Checked with step P.1's `checkRepair`.
class RepairScreen extends GameScreen {
  const RepairScreen({
    required super.question,
    required super.current,
    required super.total,
    required super.onNext,
    super.onChecked,
    super.onClose,
    super.key,
  });

  @override
  State<RepairScreen> createState() => _RepairState();
}

class _RepairState extends State<RepairScreen> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.question.promptText,
  );

  /// The first, wrong try, once made: the hint is showing.
  String? _firstTry;
  bool _checked = false;
  bool _correct = false;

  bool get _canCheck =>
      !_checked &&
      repairCanCheck(widget.question, _controller.text, firstTry: _firstTry);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _check() {
    if (!_canCheck) return;
    final typed = _controller.text;
    final correct = checkRepair(widget.question, typed);
    if (!correct && _firstTry == null) {
      setState(() => _firstTry = typed);
      return;
    }
    final hinted = correct && _firstTry != null;
    setState(() {
      _checked = true;
      _correct = correct;
    });
    widget.onChecked?.call(
      GameOutcome(
        question: widget.question,
        correct: correct,
        hinted: hinted,
        answer: typed,
      ),
    );
  }

  AnswerFieldState get _fieldState {
    if (_checked) {
      return _correct ? AnswerFieldState.correct : AnswerFieldState.wrong;
    }
    if (_firstTry != null &&
        normaliseAnswer(_controller.text) == normaliseAnswer(_firstTry!)) {
      return AnswerFieldState.tryAgain;
    }
    return AnswerFieldState.editing;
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
      onButton: _checked ? widget.onNext : (_canCheck ? _check : null),
      children: [
        PromptCard(
          label: 'Original version',
          child: MarkedSentence(runs: q.promptRuns),
        ),
        if (q.missingWord) const GameNote(missingWordNote),
        GameNote(
          'Focus: ${repairFocusText(q)}',
          icon: Icons.center_focus_strong_outlined,
          key: const ValueKey('game-repair-focus'),
        ),
        GameAnswerField(
          controller: _controller,
          state: _fieldState,
          label: 'Change the marked words',
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _check(),
          semanticLabel: 'Your corrected sentence',
          multiline: true,
        ),
        if (!_checked) MoreContext(question: q),
        if (_firstTry != null && !_checked)
          GameNote(
            'Not quite. Hint: ${repairHintText(q)}',
            icon: Icons.lightbulb_outline,
            key: const ValueKey('game-repair-hint'),
          ),
        if (_checked)
          GameResult(
            correct: _correct,
            hinted: _firstTry != null,
            answer: correctAnswerText(q),
            question: q,
          ),
      ],
    );
  }
}
