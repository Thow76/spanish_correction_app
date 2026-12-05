/// Guided and Free practice on the practice database (practice track, step
/// P.9; decision G6).
///
/// This is the part of step P.9 that reads and writes the database. The
/// rules themselves (sizes, the split, the gaps, what a round means) are
/// plain Dart in `domain/guided_rules.dart`, and the move up the ladder is
/// step P.2's `nextStage`.
///
/// What it does:
/// - makes Guided groups, suggested (one kind or mixed) or picked by hand;
/// - stores every answer as an attempt, in a group or in Free play;
/// - applies a finished round to its group: a pass moves every mistake up
///   a stage and stores when the next stage opens; misses leave a retry
///   holding only the missed ones; a mistake wrong three times in a row
///   is offered a move to the revision group for its stage, and moves only
///   if the learner says yes ([moveToRevision]);
/// - answers the questions the Learn screens will ask: which groups are
///   open, when the next one opens, and how each stage's revision group
///   stands.
///
/// Free play only ever writes attempts. Nothing in this file is a screen,
/// sends a notification or calls anything outside the phone.
///
/// The time always comes from [PracticeDatabase.now], so a test can fix it.
library;

import 'package:drift/drift.dart';

import '../data/practice_database.dart';
import '../domain/guided_rules.dart';
import '../domain/practice_subcategory.dart';
import '../domain/question.dart';
import '../domain/stage_ladder.dart';

/// Thrown when something asked of Guided practice cannot be done, with the
/// reason in plain words: for example a group of 7, a round in a group
/// that has not opened yet, or a mistake that is already in a group.
class GuidedPracticeRefused implements Exception {
  const GuidedPracticeRefused(this.message);

  final String message;

  @override
  String toString() => 'GuidedPracticeRefused: $message';
}

/// One Guided group as the Learn start screen shows it.
class GuidedGroupSummary {
  const GuidedGroupSummary({
    required this.group,
    required this.size,
    required this.toRetry,
    required this.isOpen,
  });

  /// The group's row: its stage, kind, category and subcategory, and when
  /// its stage opens.
  final PracticeGroup group;

  /// How many mistakes the group holds.
  final int size;

  /// How many of them the next round holds as a retry; 0 when the next
  /// round is a full one.
  final int toRetry;

  /// Whether the group can be played now.
  final bool isOpen;

  /// When the group's stage opens, or none when it is open already.
  DateTime? get unlocksAt => isOpen ? null : group.unlocksAt;
}

/// The revision group of one stage as the Learn start screen shows it.
class RevisionGroupSummary {
  const RevisionGroupSummary({
    required this.group,
    required this.count,
    required this.isPlayable,
  });

  final PracticeGroup group;

  /// How many mistakes it holds.
  final int count;

  /// Whether it holds enough to be played ([revisionGroupPlayableAt]).
  final bool isPlayable;

  /// The stage it collects for, as step P.2's rank.
  int get stage => group.stage;
}

/// How a finished round left its group.
enum GuidedRoundOutcome {
  /// Every mistake left in the group has been answered right: the group
  /// moved up a stage, or finished after the final round.
  passed,

  /// Some mistakes were missed: the next round is a retry of only those.
  retry,

  /// Every mistake left for the revision group, so the group has nothing
  /// more to play. Only [GuidedPractice.moveToRevision] can empty a group.
  emptied,
}

/// What a finished round did, for the end-of-round summary.
class GuidedRoundResult {
  const GuidedRoundResult({
    required this.outcome,
    required this.group,
    required this.missedItemIds,
    this.readyToMoveItemIds = const [],
    this.movedToRevisionItemIds = const [],
  });

  final GuidedRoundOutcome outcome;

  /// The group as it stands after the round.
  final PracticeGroup group;

  /// The mistakes the retry holds, in the group's order.
  final List<String> missedItemIds;

