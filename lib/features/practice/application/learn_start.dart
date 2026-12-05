/// What the games' start screen in Learn shows (slice L, build step L.1;
/// decision G9), gathered in one place so the screen adds no rules of its
/// own.
///
/// Everything here is read from step P.9's [GuidedPractice] and the
/// practice database. Nothing is written, nothing is sent anywhere and no
/// AI is called.
library;

import 'package:drift/drift.dart';

import '../data/practice_database.dart';
import '../domain/guided_rules.dart';
import 'guided_practice.dart';

/// The start screen's view of the games for one language.
class LearnStart {
  const LearnStart({
    required this.mistakeCount,
    required this.openGroups,
    required this.waitingGroups,
    required this.revisionGroups,
  });

  /// How many mistakes the games hold for the language, retired ones
  /// included. None means the learner has not saved any yet.
  final int mistakeCount;

  /// The Guided groups that can be played now, oldest first.
  final List<GuidedGroupSummary> openGroups;

  /// The Guided groups whose stage has not opened yet, soonest first.
  final List<GuidedGroupSummary> waitingGroups;

  /// The revision group of each stage that holds at least one mistake,
  /// lowest stage first.
  final List<RevisionGroupSummary> revisionGroups;

  /// Whether the learner has any mistakes in the games at all.
  bool get hasMistakes => mistakeCount > 0;

  /// Whether anything can be played now in Guided: an open group, or a
  /// revision group holding enough to be played.
  bool get anythingOpen =>
      openGroups.isNotEmpty || revisionGroups.any((r) => r.isPlayable);

  /// When the next waiting group opens, shown only when nothing is open;
  /// none when something is open or no group is waiting.
  DateTime? get nextUnlockTime => anythingOpen || waitingGroups.isEmpty
      ? null
      : waitingGroups.first.unlocksAt;
}

/// Reads what the start screen shows for [language] (as `Language.name`).
Future<LearnStart> loadLearnStart(
  GuidedPractice practice, {
  required String language,
}) async {
  final database = practice.database;
  final count = database.practiceItems.id.count();
  final row =
      await (database.selectOnly(database.practiceItems)
            ..addColumns([count])
            ..where(database.practiceItems.language.equals(language)))
          .getSingle();
  return LearnStart(
    mistakeCount: row.read(count) ?? 0,
    openGroups: await practice.openGroups(language: language),
    waitingGroups: await practice.waitingGroups(language: language),
    revisionGroups: await practice.revisionGroups(language: language),
  );
}

/// The name of a stage as the games show it: "Stage 1" to "Stage 6", then
/// "Final round" for consolidation.
String practiceStageName(int stage) =>
    stage >= finalRoundRank ? 'Final round' : 'Stage $stage';

/// What a Guided group is made of, in a few words: "Picked by hand",
/// "Mixed", a category, or a category and subcategory.
String practiceGroupKindName(PracticeGroup group) => switch (group.kind) {
  PracticeGroupKind.handPicked => 'Picked by hand',
  PracticeGroupKind.mixed => 'Mixed',
  PracticeGroupKind.oneKind =>
    group.subcategory == null
        ? group.category
        : '${group.category}: ${group.subcategory!.label}',
};
