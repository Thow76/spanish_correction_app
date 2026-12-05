// Offline tests for the games' questions written by the AI (build step
// L.8b). The AI is a stand-in: no call leaves the test.
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/corrections/data/openai_chat_completions_client.dart';
import 'package:spanish_correction_app/features/practice/application/ai_question_writer.dart';
import 'package:spanish_correction_app/features/practice/application/games_preview.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/data/practice_question_store.dart';
import 'package:spanish_correction_app/features/practice/domain/ai_questions.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_parser.dart';

import 'games_preview_test_support.dart';

/// A reply that keeps every rule for any mistake, built from the request.
String goodReply(String request, {String? focus, String? hint}) {
  return jsonEncode({
    'wrong_options': ['xxuno', 'xxdos', 'xxtres'],
    'focus': focus ?? 'Look at this part',
    'hint': hint ?? 'Think about what fits here.',
    'english_word': '',
    'match_pair': {'has_pair': false, 'left': '', 'right': ''},
    'rule': 'the rule',
    'meaning': 'what it means',
  });
}

/// A stand-in for the AI service that answers with [replies] in turn (the
/// last one again when they run out) and keeps every request.
class FakeAi {
  FakeAi(this.replies);

  final List<String Function(String request)> replies;
  final List<String> requests = [];
  final List<Duration> timeouts = [];
  bool fails = false;

  Future<String> call({
    required String model,
    required String systemPrompt,
    required List<ChatCompletionsMessage> messages,
    String stageLabel = '',
    Map<String, Object?>? responseFormat,
    Duration responseTimeout = const Duration(seconds: 30),
  }) async {
    if (fails) throw const ChatCompletionsException('offline');
    final request = messages.single.content;
    requests.add(request);
    timeouts.add(responseTimeout);
    final reply = replies[min(requests.length - 1, replies.length - 1)];
    return reply(request);
  }
}