  /// The mistakes wrong three times in a row in this round, which the
  /// learner is to be asked about: "move this into a revision group so the
  /// group can proceed?" (G14; step L.4 asks). Each is still in
  /// [missedItemIds]; nothing has moved.
  final List<String> readyToMoveItemIds;

  /// The mistakes moved to the revision group, by [GuidedPractice
  /// .moveToRevision] after the learner said yes. Always empty for a
  /// finished round.
  final List<String> movedToRevisionItemIds;

  /// When the group's next stage opens, after a pass; none otherwise, and
  /// none after the final round.
  DateTime? get unlocksAt =>
      outcome == GuidedRoundOutcome.passed ? group.unlocksAt : null;

  /// Whether the group passed its final round, which retires its mistakes.
  bool get finishedLadder =>
      outcome == GuidedRoundOutcome.passed && group.finished;
}

/// Guided and Free practice on one practice database.
class GuidedPractice {
  GuidedPractice(this.database);

  final PracticeDatabase database;

  // ---------------------------------------------------------------------
  // Making groups
  // ---------------------------------------------------------------------

  /// The mistakes that could go into a new Guided group: in [language], not
  /// retired, and not already in a group that is still being played (a
  /// revision group counts). Oldest first.
  ///
  /// [stage] keeps only the mistakes played at that stage (a mistake not on
  /// the ladder yet is played at stage 1). [category] and [subcategory]
  /// keep only that kind.
  Future<List<PracticeItem>> waitingMistakes({
    required String language,
    int? stage,
    String? category,
    PracticeSubcategory? subcategory,
  }) async {
    final taken = await _itemIdsInLiveGroups();
    final rows =
        await (database.select(database.practiceItems)
              ..where((t) => t.language.equals(language))
              ..orderBy([
                (t) => OrderingTerm(expression: t.createdAt),
                (t) => OrderingTerm(expression: t.id),
              ]))
            .get();
    final wantedCategory = subcategory?.category ?? category;
    return [
      for (final row in rows)
        if (!_isRetired(row) &&
            !taken.contains(row.id) &&
            (stage == null || playingStageRank(row.ladderStage) == stage) &&
            (wantedCategory == null || row.category == wantedCategory) &&
            (subcategory == null || row.subcategory == subcategory))
          row,
    ];
  }

  /// Makes the suggested Guided group or groups for [count] mistakes at
  /// [stage], and stores them.
  ///
  /// [count] is 5, 10 or 15 for one group: the most it holds. When fewer
  /// mistakes are waiting, the group holds all of them ([groupSizeHeld]);
  /// when more are waiting, the rest stay waiting. A count above 15 is the
  /// "All N" choice: that many mistakes split evenly into as many groups as
  /// are needed at 15 each ([suggestedSplit]).
  ///
  /// [oneKind] is the learner's choice between a group of one kind (true)
  /// and a mixed group (false), made once: the group keeps it through every
  /// stage (G14). A group of one kind needs a [category] or a [subcategory]. A mixed
  /// group takes one mistake from each kind in turn; given a [category],
  /// it mixes that category's subcategories.
  ///
  /// The oldest waiting mistakes are taken first. Throws
  /// [GuidedPracticeRefused] when the count is not allowed, when no mistakes
  /// are waiting, or, for a count above 15, when fewer are waiting.
  Future<List<PracticeGroup>> makeSuggestedGroups({
    required String language,
    required int stage,
    required int count,
    required bool oneKind,
    String? category,
    PracticeSubcategory? subcategory,
  }) {
    final asOneKind = oneKind;
    if (asOneKind && category == null && subcategory == null) {
      throw const GuidedPracticeRefused(
        'A group of one kind needs a category or a subcategory.',
      );
    }
    if (!asOneKind && subcategory != null) {
      throw const GuidedPracticeRefused(
        'A mixed group cannot be made from a single subcategory.',
      );
    }
    _checkChosenCount(count);
    return database.transaction(() async {
      final waiting = await waitingMistakes(
        language: language,
        stage: stage,
        category: category,
        subcategory: subcategory,
      );
      if (waiting.isEmpty) {
        throw const GuidedPracticeRefused(
          'There are no mistakes here yet, so no group can be made.',
        );
      }
      if (count > largestGuidedGroup && waiting.length < count) {
        throw GuidedPracticeRefused(
          'Only ${waiting.length} mistakes are waiting; $count were asked '
          'for.',
        );
      }
      final size = count > largestGuidedGroup
          ? count
          : groupSizeHeld(count, waiting.length);
      final List<PracticeItem> picked;
      if (asOneKind) {
        picked = waiting.take(size).toList();
      } else {
        final piles = <String, List<PracticeItem>>{};
        for (final item in waiting) {
          final kind = '${item.category}/${item.subcategory?.storedValue}';
          piles.putIfAbsent(kind, () => []).add(item);
        }
        picked = pickAcrossKinds(piles.values.toList(), size);
      }
      return _storeGroups(
        language: language,
        stage: stage,
        kind: asOneKind ? PracticeGroupKind.oneKind : PracticeGroupKind.mixed,
        category: asOneKind ? (subcategory?.category ?? category!) : '',
        subcategory: asOneKind ? subcategory : null,
        itemIds: [for (final item in picked) item.id],
      );
    });
  }

