// Offline tests for gathering a group's questions for the games preview
// (slice L, step L.3).
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/application/games_preview.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/stage_ladder.dart';

import 'games_preview_test_support.dart';

void main() {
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
}
