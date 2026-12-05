/// The rules of Guided practice that need no storage (practice track, step
/// P.9; decision G6).
///
/// Everything here is plain Dart: the sizes a Guided group may have, how a
/// larger pile of mistakes is split, which kind of group is suggested first,
/// how long the wait is after a group passes a stage, and what one finished
/// round means for each mistake in a group. The part that reads and writes
/// the practice database is `application/guided_practice.dart`.
library;

import 'stage_ladder.dart';

/// The group sizes the learner chooses from (G6, changed 5 December 2026).
/// Each is the most a group can hold, not an exact amount: a group holds
/// the chosen size or the number of mistakes waiting, whichever is smaller.
const List<int> guidedGroupSizes = [5, 10, 15];

/// The largest Guided group. More mistakes than this are split.
const int largestGuidedGroup = 15;

/// How many mistakes a stage's revision group must hold before it can be
/// played (G6, point 2): the same as the smallest Guided group.
const int revisionGroupPlayableAt = 5;

/// How many retries in a row a mistake may stay wrong before it leaves its
/// group for the stage's revision group (G6, point 1).
const int retriesBeforeRevision = 2;

/// The first stage at which a suggested group starts as mixed. Below it a
/// suggested group starts as one kind (G6, point 5).
const int firstMixedStageRank = 4;

/// The wait after a group passes a stage, before its next stage opens (G6,
/// point 4). The first entry is the wait after stage 1, the next after
/// stage 2, and so on; the last is the wait after stage 6 (the translation
/// stage, step P.10), before the final round. G6 gave five waits for five
/// stages, ending "two weeks before the final round"; with the translation
/// stage in between, the wait after stage 5 and the wait before the final
/// round are both two weeks. These are the only copies of the numbers:
/// change them here.
const List<Duration> stageGaps = [
  Duration(days: 1),
  Duration(days: 2),
  Duration(days: 4),
  Duration(days: 7),
  Duration(days: 14),
  Duration(days: 14),
];

/// The rank of the final round: the consolidation round that follows
/// stage 6. A group that passes it is finished and its mistakes are retired.
const int finalRoundRank = consolidationRank;

/// Whether [size] is one of the sizes the learner chooses from: 5, 10 or
/// 15. Each is the most a group holds (G6, changed 5 December 2026).
bool isGuidedGroupSize(int size) => guidedGroupSizes.contains(size);

/// Whether [count] mistakes can be made into Guided groups: any number from
/// 1 to 15 makes one group, and more than 15 are split ([suggestedSplit]).
/// None make nothing (G6, changed 5 December 2026).
bool canMakeGroupsFrom(int count) => count >= 1;

/// How many mistakes a group holds when the learner chooses [chosenSize]
/// (5, 10 or 15) and [waiting] mistakes are there to draw on: whichever is
/// smaller. 3 waiting with 5 chosen make a group of 3; 12 waiting with 5
/// chosen make a group of 5, and the other 7 stay waiting.
int groupSizeHeld(int chosenSize, int waiting) =>
    waiting < chosenSize ? (waiting < 0 ? 0 : waiting) : chosenSize;

/// The counts the learner can choose from when [waiting] mistakes are there
/// to draw on: always 5, 10 and 15, each the most the group will hold, and,
/// when more than 15 are waiting, all of them, to be split. With none
/// waiting the choices are still listed, but nothing can be stored.
List<int> groupCountsOnOffer(int waiting) => [
  ...guidedGroupSizes,
  if (waiting > largestGuidedGroup) waiting,
];

/// The suggested sizes of the groups for [count] mistakes.
///
/// Up to 15 mistakes make one group. More than 15 make as many groups as
/// are needed at 15 each, sized evenly: 22 gives 11 and 11, 31 gives 11, 10
/// and 10. When the count does not divide evenly the larger groups come
/// first.
List<int> suggestedSplit(int count) {
  if (count <= 0) return const [];
  final groups = (count / largestGuidedGroup).ceil();
  final base = count ~/ groups;
  final larger = count % groups;
  return [for (var i = 0; i < groups; i++) i < larger ? base + 1 : base];
}

/// Whether a suggested group at stage [stageRank] starts as one kind (true)
/// or as mixed (false). The learner can change it each time. Stages 1 to 3
/// start as one kind; stage 4 and everything after it start as mixed.
bool startsAsOneKind(int stageRank) => stageRank < firstMixedStageRank;

/// The wait after a group passes stage [passedStageRank] (1 to 6), or none
/// when nothing follows (after the final round).
Duration? gapAfterStage(int passedStageRank) {
  final index = passedStageRank - firstStageRank;
  if (index < 0 || index >= stageGaps.length) return null;
  return stageGaps[index];
}