  /// Makes a Guided group from the mistakes the learner picked by hand,
  /// kept exactly as picked and in the order picked, and stores it.
  ///
  /// Any number from 1 to 15 makes one group. More than 15 are split evenly
  /// ([suggestedSplit]), in the order picked.
  ///
  /// Throws [GuidedPracticeRefused] when the count is not allowed, when a
  /// mistake is unknown, retired, in another language or already in a group
  /// that is still being played, or when the mistakes are not all at the
  /// same stage (a group plays one stage at a time).
  Future<List<PracticeGroup>> makeHandPickedGroups({
    required String language,
    required List<String> itemIds,
  }) {
    if (itemIds.toSet().length != itemIds.length) {
      throw const GuidedPracticeRefused('A mistake was picked twice.');
    }
    _checkCount(itemIds.length);
    return database.transaction(() async {
      final rows = await (database.select(
        database.practiceItems,
      )..where((t) => t.id.isIn(itemIds))).get();
      final byId = {for (final row in rows) row.id: row};
      final taken = await _itemIdsInLiveGroups();
      int? stage;
      for (final id in itemIds) {
        final item = byId[id];
        if (item == null) {
          throw GuidedPracticeRefused('There is no mistake with the id $id.');
        }
        if (item.language != language) {
          throw GuidedPracticeRefused('The mistake $id is not in $language.');
        }
        if (_isRetired(item)) {
          throw GuidedPracticeRefused('The mistake $id is finished.');
        }
        if (taken.contains(id)) {
          throw GuidedPracticeRefused('The mistake $id is already in a group.');
        }
        final itemStage = playingStageRank(item.ladderStage);
        stage ??= itemStage;
        if (itemStage != stage) {
          throw const GuidedPracticeRefused(
            'The mistakes in a group must all be at the same stage.',
          );
        }
      }
      return _storeGroups(
        language: language,
        stage: stage!,
        kind: PracticeGroupKind.handPicked,
        category: '',
        subcategory: null,
        itemIds: itemIds,
      );
    });
  }

  // ---------------------------------------------------------------------
  // Answers
  // ---------------------------------------------------------------------

  /// Stores one answer given in a Guided group as an attempt. The stage
  /// written is the group's. Nothing else changes until the round is
  /// finished ([finishRound]).
  Future<PracticeAttempt> recordGuidedAnswer({
    required String groupId,
    required String itemId,
    required GameType game,
    required bool correct,
    String? questionId,
    String answer = '',
  }) => database.transaction(() async {
    final group = await _group(groupId);
    final member =
        await (database.select(database.practiceGroupItems)..where(
              (t) => t.groupId.equals(groupId) & t.itemId.equals(itemId),
            ))
            .getSingleOrNull();
    if (member == null) {
      throw GuidedPracticeRefused(
        'The mistake $itemId is not in the group $groupId.',
      );
    }
    return _storeAttempt(
      itemId: itemId,
      questionId: questionId,
      groupId: groupId,
      mode: PracticeMode.guided,
      game: game,
      stage: group.stage,
      answer: answer,
      correct: correct,
    );
  });

