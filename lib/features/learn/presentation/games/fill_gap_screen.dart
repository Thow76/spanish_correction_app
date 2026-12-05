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
///
/// When the learner types (Fill the gap typed), the gap is one slot per
/// word of the answer, each as wide as that word, so he can see how many
/// words go in and roughly how long each is (Andrew, 5 Dec 2026). What he
/// types fills the slots word by word. There is no word in brackets:
/// after a wrong first try he gets the hint (the English for the answer,
/// or else a nudge) and a second try, as in Repair (Andrew, 5 Dec 2026).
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

  /// Typed only: the first, wrong try, once made; the hint is showing.
  String? _firstTry;
  bool _checked = false;
  bool _correct = false;

  bool get _optionMode => widget.question.hasOptions;

  String get _answer => _optionMode ? (_chosen ?? '') : _controller.text;

  bool get _hasHint =>
      !_optionMode && (widget.question.hint?.trim() ?? '').isNotEmpty;

  bool get _canCheck =>
      !_checked &&
      normaliseAnswer(_answer).isNotEmpty &&
      (_firstTry == null ||
          normaliseAnswer(_answer) != normaliseAnswer(_firstTry!));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _check() {
    if (!_canCheck) return;
    final answer = _answer;
    final correct = checkChosenOrTyped(widget.question, answer);
    if (!correct && _hasHint && _firstTry == null) {
      setState(() => _firstTry = answer);
      return;
    }
    setState(() {
      _checked = true;
      _correct = correct;
    });
    widget.onChecked?.call(
      GameOutcome(
        question: widget.question,
        correct: correct,
        hinted: correct && _firstTry != null,
        answer: answer,
      ),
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
                // Typed: one slot per word of the answer.
                if (_optionMode)
                  _slot(
                    key: const ValueKey('game-gap-slot'),
                    text: fill,
                    colour: gapColour,
                  )
                else
                  ..._wordSlots(
                    q.answers.isEmpty ? '' : q.answers.first,
                    gapColour,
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
            state: _checked
                ? (_correct ? AnswerFieldState.correct : AnswerFieldState.wrong)
                : (_firstTry != null &&
                          normaliseAnswer(_controller.text) ==
                              normaliseAnswer(_firstTry!)
                      ? AnswerFieldState.tryAgain
                      : AnswerFieldState.editing),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _check(),
            semanticLabel: 'The missing word',
          ),
        if (!_checked && !_optionMode) MoreContext(question: q),
        if (_firstTry != null && !_checked)
          GameNote(
            'Not quite. Hint: ${q.hint!.trim()}',
            icon: Icons.lightbulb_outline,
            key: const ValueKey('game-gap-hint'),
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

  /// One gap slot. [minWidth] is the width of the word it stands for, when
  /// there is one.
  WidgetSpan _slot({
    required Key key,
    required String? text,
    required Color colour,
    double minWidth = 56,
  }) => WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: Container(
      key: key,
      constraints: BoxConstraints(minWidth: minWidth),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.12),
        border: Border(bottom: BorderSide(color: colour, width: 2)),
      ),
      child: Text(
        text ?? '\u00A0',
        textAlign: TextAlign.center,
        style: promptTextStyle.copyWith(
          color: colour,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  /// Fill the gap typed: one slot per word of [answer], each as wide as
  /// that word, with spaces between. Before Check each slot shows the
  /// matching word typed so far (anything past the last slot goes in the
  /// last one); after Check, the right words.
  List<InlineSpan> _wordSlots(String answer, Color colour) {
    final words = answer.trim().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    if (words.isEmpty) words.add('');
    final typed = _controller.text.trim().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    final style = promptTextStyle.copyWith(fontWeight: FontWeight.w600);
    final spans = <InlineSpan>[];
    for (var i = 0; i < words.length; i++) {
      String? text;
      if (_checked) {
        text = words[i];
      } else if (i < typed.length) {
        text = i == words.length - 1 ? typed.sublist(i).join(' ') : typed[i];
      }
      final painter = TextPainter(
        text: TextSpan(text: words[i], style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      if (i > 0) spans.add(const TextSpan(text: ' '));
      spans.add(
        _slot(
          key: ValueKey(i == 0 ? 'game-gap-slot' : 'game-gap-slot-$i'),
          text: text,
          colour: colour,
          minWidth: painter.width + 8,
        ),
      );
      painter.dispose();
    }
    return spans;
  }
}
