// The question prompt in a test program (build step L.8a; decision G14).
//
// Purpose: show Andrew the prompt that will write the games' questions, on
// his own mistakes, before the app uses it (step L.8b). One AI call per
// mistake. No app code calls this.
//
// What the code decides, never the AI (P.7's rules, kept):
// - how much of his sentence is shown (the whole sentence up to 15 words,
//   otherwise 6 words either side of the change, cut at a sentence end);
// - which words are marked (only the changed words, widened to whole
//   words; for Choose a correction one stretch from the first change to
//   the last);
// - whether the Spot the error sentence is already correct or has the
//   mistake (at random, about one in three correct; to review later).
//
// What the AI writes, with the original games' rules: the wrong options for
// Choose a correction, the focus line and the hint, the new sentences for
// Fill the gap (with options and typed) and Spot the error, a Matching
// pair where the point has one, and the rule and meaning lines.
//
// Every question is checked with P.1's parser and the checks the brief
// lists, and the report shows each mistake, every question written for it,
// which checks failed, and the cost and time per mistake.
//
// Run offline (no API calls):
//   flutter test test/practice_question_prompt_harness.dart --exclude-tags live
//
// Run live deliberately (one call per mistake on GPT-5.5; real cost). The
// key comes from OPENAI_API_KEY in your terminal or, failing that, the .env
// file in the project folder:
//   QUESTIONS_LIVE=true \
//   flutter test test/practice_question_prompt_harness.dart --tags live --timeout none
//
// Optional settings:
// - QUESTIONS_ROWS: how many rows of the Test Review export to use,
//   defaults to 10. "all" uses every row.
// - QUESTIONS_FIRST_ROW: skip this many rows first, defaults to 0, so a
//   second run can look at different mistakes.
// - QUESTIONS_MADE_UP: "off" leaves out the made-up mistakes kept below;
//   on by default.
// - QUESTIONS_CSV: the export, defaults to secrets/test_review.csv.
// - QUESTIONS_OUTPUT: the report, defaults to docs/practice_question_prompt.md.
// - QUESTIONS_MODEL: defaults to gpt-5.5.
// - QUESTIONS_SEED: a number, to repeat the same random choices (option
//   order and which Spot the error sentences are already correct).
// - QUESTIONS_CALL_DELAY_MS: pause between calls, defaults to 300.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:spanish_correction_app/features/practice/domain/ai_questions.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';
import 'package:spanish_correction_app/features/practice/domain/question_parser.dart';
import 'package:spanish_correction_app/features/practice/domain/test_review_csv.dart';

import 'shared/model_pricing.dart';
import 'shared/openai_key.dart';

/// The model, in one setting (the app's usual model for its other calls).
const String defaultQuestionsModel = 'gpt-5.5';
const String defaultQuestionsOutputPath = 'docs/practice_question_prompt.md';
const String defaultQuestionsCsvPath = 'secrets/test_review.csv';
const int defaultQuestionsRows = 10;
// ---------------------------------------------------------------------------
// The mistakes
// ---------------------------------------------------------------------------

/// A few made-up mistakes kept in the program, so every kind is tried even
/// when his own rows have none: a missing word, a mistake in two places, a
/// verb form, a preposition and a long sentence.
const List<PromptMistake> madeUpMistakes = [
  PromptMistake(
    id: 'made-up-missing-word',
    written: 'El sábado voy cine con mis amigos.',
    corrected: 'El sábado voy al cine con mis amigos.',
    category: PracticeCategory.grammar,
    subcategory: 'Articles',
    explanation: 'ir a + el = al before a place',
    message: 'Hola! El sábado voy cine con mis amigos. ¿Quieres venir?',
    note: 'a missing word',
  ),
  PromptMistake(
    id: 'made-up-two-places',
    written: 'Ayer fue a la tienda y compré pan por mi madre.',
    corrected: 'Ayer fui a la tienda y compré pan para mi madre.',
    category: PracticeCategory.grammar,
    subcategory: 'Verb forms',
    explanation: 'yo fui = I went; para = for (someone)',
    message: 'Ayer fue a la tienda y compré pan por mi madre. Estaba cansado.',
    note: 'a mistake in two places',
  ),
  PromptMistake(
    id: 'made-up-verb-form',
    written: 'Espero que tienes un buen viaje.',
    corrected: 'Espero que tengas un buen viaje.',
    category: PracticeCategory.grammar,
    subcategory: 'Subjunctive',
    explanation: 'esperar que + subjunctive',
    message: '¡Qué bien! Espero que tienes un buen viaje.',
    note: 'a verb form',
  ),
  PromptMistake(
    id: 'made-up-preposition',
    written: 'Estoy pensando de cambiar de trabajo.',
    corrected: 'Estoy pensando en cambiar de trabajo.',
    category: PracticeCategory.grammar,
    subcategory: 'Prepositions',
    explanation: 'pensar en + infinitive = to be thinking of doing something',
    note: 'a preposition with a Matching pair',
  ),
  PromptMistake(
    id: 'made-up-long-sentence',
    written:
        'La semana pasada mis compañeros de trabajo y yo fuimos a un '
        'restaurante nuevo que está cerca de la oficina y la comida fue '
        'muy rico pero un poco cara.',
    corrected:
        'La semana pasada mis compañeros de trabajo y yo fuimos a un '
        'restaurante nuevo que está cerca de la oficina y la comida fue '
        'muy rica pero un poco cara.',
    category: PracticeCategory.grammar,
    subcategory: 'Gender agreement',
    explanation: 'la comida is feminine, so rica',
    note: 'a long sentence, so only part of it is shown',
  ),
];