  /// Stores one answer given in Free play as an attempt, and changes
  /// nothing else: no stage, no lock and no group (G6, point 3).
  ///
  /// [stage] is the stage of the question asked; left out, it is the stage
  /// the mistake is played at now.
  Future<PracticeAttempt> recordFreeAnswer({
    required String itemId,
    required GameType game,
    required bool correct,
    String? questionId,
    int? stage,
    String answer = '',
  }) => database.transaction(() async {
    final item = await (database.select(
      database.practiceItems,
    )..where((t) => t.id.equals(itemId))).getSingleOrNull();
    if (item == null) {
      throw GuidedPracticeRefused('There is no mistake with the id $itemId.');
    }
    return _storeAttempt(
      itemId: itemId,
      questionId: questionId,
      groupId: null,
      mode: PracticeMode.free,
      game: game,
      stage: stage ?? playingStageRank(item.ladderStage),
      answer: answer,
      correct: correct,
    );
  });

  // ---------------------------------------------------------------------
  // Rounds
  // ---------------------------------------------------------------------

  /// The mistakes the group's next round holds, in the group's order: only
  /// the missed ones after a round with misses, otherwise all of them.
  Future<List<PracticeItem>> roundItems(String groupId) async {
    final members = await _members(groupId);
    final ids = [
      for (final member in membersForNextRound(_asMembers(members)))
        member.itemId,
    ];
    final rows = await (database.select(
      database.practiceItems,
    )..where((t) => t.id.isIn(ids))).get();
    final byId = {for (final row in rows) row.id: row};
    return [for (final id in ids) byId[id]!];
  }

  /// Applies a finished round to its group.
  ///
  /// [rightByItem] says, for each mistake the round held ([roundItems]),
  /// whether every answer given for it was right. The answers themselves
  /// are stored one at a time with [recordGuidedAnswer].
  ///
  /// - **Every mistake right:** the group passes. Each of its mistakes
  ///   moves up a stage by step P.2's ladder, the group moves to the next
  ///   stage, and the time that stage opens is stored on the group
  ///   ([stageGaps]). After the final round the mistakes are retired and
  ///   the group is finished.
  /// - **Some missed:** nothing moves. The missed ones are marked, and the
  ///   next round is a retry holding only those.
  /// - **Wrong three times in a row** (the first round and two retries):
  ///   the mistake stays in the group, missed, and the result names it as
  ///   ready to move ([GuidedRoundResult.readyToMoveItemIds]). It moves to
  ///   the revision group only when the learner says yes, with
  ///   [moveToRevision]; if not, it stays and its count carries on (G14).
  ///
  /// A wrong answer in a group never drops a mistake back a stage or locks
  /// one: the retry and the revision group take that place (G6, point 1).
  ///
  /// Throws [GuidedPracticeRefused] when the group is finished, has not
  /// opened yet, or is a revision group still below
  /// [revisionGroupPlayableAt]; and an [ArgumentError] when [rightByItem]
  /// does not cover exactly the round's mistakes.
  Future<GuidedRoundResult> finishRound({
    required String groupId,
    required Map<String, bool> rightByItem,
  }) => database.transaction(() async {
    final now = database.now();
    final group = await _group(groupId);
    final memberRows = await _members(groupId);
    if (group.finished) {
      throw const GuidedPracticeRefused('This group is finished.');
    }
    if (!_isOpen(group, now)) {
      throw GuidedPracticeRefused(
        'This group opens at ${group.unlocksAt}; it cannot be played yet.',
      );
    }
    if (group.isRevision && memberRows.length < revisionGroupPlayableAt) {
      throw GuidedPracticeRefused(
        'A revision group can be played once it holds '
        '$revisionGroupPlayableAt mistakes; this one holds '
        '${memberRows.length}.',
      );
    }

    final verdict = judgeRound(
      members: _asMembers(memberRows),
      rightByItem: rightByItem,
      inRevisionGroup: group.isRevision,
    );

    // Mark each mistake the round held as right or missed.
    for (final row in memberRows) {
      if (!rightByItem.containsKey(row.itemId)) continue;
      final missed = verdict.missed.contains(row.itemId);
      final failed = missed ? verdict.failedRetries[row.itemId]! : 0;
      if (row.missedLastRound == missed && row.failedRetries == failed) {
        continue;
      }
      await (database.update(
        database.practiceGroupItems,
      )..where((t) => t.id.equals(row.id))).write(
        PracticeGroupItemsCompanion(
          missedLastRound: Value(missed),
          failedRetries: Value(failed),
          changedAt: Value(now),
        ),
      );
    }

    final retries = group.retriesAtStage + (verdict.wasRetry ? 1 : 0);
    final GuidedRoundOutcome outcome;
    if (verdict.missed.isNotEmpty) {
      outcome = GuidedRoundOutcome.retry;
      await _writeGroup(
        groupId,
        PracticeGroupsCompanion(
          retriesAtStage: Value(retries),
          changedAt: Value(now),
        ),
      );
    } else {
      outcome = GuidedRoundOutcome.passed;
      await _pass(group, [for (final row in memberRows) row.itemId], now);
    }

    return GuidedRoundResult(
      outcome: outcome,
      group: await _group(groupId),
      missedItemIds: verdict.missed,
      readyToMoveItemIds: verdict.readyToMove,
    );
  });

