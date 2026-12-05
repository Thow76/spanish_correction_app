// A practice database in memory with five made-up mistakes, their stored
// questions and one Guided group, for the games preview tests (slice L,
// step L.3). Nothing is written to disk and nothing is sent anywhere.
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:spanish_correction_app/features/practice/application/guided_practice.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/data/practice_question_store.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';

/// The five mistakes: as written, as corrected, and the two phrases.
const previewMistakes = [
  ('Voy en la playa.', 'Voy a la playa.', 'en', 'a'),
  ('Pienso de ti.', 'Pienso en ti.', 'de', 'en'),
  ('Soy cansado hoy.', 'Estoy cansado hoy.', 'Soy', 'Estoy'),
  ('Mi hermano esta aquí.', 'Mi hermano está aquí.', 'esta', 'está'),
  (
    'Tengo ir al médico.',
    'Tengo que ir al médico.',
    'Tengo ir',
    'Tengo que ir',
  ),
];

PracticeDatabase previewDatabase() => PracticeDatabase(
  NativeDatabase.memory(),
  clock: () => DateTime(2026, 12, 5, 18),
);

/// Adds the five mistakes, builds and stores their questions (as step P.8
/// does on save), makes them one hand-picked group and returns its id.
Future<String> addPreviewGroup(PracticeDatabase database) async {
  final ids = <String>[];
  for (var i = 0; i < previewMistakes.length; i++) {
    final (written, corrected, from, to) = previewMistakes[i];
    final id = 'P${i + 1}';
    ids.add(id);
    await database
        .into(database.practiceItems)
        .insert(
          PracticeItemsCompanion.insert(
            id: Value(id),
            createdAt: Value(DateTime(2026, 11, 1).add(Duration(minutes: i))),
            language: 'spanish',
            originalSentence: written,
            correctedSentence: corrected,
            originalPhrase: from,
            correctedPhrase: to,
            explanation: Value('Explanation $id.'),
            category: PracticeCategory.grammar,
            subcategory: const Value(PracticeSubcategory.prepositions),
            inputMode: PracticeInputMode.typed,
          ),
        );
    await PracticeQuestionStore(database).buildFor(id);
  }
  final groups = await GuidedPractice(
    database,
  ).makeHandPickedGroups(language: 'spanish', itemIds: ids);
  return groups.single.id;
}

/// Everything the database holds that a preview must not change: the
/// attempts, each mistake's stage and lock, and each group's state.
Future<String> previewSnapshot(PracticeDatabase database) async {
  final attempts = await database.select(database.practiceAttempts).get();
  final items = await database.select(database.practiceItems).get();
  final groups = await database.select(database.practiceGroups).get();
  final members = await database.select(database.practiceGroupItems).get();
  return [
    'attempts ${attempts.length}',
    for (final item in items)
      '${item.id} ${item.ladderStage} ${item.lockedStage} ${item.retired}',
    for (final group in groups)
      '${group.id} ${group.stage} ${group.retriesAtStage} ${group.unlocksAt} '
          '${group.finished}',
    for (final member in members)
      '${member.itemId} ${member.missedLastRound} ${member.failedRetries}',
  ].join('\n');
}