/// His mistake from a Test Review row (P.11's reader). The sheet keeps no
/// separate message, so the text as written stands for it.
PromptMistake mistakeFromRow(TestReviewRow row) => PromptMistake(
  id: row.itemId.isEmpty ? 'row-${row.rowNumber}' : row.itemId,
  written: row.original,
  corrected: row.corrected,
  category: row.category,
  subcategory: row.subcategory?.label ?? '',
  explanation: explanationWithoutCorrection(row.explanation, row.corrected),
  message: row.original,
);

/// The rows the switch chooses: [count] rows after skipping [skip]; null
/// count means every row.
List<TestReviewRow> chosenRows(
  List<TestReviewRow> rows, {
  int? count,
  int skip = 0,
}) {
  final after = rows.skip(skip);
  return (count == null ? after : after.take(count)).toList();
}

// ---------------------------------------------------------------------------
// The call
// ---------------------------------------------------------------------------

class QuestionCallException implements Exception {
  const QuestionCallException(this.message);
  final String message;
  @override
  String toString() => message;
}

class CallResult {
  const CallResult({
    required this.text,
    required this.inputTokens,
    required this.outputTokens,
    required this.ms,
  });
  final String text;
  final int inputTokens;
  final int outputTokens;
  final int ms;
}

/// One call, with up to three retries on a failed connection.
Future<CallResult> callForQuestions({
  required HttpClient httpClient,
  required String apiKey,
  required String model,
  required String request,
}) async {
  final stopwatch = Stopwatch()..start();
  var attempt = 0;
  while (true) {
    try {
      final http = await httpClient
          .postUrl(Uri.https('api.openai.com', '/v1/chat/completions'))
          .timeout(const Duration(seconds: 15));
      http.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $apiKey')
        ..set(HttpHeaders.contentTypeHeader, ContentType.json.mimeType);
      http.add(
        utf8.encode(
          jsonEncode({
            'model': model,
            'messages': [
              {'role': 'system', 'content': questionPromptInstructions},
              {'role': 'user', 'content': request},
            ],
            'response_format': questionResponseFormat,
          }),
        ),
      );
      final response = await http.close().timeout(const Duration(seconds: 180));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw QuestionCallException('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final choices = decoded['choices'] as List<dynamic>;
      final message = (choices.first as Map<String, dynamic>)['message'];
      final content = (message as Map<String, dynamic>)['content'] as String?;
      if (content == null || content.trim().isEmpty) {
        throw const QuestionCallException('the reply was empty');
      }
      final usage = decoded['usage'] as Map<String, dynamic>? ?? const {};
      stopwatch.stop();
      return CallResult(
        text: content.trim(),
        inputTokens: (usage['prompt_tokens'] as num?)?.toInt() ?? 0,
        outputTokens: (usage['completion_tokens'] as num?)?.toInt() ?? 0,
        ms: stopwatch.elapsedMilliseconds,
      );
    } on Exception catch (e) {
      attempt++;
      if (attempt > 3) {
        throw QuestionCallException('the call failed after retries: $e');
      }
      final pause = Duration(seconds: 1 << attempt);
      // ignore: avoid_print
      print('    call failed ($e); retrying in ${pause.inSeconds}s');
      await Future<void>.delayed(pause);
    }
  }
}

// ---------------------------------------------------------------------------
// One mistake's result, and the report
// ---------------------------------------------------------------------------

class MistakeResult {
  const MistakeResult({
    required this.mistake,
    this.part,
    this.ai,
    this.questions = const [],
    this.problems = const [],
    this.error,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.ms = 0,
  });

  final PromptMistake mistake;
  final CodePart? part;
  final AiPart? ai;
  final List<Map<String, Object?>> questions;

  /// The checks that failed.
  final List<String> problems;

  /// Why no questions were written (the code could not do its part, or
  /// the call failed), or null.
  final String? error;
  final int inputTokens;
  final int outputTokens;
  final int ms;

  bool get passed => error == null && problems.isEmpty;
}

/// Everything after the call for one mistake: read the reply, put the
/// questions together and check them.
MistakeResult resultFromReply({
  required PromptMistake mistake,
  required CodePart part,
  required CallResult reply,
  required Random random,
}) {
  final AiPart ai;
  try {
    ai = parseAiPart(reply.text);
  } on FormatException catch (e) {
    return MistakeResult(
      mistake: mistake,
      part: part,
      error: 'the reply could not be read: ${e.message}',
      inputTokens: reply.inputTokens,
      outputTokens: reply.outputTokens,
      ms: reply.ms,
    );
  }
  final questions = assembleQuestions(
    mistake: mistake,
    part: part,
    ai: ai,
    random: random,
  );
  return MistakeResult(
    mistake: mistake,
    part: part,
    ai: ai,
    questions: questions,
    problems: [
      if (part.chooseProblem != null)
        'no Choose a correction question: ${part.chooseProblem}',
      ...checkQuestions(
        mistake: mistake,
        part: part,
        ai: ai,
        questions: questions,
      ),
    ],
    inputTokens: reply.inputTokens,
    outputTokens: reply.outputTokens,
    ms: reply.ms,
  );
}

String _seconds(int ms) => '${(ms / 1000).toStringAsFixed(1)} s';

String buildQuestionReport({
  required String model,
  required List<MistakeResult> results,
  required DateTime generatedAt,
}) {
  final b = StringBuffer();
  final input = results.fold<int>(0, (s, r) => s + r.inputTokens);
  final output = results.fold<int>(0, (s, r) => s + r.outputTokens);
  final ms = results.fold<int>(0, (s, r) => s + r.ms);
  final total = estimateCostUsd(
    model: model,
    inputTokens: input,
    outputTokens: output,
  );
  final called = results.where((r) => r.ai != null).length;
  final passed = results.where((r) => r.passed).length;
  final errors = results.where((r) => r.error != null).length;

  b
    ..writeln('# Game questions written by the AI: samples')
    ..writeln()
    ..writeln(
      'Made ${generatedAt.toUtc().toIso8601String()} on `$model`, one call '
      'per mistake.',
    )
    ..writeln()
    ..writeln('## Summary')
    ..writeln()
    ..writeln('- Mistakes: ${results.length}')
    ..writeln('- Every check passed: $passed of ${results.length}')
    ..writeln('- Stopped before any questions: $errors')
    ..writeln('- Total cost: ${total.display}')
    ..writeln(
      '- Average cost per mistake: '
      '${called == 0 ? 'n/a' : estimateCostUsd(model: model, inputTokens: input ~/ called, outputTokens: output ~/ called).display}',
    )
    ..writeln(
      '- Average time per mistake: '
      '${called == 0 ? 'n/a' : _seconds(ms ~/ called)}',
    )
    ..writeln()
    ..writeln(
      'The code decides how much of the sentence is shown, which words are '
      'bold, and whether the Spot the error sentence is already correct. '
      'Everything else in each question is written by the AI. The checks '
      'are automatic, so please read the questions too: whether the wrong '
      'options are really wrong and the hints are helpful is for you to '
      'judge.',
    )
    ..writeln();

  for (final r in results) {
    final m = r.mistake;
    b
      ..writeln('---')
      ..writeln()
      ..writeln('## ${m.id}${m.note.isEmpty ? '' : ' (made up: ${m.note})'}')
      ..writeln()
      ..writeln('- **As written:** ${m.written}')
      ..writeln('- **Corrected:** ${m.corrected}')
      ..writeln(
        '- **Kind:** ${m.category}'
        '${m.subcategory.isEmpty ? '' : ' · ${m.subcategory}'}',
      );
    if (m.explanation.isNotEmpty) {
      b.writeln('- **Explanation:** ${m.explanation}');
    }
    if (m.message.isNotEmpty && m.message != m.written) {
      b.writeln('- **Whole message:** ${m.message}');
    }
    final part = r.part;
    if (part != null) {
      b
        ..writeln('- **Shown (decided by the code):** ${part.repairPrompt}')
        ..writeln(
          '- **Spot the error (decided by the code):** '
          '${part.spotErrorAlreadyCorrect ? 'already correct' : 'with the mistake'}',
        );
    }
    b.writeln(
      '- **Cost and time:** '
      '${estimateCostUsd(model: model, inputTokens: r.inputTokens, outputTokens: r.outputTokens).display}, '
      '${_seconds(r.ms)}',
    );
    b.writeln();
    if (r.error != null) {
      b
        ..writeln('**No questions:** ${r.error}')
        ..writeln();
      continue;
    }
    final ai = r.ai!;
    for (final q in r.questions) {
      final id = q['id']! as String;
      final options = q['options'] as List<String>?;
      final answers = q['answers']! as List<Object?>;
      b
        ..writeln('### ${_stageLine(id)}')
        ..writeln()
        ..writeln('> ${q['prompt']}')
        ..writeln();
      if (options != null) b.writeln('- Options: ${options.join(' · ')}');
      b.writeln('- Right answer: ${answers.first}');
      if (q['focus'] != null) b.writeln('- Focus: ${q['focus']}');
      if (q['hint'] != null) b.writeln('- Hint: ${q['hint']}');
      b.writeln();
    }
    b
      ..writeln(
        '- **Matching pair:** '
        '${ai.hasPair ? '${ai.pairLeft} = ${ai.pairRight}' : 'none'}',
      )
      ..writeln('- **Rule:** ${ai.rule}')
      ..writeln('- **Meaning:** ${ai.meaning}')
      ..writeln();
    if (r.problems.isEmpty) {
      b.writeln('**Checks:** all passed.');
    } else {
      b.writeln('**Checks that failed:**');
      for (final p in r.problems) {
        b.writeln('- $p');
      }
    }
    b.writeln();
  }

  final round = matchRoundFrom([
    for (final r in results)
      if (r.ai != null) r.ai!,
  ]);
  b
    ..writeln('---')
    ..writeln()
    ..writeln('## A Matching round from these pairs')
    ..writeln();
  if (round == null) {
    b.writeln('Fewer than two mistakes had a pair, so there is no round.');
  } else {
    var parses = 'it parses';
    try {
      questionFromJson(round);
    } on FormatException catch (e) {
      parses = 'it does not parse: ${e.message}';
    }
    for (final pair in round['answers']! as List<Object?>) {
      final p = pair! as List<String>;
      b.writeln('- ${p[0]} = ${p[1]}');
    }
    b
      ..writeln()
      ..writeln('Check: $parses.');
  }
  b
    ..writeln()
    ..writeln(pricingSection([model]));
  return b.toString();
}

String _stageLine(String id) => switch (id.split('-').last) {
  's1' => 'Stage 1 · Choose a correction',
  's2' => 'Stage 2 · Fill the gap with options',
  's3' => 'Stage 3 · Repair',
  's4' => 'Stage 4 · Fill the gap typed',
  's5' => 'Stage 5 · Spot the error',
  _ => id,
};

// ---------------------------------------------------------------------------
// Settings
// ---------------------------------------------------------------------------

String _setting(Map<String, String> env, String key, String fallback) {
  final value = env[key]?.trim() ?? '';
  return value.isEmpty ? fallback : value;
}

bool questionsLiveOptIn(Map<String, String> env) =>
    env['QUESTIONS_LIVE']?.trim().toLowerCase() == 'true';

/// How many rows to use: a number, or null for "all".
int? questionsRowCount(Map<String, String> env) {
  final v = env['QUESTIONS_ROWS']?.trim().toLowerCase() ?? '';
  if (v.isEmpty) return defaultQuestionsRows;
  if (v == 'all') return null;
  final n = int.tryParse(v);
  if (n == null || n < 0) {
    throw ArgumentError('QUESTIONS_ROWS must be a number or "all", not "$v".');
  }
  return n;
}

int questionsFirstRow(Map<String, String> env) =>
    int.tryParse(env['QUESTIONS_FIRST_ROW']?.trim() ?? '') ?? 0;

bool questionsMadeUp(Map<String, String> env) {
  final v = env['QUESTIONS_MADE_UP']?.trim().toLowerCase() ?? '';
  return v != 'off' && v != 'false';
}

Random questionsRandom(Map<String, String> env) {
  final seed = int.tryParse(env['QUESTIONS_SEED']?.trim() ?? '');
  return seed == null ? Random() : Random(seed);
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

/// A reply that keeps every rule, for the made-up preposition mistake.
const String goodPrepositionReply = '''
{
  "choose_wrong_options": ["a", "por"],
  "focus": "Which word follows pensando here?",
  "hint": "Think of the word you use for thinking about something.",
  "fill_gap_options": {"sentence": "Siempre pienso ___ mis vacaciones.", "answer": "en", "wrong_options": ["de", "a"]},
  "fill_gap_typed": {"sentence": "Ella está pensando ___ mudarse a Madrid.", "answer": "en"},
  "spot_error": {"sentence": "Mi hermano piensa de viajar a Perú.", "corrected": "Mi hermano piensa en viajar a Perú."},
  "match_pair": {"has_pair": true, "left": "pensar", "right": "en"},
  "rule": "pensar en + infinitive",
  "meaning": "to be thinking of doing something"
}''';

void main() {
  group('the code decides the window and the marks', () {
    CodePart partOf(String id, {bool correct = false}) {
      final m = madeUpMistakes.firstWhere((m) => m.id == id);
      final part = codePartFor(m, random: _FixedRandom(correct ? 0 : 1)).part;
      expect(part, isNotNull, reason: id);
      return part!;
    }

    test('a preposition: one bold word and its replacement', () {
      final part = partOf('made-up-preposition');
      expect(part.choosePrompt, 'Estoy pensando **de** cambiar de trabajo.');
      expect(part.repairPrompt, 'Estoy pensando **de** cambiar de trabajo.');
      expect(part.boldWritten, 'de');
      expect(part.boldCorrected, 'en');
      expect(part.window, 'Estoy pensando en cambiar de trabajo.');
      expect(part.missingWord, isFalse);
      expect(part.chooseProblem, isNull);
    });

    test('a missing word: the words either side are bold, and the answer '
        'is the whole phrase', () {
      final part = partOf('made-up-missing-word');
      expect(part.missingWord, isTrue);
      expect(part.choosePrompt, 'El sábado **voy cine** con mis amigos.');
      expect(part.boldCorrected, 'voy al cine');
    });

    test('two places: one stretch from the first change to the last', () {
      final part = partOf('made-up-two-places');
      expect(
        part.choosePrompt,
        'Ayer **fue a la tienda y compré pan por** mi madre.',
      );
      expect(part.repairPrompt, contains('**fue**'));
      expect(part.repairPrompt, contains('**por**'));
      expect(part.boldCorrected, 'fui a la tienda y compré pan para');
    });

    test('a long sentence shows only part of it', () {
      final part = partOf('made-up-long-sentence');
      expect(wordCount(part.window), lessThanOrEqualTo(13));
      expect(part.window, contains('muy rica'));
      expect(part.choosePrompt, contains('**rico**'));
      expect(part.window, isNot(startsWith('La semana pasada')));
    });

    test('a sentence with no change gets no questions, and says why', () {
      final result = codePartFor(
        const PromptMistake(
          id: 'same',
          written: 'Hola.',
          corrected: 'Hola.',
          category: PracticeCategory.grammar,
        ),
        random: Random(1),
      );
      expect(result.part, isNull);
      expect(result.problem, contains('do not differ'));
    });

    test('about one in three Spot the error sentences are already '
        'correct', () {
      final random = Random(7);
      var correct = 0;
      for (var i = 0; i < 3000; i++) {
        final part = codePartFor(madeUpMistakes.first, random: random).part!;
        if (part.spotErrorAlreadyCorrect) correct++;
      }
      expect(correct / 3000, closeTo(1 / 3, 0.03));
    });
  });

  group('the prompt', () {
    test('keeps the original rules', () {
      const p = questionPromptInstructions;
      expect(p, contains('Never rewrite'));
      expect(p, contains('never the learner\'s own unchanged wording'));
      expect(p, contains('never a synonym'));
      expect(p, contains('whole replacement phrases'));
      expect(p, contains('6 words at most'));
      expect(p, contains('12 words at most'));
      expect(
        p,
        contains(
          'except masculine, feminine, singular, plural, past, present and '
          'subjunctive',
        ),
      );
      expect(p, contains('Espero que ___ (tener) un buen viaje.'));
      expect(p, contains('the same sentence, character for character'));
      expect(p, contains('"pensar" and "en"'));
    });

    test('the response shape is strict: every field required, nothing '
        'extra', () {
      void strict(Map<String, Object?> schema) {
        if (schema['type'] != 'object') return;
        final props = schema['properties']! as Map<String, Object?>;
        expect(schema['additionalProperties'], isFalse);
        expect((schema['required']! as List).toSet(), props.keys.toSet());
        for (final p in props.values) {
          strict(p! as Map<String, Object?>);
        }
      }

      final js = questionResponseFormat['json_schema']! as Map<String, Object?>;
      expect(js['strict'], isTrue);
      strict(js['schema']! as Map<String, Object?>);
    });

    test('the request carries what the code decided, and the random '
        'Spot the error choice', () {
      final m = madeUpMistakes.firstWhere((m) => m.id == 'made-up-verb-form');
      final part = codePartFor(m, random: _FixedRandom(0)).part!;
      final request = jsonDecode(questionRequest(m, part)) as Map;
      expect(request['bold_words_as_written'], 'tienes');
      expect(request['bold_words_corrected'], 'tengas');
      expect(request['whole_message'], m.message);
      expect(request['spot_error_sentence_must_be'], 'already correct');
      expect(request['subcategory'], 'Subjunctive');
    });

    test('names no model', () {
      expect(questionPromptInstructions.toLowerCase(), isNot(contains('gpt')));
    });
  });

  group('the questions and the checks', () {
    final mistake = madeUpMistakes.firstWhere(
      (m) => m.id == 'made-up-preposition',
    );
    final part = codePartFor(mistake, random: _FixedRandom(1)).part!;
    const reply = CallResult(
      text: goodPrepositionReply,
      inputTokens: 1000,
      outputTokens: 400,
      ms: 4200,
    );

    MistakeResult resultWith(String text, {CodePart? codePart}) =>
        resultFromReply(
          mistake: mistake,
          part: codePart ?? part,
          reply: CallResult(
            text: text,
            inputTokens: 1000,
            outputTokens: 400,
            ms: 4200,
          ),
          random: Random(3),
        );

    String edited(String key, Object? value) {
      final json = jsonDecode(goodPrepositionReply) as Map<String, dynamic>;
      json[key] = value;
      return jsonEncode(json);
    }

    test('a reply that keeps every rule gives five questions that parse '
        'and pass', () {
      final result = resultFromReply(
        mistake: mistake,
        part: part,
        reply: reply,
        random: Random(3),
      );
      expect(result.problems, isEmpty);
      expect(result.questions, hasLength(5));
      final questions = [for (final q in result.questions) questionFromJson(q)];
      expect(questions.map((q) => q.stage.number), [1, 2, 3, 4, 5]);
      final choose = questions.first;
      expect(choose.options, hasLength(3));
      expect(choose.options, contains('en'));
      expect(choose.focus, isNotNull);
      expect(choose.rule, 'pensar en + infinitive');
      expect(questions[1].prompt, startsWith(newExampleLabel));
      expect(questions[2].answers, ['Estoy pensando en cambiar de trabajo.']);
    });

    test('his own wording as an option is caught', () {
      final r = resultWith(edited('choose_wrong_options', ['de', 'a']));
      expect(r.problems, contains(contains('offers his own wording "de"')));
    });

    test('the right answer offered twice is taken out by the code', () {
      final r = resultWith(edited('choose_wrong_options', ['en', 'a', 'por']));
      expect(r.problems.join('\n'), contains('right answer twice'));
      final choose = questionFromJson(r.questions.first);
      expect(choose.options!.toSet(), {'en', 'a', 'por'});
    });

    test('a hint that gives the answer, or is too long, is caught', () {
      final r = resultWith(
        edited(
          'hint',
          'Use en after pensando because that is the rule for thinking about things.',
        ),
      );
      expect(r.problems, contains(contains('the hint gives away "en"')));
      expect(r.problems, contains(contains('the hint has 13 words')));
    });

    test('a focus line with a grammar word is caught', () {
      final r = resultWith(edited('focus', 'The preposition after pensar'));
      expect(r.problems, contains(contains('grammar words: preposition')));
      expect(grammarWordsIn('Think about the subjunctive'), isEmpty);
    });

    test('a new sentence that is his own sentence is caught', () {
      final r = resultWith(
        edited('fill_gap_typed', {
          'sentence': 'Estoy pensando ___ cambiar de trabajo.',
          'answer': 'en',
        }),
      );
      expect(r.problems, contains(contains('Fill the gap typed is his own')));
    });

    test('a Spot the error sentence of the wrong kind is caught', () {
      final correctPart = codePartFor(mistake, random: _FixedRandom(0)).part!;
      expect(correctPart.spotErrorAlreadyCorrect, isTrue);
      final r = resultWith(goodPrepositionReply, codePart: correctPart);
      expect(r.problems, contains(contains('was to be already correct')));
    });

    test('a gap missing or doubled is caught', () {
      final r = resultWith(
        edited('fill_gap_options', {
          'sentence': 'Pienso ___ ti y ___ ella.',
          'answer': 'en',
          'wrong_options': ['de', 'a'],
        }),
      );
      expect(r.problems, contains(contains('has 2 gaps')));
    });

    test('a reply of the wrong shape is reported, not hidden', () {
      final r = resultWith('{"focus": 3}');
      expect(r.error, contains('could not be read'));
      expect(r.passed, isFalse);
    });

    test('a one-letter answer is not looked for in an English hint', () {
      expect(holdsPhrase('Think of a place', 'a'), isFalse);
      expect(holdsPhrase('Use en here', 'en'), isTrue);
      expect(holdsPhrase('Then go', 'en'), isFalse);
    });

    test('Matching pairs from several mistakes make a round that '
        'parses', () {
      final ai = parseAiPart(goodPrepositionReply);
      expect(matchRoundFrom([ai]), isNull);
      final round = matchRoundFrom([ai, ai])!;
      expect(questionFromJson(round).pairs, hasLength(2));
    });
  });

  group('his rows and the settings', () {
    TestReviewRow row(int n) => TestReviewRow(
      rowNumber: n,
      itemId: 'FB-$n',
      original: 'Voy en la playa.',
      corrected: 'Voy a la playa.',
      originalPhrase: 'en',
      correctedPhrase: 'a',
      explanation: 'ir a + place',
      source: '',
      label: 'Prepositions',
      category: PracticeCategory.grammar,
      subcategory: PracticeSubcategory.prepositions,
      ladderStage: 0,
      lockedStage: 0,
      retired: false,
    );

    test('a row becomes a mistake with its subcategory and message', () {
      final m = mistakeFromRow(row(5));
      expect(m.id, 'FB-5');
      expect(m.subcategory, 'Prepositions');
      expect(m.message, 'Voy en la playa.');
      expect(codePartFor(m, random: Random(1)).part!.boldCorrected, 'a');
    });

    test('the switch chooses how many rows, and from where', () {
      final rows = [for (var i = 2; i < 30; i++) row(i)];
      expect(chosenRows(rows, count: 10), hasLength(10));
      expect(chosenRows(rows, count: 3, skip: 5).first.rowNumber, 7);
      expect(chosenRows(rows), hasLength(28));
      expect(questionsRowCount({}), defaultQuestionsRows);
      expect(questionsRowCount({'QUESTIONS_ROWS': 'all'}), isNull);
      expect(questionsRowCount({'QUESTIONS_ROWS': '25'}), 25);
      expect(
        () => questionsRowCount({'QUESTIONS_ROWS': 'lots'}),
        throwsArgumentError,
      );
      expect(questionsFirstRow({'QUESTIONS_FIRST_ROW': '40'}), 40);
      expect(questionsMadeUp({}), isTrue);
      expect(questionsMadeUp({'QUESTIONS_MADE_UP': 'off'}), isFalse);
      expect(questionsLiveOptIn({}), isFalse);
      expect(questionsLiveOptIn({'QUESTIONS_LIVE': 'true'}), isTrue);
    });

    test('the model is GPT-5.5, in one setting, with a known price', () {
      expect(defaultQuestionsModel, 'gpt-5.5');
      expect(
        verifiedPricingPerModel.containsKey(defaultQuestionsModel),
        isTrue,
      );
    });
  });

  group('the report', () {
    final mistake = madeUpMistakes.firstWhere(
      (m) => m.id == 'made-up-preposition',
    );
    final part = codePartFor(mistake, random: _FixedRandom(1)).part!;
    final good = resultFromReply(
      mistake: mistake,
      part: part,
      reply: const CallResult(
        text: goodPrepositionReply,
        inputTokens: 1000,
        outputTokens: 400,
        ms: 4200,
      ),
      random: Random(3),
    );

    test('shows each mistake, every question, the checks, cost and '
        'time', () {
      final report = buildQuestionReport(
        model: defaultQuestionsModel,
        results: [
          good,
          MistakeResult(mistake: madeUpMistakes.first, error: 'HTTP 500'),
        ],
        generatedAt: DateTime.utc(2026, 12, 5),
      );
      expect(report, contains('## Summary'));
      expect(report, contains('Every check passed: 1 of 2'));
      expect(report, contains('Stopped before any questions: 1'));
      // 1,000 input and 400 output tokens at \$5 and \$30 per million.
      expect(report, contains('\$0.017000'));
      expect(report, contains('4.2 s'));
      expect(report, contains('### Stage 1 · Choose a correction'));
      expect(report, contains('> Estoy pensando **de** cambiar de trabajo.'));
      expect(report, contains('### Stage 5 · Spot the error'));
      expect(report, contains('**Matching pair:** pensar = en'));
      expect(report, contains('**Checks:** all passed.'));
      expect(report, contains('**No questions:** HTTP 500'));
      expect(report, contains('(made up: a preposition with a Matching pair)'));
    });

    test('lists the checks that failed', () {
      final bad = resultFromReply(
        mistake: mistake,
        part: part,
        reply: CallResult(
          text: goodPrepositionReply.replaceFirst('"a", "por"', '"de", "por"'),
          inputTokens: 1,
          outputTokens: 1,
          ms: 1,
        ),
        random: Random(3),
      );
      final report = buildQuestionReport(
        model: defaultQuestionsModel,
        results: [bad],
        generatedAt: DateTime.utc(2026, 12, 5),
      );
      expect(report, contains('**Checks that failed:**'));
      expect(report, contains('offers his own wording "de"'));
    });
  });

  test('game questions written for his mistakes', tags: 'live', () async {
    final env = Platform.environment;
    if (!questionsLiveOptIn(env)) {
      // ignore: avoid_print
      print('Skipping the live run. Set QUESTIONS_LIVE=true to opt in.');
      return;
    }
    final apiKey = openAiApiKeyFor(env);
    if (apiKey.isEmpty) fail(noApiKeyMessage);

    final model = _setting(env, 'QUESTIONS_MODEL', defaultQuestionsModel);
    final output = _setting(
      env,
      'QUESTIONS_OUTPUT',
      defaultQuestionsOutputPath,
    );
    final csvPath = _setting(env, 'QUESTIONS_CSV', defaultQuestionsCsvPath);
    final delay = Duration(
      milliseconds:
          int.tryParse(env['QUESTIONS_CALL_DELAY_MS']?.trim() ?? '') ?? 300,
    );
    final random = questionsRandom(env);

    final mistakes = <PromptMistake>[];
    final csv = File(csvPath);
    if (csv.existsSync()) {
      final file = readTestReview(csv.readAsStringSync());
      if (file.problem != null) fail('$csvPath: ${file.problem}');
      mistakes.addAll(
        chosenRows(
          file.rows,
          count: questionsRowCount(env),
          skip: questionsFirstRow(env),
        ).map(mistakeFromRow),
      );
    } else {
      // ignore: avoid_print
      print('No $csvPath found; using the made-up mistakes only.');
    }
    if (questionsMadeUp(env) || mistakes.isEmpty) {
      mistakes.addAll(madeUpMistakes);
    }

    final httpClient = HttpClient();
    final results = <MistakeResult>[];
    for (final mistake in mistakes) {
      final code = codePartFor(mistake, random: random);
      final part = code.part;
      if (part == null) {
        results.add(MistakeResult(mistake: mistake, error: code.problem));
        continue;
      }
      try {
        final reply = await callForQuestions(
          httpClient: httpClient,
          apiKey: apiKey,
          model: model,
          request: questionRequest(mistake, part),
        );
        results.add(
          resultFromReply(
            mistake: mistake,
            part: part,
            reply: reply,
            random: random,
          ),
        );
      } on QuestionCallException catch (e) {
        results.add(
          MistakeResult(mistake: mistake, part: part, error: e.message),
        );
      }
      final last = results.last;
      // ignore: avoid_print
      print(
        '=== ${mistake.id}: '
        '${last.error ?? (last.passed ? 'all checks passed' : '${last.problems.length} checks failed')}',
      );
      await Future<void>.delayed(delay);
    }
    httpClient.close();

    final report = buildQuestionReport(
      model: model,
      results: results,
      generatedAt: DateTime.now(),
    );
    final file = File(output);
    await file.parent.create(recursive: true);
    await file.writeAsString(report);
    // ignore: avoid_print
    print('Wrote the samples to $output');
  });
}

/// A random source whose nextInt always gives [value] (kept in range), so
/// a test can fix the Spot the error choice: 0 means already correct.
class _FixedRandom implements Random {
  _FixedRandom(this.value);
  final int value;
  @override
  int nextInt(int max) => value % max;
  @override
  double nextDouble() => 0;
  @override
  bool nextBool() => false;
}
