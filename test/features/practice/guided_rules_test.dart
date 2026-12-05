// Offline tests for the Guided rules that need no storage (practice track,
// step P.9; decision G6).
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/domain/guided_rules.dart';

void main() {
  group('group sizes and the split', () {
    test('the sizes chosen from are 5, 10 and 15', () {
      expect(guidedGroupSizes, [5, 10, 15]);
      for (final size in [5, 10, 15]) {
        expect(isGuidedGroupSize(size), isTrue);
      }
      for (final size in [0, 1, 4, 6, 7, 11, 14, 16, 20, 30]) {
        expect(isGuidedGroupSize(size), isFalse);
      }
    });

    test('22 mistakes are split into 11 and 11', () {
      expect(suggestedSplit(22), [11, 11]);
    });

    test('more than 15 take the groups needed at 15 each, sized evenly', () {
      expect(suggestedSplit(16), [8, 8]);
      expect(suggestedSplit(23), [12, 11]);
      expect(suggestedSplit(30), [15, 15]);
      expect(suggestedSplit(31), [11, 10, 10]);
      expect(suggestedSplit(45), [15, 15, 15]);
      expect(suggestedSplit(46), [12, 12, 11, 11]);
    });

    test('15 or fewer stay as one group, and none give no group', () {
      expect(suggestedSplit(15), [15]);
      expect(suggestedSplit(10), [10]);
      expect(suggestedSplit(5), [5]);
      expect(suggestedSplit(0), isEmpty);
    });

    test('every split uses each mistake once and no group is over 15', () {
      for (var count = 1; count <= 200; count++) {
        final sizes = suggestedSplit(count);
        expect(sizes.fold<int>(0, (sum, size) => sum + size), count);
        expect(sizes.every((size) => size <= largestGuidedGroup), isTrue);
        expect(sizes.first - sizes.last, lessThanOrEqualTo(1));
      }
    });
  });

  group('what the Make a group screen may offer (G6, changed 5 December '
      '2026)', () {
    test('any number of mistakes from 1 up can be made into groups', () {
      for (final count in [1, 3, 4, 5, 7, 10, 12, 15, 16, 22, 40]) {
        expect(canMakeGroupsFrom(count), isTrue, reason: '$count');
      }
      expect(canMakeGroupsFrom(0), isFalse);
    });

    test('5, 10 and 15 are always offered, however many are waiting', () {
      for (final waiting in [0, 1, 3, 4, 5, 7, 12, 15]) {
        expect(groupCountsOnOffer(waiting), [5, 10, 15], reason: '$waiting');
      }
    });

    test('a group holds the chosen size or the number waiting, whichever '
        'is smaller', () {
      expect(groupSizeHeld(5, 3), 3);
      expect(groupSizeHeld(10, 7), 7);
      expect(groupSizeHeld(15, 12), 12);
      expect(groupSizeHeld(5, 12), 5);
      expect(groupSizeHeld(5, 1), 1);
      expect(groupSizeHeld(5, 0), 0);
      expect(groupSizeHeld(10, 10), 10);
    });

    test('with more than 15 waiting, all of them are offered as well', () {
      expect(groupCountsOnOffer(16), [5, 10, 15, 16]);
      expect(groupCountsOnOffer(22), [5, 10, 15, 22]);
    });
  });

  group('one kind or mixed', () {
    test('a mixed pick takes one from each kind in turn', () {
      final picked = pickAcrossKinds([
        ['a1', 'a2', 'a3', 'a4'],
        ['b1'],
        ['c1', 'c2'],
      ], 5);
      expect(picked, ['a1', 'b1', 'c1', 'a2', 'c2']);
      expect(
        pickAcrossKinds([
          ['a1'],
          ['b1'],
        ], 5),
        ['a1', 'b1'],
      );
    });
  });

  group('the gaps', () {
    test('are one list: 1, 2, 4, 7, 14 and 14 days', () {
      expect(stageGaps, const [
        Duration(days: 1),
        Duration(days: 2),
        Duration(days: 4),
        Duration(days: 7),
        Duration(days: 14),
        Duration(days: 14),
      ]);
    });

    test('each follows its stage, with 14 days before the final round', () {
      expect(gapAfterStage(1), const Duration(days: 1));
      expect(gapAfterStage(2), const Duration(days: 2));
      expect(gapAfterStage(3), const Duration(days: 4));
      expect(gapAfterStage(4), const Duration(days: 7));
      expect(gapAfterStage(5), const Duration(days: 14));
      // Stage 6 is the translation stage (step P.10).
      expect(gapAfterStage(6), const Duration(days: 14));
      expect(finalRoundRank, 7);
    });

    test('nothing follows the final round', () {
      expect(gapAfterStage(7), isNull);
      expect(gapAfterStage(0), isNull);
    });
  });

  test('a mistake not on the ladder yet is played at stage 1', () {
    expect(playingStageRank(0), 1);
    expect(playingStageRank(1), 1);
    expect(playingStageRank(4), 4);
  });

  group('one finished round', () {
    const fresh = [
      GroupMember(itemId: 'a'),
      GroupMember(itemId: 'b'),
      GroupMember(itemId: 'c'),
    ];

    test('a full round holds every mistake', () {
      expect(nextRoundIsRetry(fresh), isFalse);
      expect(membersForNextRound(fresh).map((m) => m.itemId), ['a', 'b', 'c']);
    });

    test('every answer right passes the group', () {
      final verdict = judgeRound(
        members: fresh,
        rightByItem: {'a': true, 'b': true, 'c': true},
      );
      expect(verdict.wasRetry, isFalse);
      expect(verdict.missed, isEmpty);
      expect(verdict.readyToMove, isEmpty);
      expect(verdict.passes, isTrue);
    });

    test('one wrong answer is enough to stop the pass', () {
      final verdict = judgeRound(
        members: fresh,
        rightByItem: {'a': true, 'b': false, 'c': true},
      );
      expect(verdict.missed, ['b']);
      expect(verdict.failedRetries, {'b': 0});
      expect(verdict.readyToMove, isEmpty);
      expect(verdict.passes, isFalse);
    });

    test('a retry holds only the missed ones', () {
      const members = [
        GroupMember(itemId: 'a'),
        GroupMember(itemId: 'b', missedLastRound: true),
        GroupMember(itemId: 'c', missedLastRound: true),
      ];
      expect(nextRoundIsRetry(members), isTrue);
      expect(membersForNextRound(members).map((m) => m.itemId), ['b', 'c']);
    });

    test('wrong in the first retry counts one failed retry', () {
      final verdict = judgeRound(
        members: const [
          GroupMember(itemId: 'a'),
          GroupMember(itemId: 'b', missedLastRound: true),
          GroupMember(itemId: 'c', missedLastRound: true),
        ],
        rightByItem: {'b': false, 'c': true},
      );
      expect(verdict.wasRetry, isTrue);
      expect(verdict.missed, ['b']);
      expect(verdict.failedRetries, {'b': 1});
      expect(verdict.readyToMove, isEmpty);
    });

    test('wrong three times in a row: named as ready to move, but it '
        'stays in the group, missed, so the group does not pass (G14)', () {
      final verdict = judgeRound(
        members: const [
          GroupMember(itemId: 'a'),
          GroupMember(itemId: 'b', missedLastRound: true, failedRetries: 1),
        ],
        rightByItem: {'b': false},
      );
      expect(verdict.readyToMove, ['b']);
      expect(verdict.missed, ['b']);
      expect(verdict.failedRetries, {'b': 2});
      expect(verdict.passes, isFalse);
    });

    test('kept in the group after saying no, its count carries on and it '
        'is offered again', () {
      final verdict = judgeRound(
        members: const [
          GroupMember(itemId: 'b', missedLastRound: true, failedRetries: 2),
        ],
        rightByItem: {'b': false},
      );
      expect(verdict.readyToMove, ['b']);
      expect(verdict.failedRetries, {'b': 3});
    });

    test('right at last after saying no: the group passes', () {
      final verdict = judgeRound(
        members: const [
          GroupMember(itemId: 'a'),
          GroupMember(itemId: 'b', missedLastRound: true, failedRetries: 2),
        ],
        rightByItem: {'b': true},
      );
      expect(verdict.readyToMove, isEmpty);
      expect(verdict.passes, isTrue);
    });

    test('in a revision group it stays and its count starts again', () {
      final verdict = judgeRound(
        members: const [
          GroupMember(itemId: 'a'),
          GroupMember(itemId: 'b', missedLastRound: true, failedRetries: 1),
        ],
        rightByItem: {'b': false},
        inRevisionGroup: true,
      );
      expect(verdict.readyToMove, isEmpty);
      expect(verdict.missed, ['b']);
      expect(verdict.failedRetries, {'b': 0});
    });

    test('a round must report exactly its own mistakes', () {
      expect(
        () => judgeRound(members: fresh, rightByItem: {'a': true, 'b': true}),
        throwsArgumentError,
      );
      expect(
        () => judgeRound(
          members: const [
            GroupMember(itemId: 'a'),
            GroupMember(itemId: 'b', missedLastRound: true),
          ],
          rightByItem: {'a': true, 'b': true},
        ),
        throwsArgumentError,
      );
      expect(
        () => judgeRound(
          members: fresh,
          rightByItem: {'a': true, 'b': true, 'x': true},
        ),
        throwsArgumentError,
      );
    });
  });
}