void main() {
  late PracticeDatabase database;

  setUp(() => database = previewDatabase());
  tearDown(() => database.close());

  Future<PracticeItem> item(String id) => (database.select(
    database.practiceItems,
  )..where((t) => t.id.equals(id))).getSingle();

  AiQuestionWriter writerFor(FakeAi ai) =>
      AiQuestionWriter(call: ai.call, model: 'gpt-5.5', random: Random(2));

  group('writing one mistake', () {
    test('stage 1 is his sentence with the error in bold and three '
        'options; every stage 1 to 5 is written', () async {
      await addPreviewGroup(database);
      final ai = FakeAi([goodReply]);
      final written = (await writerFor(ai).write(await item('P2')))!;

      expect(written, hasLength(5));
      final questions = [for (final q in written) questionFromJson(q)];
      expect([for (final q in questions) q.stage.number], [1, 2, 3, 4, 5]);
      final choose = questions.first;
      expect(choose.game, GameType.chooseCorrection);
      expect(choose.prompt, 'Pienso **de** ti.');
      expect(choose.prompt, isNot(contains('___')));
      expect(choose.options!.toSet(), {'en', 'xxuno', 'xxdos', 'xxtres'});
      expect(choose.answers, ['en']);
      expect(choose.focus, 'Look at this part');
      expect(choose.rule, 'the rule');

      // Every stage is on his own sentence: the same mistake all the way.
      final fill = questions[1];
      expect(fill.prompt, 'Pienso ___ ti.');
      expect(fill.answers, ['en']);
      expect(fill.options!.toSet(), {'en', 'xxuno', 'xxdos', 'xxtres'});
      expect(questions[2].prompt, 'Pienso **de** ti.');
      expect(questions[3].prompt, 'Pienso ___ ti.');
      expect(questions[3].options, isNull);
      expect(questions[3].answers, ['en']);
      expect(questions[4].prompt, anyOf('Pienso de ti.', 'Pienso en ti.'));
      expect(questions[4].answers, ['Pienso en ti.']);
      expect(written.every((q) => q[writtenByKey] == writtenByAi), isTrue);
      expect(ai.timeouts.single, questionWriterTimeout);

      final request = jsonDecode(ai.requests.single) as Map;
      expect(request['bold_words_as_written'], 'de');
      expect(request['bold_words_corrected'], 'en');
    });

    test('a mistake in two words gets a stage 1 question too', () async {
      await addPreviewGroup(database);
      final written = (await writerFor(
        FakeAi([goodReply]),
      ).write(await item('P5')))!;
      final choose = questionFromJson(written.first);
      expect(choose.game, GameType.chooseCorrection);
      expect(choose.answers.single, contains('que'));
      expect(choose.missingWord, isTrue);
    });

    test('an unreadable reply is asked for once more', () async {
      await addPreviewGroup(database);
      final ai = FakeAi([(_) => 'not json', goodReply]);
      final written = await writerFor(ai).write(await item('P1'));
      expect(ai.requests, hasLength(2));
      expect(written, hasLength(5));
    });

    test('two unreadable replies write nothing', () async {
      await addPreviewGroup(database);
      final ai = FakeAi([(_) => 'not json']);
      expect(await writerFor(ai).write(await item('P1')), isNull);
      expect(ai.requests, hasLength(maxAttempts));
    });

    test('his own wording or the right answer among the options is taken '
        'out by the code, and the question is kept', () async {
      await addPreviewGroup(database);
      String slips(String request) {
        final json = jsonDecode(goodReply(request)) as Map<String, dynamic>;
        json['wrong_options'] = ['en', 'A', 'xxuno', 'xxdos', 'xxuno'];
        return jsonEncode(json);
      }

      final ai = FakeAi([slips]);
      // P1: "Voy en la playa." corrected to "Voy a la playa."
      final written = (await writerFor(ai).write(await item('P1')))!;
      expect(ai.requests, hasLength(1));
      expect(written, hasLength(5));
      final choose = questionFromJson(written.first);
      expect(choose.options!.toSet(), {'a', 'xxuno', 'xxdos'});
    });

    test('too few usable options are asked for again, and the question '
        'is kept if it still fails', () async {
      await addPreviewGroup(database);
      String oneOption(String request) {
        final json = jsonDecode(goodReply(request)) as Map<String, dynamic>;
        json['wrong_options'] = ['xxuno'];
        return jsonEncode(json);
      }

      final ai = FakeAi([oneOption]);
      final written = (await writerFor(ai).write(await item('P1')))!;
      expect(ai.requests, hasLength(maxAttempts));
      expect(written, hasLength(5));

      final second = FakeAi([oneOption, goodReply]);
      await writerFor(second).write(await item('P1'));
      expect(second.requests, hasLength(2));
    });

    test('the typed gap shows no word in brackets; its hint is the English '
        'for the answer, or else the hint, and never the answer', () async {
      await addPreviewGroup(database);
      String withEnglish(String english) => jsonEncode(
        (jsonDecode(goodReply('')) as Map<String, dynamic>)
          ..['english_word'] = english,
      );
      // P3: "Soy cansado hoy." corrected to "Estoy cansado hoy."
      final written = (await writerFor(
        FakeAi([(_) => withEnglish('I am')]),
      ).write(await item('P3')))!;
      expect(written[3]['prompt'], '___ cansado hoy.');
      expect(written[3]['hint'], 'In English: I am');
      expect(written[1]['prompt'], '___ cansado hoy.');

      final same = (await writerFor(
        FakeAi([(_) => withEnglish('Estoy')]),
      ).write(await item('P3')))!;
      expect(same[3]['prompt'], '___ cansado hoy.');
      expect(same[3]['hint'], isNot(contains('Estoy')));
    });

    test('Spot the error is his own sentence: as he wrote it, or about '
        'one time in three already corrected', () async {
      await addPreviewGroup(database);
      final shown = <String>{};
      final writer = AiQuestionWriter(
        call: FakeAi([goodReply]).call,
        model: 'gpt-5.5',
        random: Random(5),
      );
      for (var i = 0; i < 30; i++) {
        final written = (await writer.write(await item('P1')))!;
        shown.add(written.last['prompt']! as String);
        expect(written.last['answers'], ['Voy a la playa.']);
      }
      expect(shown, {'Voy en la playa.', 'Voy a la playa.'});
    });

    test('a word that was only removed still gets a stage 1 question: '
        'the word before it is bold too', () {
      const mistake = PromptMistake(
        id: 'R',
        written: 'Me gusta mucho yo.',
        corrected: 'Me gusta mucho.',
        category: 'Grammar',
      );
      final part = codePartFor(mistake, random: Random(1)).part!;
      expect(part.chooseProblem, isNull);
      expect(part.choosePrompt, 'Me gusta **mucho yo**.');
      expect(part.boldCorrected, 'mucho');
    });

    test('a hint that gives the answer away is left off', () async {
      await addPreviewGroup(database);
      final ai = FakeAi([(r) => goodReply(r, hint: 'Use en with pienso.')]);
      final written = (await writerFor(ai).write(await item('P2')))!;
      expect(written, hasLength(5));
      expect(written.any((q) => q.containsKey('hint')), isFalse);
      expect(written.any((q) => q.containsKey('focus')), isFalse);
    });
  });

  group('the store', () {
    test('questions built by the old rules are written again by the AI, '
        'keeping ordering and translation from the rules', () async {
      final groupId = await addPreviewGroup(database);
      final ai = FakeAi([goodReply]);
      final store = PracticeQuestionStore(database, writer: writerFor(ai));

      expect(await store.hasAiQuestions('P1'), isFalse);
      expect(await store.buildMissing(), 5);
      expect(ai.requests, hasLength(5));
      for (final id in ['P1', 'P2', 'P3', 'P4', 'P5']) {
        expect(await store.hasAiQuestions(id), isTrue, reason: id);
      }

      final all = await previewQuestionsForGroup(database, groupId);
      final stageOne = questionsAtStage(all, LadderStage.one);
      expect(stageOne, hasLength(5));
      expect(
        stageOne.every((q) => q.hasMarks && q.options!.length == 4),
        isTrue,
      );
      expect(all.any((q) => q.game == GameType.order), isTrue);

      // Matching is made from the AI's pairs: the stand-in gave none.
      expect(all.any((q) => q.game == GameType.match), isFalse);

      // Done once: nothing more to write.
      expect(await store.buildMissing(), 0);
      expect(ai.requests, hasLength(5));
    });

    test('a failed call keeps what the mistake had, for next time', () async {
      await addPreviewGroup(database);
      final ai = FakeAi([goodReply])..fails = true;
      final store = PracticeQuestionStore(database, writer: writerFor(ai));
      final before = await store.questionsOf('P1');

      expect(await store.buildMissing(), 0);
      expect((await store.questionsOf('P1')).length, before.length);
      expect(await store.hasAiQuestions('P1'), isFalse);

      ai.fails = false;
      expect(await store.buildMissing(), 5);
    });

    test('the group and its mistakes keep their place', () async {
      final groupId = await addPreviewGroup(database);
      final before = await previewSnapshot(database);
      await PracticeQuestionStore(
        database,
        writer: writerFor(FakeAi([goodReply])),
      ).buildMissing();
      expect(await previewSnapshot(database), before);
      expect(await previewQuestionsForGroup(database, groupId), isNotEmpty);
    });
  });

  group('opening a group', () {
    test('old questions are never played: only mistakes the AI has '
        'written show, and writing them reports progress', () async {
      final groupId = await addPreviewGroup(database);
      final ai = FakeAi([goodReply]);
      final store = PracticeQuestionStore(database, writer: writerFor(ai));
      expect(identical(PracticeQuestionStore.of(database), store), isTrue);

      // Nothing written yet: nothing to play, not the old questions.
      expect(await previewQuestionsForGroup(database, groupId), isEmpty);

      final progress = <String>[];
      final failures = await store.ensureWritten(
        await previewItemIds(database, groupId),
        onProgress: (ready, total) => progress.add('$ready/$total'),
      );
      expect(failures, isEmpty);
      expect(progress.first, '0/5');
      expect(progress.last, '5/5');

      final all = await previewQuestionsForGroup(database, groupId);
      for (final stage in [
        LadderStage.one,
        LadderStage.two,
        LadderStage.three,
        LadderStage.four,
        LadderStage.five,
      ]) {
        expect(
          {for (final q in questionsAtStage(all, stage)) q.item},
          {'P1', 'P2', 'P3', 'P4', 'P5'},
          reason: '$stage',
        );
      }
    });

    test('a failed call is reported with its reason, and those mistakes '
        'are left out, not shown in the old form', () async {
      final groupId = await addPreviewGroup(database);
      final ai = FakeAi([goodReply])..fails = true;
      final store = PracticeQuestionStore(database, writer: writerFor(ai));
      final failures = await store.ensureWritten(
        await previewItemIds(database, groupId),
      );
      expect(failures, hasLength(5));
      expect(failures.values.first, contains('offline'));
      expect(await previewQuestionsForGroup(database, groupId), isEmpty);
    });

    test('one mistake is never written twice at once', () async {
      final groupId = await addPreviewGroup(database);
      final ai = FakeAi([goodReply]);
      final store = PracticeQuestionStore(database, writer: writerFor(ai));
      final ids = await previewItemIds(database, groupId);
      await Future.wait([store.buildMissing(), store.ensureWritten(ids)]);
      expect(ai.requests.length, lessThanOrEqualTo(8));
      expect(await store.ensureWritten(ids), isEmpty);
    });

    test('Matching is made from the pattern pairs the AI gave', () async {
      final groupId = await addPreviewGroup(database);
      var n = 0;
      String withPair(String request) {
        final json = jsonDecode(goodReply(request)) as Map<String, dynamic>;
        n++;
        json['match_pair'] = {
          'has_pair': true,
          'left': 'verbo$n',
          'right': 'prep$n',
        };
        return jsonEncode(json);
      }

      final store = PracticeQuestionStore(
        database,
        writer: writerFor(FakeAi([withPair])),
      );
      await store.ensureWritten(await previewItemIds(database, groupId));
      final all = await previewQuestionsForGroup(database, groupId);
      final match = all.last;
      expect(match.game, GameType.match);
      expect(match.pairs, hasLength(5));
      expect(match.pairs.first.left, startsWith('verbo'));
    });
  });

  group('kept questions', () {
    test('drop refused questions, strip a failed focus and hint, and mark '
        'the rest', () {
      final questions = [
        {'id': 'A-s1', 'focus': 'f', 'hint': 'h'},
        {'id': 'A-s2'},
        {'id': 'A-s3', 'focus': 'f', 'hint': 'h'},
      ];
      final kept = keptQuestions(questions, const [
        QuestionCheck('refused', stage: 's2'),
        QuestionCheck('long hint', effect: CheckEffect.dropsFocusAndHint),
        QuestionCheck('grammar word', effect: CheckEffect.noteOnly),
      ]);
      expect(kept, [
        {'id': 'A-s1', writtenByKey: writtenByAi},
        {'id': 'A-s3', writtenByKey: writtenByAi},
      ]);
      expect(keptQuestions(questions, const []), hasLength(3));
    });
  });
}
