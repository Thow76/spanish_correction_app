import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../shared/design/app_spacing.dart';
import '../../../practice/domain/answer_check.dart';
import '../../../practice/domain/game_play.dart';
import '../../../practice/domain/question.dart';
import 'game_frame.dart';

/// Matching (slice L, build step L.3), ported from the web games' screen
/// of the same name (`docs/games_port_source/screens/
/// match_screen.dart.txt`).
///
/// Several mistakes' words as written on the left and their corrected words
/// on the right, shuffled. The learner taps one tile on each side to pair
/// them. Each pairing is checked as it is made, with step P.1's
/// `isMatchingPair`, as in the web games: a right pair stays matched; a
/// wrong one shows as wrong until the next tap. There is no Check button:
/// once every pair is matched the question is done, and it counts as right
/// only if no wrong pairing was tried.
class MatchScreen extends GameScreen {
  const MatchScreen({
    required super.question,
    required super.current,
    required super.total,
    required super.onNext,
    super.onChecked,
    super.onClose,
    this.random,
    super.key,
  });

  /// Shuffles the right-hand tiles; tests pass a seeded one.
  final Random? random;

  @override
  State<MatchScreen> createState() => _MatchState();
}

class _MatchState extends State<MatchScreen> {
  late final List<String> _lefts = [
    for (final pair in widget.question.pairs) pair.left,
  ];
  late final List<String> _rights = shuffledMatchRights(
    widget.question,
    widget.random ?? Random(),
  );

  int? _pickedLeft;
  int? _pickedRight;
  final Set<int> _matchedLeft = {};
  final Set<int> _matchedRight = {};
  int? _wrongLeft;
  int? _wrongRight;
  final List<MatchPair> _wrongTries = [];
  bool _done = false;

  void _tapLeft(int i) {
    if (_done || _matchedLeft.contains(i)) return;
    setState(() {
      _wrongLeft = _wrongRight = null;
      _pickedLeft = _pickedLeft == i ? null : i;
      _tryPair();
    });
    _reportIfDone();
  }

  void _tapRight(int i) {
    if (_done || _matchedRight.contains(i)) return;
    setState(() {
      _wrongLeft = _wrongRight = null;
      _pickedRight = _pickedRight == i ? null : i;
      _tryPair();
    });
    _reportIfDone();
  }

  bool _reported = false;

  /// Tells whoever plays the round, once, that the last pair is matched.
  void _reportIfDone() {
    if (!_done || _reported) return;
    _reported = true;
    widget.onChecked?.call(
      GameOutcome(
        question: widget.question,
        correct: _wrongTries.isEmpty,
        answer: [
          for (final t in _wrongTries) '${t.left} → ${t.right}',
        ].join(' · '),
      ),
    );
  }

  /// Called inside setState once a tile is picked on each side.
  void _tryPair() {
    final l = _pickedLeft;
    final r = _pickedRight;
    if (l == null || r == null) return;
    _pickedLeft = _pickedRight = null;
    if (isMatchingPair(widget.question, _lefts[l], _rights[r])) {
      _matchedLeft.add(l);
      _matchedRight.add(r);
      if (_matchedLeft.length == _lefts.length) _done = true;
      return;
    }
    final tried = MatchPair(_lefts[l], _rights[r]);
    if (!_wrongTries.contains(tried)) _wrongTries.add(tried);
    _wrongLeft = l;
    _wrongRight = r;
  }

  OptionState _state(int i, Set<int> matched, int? wrong, int? picked) {
    if (matched.contains(i)) return OptionState.correct;
    if (wrong == i) return OptionState.wrong;
    if (picked == i) return OptionState.selected;
    return OptionState.resting;
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    return GameFrame(
      question: q,
      current: widget.current,
      total: widget.total,
      onClose: widget.onClose,
      buttonLabel: nextLabel(isLast: widget.isLast),
      onButton: _done ? widget.onNext : null,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < _lefts.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: OptionTile(
                        key: ValueKey('game-match-left-$i'),
                        label: _lefts[i],
                        state: _state(i, _matchedLeft, _wrongLeft, _pickedLeft),
                        onTap: () => _tapLeft(i),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < _rights.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: OptionTile(
                        key: ValueKey('game-match-right-$i'),
                        label: _rights[i],
                        state: _state(
                          i,
                          _matchedRight,
                          _wrongRight,
                          _pickedRight,
                        ),
                        onTap: () => _tapRight(i),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (_done)
          GameResult(
            correct: _wrongTries.isEmpty,
            answer: correctAnswerText(q),
            question: q,
          ),
      ],
    );
  }
}
