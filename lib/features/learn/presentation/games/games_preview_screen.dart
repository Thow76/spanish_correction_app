import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../shared/design/app_colors.dart';
import '../../../../shared/design/app_spacing.dart';
import '../../../../shared/widgets/app_header.dart';
import '../../../../shared/widgets/primary_action_button.dart';
import '../../../practice/application/games_preview.dart';
import '../../../practice/data/practice_database.dart';
import '../../../practice/data/practice_question_store.dart';
import '../../../practice/domain/question.dart';
import '../../../practice/domain/stage_ladder.dart';
import 'game_screen_for.dart';

/// A preview of the game screens on one group's questions (slice L, build
/// step L.3), so the screens can be tried before step L.4 builds a real
/// round.
///
/// It plays one stage of the group's stored questions at a time, starting
/// on the stage the group is at; the learner can pick any other stage to
/// try it on its own. It changes nothing: no answer is stored, no stage moves and the group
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
  /// Every question of the group, or null while loading.
  List<Question>? _all;

  /// The stage being tried.
  LadderStage? _stage;

  /// The group's own stage.
  LadderStage? _groupStage;

  List<Question>? get _questions {
    final all = _all;
    final stage = _stage;
    if (all == null) return null;
    return stage == null ? const [] : questionsAtStage(all, stage);
  }

  /// The question on screen, or null on the opening page; equal to the
  /// number of questions at the end.
  int? _index;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// While the AI writes the group's questions: how many mistakes are
  /// ready and how many there are.
  ({int ready, int total})? _writing;

  /// Why some mistakes have no questions yet, when writing them failed.
  String? _writingProblem;

  Future<void> _load() async {
    final store = PracticeQuestionStore.of(widget.database);
    if (store.writesWithAi) {
      // Every mistake's questions are written before anything is played,
      // so the group never shows a mix of new and old questions.
      final ids = await previewItemIds(widget.database, widget.groupId);
      final failures = await store.ensureWritten(
        ids,
        onProgress: (ready, total) {
          if (mounted) {
            setState(() => _writing = (ready: ready, total: total));
          }
        },
      );
      if (!mounted) return;
      _writingProblem = failures.isEmpty
          ? null
          : 'Questions could not be written for ${failures.length} of '
                '${ids.length} mistakes, so they are left out for now. '
                'Reason: ${failures.values.first}';
    }
    final questions = await previewQuestionsForGroup(
      widget.database,
      widget.groupId,
    );
    final groupStage = await groupStageForPreview(
      widget.database,
      widget.groupId,
    );
    if (!mounted) return;
    final stages = stagesInPreview(questions);
    setState(() {
      _writing = null;
      _all = questions;
      _groupStage = groupStage;
      _stage = stages.contains(groupStage)
          ? groupStage
          : (stages.isEmpty ? null : stages.first);
    });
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
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(color: AppColors.cyan),
                        if (_writing != null) ...[
                          const SizedBox(height: AppSpacing.lg),
                          Text(
                            'Writing questions: ${_writing!.ready} of '
                            '${_writing!.total} mistakes ready',
                            key: const ValueKey('preview-writing'),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ],
                    ),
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
                      if (_writingProblem != null) ...[
                        Text(
                          _writingProblem!,
                          key: const ValueKey('preview-writing-problem'),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        PrimaryActionButton(
                          key: const ValueKey('preview-writing-retry'),
                          label: 'Try again',
                          onPressed: () {
                            setState(() {
                              _all = null;
                              _writingProblem = null;
                            });
                            _load();
                          },
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      ..._page(_all!, questions, finished: index != null),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  List<Widget> _page(
    List<Question> all,
    List<Question> questions, {
    required bool finished,
  }) {
    const body = TextStyle(color: AppColors.textSecondary, fontSize: 15);
    final stage = _stage;
    if (questions.isEmpty || stage == null) {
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
          'That was every question of ${previewStageLabel(stage, all)} '
          'for this group. ${GamesPreviewScreen.previewNote}',
          key: const ValueKey('preview-finished'),
          style: body,
        ),
        const SizedBox(height: AppSpacing.xl),
        PrimaryActionButton(
          key: const ValueKey('preview-another-stage'),
          label: 'Try another stage',
          onPressed: () => setState(() => _index = null),
        ),
        const SizedBox(height: AppSpacing.md),
        PrimaryActionButton(
          key: const ValueKey('preview-back'),
          label: 'Back to your groups',
          onPressed: _close,
        ),
      ];
    }
    final groupStage = _groupStage;
    return [
      const Text(
        GamesPreviewScreen.previewNote,
        key: ValueKey('preview-note'),
        style: body,
      ),
      const SizedBox(height: AppSpacing.md),
      if (groupStage != null)
        Text(
          'This group is at ${groupStage.label}. Pick a stage to try it on '
          'its own.',
          key: const ValueKey('preview-group-stage'),
          style: body,
        ),
      const SizedBox(height: AppSpacing.md),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final s in stagesInPreview(all))
            ChoiceChip(
              key: ValueKey('preview-stage-${stageRank(s)}'),
              label: Text(previewStageLabel(s, all)),
              selected: s == stage,
              onSelected: (_) => setState(() => _stage = s),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        '${questions.length} questions: ${previewStageLabel(stage, all)}.',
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