  /// Moves [itemIds] from their group to the revision group of the same
  /// stage, after the learner said yes to "move this into a revision group
  /// so the group can proceed?" (G14). Their own stage and lock do not
  /// change.
  ///
  /// Only mistakes the group's latest round named as ready to move can be
  /// moved: wrong three times in a row ([retriesBeforeRevision] failed
  /// retries or more), in a group that is not itself a revision group. If
  /// everything left in the group has then been answered right, the group
  /// passes in the same step; if nothing is left, it is emptied.
  ///
  /// Throws [GuidedPracticeRefused] when the group is finished or is a
  /// revision group, or when one of [itemIds] is not ready to move.
  Future<GuidedRoundResult> moveToRevision({
    required String groupId,
    required List<String> itemIds,
  }) => database.transaction(() async {
    final now = database.now();
    final group = await _group(groupId);
    final memberRows = await _members(groupId);
    if (group.finished) {
      throw const GuidedPracticeRefused('This group is finished.');
    }
    if (group.isRevision) {
      throw const GuidedPracticeRefused(
        'A mistake in a revision group has nowhere else to go.',
      );
    }
    final ready = {
      for (final row in memberRows)
        if (row.missedLastRound && row.failedRetries >= retriesBeforeRevision)
          row.itemId,
    };
    final moving = itemIds.toSet();
    if (moving.isEmpty || !ready.containsAll(moving)) {
      throw GuidedPracticeRefused(
        'Only a mistake wrong three times in a row can be moved to the '
        'revision group: ${moving.difference(ready).toList()}',
      );
    }

    final revision = await _revisionGroupFor(
      language: group.language,
      stage: group.stage,
      now: now,
    );
    final there = await _members(revision.id);
    // A mistake that arrives while the revision group is part-way through
    // its retries joins the retry, so the group cannot pass without it.
    final joinsRetry = nextRoundIsRetry(_asMembers(there));
    var position = there.isEmpty ? 0 : there.last.position + 1;
    for (final row in memberRows) {
      if (!moving.contains(row.itemId)) continue;
      await (database.update(
        database.practiceGroupItems,
      )..where((t) => t.id.equals(row.id))).write(
        PracticeGroupItemsCompanion(
          groupId: Value(revision.id),
          position: Value(position++),
          missedLastRound: Value(joinsRetry),
          failedRetries: const Value(0),
          changedAt: Value(now),
        ),
      );
    }
    await (database.update(database.practiceGroups)
          ..where((t) => t.id.equals(revision.id)))
        .write(PracticeGroupsCompanion(changedAt: Value(now)));

    final staying = [
      for (final row in memberRows)
        if (!moving.contains(row.itemId)) row,
    ];
    final stillMissed = [
      for (final row in staying)
        if (row.missedLastRound) row.itemId,
    ];
    final GuidedRoundOutcome outcome;
    if (staying.isEmpty) {
      outcome = GuidedRoundOutcome.emptied;
      await _writeGroup(
        groupId,
        PracticeGroupsCompanion(
          finished: const Value(true),
          changedAt: Value(now),
        ),
      );
    } else if (stillMissed.isNotEmpty) {
      outcome = GuidedRoundOutcome.retry;
      await _writeGroup(
        groupId,
        PracticeGroupsCompanion(changedAt: Value(now)),
      );
    } else {
      outcome = GuidedRoundOutcome.passed;
      await _pass(group, [for (final row in staying) row.itemId], now);
    }

    return GuidedRoundResult(
      outcome: outcome,
      group: await _group(groupId),
      missedItemIds: stillMissed,
      movedToRevisionItemIds: moving.toList(),
    );
  });

