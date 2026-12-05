import 'dart:math';

import 'package:flutter/material.dart';

import '../../../practice/domain/game_play.dart';
import '../../../practice/domain/question.dart';
import 'choose_correction_screen.dart';
import 'fill_gap_screen.dart';
import 'match_screen.dart';
import 'order_screen.dart';
import 'repair_screen.dart';
import 'spot_error_screen.dart';
import 'translation_screen.dart';

/// The game screen for [question]'s game (slice L, build step L.3), for
/// whoever plays a round: the preview now, the round of step L.4 later.
///
/// [current] and [total] give the round count; [onChecked] hears each
/// checked answer; [onNext] moves on. A new [key] per question makes each
/// screen start afresh.
Widget gameScreenFor(
  Question question, {
  required int current,
  required int total,
  required VoidCallback onNext,
  ValueChanged<GameOutcome>? onChecked,
  VoidCallback? onClose,
  Random? random,
  Key? key,
}) => switch (question.game) {
  GameType.chooseCorrection => ChooseCorrectionScreen(
    key: key,
    question: question,
    current: current,
    total: total,
    onNext: onNext,
    onChecked: onChecked,
    onClose: onClose,
  ),
  GameType.fillGap => FillGapScreen(
    key: key,
    question: question,
    current: current,
    total: total,
    onNext: onNext,
    onChecked: onChecked,
    onClose: onClose,
  ),
  GameType.repair => RepairScreen(
    key: key,
    question: question,
    current: current,
    total: total,
    onNext: onNext,
    onChecked: onChecked,
    onClose: onClose,
  ),
  GameType.spotError => SpotErrorScreen(
    key: key,
    question: question,
    current: current,
    total: total,
    onNext: onNext,
    onChecked: onChecked,
    onClose: onClose,
  ),
  GameType.order => OrderScreen(
    key: key,
    question: question,
    current: current,
    total: total,
    onNext: onNext,
    onChecked: onChecked,
    onClose: onClose,
    random: random,
  ),
  GameType.match => MatchScreen(
    key: key,
    question: question,
    current: current,
    total: total,
    onNext: onNext,
    onChecked: onChecked,
    onClose: onClose,
    random: random,
  ),
  GameType.translate => TranslationScreen(
    key: key,
    question: question,
    current: current,
    total: total,
    onNext: onNext,
    onChecked: onChecked,
    onClose: onClose,
  ),
};
