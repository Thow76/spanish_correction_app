import 'package:flutter/material.dart';

import '../../../practice/domain/answer_check.dart';
import '../../../practice/domain/game_play.dart';
import 'game_frame.dart';

/// The translation question (slice L, build step L.3; decision G7), in the
/// same style as the other games: the English version of the sentence with
/// one part highlighted, and a field for the Spanish of that part. Only
/// the saved correction is right; it is marked with step P.1's answer
/// checking (`checkTranslation`), with no AI.
///
/// Only the English sentence that holds the highlighted part is shown,
/// never a whole long message, and he may translate just the highlighted
/// part or the whole sentence; only the highlighted part is checked
/// (Andrew, 5 Dec 2026).
class TranslationScreen extends GameScreen {
  const TranslationScreen({
    required super.question,
    required super.current,
    required super.total,
    required super.onNext,
    super.onChecked,
    super.onClose,
    super.key,
  });

  @override
  State<TranslationScreen> createState() => _TranslationState();
}

class _TranslationState extends State<TranslationScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _checked = false;
  bool _correct = false;

  bool get _canCheck =>
      !_checked && normaliseAnswer(_controller.text).isNotEmpty;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _check() {
    if (!_canCheck) return;
    final typed = _controller.text;
    final correct = checkTranslation(widget.question, typed);
    setState(() {
      _checked = true;
      _correct = correct;
    });
    widget.onChecked?.call(
      GameOutcome(question: widget.question, correct: correct, answer: typed),
    );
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
          label: 'In English',
          child: MarkedSentence(runs: sentenceAroundMarks(q.promptRuns)),
        ),
        if (!_checked) MoreContext(question: q),
        GameAnswerField(
          controller: _controller,
          state: !_checked
              ? AnswerFieldState.editing
              : (_correct ? AnswerFieldState.correct : AnswerFieldState.wrong),
          label: 'In Spanish: the highlighted words, or the whole sentence',
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _check(),
          semanticLabel: 'The Spanish for the highlighted words',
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