  // ---------------------------------------------------------------------
  // What the Learn screens ask
  // ---------------------------------------------------------------------

  /// Every Guided group still being played, open or waiting, oldest first.
  /// Revision groups that are still collecting are not here (see
  /// [revisionGroups]); nor is a group whose mistakes have all been
  /// removed. [language] left out means every language.
  Future<List<GuidedGroupSummary>> guidedGroups({String? language}) async {
    final now = database.now();
    final groups = await _liveGroups(language: language, revision: false);
    final summaries = <GuidedGroupSummary>[];
    for (final group in groups) {
      final members = _asMembers(await _members(group.id));
      if (members.isEmpty) continue;
      summaries.add(
        GuidedGroupSummary(
          group: group,
          size: members.length,
          toRetry: members.where((m) => m.missedLastRound).length,
          isOpen: _isOpen(group, now),
        ),
      );
    }
    return summaries;
  }

  /// The Guided groups that can be played now.
  Future<List<GuidedGroupSummary>> openGroups({String? language}) async => [
    for (final summary in await guidedGroups(language: language))
      if (summary.isOpen) summary,
  ];

  /// The Guided groups whose stage has not opened yet, soonest first.
  Future<List<GuidedGroupSummary>> waitingGroups({String? language}) async {
    final waiting = [
      for (final summary in await guidedGroups(language: language))
        if (!summary.isOpen) summary,
    ];
    waiting.sort((a, b) => a.unlocksAt!.compareTo(b.unlocksAt!));
    return waiting;
  }

  /// The soonest time a waiting group's stage opens, or none when no group
  /// is waiting. For the Learn start screen when nothing is open, and for
  /// the daily reminder.
  Future<DateTime?> nextUnlockTime({String? language}) async {
    final waiting = await waitingGroups(language: language);
    return waiting.isEmpty ? null : waiting.first.unlocksAt;
  }

  /// The revision group of each stage that holds at least one mistake,
  /// lowest stage first, with how many it holds and whether it can be
  /// played (5 or more).
  Future<List<RevisionGroupSummary>> revisionGroups({String? language}) async {
    final groups = await _liveGroups(language: language, revision: true);
    groups.sort((a, b) => a.stage.compareTo(b.stage));
    final summaries = <RevisionGroupSummary>[];
    for (final group in groups) {
      final count = (await _members(group.id)).length;
      if (count == 0) continue;
      summaries.add(
        RevisionGroupSummary(
          group: group,
          count: count,
          isPlayable: count >= revisionGroupPlayableAt,
        ),
      );
    }
    return summaries;
  }

