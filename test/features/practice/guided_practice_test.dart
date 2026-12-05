// Offline tests for Guided and Free practice on the practice database
// (practice track, step P.9; decision G6). The database is held in memory
// and the clock is fixed by the test: nothing is written to disk and nothing
// is sent anywhere.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/application/guided_practice.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/domain/guided_rules.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/stage_ladder.dart';

final refused = throwsA(isA<GuidedPracticeRefused>());

void main() {
  late PracticeDatabase database;
  late GuidedPractice practice;

  // The time the database's clock gives. Tests move it forward by hand.
  late DateTime now;

  // Counts the mistakes written, so each is a minute newer than the last.
  var written = 0;

  setUp(() {
    now = DateTime(2026, 12, 1, 18);
    written = 0;
    database = PracticeDatabase(NativeDatabase.memory(), clock: () => now);
    practice = GuidedPractice(database);
  });

  tearDown(() => database.close());

  /// Writes one mistake straight into the database, as step P.6 will.
  Future<void> addMistake(
    String id, {
    String category = PracticeCategory.grammar,
    PracticeSubcategory? subcategory = PracticeSubcategory.prepositions,
    int ladderStage = 0,
    int lockedStage = 0,
    String language = 'spanish',
  }) => database
      .into(database.practiceItems)
      .insert(
        PracticeItemsCompanion.insert(
          id: Value(id),
          createdAt: Value(
            DateTime(2026, 11, 1).add(Duration(minutes: written++)),
          ),
          language: language,
          originalSentence: 'Estoy pensando de cambiar de trabajo.',
          correctedSentence: 'Estoy pensando en cambiar de trabajo.',
          originalPhrase: 'de',
          correctedPhrase: 'en',
          category: category,
          subcategory: Value(subcategory),
          inputMode: PracticeInputMode.typed,
          ladderStage: Value(ladderStage),
          lockedStage: Value(lockedStage),
        ),
      );

  /// Writes [count] mistakes named `<prefix>1`, `<prefix>2`, ... and gives
  /// their ids back.
  Future<List<String>> addMistakes(
    String prefix,
    int count, {
    String category = PracticeCategory.grammar,
    PracticeSubcategory? subcategory = PracticeSubcategory.prepositions,
    int ladderStage = 0,
  }) async {
    final ids = [for (var i = 1; i <= count; i++) '$prefix$i'];
    for (final id in ids) {
      await addMistake(
        id,
        category: category,
        subcategory: subcategory,
        ladderStage: ladderStage,
      );
    }
    return ids;
  }

  Future<PracticeGroup> handPicked(List<String> ids) async =>
      (await practice.makeHandPickedGroups(
        language: 'spanish',
        itemIds: ids,
      )).single;

  Future<List<String>> memberIds(String groupId) async {
    final rows =
        await (database.select(database.practiceGroupItems)
              ..where((t) => t.groupId.equals(groupId))
              ..orderBy([(t) => OrderingTerm(expression: t.position)]))
            .get();
    return [for (final row in rows) row.itemId];
  }

  Future<PracticeItem> mistake(String id) => (database.select(
    database.practiceItems,
  )..where((t) => t.id.equals(id))).getSingle();

  Future<PracticeGroup> groupRow(String id) => (database.select(
    database.practiceGroups,
  )..where((t) => t.id.equals(id))).getSingle();

  Future<List<String>> roundIds(String groupId) async => [
    for (final item in await practice.roundItems(groupId)) item.id,
  ];

  /// Finishes the group's next round with every mistake right except
  /// [wrong].
  Future<GuidedRoundResult> playRound(
    String groupId, {
    Set<String> wrong = const {},
  }) async => practice.finishRound(
    groupId: groupId,
    rightByItem: {
      for (final id in await roundIds(groupId)) id: !wrong.contains(id),
    },
  );

  /// Gets [ids] wrong in a full round and in two retries, which makes them
  /// ready to move to the revision group.
  Future<GuidedRoundResult> failThreeTimes(
    String groupId,
    Set<String> ids,
  ) async {
    await playRound(groupId, wrong: ids);
    await playRound(groupId, wrong: ids);
    return playRound(groupId, wrong: ids);
  }

  /// Gets [ids] wrong three times and then says yes to moving them to the
  /// revision group.
  Future<GuidedRoundResult> failAndMove(String groupId, Set<String> ids) async {
    await failThreeTimes(groupId, ids);
    return practice.moveToRevision(groupId: groupId, itemIds: ids.toList());
  }

  group('making suggested groups', () {
    test('a group of 5 of one subcategory takes the oldest five of that '
        'kind and is stored open at stage 1', () async {
      await addMistakes('prep', 7);
      await addMistakes('art', 6, subcategory: PracticeSubcategory.articles);

      final groups = await practice.makeSuggestedGroups(
        language: 'spanish',
        stage: 1,
        count: 5,
        oneKind: true,
        subcategory: PracticeSubcategory.articles,
      );

      final group = groups.single;
      expect(group.kind, PracticeGroupKind.oneKind);
      expect(group.category, PracticeCategory.grammar);
      expect(group.subcategory, PracticeSubcategory.articles);
      expect(group.stage, 1);
      expect(group.isRevision, isFalse);
      expect(group.unlocksAt, isNull);
      expect(group.finished, isFalse);
      expect(group.createdAt, now);
      expect(group.changedAt, now);
      expect(await memberIds(group.id), [
        'art1',
        'art2',
        'art3',
        'art4',
        'art5',
      ]);

      final open = await practice.openGroups(language: 'spanish');
      expect(open.single.group.id, group.id);
      expect(open.single.size, 5);
    });

    test('a group of 10 of one category takes any of its '
        'subcategories', () async {
      await addMistakes('prep', 6);
      await addMistakes('art', 6, subcategory: PracticeSubcategory.articles);
      await addMistakes(
        'acc',
        6,
        category: PracticeCategory.spelling,
        subcategory: PracticeSubcategory.writtenAccents,
      );

      final group = (await practice.makeSuggestedGroups(
        language: 'spanish',
        stage: 1,
        count: 10,
        oneKind: true,
        category: PracticeCategory.grammar,
      )).single;

      expect(group.kind, PracticeGroupKind.oneKind);
      expect(group.category, PracticeCategory.grammar);
      expect(group.subcategory, isNull);
      final members = await memberIds(group.id);
      expect(members, hasLength(10));
      expect(members.any((id) => id.startsWith('acc')), isFalse);
    });

    test('a group of 15 can be made', () async {
      await addMistakes('prep', 15);
      final group = (await practice.makeSuggestedGroups(
        language: 'spanish',
        stage: 1,
        count: 15,
        oneKind: true,
        subcategory: PracticeSubcategory.prepositions,
      )).single;
      expect(await memberIds(group.id), hasLength(15));
    });

    test('one kind needs a kind named, at any stage', () async {
      for (final stage in [1, 4]) {
        await addMistakes('s$stage-', 5, ladderStage: stage);
        final group = (await practice.makeSuggestedGroups(
          language: 'spanish',
          stage: stage,
          count: 5,
          oneKind: true,
          category: PracticeCategory.grammar,
        )).single;
        expect(group.kind, PracticeGroupKind.oneKind);
        expect(group.stage, stage);
      }
      await addMistakes('more', 5);
      expect(
        () => practice.makeSuggestedGroups(
          language: 'spanish',
          stage: 1,
          count: 5,
          oneKind: true,
        ),
        refused,
      );
    });

    test('a mixed group is spread across the kinds', () async {
      await addMistakes('prep', 4, ladderStage: 4);
      await addMistakes(
        'acc',
        2,
        category: PracticeCategory.spelling,
        subcategory: PracticeSubcategory.writtenAccents,
        ladderStage: 4,
      );
      await addMistakes(
        'nat',
        3,
        category: PracticeCategory.naturalPhrasing,
        subcategory: null,
        ladderStage: 4,
      );

      final group = (await practice.makeSuggestedGroups(
        language: 'spanish',
        stage: 4,
        count: 5,
        oneKind: false,
      )).single;

      expect(group.kind, PracticeGroupKind.mixed);
      expect(group.category, '');
      expect(group.subcategory, isNull);
      expect(group.stage, 4);
      expect(await memberIds(group.id), [
        'prep1',
        'acc1',
        'nat1',
        'prep2',
        'acc2',
      ]);
    });

    test('the learner can choose mixed early and one kind late', () async {
      await addMistakes('prep', 5);
      await addMistakes('art', 5, subcategory: PracticeSubcategory.articles);
      final early = (await practice.makeSuggestedGroups(
        language: 'spanish',
        stage: 1,
        count: 5,
        oneKind: false,
      )).single;
      expect(early.kind, PracticeGroupKind.mixed);
      expect(
        (await memberIds(early.id)).where((id) => id.startsWith('art')),
        isNotEmpty,
      );

      await addMistakes('late', 5, ladderStage: 5);
      final late = (await practice.makeSuggestedGroups(
        language: 'spanish',
        stage: 5,
        count: 5,
        oneKind: true,
        subcategory: PracticeSubcategory.prepositions,
      )).single;
      expect(late.kind, PracticeGroupKind.oneKind);
      expect(late.subcategory, PracticeSubcategory.prepositions);
      expect(late.stage, 5);
    });

    test('22 mistakes are split into two groups of 11', () async {
      await addMistakes('prep', 22);

      final groups = await practice.makeSuggestedGroups(
        language: 'spanish',
        stage: 1,
        count: 22,
        oneKind: true,
        subcategory: PracticeSubcategory.prepositions,
      );

      expect(groups, hasLength(2));
      final first = await memberIds(groups[0].id);
      final second = await memberIds(groups[1].id);
      expect(first, hasLength(11));
      expect(second, hasLength(11));
      expect({...first, ...second}, hasLength(22));
      expect(await practice.openGroups(), hasLength(2));
    });

    test('a chosen size that is not 5, 10 or 15 (or All N above 15) is '
        'refused', () async {
      await addMistakes('prep', 15);
      for (final count in [0, 4, 7, 12]) {
        expect(
          () => practice.makeSuggestedGroups(
            language: 'spanish',
            stage: 1,
            count: count,
            oneKind: true,
            subcategory: PracticeSubcategory.prepositions,
          ),
          refused,
        );
      }
      expect(await database.select(database.practiceGroups).get(), isEmpty);
    });

    // G6, changed 5 December 2026: 5, 10 and 15 are the most a group
    // holds. The group holds the chosen size or the number waiting,
    // whichever is smaller.
    for (final (waiting, chosen, held) in [
      (3, 5, 3),
      (7, 10, 7),
      (12, 15, 12),
      (12, 5, 5),
      (1, 5, 1),
    ]) {
      test(
        '$waiting waiting with $chosen chosen make a group of $held',
        () async {
          await addMistakes('prep', waiting);
          final groups = await practice.makeSuggestedGroups(
            language: 'spanish',
            stage: 1,
            count: chosen,
            oneKind: true,
            subcategory: PracticeSubcategory.prepositions,
          );
          expect(groups, hasLength(1));
          expect(await memberIds(groups.single.id), hasLength(held));
          final left = await practice.waitingMistakes(
            language: 'spanish',
            stage: 1,
          );
          expect(left, hasLength(waiting - held));
        },
      );
    }

    test(
      'a mixed group with fewer waiting than chosen holds them all',
      () async {
        await addMistakes('prep', 2);
        await addMistakes(
          'acc',
          2,
          category: PracticeCategory.spelling,
          subcategory: PracticeSubcategory.writtenAccents,
        );
        final groups = await practice.makeSuggestedGroups(
          language: 'spanish',
          stage: 1,
          count: 10,
          oneKind: false,
        );
        expect(await memberIds(groups.single.id), hasLength(4));
      },
    );

    test('with no mistakes waiting, nothing is stored', () async {
      await expectLater(
        practice.makeSuggestedGroups(
          language: 'spanish',
          stage: 1,
          count: 5,
          oneKind: true,
          subcategory: PracticeSubcategory.prepositions,
        ),
        refused,
      );
      expect(await database.select(database.practiceGroups).get(), isEmpty);
    });

    test('All N above 15 still needs that many waiting', () async {
      await addMistakes('prep', 16);
      await expectLater(
        practice.makeSuggestedGroups(
          language: 'spanish',
          stage: 1,
          count: 17,
          oneKind: true,
          subcategory: PracticeSubcategory.prepositions,
        ),
        refused,
      );
      expect(await database.select(database.practiceGroups).get(), isEmpty);
    });

    test('a mistake already in a group, at another stage, retired or in '
        'another language is not suggested', () async {
      final ids = await addMistakes('prep', 6);
      await addMistake('later', ladderStage: 3);
      await addMistake('done', ladderStage: retiredRank);
      await addMistake('other', language: 'portuguese');
      await handPicked(ids.take(5).toList());

      final waiting = await practice.waitingMistakes(
        language: 'spanish',
        stage: 1,
      );
      expect(waiting.map((item) => item.id), ['prep6']);
      final any = await practice.waitingMistakes(language: 'spanish');
      expect(any.map((item) => item.id), ['prep6', 'later']);
    });
  });

  group('making hand-picked groups', () {
    test('the group is kept as picked, in the order picked', () async {
      await addMistakes('prep', 3);
      await addMistakes(
        'acc',
        3,
        category: PracticeCategory.spelling,
        subcategory: PracticeSubcategory.writtenAccents,
      );
      final picked = ['acc3', 'prep1', 'acc1', 'prep3', 'prep2'];

      final group = await handPicked(picked);

      expect(group.kind, PracticeGroupKind.handPicked);
      expect(group.category, '');
      expect(group.subcategory, isNull);
      expect(group.stage, 1);
      expect(await memberIds(group.id), picked);
    });

    test('22 picked mistakes are split 11 and 11 in the order '
        'picked', () async {
      final ids = (await addMistakes('prep', 22)).reversed.toList();
      final groups = await practice.makeHandPickedGroups(
        language: 'spanish',
        itemIds: ids,
      );
      expect(groups, hasLength(2));
      expect(await memberIds(groups[0].id), ids.sublist(0, 11));
      expect(await memberIds(groups[1].id), ids.sublist(11));
      expect(
        groups.every((g) => g.kind == PracticeGroupKind.handPicked),
        isTrue,
      );
    });

    test('any pick from 1 to 15 makes one group', () async {
      final ids = await addMistakes('prep', 15);
      for (final count in [1, 7]) {
        final picked = count == 1 ? [ids.first] : ids.sublist(1, 8);
        final groups = await practice.makeHandPickedGroups(
          language: 'spanish',
          itemIds: picked,
        );
        expect(groups, hasLength(1));
        expect(await memberIds(groups.single.id), picked);
      }
    });

    test('an empty pick is refused', () async {
      expect(
        () => practice.makeHandPickedGroups(language: 'spanish', itemIds: []),
        refused,
      );
    });

    test('a mistake already in a group cannot be picked again', () async {
      final ids = await addMistakes('prep', 9);
      await handPicked(ids.take(5).toList());
      await expectLater(
        practice.makeHandPickedGroups(
          language: 'spanish',
          itemIds: ids.sublist(4),
        ),
        refused,
      );
      expect(
        await database.select(database.practiceGroups).get(),
        hasLength(1),
      );
    });

    test('mistakes at different stages, unknown mistakes and the same '
        'mistake twice are refused', () async {
      final ids = await addMistakes('prep', 5);
      await addMistake('later', ladderStage: 2);
      await expectLater(
        practice.makeHandPickedGroups(
          language: 'spanish',
          itemIds: [...ids.take(4), 'later'],
        ),
        refused,
      );
      await expectLater(
        practice.makeHandPickedGroups(
          language: 'spanish',
          itemIds: [...ids.take(4), 'no-such-mistake'],
        ),
        refused,
      );
      expect(
        () => practice.makeHandPickedGroups(
          language: 'spanish',
          itemIds: [...ids.take(4), ids.first],
        ),
        refused,
      );
    });
  });

  group('a full pass', () {
    test('moves every mistake up a stage and stores when the next stage '
        'opens', () async {
      final ids = await addMistakes('prep', 5);
      final group = await handPicked(ids);

      final result = await playRound(group.id);

      expect(result.outcome, GuidedRoundOutcome.passed);
      expect(result.missedItemIds, isEmpty);
      expect(result.movedToRevisionItemIds, isEmpty);
      expect(result.unlocksAt, DateTime(2026, 12, 2, 18));
      final after = await groupRow(group.id);
      expect(after.stage, 2);
      expect(after.lastPassedAt, now);
      expect(after.unlocksAt, DateTime(2026, 12, 2, 18));
      expect(after.retriesAtStage, 0);
      expect(after.finished, isFalse);
      for (final id in ids) {
        final item = await mistake(id);
        expect(item.ladderStage, 2);
        expect(item.lockedStage, 0);
        expect(item.retired, isFalse);
      }
    });

    test('opens each next stage after its gap, 1, 2, 4, 7, 14 then 14 '
        'days, and the final round retires the mistakes', () async {
      final ids = await addMistakes('prep', 5);
      final group = await handPicked(ids);
      const gapDays = [1, 2, 4, 7, 14, 14];

      for (var stage = 1; stage <= 6; stage++) {
        final passedAt = now;
        final result = await playRound(group.id);
        final opens = passedAt.add(Duration(days: gapDays[stage - 1]));

        expect(result.outcome, GuidedRoundOutcome.passed);
        expect(result.unlocksAt, opens, reason: 'after stage $stage');
        final after = await groupRow(group.id);
        expect(after.stage, stage + 1);
        expect(after.unlocksAt, opens);
        expect(after.lastPassedAt, passedAt);
        expect((await mistake(ids.first)).ladderStage, stage + 1);

        // Until the gap has run the group is waiting, not open.
        expect(await practice.openGroups(), isEmpty);
        expect(await practice.nextUnlockTime(), opens);
        await expectLater(playRound(group.id), refused);
        now = opens.subtract(const Duration(seconds: 1));
        expect(await practice.openGroups(), isEmpty);
        await expectLater(playRound(group.id), refused);

        // At the stored time it is open again.
        now = opens;
        expect((await practice.openGroups()).single.group.id, group.id);
        expect(await practice.nextUnlockTime(), isNull);
      }

      // The final round.
      expect((await groupRow(group.id)).stage, finalRoundRank);
      final last = await playRound(group.id);
      expect(last.outcome, GuidedRoundOutcome.passed);
      expect(last.finishedLadder, isTrue);
      expect(last.unlocksAt, isNull);
      final finished = await groupRow(group.id);
      expect(finished.finished, isTrue);
      expect(finished.unlocksAt, isNull);
      expect(finished.lastPassedAt, now);
      for (final id in ids) {
        final item = await mistake(id);
        expect(item.retired, isTrue);
        expect(item.ladderStage, retiredRank);
        expect(item.changedAt, now);
      }
      expect(await practice.openGroups(), isEmpty);
      expect(await practice.nextUnlockTime(), isNull);
      await expectLater(playRound(group.id), refused);
    });

    test('clears a lock the pass wins back, as the ladder says', () async {
      final ids = [for (var i = 1; i <= 5; i++) 'locked$i'];
      for (final id in ids) {
        await addMistake(id, ladderStage: 2, lockedStage: 3);
      }
      final group = await handPicked(ids);
      expect(group.stage, 2);

      await playRound(group.id);

      final item = await mistake(ids.first);
      expect(item.ladderStage, 3);
      expect(item.lockedStage, 0);
    });

    test('stamps every changed row with the time of the pass', () async {
      final ids = await addMistakes('prep', 5);
      final group = await handPicked(ids);
      now = DateTime(2026, 12, 3, 9, 30);

      await playRound(group.id);

      expect((await groupRow(group.id)).changedAt, now);
      for (final id in ids) {
        expect((await mistake(id)).changedAt, now);
      }
    });
  });

  group('a round with misses', () {
    test('does not pass, moves nothing, and the retry holds only the '
        'missed ones', () async {
      final ids = await addMistakes('prep', 5);
      final group = await handPicked(ids);
      expect(await roundIds(group.id), ids);

      now = DateTime(2026, 12, 1, 19);
      final result = await playRound(group.id, wrong: {'prep2', 'prep4'});

      expect(result.outcome, GuidedRoundOutcome.retry);
      expect(result.missedItemIds, ['prep2', 'prep4']);
      expect(result.movedToRevisionItemIds, isEmpty);
      expect(result.unlocksAt, isNull);
      expect(await roundIds(group.id), ['prep2', 'prep4']);
      final after = await groupRow(group.id);
      expect(after.stage, 1);
      expect(after.unlocksAt, isNull);
      expect(after.lastPassedAt, isNull);
      expect(after.retriesAtStage, 0);
      expect(after.changedAt, now);
      for (final id in ids) {
        final item = await mistake(id);
        expect(item.ladderStage, 0);
        expect(item.lockedStage, 0);
      }
      final summary = (await practice.openGroups()).single;
      expect(summary.size, 5);
      expect(summary.toRetry, 2);

      // The marks on the missed ones carry the time of the round.
      final members = await (database.select(
        database.practiceGroupItems,
      )..where((t) => t.groupId.equals(group.id))).get();
      for (final member in members) {
        final missed = member.itemId == 'prep2' || member.itemId == 'prep4';
        expect(member.missedLastRound, missed);
        expect(member.failedRetries, 0);
        if (missed) expect(member.changedAt, now);
      }
    });

    test('a retry must report only the missed ones', () async {
      final ids = await addMistakes('prep', 5);
      final group = await handPicked(ids);
      await playRound(group.id, wrong: {'prep2'});

      await expectLater(
        practice.finishRound(
          groupId: group.id,
          rightByItem: {for (final id in ids) id: true},
        ),
        throwsArgumentError,
      );
      expect((await groupRow(group.id)).stage, 1);
    });

    test('passes once the retry is all right, and every mistake moves '
        'up, not only the retried ones', () async {
      final ids = await addMistakes('prep', 5);
      final group = await handPicked(ids);
      await playRound(group.id, wrong: {'prep2', 'prep4'});

      final first = await playRound(group.id, wrong: {'prep4'});
      expect(first.outcome, GuidedRoundOutcome.retry);
      expect(first.missedItemIds, ['prep4']);
      expect(await roundIds(group.id), ['prep4']);
      expect((await groupRow(group.id)).retriesAtStage, 1);

      final second = await playRound(group.id);
      expect(second.outcome, GuidedRoundOutcome.passed);
      expect(second.unlocksAt, now.add(const Duration(days: 1)));
      final after = await groupRow(group.id);
      expect(after.stage, 2);
      expect(after.retriesAtStage, 0);
      for (final id in ids) {
        expect((await mistake(id)).ladderStage, 2);
      }
      expect(await memberIds(group.id), ids);

      // The next stage starts with a full round again.
      now = after.unlocksAt!;
      expect(await roundIds(group.id), ids);
    });

    test('a wrong answer at a later stage does not drop the mistake back '
        'or lock a stage', () async {
      final ids = await addMistakes('late', 5, ladderStage: 3);
      final group = await handPicked(ids);

      await playRound(group.id, wrong: {'late1'});

      final item = await mistake('late1');
      expect(item.ladderStage, 3);
      expect(item.lockedStage, 0);
    });
  });

  group('the revision group', () {
    test('a mistake still wrong after two retries can leave its group for '
        'the revision group of its stage, without changing stage', () async {
      final ids = await addMistakes('late', 5, ladderStage: 3);
      final group = await handPicked(ids);

      final full = await playRound(group.id, wrong: {'late2', 'late5'});
      expect(full.outcome, GuidedRoundOutcome.retry);
      final first = await playRound(group.id, wrong: {'late2'});
      expect(first.outcome, GuidedRoundOutcome.retry);
      expect(first.readyToMoveItemIds, isEmpty);
      expect(await practice.revisionGroups(), isEmpty);

      now = DateTime(2026, 12, 1, 20);
      final third = await playRound(group.id, wrong: {'late2'});
      // Nothing moves until the learner says yes.
      expect(third.outcome, GuidedRoundOutcome.retry);
      expect(third.readyToMoveItemIds, ['late2']);
      expect(third.movedToRevisionItemIds, isEmpty);
      expect(await practice.revisionGroups(), isEmpty);
      expect(await memberIds(group.id), hasLength(5));

      final second = await practice.moveToRevision(
        groupId: group.id,
        itemIds: ['late2'],
      );

      // The stuck mistake has gone, so the rest of the group passes.
      expect(second.movedToRevisionItemIds, ['late2']);
      expect(second.missedItemIds, isEmpty);
      expect(second.outcome, GuidedRoundOutcome.passed);
      expect(await memberIds(group.id), ['late1', 'late3', 'late4', 'late5']);
      expect((await groupRow(group.id)).stage, 4);
      expect((await mistake('late1')).ladderStage, 4);

      final stuck = await mistake('late2');
      expect(stuck.ladderStage, 3);
      expect(stuck.lockedStage, 0);
      expect(stuck.retired, isFalse);

      final revision = (await practice.revisionGroups()).single;
      expect(revision.stage, 3);
      expect(revision.count, 1);
      expect(revision.isPlayable, isFalse);
      expect(revision.group.isRevision, isTrue);
      expect(revision.group.language, 'spanish');
      expect(revision.group.changedAt, now);
      expect(await memberIds(revision.group.id), ['late2']);
      final place = await (database.select(
        database.practiceGroupItems,
      )..where((t) => t.itemId.equals('late2'))).getSingle();
      expect(place.missedLastRound, isFalse);
      expect(place.failedRetries, 0);
      expect(place.changedAt, now);
    });

    test('the group does not pass while a mistake is still missed and '
        'has retries left', () async {
      final group = await handPicked(await addMistakes('z', 5));
      await playRound(group.id, wrong: {'z1'});
      final result = await playRound(group.id, wrong: {'z1'});

      // One failed retry: z1 stays, and the group waits for it.
      expect(result.outcome, GuidedRoundOutcome.retry);
      expect(result.readyToMoveItemIds, isEmpty);
      final waiting = await groupRow(group.id);
      expect(waiting.stage, 1);
      expect(waiting.retriesAtStage, 1);
      expect(waiting.unlocksAt, isNull);
      expect(await roundIds(group.id), ['z1']);
      expect((await mistake('z2')).ladderStage, 0);
      expect(await practice.revisionGroups(), isEmpty);
    });

    test('one mistake leaves while another, missed later, keeps the group '
        'waiting', () async {
      final group = await handPicked(await addMistakes('w', 5));
      await playRound(group.id, wrong: {'w1', 'w2'});
      await playRound(group.id, wrong: {'w1', 'w2'});
      await playRound(group.id, wrong: {'w1'});
      await practice.moveToRevision(groupId: group.id, itemIds: ['w1']);
      // Both failed the first retry; w1 failed the second and has left,
      // w2 was right in it, so the group has passed without w1.
      expect(await memberIds(group.id), ['w2', 'w3', 'w4', 'w5']);
      expect((await groupRow(group.id)).stage, 2);
      expect((await practice.revisionGroups()).single.count, 1);
    });

    test('a group whose mistakes all leave has nothing more to '
        'play', () async {
      final ids = await addMistakes('prep', 5);
      final group = await handPicked(ids);

      final result = await failAndMove(group.id, ids.toSet());

      expect(result.outcome, GuidedRoundOutcome.emptied);
      expect(result.movedToRevisionItemIds, ids);
      expect((await groupRow(group.id)).finished, isTrue);
      expect(await practice.openGroups(), isEmpty);
      for (final id in ids) {
        expect((await mistake(id)).ladderStage, 0);
      }
    });

    test('is not playable at 4 and is playable at 5', () async {
      final ids = await addMistakes('prep', 5);
      final group = await handPicked(ids);
      await failAndMove(group.id, ids.take(4).toSet());

      final atFour = (await practice.revisionGroups()).single;
      expect(atFour.count, 4);
      expect(atFour.isPlayable, isFalse);
      await expectLater(
        practice.finishRound(
          groupId: atFour.group.id,
          rightByItem: {for (final id in ids.take(4)) id: true},
        ),
        refused,
      );

      final more = await addMistakes('art', 5);
      final second = await handPicked(more);
      await failAndMove(second.id, {'art1'});

      final atFive = (await practice.revisionGroups()).single;
      expect(atFive.group.id, atFour.group.id);
      expect(atFive.stage, 1);
      expect(atFive.count, 5);
      expect(atFive.isPlayable, isTrue);
      expect(await roundIds(atFive.group.id), [
        'prep1',
        'prep2',
        'prep3',
        'prep4',
        'art1',
      ]);
    });

    test('is kept apart for each stage', () async {
      final early = await addMistakes('early', 5);
      final late = await addMistakes('late', 5, ladderStage: 3);
      await failAndMove((await handPicked(early)).id, {'early1'});
      await failAndMove((await handPicked(late)).id, {'late1', 'late2'});

      final revisions = await practice.revisionGroups();
      expect(revisions.map((r) => r.stage), [1, 3]);
      expect(revisions.map((r) => r.count), [1, 2]);
    });

    test('once playable it plays, retries and passes like any '
        'group', () async {
      final ids = await addMistakes('prep', 5);
      await failAndMove((await handPicked(ids)).id, ids.toSet());
      final revision = (await practice.revisionGroups()).single;
      expect(revision.isPlayable, isTrue);
      // Mistakes waiting in a revision group are not offered for a new
      // group.
      expect(await practice.waitingMistakes(language: 'spanish'), isEmpty);

      final missed = await playRound(revision.group.id, wrong: {'prep3'});
      expect(missed.outcome, GuidedRoundOutcome.retry);
      expect(await roundIds(revision.group.id), ['prep3']);

      now = DateTime(2026, 12, 5, 10);
      final passed = await playRound(revision.group.id);
      expect(passed.outcome, GuidedRoundOutcome.passed);
      expect(passed.unlocksAt, DateTime(2026, 12, 6, 10));
      for (final id in ids) {
        expect((await mistake(id)).ladderStage, 2);
      }

      // From here it is an ordinary group at stage 2, waiting for its gap.
      final after = await groupRow(revision.group.id);
      expect(after.stage, 2);
      expect(after.isRevision, isFalse);
      expect(after.unlocksAt, DateTime(2026, 12, 6, 10));
      expect(await practice.revisionGroups(), isEmpty);
      expect((await practice.waitingGroups()).single.group.id, after.id);
      now = DateTime(2026, 12, 6, 10);
      expect((await practice.openGroups()).single.group.id, after.id);
      final next = await playRound(after.id);
      expect(next.outcome, GuidedRoundOutcome.passed);
      expect((await groupRow(after.id)).stage, 3);
    });

    test('a mistake stuck again inside a revision group stays in it, and '
        'the group passes only when every answer is right', () async {
      final ids = await addMistakes('prep', 5);
      await failAndMove((await handPicked(ids)).id, ids.toSet());
      final revision = (await practice.revisionGroups()).single;

      final result = await failThreeTimes(revision.group.id, {'prep1'});

      expect(result.outcome, GuidedRoundOutcome.retry);
      expect(result.readyToMoveItemIds, isEmpty);
      await expectLater(
        practice.moveToRevision(groupId: revision.group.id, itemIds: ['prep1']),
        refused,
      );
      expect(await memberIds(revision.group.id), ids);
      expect(await roundIds(revision.group.id), ['prep1']);
      expect((await mistake('prep1')).ladderStage, 0);
      expect(
        (await playRound(revision.group.id)).outcome,
        GuidedRoundOutcome.passed,
      );
    });

    test('saying no keeps the mistake in its group: it is offered again '
        'after each wrong answer, and the group passes once it is '
        'right', () async {
      final group = await handPicked(await addMistakes('no', 5));
      final third = await failThreeTimes(group.id, {'no1'});
      expect(third.readyToMoveItemIds, ['no1']);

      // The learner said no, so nothing was moved.
      final fourth = await playRound(group.id, wrong: {'no1'});
      expect(fourth.outcome, GuidedRoundOutcome.retry);
      expect(fourth.readyToMoveItemIds, ['no1']);
      expect(await memberIds(group.id), hasLength(5));
      expect(await practice.revisionGroups(), isEmpty);

      final right = await playRound(group.id);
      expect(right.outcome, GuidedRoundOutcome.passed);
      expect(await memberIds(group.id), hasLength(5));
      expect((await groupRow(group.id)).stage, 2);
    });

    test('only a mistake wrong three times in a row can be moved', () async {
      final group = await handPicked(await addMistakes('ref', 5));
      await playRound(group.id, wrong: {'ref1', 'ref2'});
      await playRound(group.id, wrong: {'ref1', 'ref2'});
      final third = await playRound(group.id, wrong: {'ref1'});
      expect(third.readyToMoveItemIds, ['ref1']);

      // ref2 was right in the last round, ref3 was never wrong.
      for (final ids in [
        ['ref2'],
        ['ref3'],
        ['ref1', 'ref2'],
        <String>[],
      ]) {
        await expectLater(
          practice.moveToRevision(groupId: group.id, itemIds: ids),
          refused,
        );
      }
      expect(await memberIds(group.id), hasLength(5));
      expect(await practice.revisionGroups(), isEmpty);
    });

    test('a mistake that arrives during a retry has to be answered before '
        'the group passes', () async {
      final ids = await addMistakes('prep', 5);
      await failAndMove((await handPicked(ids)).id, ids.toSet());
      final revision = (await practice.revisionGroups()).single;
      await playRound(revision.group.id, wrong: {'prep1'});

      final more = await addMistakes('art', 5);
      await failAndMove((await handPicked(more)).id, {'art1'});

      expect(await roundIds(revision.group.id), ['prep1', 'art1']);
      final result = await playRound(revision.group.id);
      expect(result.outcome, GuidedRoundOutcome.passed);
      expect((await mistake('art1')).ladderStage, 2);
    });

    test('after it has passed, the next stuck mistakes start a new '
        'revision group for the stage', () async {
      final ids = await addMistakes('prep', 5);
      await failAndMove((await handPicked(ids)).id, ids.toSet());
      final first = (await practice.revisionGroups()).single;
      await playRound(first.group.id);

      final more = await addMistakes('art', 5);
      await failAndMove((await handPicked(more)).id, {'art1'});

      final second = (await practice.revisionGroups()).single;
      expect(second.group.id, isNot(first.group.id));
      expect(second.stage, 1);
      expect(second.count, 1);
    });
  });

  group('what the Learn screens ask', () {
    test('open groups, waiting groups and the next unlock time', () async {
      final a = await handPicked(await addMistakes('a', 5));
      final b = await handPicked(await addMistakes('b', 5, ladderStage: 2));
      final c = await handPicked(await addMistakes('c', 10));
      expect(await practice.nextUnlockTime(), isNull);

      // b passes stage 2 (2 days) and then a passes stage 1 (1 day).
      await playRound(b.id);
      now = DateTime(2026, 12, 1, 20);
      await playRound(a.id);

      final open = await practice.openGroups(language: 'spanish');
      expect(open.map((s) => s.group.id), [c.id]);
      expect(open.single.size, 10);
      expect(open.single.isOpen, isTrue);
      expect(open.single.unlocksAt, isNull);

      final waiting = await practice.waitingGroups(language: 'spanish');
      expect(waiting.map((s) => s.group.id), [a.id, b.id]);
      expect(waiting.map((s) => s.unlocksAt), [
        DateTime(2026, 12, 2, 20),
        DateTime(2026, 12, 3, 18),
      ]);
      expect(waiting.map((s) => s.group.stage), [2, 3]);
      expect(await practice.nextUnlockTime(), DateTime(2026, 12, 2, 20));
      expect(await practice.guidedGroups(), hasLength(3));

      now = DateTime(2026, 12, 2, 20);
      expect((await practice.openGroups()).map((s) => s.group.id).toSet(), {
        a.id,
        c.id,
      });
      expect(await practice.nextUnlockTime(), DateTime(2026, 12, 3, 18));

      expect(await practice.openGroups(language: 'portuguese'), isEmpty);
      expect(await practice.nextUnlockTime(language: 'portuguese'), isNull);
    });

    test('a group whose mistakes have all been removed is not '
        'shown', () async {
      final ids = await addMistakes('prep', 5);
      await handPicked(ids);
      await database.delete(database.practiceItems).go();
      expect(await practice.guidedGroups(), isEmpty);
      expect(await practice.revisionGroups(), isEmpty);
    });
  });

  group('attempts', () {
    test('every Guided answer is stored as an attempt at the group\'s '
        'stage', () async {
      final ids = await addMistakes('prep', 5, ladderStage: 2);
      final group = await handPicked(ids);
      await database
          .into(database.practiceQuestions)
          .insert(
            PracticeQuestionsCompanion.insert(
              id: const Value('q-1'),
              itemId: 'prep1',
              game: 'fill_gap',
              stage: 2,
              body: '{}',
            ),
          );

      final right = await practice.recordGuidedAnswer(
        groupId: group.id,
        itemId: 'prep1',
        questionId: 'q-1',
        game: GameType.fillGap,
        answer: 'en',
        correct: true,
      );
      now = DateTime(2026, 12, 1, 18, 5);
      await practice.recordGuidedAnswer(
        groupId: group.id,
        itemId: 'prep2',
        game: GameType.fillGap,
        answer: 'de',
        correct: false,
      );

      expect(right.mode, PracticeMode.guided);
      expect(right.groupId, group.id);
      expect(right.questionId, 'q-1');
      expect(right.game, 'fill_gap');
      expect(right.stage, 2);
      expect(right.answer, 'en');
      expect(right.correct, isTrue);
      expect(right.answeredAt, DateTime(2026, 12, 1, 18));
      expect(right.changedAt, DateTime(2026, 12, 1, 18));
      final attempts = await (database.select(
        database.practiceAttempts,
      )..orderBy([(t) => OrderingTerm(expression: t.answeredAt)])).get();
      expect(attempts, hasLength(2));
      expect(attempts[1].itemId, 'prep2');
      expect(attempts[1].correct, isFalse);
      expect(attempts[1].answeredAt, now);

      // Storing answers alone moves nothing: the round has to be finished.
      expect((await groupRow(group.id)).stage, 2);
      expect((await mistake('prep1')).ladderStage, 2);
    });

    test('an answer for a mistake outside the group is refused', () async {
      final group = await handPicked(await addMistakes('prep', 5));
      await addMistake('outside');
      await expectLater(
        practice.recordGuidedAnswer(
          groupId: group.id,
          itemId: 'outside',
          game: GameType.repair,
          correct: true,
        ),
        refused,
      );
      await expectLater(
        practice.recordGuidedAnswer(
          groupId: 'no-such-group',
          itemId: 'prep1',
          game: GameType.repair,
          correct: true,
        ),
        refused,
      );
      expect(await database.select(database.practiceAttempts).get(), isEmpty);
    });
  });

  group('Free play', () {
    test('records attempts and changes no stage, lock or group', () async {
      final ids = await addMistakes('prep', 5);
      await addMistake('locked', ladderStage: 2, lockedStage: 3);
      await addMistake('loose', ladderStage: 4);
      final group = await handPicked(ids);
      await playRound(group.id, wrong: {'prep2'});

      Future<List<Object>> everythingButAttempts() async => [
        ...await (database.select(
          database.practiceItems,
        )..orderBy([(t) => OrderingTerm(expression: t.id)])).get(),
        ...await (database.select(
          database.practiceGroups,
        )..orderBy([(t) => OrderingTerm(expression: t.id)])).get(),
        ...await (database.select(
          database.practiceGroupItems,
        )..orderBy([(t) => OrderingTerm(expression: t.id)])).get(),
      ];
      final before = await everythingButAttempts();

      now = DateTime(2026, 12, 9, 8);
      // Right and wrong answers, for mistakes in a group and outside one,
      // at their own stage and at others.
      for (final id in [...ids, 'locked', 'loose']) {
        for (final correct in [true, false, true]) {
          await practice.recordFreeAnswer(
            itemId: id,
            game: GameType.chooseCorrection,
            answer: correct ? 'en' : 'de',
            correct: correct,
          );
        }
      }
      final later = await practice.recordFreeAnswer(
        itemId: 'loose',
        game: GameType.order,
        stage: consolidationRank,
        correct: true,
      );

      // Drift's rows compare field by field, changed-at time included.
      expect(await everythingButAttempts(), before);

      final attempts = await database.select(database.practiceAttempts).get();
      expect(attempts, hasLength(7 * 3 + 1));
      expect(attempts.every((a) => a.mode == PracticeMode.free), isTrue);
      expect(attempts.every((a) => a.groupId == null), isTrue);
      expect(attempts.every((a) => a.answeredAt == now), isTrue);
      expect(attempts.where((a) => !a.correct), hasLength(7));
      expect(
        attempts.where((a) => a.itemId == 'locked').map((a) => a.stage).toSet(),
        {2},
      );
      expect(
        attempts.where((a) => a.itemId == 'prep1').map((a) => a.stage).toSet(),
        {1},
      );
      expect(later.stage, consolidationRank);
      expect(later.game, 'order');

      // The Guided retry is exactly where it was.
      expect(await roundIds(group.id), ['prep2']);
      expect(await practice.revisionGroups(), isEmpty);
    });

    test('an answer for an unknown mistake is refused', () async {
      await expectLater(
        practice.recordFreeAnswer(
          itemId: 'no-such-mistake',
          game: GameType.repair,
          correct: true,
        ),
        refused,
      );
    });
  });
}