/// The stage a mistake is played at: its own stage, or stage 1 for a
/// mistake that is not on the ladder yet.
int playingStageRank(int ladderStage) =>
    ladderStage < firstStageRank ? firstStageRank : ladderStage;

/// Picks [size] mistakes for a mixed group from [kinds], a list of piles,
/// one pile per kind (category or subcategory), each in the order its
/// mistakes should be taken. One mistake is taken from each pile in turn,
/// so the group is spread across the kinds as evenly as the piles allow.
List<T> pickAcrossKinds<T>(List<List<T>> kinds, int size) {
  final picked = <T>[];
  for (var round = 0; picked.length < size; round++) {
    var took = false;
    for (final pile in kinds) {
      if (round >= pile.length) continue;
      took = true;
      picked.add(pile[round]);
      if (picked.length == size) break;
    }
    if (!took) break;
  }
  return picked;
}

/// One mistake's standing in its group before a round.
class GroupMember {
  const GroupMember({
    required this.itemId,
    this.missedLastRound = false,
    this.failedRetries = 0,
  });

  /// The practice item's id.
  final String itemId;

  /// Whether it was answered wrong in the group's latest round.
  final bool missedLastRound;

  /// How many retries in a row it has stayed wrong.
  final int failedRetries;
}

/// Whether the group's next round is a retry: true when any mistake was
/// missed in the latest round.
bool nextRoundIsRetry(Iterable<GroupMember> members) =>
    members.any((member) => member.missedLastRound);

/// The mistakes the group's next round holds, in the group's order: only
/// the missed ones after a round with misses, otherwise all of them.
List<GroupMember> membersForNextRound(List<GroupMember> members) =>
    nextRoundIsRetry(members)
    ? [
        for (final member in members)
          if (member.missedLastRound) member,
      ]
    : members;

/// What a finished round means for a group.
class RoundVerdict {
  const RoundVerdict({
    required this.wasRetry,
    required this.missed,
    required this.failedRetries,
    required this.toRevision,
  });

  /// Whether the round was a retry.
  final bool wasRetry;

  /// The mistakes still to be got right in this group: the next retry
  /// holds exactly these. Empty when nothing is left to retry.
  final List<String> missed;

  /// For each mistake in [missed], how many retries in a row it has now
  /// stayed wrong.
  final Map<String, int> failedRetries;

  /// The mistakes that leave the group for the stage's revision group,
  /// because they were still wrong after [retriesBeforeRevision] retries.
  final List<String> toRevision;

  /// Whether the group passes: nothing is left to retry and at least one
  /// mistake stays in the group.
  bool passesWith(int membersBefore) =>
      missed.isEmpty && membersBefore > toRevision.length;
}

/// Judges one finished round.
///
/// [members] is every mistake in the group as it stood before the round,
/// in the group's order. [rightByItem] says, for each mistake the round
/// held (see [membersForNextRound]), whether every answer for it was right.
///
/// - A mistake answered wrong is missed. In a full round its count of
///   failed retries starts at 0; in a retry the count goes up by one.
/// - A mistake that reaches [retriesBeforeRevision] failed retries leaves
///   for the revision group. In a revision group ([inRevisionGroup]) there
///   is nowhere else to go: it stays, and its count starts again.
/// - A mistake answered right is no longer missed.
///
/// Throws an [ArgumentError] when [rightByItem] does not cover exactly the
/// mistakes the round held.
RoundVerdict judgeRound({
  required List<GroupMember> members,
  required Map<String, bool> rightByItem,
  bool inRevisionGroup = false,
}) {
  final wasRetry = nextRoundIsRetry(members);
  final played = membersForNextRound(members);
  final playedIds = {for (final member in played) member.itemId};
  if (playedIds.length != rightByItem.length ||
      !playedIds.containsAll(rightByItem.keys)) {
    throw ArgumentError.value(
      rightByItem.keys.toList(),
      'rightByItem',
      'A round must give a result for each of its mistakes and no others: '
          '${playedIds.toList()}',
    );
  }
  final missed = <String>[];
  final failed = <String, int>{};
  final toRevision = <String>[];
  for (final member in played) {
    if (rightByItem[member.itemId]!) continue;
    final count = wasRetry ? member.failedRetries + 1 : 0;
    if (count >= retriesBeforeRevision) {
      if (!inRevisionGroup) {
        toRevision.add(member.itemId);
        continue;
      }
      missed.add(member.itemId);
      failed[member.itemId] = 0;
      continue;
    }
    missed.add(member.itemId);
    failed[member.itemId] = count;
  }
  return RoundVerdict(
    wasRetry: wasRetry,
    missed: missed,
    failedRetries: failed,
    toRevision: toRevision,
  );
}
