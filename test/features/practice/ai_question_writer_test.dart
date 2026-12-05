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
  final r = jsonDecode(request) as Map<String, dynamic>;
  final correct = r['spot_error_sentence_must_be'] == 'already correct';
  return jsonEncode({
    'choose_wrong_options': ['xxuno', 'xxdos'],
    'focus': focus ?? 'Look at this part',
    'hint': hint ?? 'Think about what fits here.',
    'fill_gap_options': {
      'sentence': 'Nunca ___ nada nuevo.',
      'answer': 'zzuno',
      'wrong_options': ['zzdos', 'zztres'],
    },
    'fill_gap_typed': {'sentence': 'Otra frase ___ aquí.', 'answer': 'qquno'},
    'spot_error': {
      'sentence': correct ? 'Una frase nueva.' : 'Una frase nuevo.',
      'corrected': 'Una frase nueva.',
    },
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
      expect(choose.options!.toSet(), {'en', 'xxuno', 'xxdos'});
      expect(choose.answers, ['en']);
      expect(choose.focus, 'Look at this part');
      expect(choose.rule, 'the rule');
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
      expect(ai.requests, hasLength(2));
    });

    test('a question that fails its check twice is left out; the rest '
        'are kept', () async {
      await addPreviewGroup(database);
      String ownWording(String request) {
        final json = jsonDecode(goodReply(request)) as Map<String, dynamic>;
        json['choose_wrong_options'] = ['en', 'xxdos'];
        return jsonEncode(json);
      }

      final ai = FakeAi([ownWording]);
      final written = (await writerFor(ai).write(await item('P1')))!;
      expect(ai.requests, hasLength(2));
      expect(
        [for (final q in written) q['id']],
        ['P1-s2', 'P1-s3', 'P1-s4', 'P1-s5'],
      );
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
        stageOne.every((q) => q.hasMarks && q.options!.length == 3),
        isTrue,
      );
      expect(all.any((q) => q.game == GameType.order), isTrue);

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
