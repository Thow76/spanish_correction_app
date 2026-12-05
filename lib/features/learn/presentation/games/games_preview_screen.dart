import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../shared/design/app_colors.dart';
import '../../../../shared/design/app_spacing.dart';
import '../../../../shared/widgets/app_header.dart';
import '../../../../shared/widgets/primary_action_button.dart';
import '../../../practice/application/games_preview.dart';
import '../../../practice/data/practice_database.dart';
import '../../../practice/domain/question.dart';
import 'game_screen_for.dart';

/// A preview of the game screens on one group's questions (slice L, build
/// step L.3), so the screens can be tried before step L.4 builds a real
/// round.
///
/// It plays the group's stored questions one after another, game by game,
/// and changes nothing: no answer is stored, no stage moves and the group
/// stays as it was. Each question shows whether it was right and the right
/// answer, then Next moves on. Step L.4 replaces this with the round
/// itself.
class GamesPreviewScreen extends StatefulWidget {
  const GamesPreviewScreen({
    required this.database,
    required this.groupId,
    this.random,
    super.key,
  });

  final PracticeDatabase database;
  final String groupId;

  /// Shuffles words and tiles; tests pass a seeded one.
  final Random? random;

  /// The line shown before the first question and at the end.
  static const String previewNote =
      'This is a preview of the game screens. Nothing you answer here is '
      'stored, and no stage or group changes.';

  @override
  State<GamesPreviewScreen> createState() => _GamesPreviewScreenState();
}

class _GamesPreviewScreenState extends State<GamesPreviewScreen> {
  List<Question>? _questions;

  /// The question on screen, or null on the opening page; equal to the
  /// number of questions at the end.
  int? _index;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final questions = await previewQuestionsForGroup(
      widget.database,
      widget.groupId,
    );
    if (!mounted) return;
    setState(() => _questions = questions);
  }

  void _close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    final questions = _questions;
    final index = _index;
    if (questions != null && index != null && index < questions.length) {
      return gameScreenFor(
        questions[index],
        key: ValueKey('preview-question-$index'),
        current: index + 1,
        total: questions.length,
        onNext: () => setState(() => _index = index + 1),
        onClose: _close,
        random: widget.random,
      );
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: questions == null
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.cyan),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      AppHeader(
                        title: 'Try the games',
                        leading: IconButton(
                          tooltip: 'Back',
                          icon: const Icon(
                            Icons.arrow_back,
                            color: AppColors.textPrimary,
                          ),
                          onPressed: _close,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      ..._page(questions, finished: index != null),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  List<Widget> _page(List<Question> questions, {required bool finished}) {
    const body = TextStyle(color: AppColors.textSecondary, fontSize: 15);
    if (questions.isEmpty) {
      return const [
        Text(
          'This group has no questions to show yet.',
          key: ValueKey('preview-none'),
          style: body,
        ),
      ];
    }
    if (finished) {
      return [
        Text(
          'That was every question of this group. '
          '${GamesPreviewScreen.previewNote}',
          key: const ValueKey('preview-finished'),
          style: body,
        ),
        const SizedBox(height: AppSpacing.xl),
        PrimaryActionButton(
          key: const ValueKey('preview-back'),
          label: 'Back to your groups',
          onPressed: _close,
        ),
      ];
    }
    final games = {for (final q in questions) q.game.label}.join(', ');
    return [
      const Text(
        GamesPreviewScreen.previewNote,
        key: ValueKey('preview-note'),
        style: body,
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        '${questions.length} questions: $games.',
        key: const ValueKey('preview-summary'),
        style: body,
      ),
      const SizedBox(height: AppSpacing.xl),
      PrimaryActionButton(
        key: const ValueKey('preview-start'),
        label: 'Start',
        onPressed: () => setState(() => _index = 0),
      ),
    ];
  }
}
