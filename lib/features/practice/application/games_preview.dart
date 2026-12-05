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
  final store = PracticeQuestionStore(database);
  final stored = [
    for (final item in items) ...await store.questionsOf(item.id),
  ];
  final match = buildMatchRound([
    for (final item in items) item.toQuestionSource(),
  ], id: 'preview-$groupId-match');
  return orderForPreview(stored, match: match?.question);
}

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
