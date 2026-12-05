/// The questions of one Guided group, gathered for the games preview (slice
/// L, build step L.3).
///
/// The preview lets the game screens be tried before step L.4 builds a real
/// round. It reads only: nothing is stored, no stage moves and no group
/// changes. Step L.4 replaces it with the round itself.
library;

import '../data/practice_database.dart';
import '../data/practice_item_question_source.dart';
import '../data/practice_question_store.dart';
import '../domain/question.dart';
import '../domain/question_builder.dart';
import '../domain/stage_ladder.dart';
import 'guided_practice.dart';

/// Every stored question of the mistakes in the group's next round, in
/// ladder order (all the Choose a correction questions first, then Repair,
/// and so on), so each game comes up in turn. Within one game the mistakes
/// keep the group's order.
///
/// A Matching round pairs several mistakes, so it is never stored (step
/// P.8): one is built here from the group's mistakes and put last, when
/// they give enough pairs ([buildMatchRound]).
Future<List<Question>> previewQuestionsForGroup(
  PracticeDatabase database,
  String groupId,
) async {
  final items = await GuidedPractice(database).roundItems(groupId);
  final store = PracticeQuestionStore.of(database);
  if (store.writesWithAi) {
    // The AI writes the questions (step L.8b): only mistakes it has
    // written are played, so a question built by the old fixed rules never
    // shows. Matching is made from the pattern pairs it gave.
    final stored = <Question>[];
    final pairs = <MatchPair>[];
    for (final item in items) {
      if (!await store.hasAiQuestions(item.id)) continue;
      stored.addAll(await store.questionsOf(item.id));
      final pair = await store.matchPairOf(item.id);
      if (pair != null) pairs.add(pair);
    }
    return orderForPreview(
      stored,
      match: matchRoundFromPairs(pairs, id: 'preview-$groupId-match'),
    );
  }
  final stored = [
    for (final item in items) ...await store.questionsOf(item.id),
  ];
  final match = buildMatchRound([
    for (final item in items) item.toQuestionSource(),
  ], id: 'preview-$groupId-match');
  return orderForPreview(stored, match: match?.question);
}

/// A Matching round of the AI's pattern pairs: four or five pairs as the
/// original games have. Null with fewer than four genuine pairs: Matching
/// is then skipped (Andrew, rulebook, 5 Dec 2026). A pair whose side is already in the round is
/// passed over, so no two tiles read the same.
Question? matchRoundFromPairs(List<MatchPair> pairs, {required String id}) {
  final lefts = <String>{};
  final rights = <String>{};
  final kept = <MatchPair>[];
  for (final pair in pairs) {
    if (kept.length == matchRoundMaxPairs) break;
    final left = pair.left.trim().toLowerCase();
    final right = pair.right.trim().toLowerCase();
    if (left.isEmpty || right.isEmpty) continue;
    if (lefts.contains(left) || rights.contains(right)) continue;
    lefts.add(left);
    rights.add(right);
    kept.add(pair);
  }
  if (kept.length < matchRoundMinPairs) return null;
  return Question(
    id: id,
    game: GameType.match,
    category: 'Matching',
    type: QuestionType.grammar,
    prompt: 'Match each start to what goes with it',
    pairs: kept,
  );
}

/// The ids of the mistakes in the group's next round, for writing their
/// questions before the preview opens.
Future<List<String>> previewItemIds(
  PracticeDatabase database,
  String groupId,
) async => [
  for (final item in await GuidedPractice(database).roundItems(groupId))
    item.id,
];

/// [questions] in ladder order, keeping the order they were given within
/// one stage, with [match] (if any) at the very end.
List<Question> orderForPreview(List<Question> questions, {Question? match}) {
  final position = {for (var i = 0; i < questions.length; i++) questions[i]: i};
  final ordered = [...questions]
    ..sort((a, b) {
      final byStage = stageRank(a.stage).compareTo(stageRank(b.stage));
      return byStage != 0 ? byStage : position[a]!.compareTo(position[b]!);
    });
  return [...ordered, ?match];
}

/// The stage the group is playing, as a ladder stage: the stage the
/// preview starts on.
Future<LadderStage> groupStageForPreview(
  PracticeDatabase database,
  String groupId,
) async {
  final group = await (database.select(
    database.practiceGroups,
  )..where((t) => t.id.equals(groupId))).getSingle();
  return LadderStage.values.firstWhere(
    (s) => stageRank(s) == group.stage,
    orElse: () => LadderStage.one,
  );
}

/// The stages [questions] have questions for, in ladder order.
List<LadderStage> stagesInPreview(List<Question> questions) {
  final stages = {for (final q in questions) q.stage}.toList()
    ..sort((a, b) => stageRank(a).compareTo(stageRank(b)));
  return stages;
}

/// Only the questions of [stage], in the order given, so one stage can be
/// tried on its own. Sentence ordering and Matching share the last stage.
List<Question> questionsAtStage(List<Question> questions, LadderStage stage) =>
    [
      for (final q in questions)
        if (q.stage == stage) q,
    ];

/// The stage as the preview names it: "Stage 1 · Choose a correction",
/// "Ordering and matching · Sentence ordering, Matching".
String previewStageLabel(LadderStage stage, List<Question> questions) {
  final games = {
    for (final q in questionsAtStage(questions, stage)) q.game.label,
  }.join(', ');
  final name = stage == LadderStage.consolidation
      ? 'Ordering and matching'
      : stage.label;
  return games.isEmpty ? name : '$name · $games';
}