  // ---------------------------------------------------------------------
  // Inside
  // ---------------------------------------------------------------------

  /// A hand-picked group: any number from 1 up.
  void _checkCount(int count) {
    if (canMakeGroupsFrom(count)) return;
    throw const GuidedPracticeRefused(
      'No mistakes were picked, so no group can be made.',
    );
  }

  /// A suggested group: one of 5, 10 or 15 (the most the group holds), or
  /// more than 15 for the "All N" choice.
  void _checkChosenCount(int count) {
    if (isGuidedGroupSize(count) || count > largestGuidedGroup) return;
    throw GuidedPracticeRefused(
      'A Guided group is chosen at ${guidedGroupSizes.join(', ')} (the most '
      'it holds), or as all of more than $largestGuidedGroup waiting '
      'mistakes split into several groups; $count were asked for.',
    );
  }

  bool _isRetired(PracticeItem item) =>
      item.retired || item.ladderStage >= retiredRank;

  bool _isOpen(PracticeGroup group, DateTime now) =>
      group.unlocksAt == null || !group.unlocksAt!.isAfter(now);

  List<GroupMember> _asMembers(List<PracticeGroupItem> rows) => [
    for (final row in rows)
      GroupMember(
        itemId: row.itemId,
        missedLastRound: row.missedLastRound,
        failedRetries: row.failedRetries,
      ),
  ];

  Future<PracticeGroup> _group(String groupId) async {
    final group = await (database.select(
      database.practiceGroups,
    )..where((t) => t.id.equals(groupId))).getSingleOrNull();
    if (group == null) {
      throw GuidedPracticeRefused('There is no group with the id $groupId.');
    }
    return group;
  }

  Future<void> _writeGroup(String groupId, PracticeGroupsCompanion change) =>
      (database.update(
        database.practiceGroups,
      )..where((t) => t.id.equals(groupId))).write(change);

  /// The group's mistakes, in the group's order.
  Future<List<PracticeGroupItem>> _members(String groupId) =>
      (database.select(database.practiceGroupItems)
            ..where((t) => t.groupId.equals(groupId))
            ..orderBy([
              (t) => OrderingTerm(expression: t.position),
              (t) => OrderingTerm(expression: t.id),
            ]))
          .get();

  Future<List<PracticeGroup>> _liveGroups({
    required String? language,
    required bool revision,
  }) {
    final query = database.select(database.practiceGroups)
      ..where((t) => t.finished.equals(false) & t.isRevision.equals(revision))
      ..orderBy([
        (t) => OrderingTerm(expression: t.createdAt),
        (t) => OrderingTerm(expression: t.id),
      ]);
    if (language != null) query.where((t) => t.language.equals(language));
    return query.get();
  }

  /// The ids of the mistakes that sit in a group still being played.
  Future<Set<String>> _itemIdsInLiveGroups() async {
    final query = database.select(database.practiceGroupItems).join([
      innerJoin(
        database.practiceGroups,
        database.practiceGroups.id.equalsExp(
          database.practiceGroupItems.groupId,
        ),
      ),
    ])..where(database.practiceGroups.finished.equals(false));
    final rows = await query.get();
    return {
      for (final row in rows) row.readTable(database.practiceGroupItems).itemId,
    };
  }

  /// Stores [itemIds] as one group, or as several when there are more than
  /// 15, in the order given.
  Future<List<PracticeGroup>> _storeGroups({
    required String language,
    required int stage,
    required PracticeGroupKind kind,
    required String category,
    required PracticeSubcategory? subcategory,
    required List<String> itemIds,
  }) async {
    final now = database.now();
    final groups = <PracticeGroup>[];
    var start = 0;
    for (final size in suggestedSplit(itemIds.length)) {
      final groupId = newPracticeId();
      await database
          .into(database.practiceGroups)
          .insert(
            PracticeGroupsCompanion.insert(
              id: Value(groupId),
              changedAt: Value(now),
              createdAt: Value(now),
              language: language,
              kind: kind,
              category: Value(category),
              subcategory: Value(subcategory),
              stage: Value(stage),
            ),
          );
      for (var i = 0; i < size; i++) {
        await database
            .into(database.practiceGroupItems)
            .insert(
              PracticeGroupItemsCompanion.insert(
                changedAt: Value(now),
                groupId: groupId,
                itemId: itemIds[start + i],
                position: Value(i),
              ),
            );
      }
      start += size;
      groups.add(await _group(groupId));
    }
    return groups;
  }

