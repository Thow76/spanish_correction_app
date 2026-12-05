/// Writes one mistake's game questions with one AI call (build step L.8b;
/// decision G14), using the prompt, the checks and the code's part from
/// `domain/ai_questions.dart` (step L.8a).
///
/// The code decides how much of the sentence is shown, which words are
/// bold, and whether Spot the error is already correct; the AI writes the
/// rest. Every question passes the checks before it is kept. Small slips
/// (his own wording offered as an option, the right answer twice) are put
/// right by the code. A reply that cannot be read, or that fails a check,
/// is asked for again, up to [maxAttempts] times, and the best is kept: a
/// question is left out only when it cannot be played at all, because
/// every mistake has a question at every stage.
library;

import 'dart:math';

import '../../corrections/data/openai_chat_completions_client.dart';
import '../data/practice_database.dart';
import '../domain/ai_questions.dart';

/// One call to the AI service, matching
/// `OpenAiChatCompletionsClient.completeMessages`. A parameter so tests can
/// stand in for the service.
typedef QuestionWriterCall =
    Future<String> Function({
      required String model,
      required String systemPrompt,
      required List<ChatCompletionsMessage> messages,
      String stageLabel,
      Map<String, Object?>? responseFormat,
      Duration responseTimeout,
    });

/// How many times one mistake's questions are asked for at most.
const int maxAttempts = 3;

/// How long one call may take: the questions are a long reply.
const Duration questionWriterTimeout = Duration(seconds: 120);

/// Writes the questions of one mistake.
class AiQuestionWriter {
  AiQuestionWriter({
    required QuestionWriterCall call,
    required this.model,
    Random? random,
  }) : _call = call,
       _random = random ?? Random();

  /// The writer over OpenAI's chat completions service.
  factory AiQuestionWriter.openAi(
    OpenAiChatCompletionsClient client, {
    required String model,
  }) => AiQuestionWriter(call: client.completeMessages, model: model);

  final QuestionWriterCall _call;
  final Random _random;

  /// The model every call runs on: the app's usual model for its other
  /// calls (GPT-5.5), the one setting `AppConfig.openAiCorrectionModel`.
  final String model;

  /// The questions for [item] in P.1's JSON format, each marked as written
  /// by the AI, or null when none could be written: the sentence as
  /// written and as corrected do not differ by a word, or no reply could
  /// be read. A failed call throws, as the service does.
  Future<List<Map<String, Object?>>?> write(PracticeItem item) async {
    final mistake = mistakeFromItem(item);
    final code = codePartFor(mistake, random: _random);
    final part = code.part;
    if (part == null) return null;

    List<Map<String, Object?>>? best;
    var bestScore = -1;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final reply = await _call(
        model: model,
        systemPrompt: questionPromptInstructions,
        messages: [ChatCompletionsMessage.user(questionRequest(mistake, part))],
        stageLabel: 'practice_questions',
        responseFormat: questionResponseFormat,
        responseTimeout: questionWriterTimeout,
      );
      final AiPart ai;
      try {
        ai = parseAiPart(reply);
      } on FormatException {
        continue;
      }
      final questions = assembleQuestions(
        mistake: mistake,
        part: part,
        ai: ai,
        random: _random,
      );
      final problems = findQuestionProblems(
        mistake: mistake,
        part: part,
        ai: ai,
        questions: questions,
      );
      final kept = keptQuestions(questions, problems);
      // More questions kept is better; then fewer checks failed.
      final score = kept.length * 100 - problems.length;
      if (score > bestScore) {
        best = kept;
        bestScore = score;
      }
      if (!wantsAnotherTry(problems)) break;
    }
    return best == null || best.isEmpty ? null : best;
  }
}

/// The mistake as the prompt reads it. The whole message is the text the
/// point was saved from.
PromptMistake mistakeFromItem(PracticeItem item) => PromptMistake(
  id: item.id,
  written: item.originalSentence,
  corrected: item.correctedSentence,
  category: item.category,
  subcategory: item.subcategory?.label ?? '',
  explanation: item.explanation,
  message: item.contextText,
  originalStart: item.originalStart,
  originalEnd: item.originalEnd,
  correctedStart: item.correctedStart,
  correctedEnd: item.correctedEnd,
);
