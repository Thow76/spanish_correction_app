// Offline tests for gathering a group's questions for the games preview
// (slice L, step L.3).
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/application/games_preview.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/stage_ladder.dart';

import 'games_preview_test_support.dart';

void main() {
  test('Matching runs only with at least four genuine pairs', () {
    MatchPair pair(int n) => MatchPair('izq $n', 'der $n');
    expect(
      matchRoundFromPairs([for (var n = 0; n < 3; n++) pair(n)], id: 'm'),
      isNull,
    );
    expect(
      matchRoundFromPairs([pair(0), pair(1), pair(2), pair(0)], id: 'm'),
      isNull,
    );
    expect(
      matchRoundFromPairs([
        for (var n = 0; n < 4; n++) pair(n),
      ], id: 'm')!.pairs,
      hasLength(4),
    );
  });

  late PracticeDatabase database;

  setUp(() => database = previewDatabase());
  tearDown(() => database.close());

  test('every stored question of the group comes, in ladder order', () async {
    final groupId = await addPreviewGroup(database);
    final questions = await previewQuestionsForGroup(database, groupId);

    final ranks = [for (final q in questions) stageRank(q.stage)];
    expect(ranks, [...ranks]..sort());
    final games = {for (final q in questions) q.game};
    expect(
      games,
      containsAll([
        GameType.chooseCorrection,
        GameType.repair,
        GameType.fillGap,
        GameType.spotError,
        GameType.order,
        GameType.match,
      ]),
    );
    // Within one game the mistakes keep the group's order.
    final choose = [
      for (final q in questions)
        if (q.game == GameType.chooseCorrection) q.item,
    ];
    expect(choose, ['P1', 'P2', 'P3', 'P4', 'P5']);
  });

  test('a Matching round from the group comes last', () async {
    final groupId = await addPreviewGroup(database);
    final questions = await previewQuestionsForGroup(database, groupId);

    expect(questions.last.game, GameType.match);
    expect(questions.where((q) => q.game == GameType.match), hasLength(1));
    expect(questions.last.pairs, hasLength(4));
  });

  test('gathering the questions changes nothing', () async {
    final groupId = await addPreviewGroup(database);
    final before = await previewSnapshot(database);
    await previewQuestionsForGroup(database, groupId);
    expect(await previewSnapshot(database), before);
  });

  test('ordering keeps the given order within a stage', () {
    Question q(String id, GameType game) => Question(
      id: id,
      game: game,
      category: 'Prepositions',
      type: QuestionType.grammar,
      prompt: game == GameType.repair ? 'a **b**' : 'a ___',
      answers: const ['a b'],
    );
    final ordered = orderForPreview([
      q('r1', GameType.repair),
      q('f1', GameType.fillGap),
      q('r2', GameType.repair),
      q('f2', GameType.fillGap),
    ]);
    expect([for (final x in ordered) x.id], ['r1', 'r2', 'f1', 'f2']);
  });

  group('one stage at a time', () {
    test('the preview starts on the stage the group is at', () async {
      final groupId = await addPreviewGroup(database);
      expect(await groupStageForPreview(database, groupId), LadderStage.one);

      await (database.update(database.practiceGroups)
            ..where((t) => t.id.equals(groupId)))
          .write(const PracticeGroupsCompanion(stage: Value(3)));
      expect(await groupStageForPreview(database, groupId), LadderStage.three);
    });

    test('only the chosen stage\'s questions are played', () async {
      final groupId = await addPreviewGroup(database);
      final all = await previewQuestionsForGroup(database, groupId);

      final stageOne = questionsAtStage(all, LadderStage.one);
      expect(stageOne, hasLength(5));
      expect(
        stageOne.every((q) => q.game == GameType.chooseCorrection),
        isTrue,
      );
      expect(
        [for (final q in stageOne) q.item],
        ['P1', 'P2', 'P3', 'P4', 'P5'],
      );

      final repair = questionsAtStage(all, LadderStage.three);
      expect(repair.every((q) => q.game == GameType.repair), isTrue);

      final last = questionsAtStage(all, LadderStage.consolidation);
      expect({for (final q in last) q.game}, {GameType.order, GameType.match});
    });

    test('the stages on offer are those with questions, in ladder '
        'order, each named with its games', () async {
      final groupId = await addPreviewGroup(database);
      final all = await previewQuestionsForGroup(database, groupId);
      final stages = stagesInPreview(all);
      expect(stages.first, LadderStage.one);
      expect(stages.last, LadderStage.consolidation);
      expect([
        for (final s in stages) stageRank(s),
      ], [for (final s in stages) stageRank(s)]..sort());
      expect(
        previewStageLabel(LadderStage.one, all),
        'Stage 1 · Choose a correction',
      );
      expect(
        previewStageLabel(LadderStage.consolidation, all),
        startsWith('Ordering and matching · '),
      );
    });
  });
}