  Future<PracticeAttempt> _storeAttempt({
    required String itemId,
    required String? questionId,
    required String? groupId,
    required PracticeMode mode,
    required GameType game,
    required int stage,
    required String answer,
    required bool correct,
  }) async {
    final now = database.now();
    final id = newPracticeId();
    await database
        .into(database.practiceAttempts)
        .insert(
          PracticeAttemptsCompanion.insert(
            id: Value(id),
            changedAt: Value(now),
            itemId: itemId,
            questionId: Value(questionId),
            groupId: Value(groupId),
            mode: mode,
            game: game.jsonValue,
            stage: stage,
            answer: Value(answer),
            correct: correct,
            answeredAt: Value(now),
          ),
        );
    return (database.select(
      database.practiceAttempts,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  /// The revision group that collects for [stage] in [language], made the
  /// first time it is needed.
  Future<PracticeGroup> _revisionGroupFor({
    required String language,
    required int stage,
    required DateTime now,
  }) async {
    final existing =
        await (database.select(database.practiceGroups)
              ..where(
                (t) =>
                    t.isRevision.equals(true) &
                    t.finished.equals(false) &
                    t.language.equals(language) &
                    t.stage.equals(stage),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)])
              ..limit(1))
            .getSingleOrNull();
    if (existing != null) return existing;
    final id = newPracticeId();
    await database
        .into(database.practiceGroups)
        .insert(
          PracticeGroupsCompanion.insert(
            id: Value(id),
            changedAt: Value(now),
            createdAt: Value(now),
            language: language,
            kind: PracticeGroupKind.mixed,
            isRevision: const Value(true),
            stage: Value(stage),
          ),
        );
    return _group(id);
  }

  /// Moves a group that has passed its stage, and its mistakes, forward.
  Future<void> _pass(
    PracticeGroup group,
    List<String> itemIds,
    DateTime now,
  ) async {
    final isFinalRound = group.stage >= finalRoundRank;
    final at = isFinalRound
        ? LadderStage.consolidation
        : LadderStage.values[group.stage - firstStageRank];
    final items = await (database.select(
      database.practiceItems,
    )..where((t) => t.id.isIn(itemIds))).get();
    for (final item in items) {
      var position = nextStage(
        LadderPosition(stage: item.ladderStage, lockedStage: item.lockedStage),
        at: at,
        right: true,
      );
      if (isFinalRound) {
        // The final round has been passed whole, so nothing of the mistake
        // is left to play.
        position = afterConsolidationRound(
          position,
          passedOne: true,
          anyLeft: false,
        );
      }
      await (database.update(
        database.practiceItems,
      )..where((t) => t.id.equals(item.id))).write(
        PracticeItemsCompanion(
          ladderStage: Value(position.stage),
          lockedStage: Value(position.lockedStage),
          retired: Value(position.isRetired),
          changedAt: Value(now),
        ),
      );
    }
    final gap = isFinalRound ? null : gapAfterStage(group.stage);
    await _writeGroup(
      group.id,
      PracticeGroupsCompanion(
        stage: Value(isFinalRound ? group.stage : group.stage + 1),
        retriesAtStage: const Value(0),
        lastPassedAt: Value(now),
        unlocksAt: Value(gap == null ? null : now.add(gap)),
        // A revision group that passes is an ordinary group from then on;
        // the stage's next stuck mistakes start a new revision group.
        isRevision: const Value(false),
        finished: Value(isFinalRound),
        changedAt: Value(now),
      ),
    );
  }
}
