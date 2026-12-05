/// The practice questions' format (practice track, step P.1; decisions G1
/// and G5).
///
/// Ported from the Spanish Games app (`docs/games_port_source/question.dart.txt`),
/// where questions came from a `questions.json` file written by a spreadsheet
/// script. In Corregir the questions are written by the AI when a mistake is
/// saved (G5, steps P.7 and P.8) and kept in the practice database (P.5), but
/// the shape is the same, one JSON object per question:
///
/// ```json
/// {
///   "id": "FB-0012-s1",
///   "item": "FB-0012",
///   "stage": 1,
///   "phase": 1,
///   "game": "choose_correction",
///   "type": "grammar",
///   "category": "Prepositions",
///   "prompt": "Estoy pensando **de** cambiar de trabajo.",
///   "answers": ["en"],
///   "options": ["en", "a", "por"],
///   "explanation": "pensar en + infinitive = to be thinking of doing something"
/// }
/// ```
///
/// Phase 1 prompts are the learner's own sentence with the problem words
/// wrapped in `**…**`; the model parses those into [Question.promptRuns] and
/// [Question.markedSpans]. Phase 2 prompts never contain `**`, with one
/// exception: a `translate` prompt (step P.10, decision G7) is the English
/// version of the sentence with the part to translate wrapped in `**…**`.
///
/// Left out of the port: `source` and `added`, which tied a question to its
/// row and date on the sheet. In Corregir the practice item a question belongs
/// to carries where the mistake came from.
library;

/// The two phases. Every game belongs to exactly one phase.
enum QuestionPhase {
  /// Phase 1, notice and correct: the learner's own sentence with the problem
  /// words marked, for them to correct.
  noticeAndCorrect(1, 'New corrections'),

  /// Phase 2, recall: points already corrected, in new sentences on the
  /// same pattern, with nothing marked.
  recall(2, 'Recall');

  const QuestionPhase(this.number, this.label);

  /// Value of the `phase` field in JSON: 1 or 2.
  final int number;

  /// A plain-English heading for this phase.
  final String label;

  /// Returns the phase for a JSON value (1 or 2), or `null` otherwise.
  static QuestionPhase? fromJson(Object? value) {
    for (final phase in QuestionPhase.values) {
      if (phase.number == value) return phase;
    }
    return null;
  }
}

/// The games, phase 1 first. [jsonValue] is the string used in the `game`
/// field. The first six came across from the Spanish Games app; `translate`
/// is the translation stage added in Corregir (step P.10, decision G7).
enum GameType {
  chooseCorrection(
    'choose_correction',
    'Choose a correction',
    QuestionPhase.noticeAndCorrect,
  ),
  repair('repair', 'Repair the sentence', QuestionPhase.noticeAndCorrect),
  fillGap('fill_gap', 'Fill the gap', QuestionPhase.recall),
  match('match', 'Matching', QuestionPhase.recall),
  order('order', 'Sentence ordering', QuestionPhase.recall),
  spotError('spot_error', 'Spot the error', QuestionPhase.recall),

  /// The translation stage: the English version of the sentence with one
  /// part marked; the learner types the corrected Spanish for that part.
  translate('translate', 'Translation', QuestionPhase.recall);

  const GameType(this.jsonValue, this.label, this.phase);

  /// Value of the `game` field in JSON.
  final String jsonValue;

  /// Human-readable name for buttons and headings.
  final String label;

  /// The phase this game belongs to.
  final QuestionPhase phase;

  /// True for the phase 1 games, whose prompts carry marked words.
  bool get isPhase1 => phase == QuestionPhase.noticeAndCorrect;

  /// True for the games whose prompts carry `**…**` marks: the phase 1
  /// games, which mark the problem words, and `translate`, which marks the
  /// part of the English sentence to translate.
  bool get marksPrompt => isPhase1 || this == translate;

  /// Returns the game for a JSON value, or `null` if it is not one of the
  /// games.
  static GameType? fromJson(String? value) {
    for (final game in GameType.values) {
      if (game.jsonValue == value) return game;
    }
    return null;
  }

  /// The games of one phase, in order.
  static List<GameType> forPhase(QuestionPhase phase) =>
      GameType.values.where((g) => g.phase == phase).toList();
}

/// Where a question sits on the stage ladder.
///
/// One ladder per mistake, recognise before produce:
/// 1 `choose_correction`, 2 `fill_gap` with options, 3 `repair`,
/// 4 `fill_gap` typed, 5 `spot_error`, 6 `order` and `match`, then the
/// final round, `translate` (Andrew, 5 Dec 2026: Sentence ordering moved
/// before Translation). In JSON
/// `stage` is `1`–`6` or `"consolidation"`.
enum LadderStage {
  one(1, 'Stage 1'),
  two(2, 'Stage 2'),
  three(3, 'Stage 3'),
  four(4, 'Stage 4'),
  five(5, 'Stage 5'),
  six(6, 'Stage 6'),
  consolidation(null, 'Consolidation');

  const LadderStage(this.number, this.label);

  /// 1–6, or `null` for [consolidation].
  final int? number;

  /// Plain-English name, e.g. "Stage 3" or "Consolidation".
  final String label;

  /// The value written in JSON: the number, or `"consolidation"`.
  Object get jsonValue => number ?? consolidationValue;

  /// The `stage` value for consolidation questions.
  static const String consolidationValue = 'consolidation';

  /// Reads a `stage` value: a whole number 1–6 (also written as a string or
  /// as `3.0`, as a spreadsheet or a model may give it) or `"consolidation"`
  /// (any case). Returns `null` for anything else.
  static LadderStage? fromJson(Object? value) {
    int? n;
    if (value is int) {
      n = value;
    } else if (value is double && value == value.roundToDouble()) {
      n = value.toInt();
    } else if (value is String) {
      final s = value.trim();
      if (s.toLowerCase() == consolidationValue) return consolidation;
      n = int.tryParse(s);
    }
    for (final stage in LadderStage.values) {
      if (stage.number != null && stage.number == n) return stage;
    }
    return null;
  }

  /// The stage a question of [game] belongs to. `fill_gap` is stage 2 with
  /// options and stage 4 without. Used when a question has no `stage`.
  static LadderStage forGame(GameType game, {required bool hasOptions}) =>
      switch (game) {
        GameType.chooseCorrection => one,
        GameType.fillGap => hasOptions ? two : four,
        GameType.repair => three,
        GameType.spotError => five,
        // Sentence ordering and Matching come straight before
        // Translation, which is the final round (Andrew, 5 Dec 2026).
        GameType.order || GameType.match => six,
        GameType.translate => consolidation,
      };

  /// What this stage is played with, for messages: "choose_correction",
  /// "fill_gap with options", "order or match".
  String get gameDescription => switch (this) {
    one => 'choose_correction',
    two => 'fill_gap with options',
    three => 'repair',
    four => 'fill_gap without options',
    five => 'spot_error',
    six => 'order or match',
    consolidation => 'translate',
  };
}

/// What kind of point the question makes.
enum QuestionType {
  /// A grammatical mistake: prepositions, tense, mood, ser/estar, agreement,
  /// articles, pronouns, word order, ...
  grammar('grammar', 'Grammar error'),

  /// Possible, but not what a native speaker would say: calque, unnatural
  /// phrasing, collocation, false friend, word choice, register.
  note('note', 'Language note');

  const QuestionType(this.jsonValue, this.label);

  /// Value of the `type` field in JSON.
  final String jsonValue;

  /// The label shown on a category chip ("Grammar error · Prepositions").
  final String label;

  /// Returns the type for a JSON value, or `null` if it is not one of the two.
  static QuestionType? fromJson(String? value) {
    for (final type in QuestionType.values) {
      if (type.jsonValue == value) return type;
    }
    return null;
  }

  /// Reads the games' older `severity` values: `error` is a [grammar]
  /// point and `suggestion` a [note]. Returns `null` for anything else.
  static QuestionType? fromLegacySeverity(String? value) => switch (value) {
    'error' => QuestionType.grammar,
    'suggestion' => QuestionType.note,
    _ => null,
  };
}

/// One run of a prompt sentence: its text, and whether it was inside `**…**`.
///
/// The asterisks are never part of [text].
class PromptRun {
  const PromptRun(this.text, {required this.marked});

  final String text;

  /// True for the problem words of a phase 1 prompt.
  final bool marked;

  @override
  bool operator ==(Object other) =>
      other is PromptRun && other.text == text && other.marked == marked;

  @override
  int get hashCode => Object.hash(text, marked);

  @override
  String toString() => marked ? 'PromptRun(**$text**)' : 'PromptRun($text)';
}

/// One pair for the `match` game, e.g. `pensar` / `en`.
class MatchPair {
  const MatchPair(this.left, this.right);

  final String left;
  final String right;

  List<String> toJson() => [left, right];

  @override
  bool operator ==(Object other) =>
      other is MatchPair && other.left == left && other.right == right;

  @override
  int get hashCode => Object.hash(left, right);

  @override
  String toString() => 'MatchPair($left, $right)';
}

/// One practice question, already validated.
///
/// For every game but `match`, [answers] holds the accepted answers and
/// [pairs] is empty. For `match`, [pairs] holds the pairs to match and
/// [answers] is empty.
class Question {
  /// Builds a question. [promptRuns] is worked out from [prompt] when not
  /// given, so the marks in a phase 1 prompt are available straight away.
  Question({
    required this.id,
    required this.game,
    required this.category,
    required this.type,
    required this.prompt,
    this.answers = const [],
    this.pairs = const [],
    this.options,
    this.missingWord = false,
    this.explanation = '',
    this.rule,
    this.meaning,
    this.focus,
    this.hint,
    this.context,
    LadderStage? stage,
    String? item,
    this.unlocksAfter,
    this.fixedStart,
    this.fixedEnd,
    this.ruleId,
    List<PromptRun>? promptRuns,
  }) : promptRuns = promptRuns ?? parsePromptMarks(prompt),
       stage =
           stage ??
           LadderStage.forGame(
             game,
             hasOptions: options != null && options.isNotEmpty,
           ),
       item = item ?? id;

  /// Unique per question. On the ladder `<item>-s<stage>` (FB-0012-s3,
  /// FB-0012-sc1), because a dropped-back mistake has two questions at once.
  final String id;

  /// The stage ladder stage. Taken from the JSON's `stage`, or worked out
  /// from the game when there is none ([LadderStage.forGame]).
  final LadderStage stage;

  /// The id of the mistake (the practice item) this question practises.
  /// Several questions can share one item (a dropped-back mistake;
  /// consolidation rounds). Equal to [id] when the JSON has no `item`.
  final String item;

  /// Optional: the [id] of the question that unlocks this one in the same
  /// session, after a wrong answer dropped the mistake back a stage. The
  /// question stays locked until that one is answered right this session
  /// (the padlocks, step P.2).
  final String? unlocksAfter;

  /// `order` only, optional: text shown as it is before the shuffled words
  /// when the sentence is long (the ordering window, step P.3).
  final String? fixedStart;

  /// `order` only, optional: text shown as it is after the shuffled words.
  final String? fixedEnd;

  /// Whether this question has a [fixedStart] or [fixedEnd].
  bool get hasFixedEnds =>
      (fixedStart?.trim().isNotEmpty ?? false) ||
      (fixedEnd?.trim().isNotEmpty ?? false);

  /// [window] with [fixedStart] before it and [fixedEnd] after it, joined
  /// by single spaces: the whole sentence of a long Sentence ordering
  /// question. Empty parts are left out, so with neither it is [window].
  String withFixedEnds(String window) => [
    fixedStart,
    window,
    fixedEnd,
  ].map((s) => s?.trim() ?? '').where((s) => s.isNotEmpty).join(' ');

  /// `match` only, optional: the rule bank id the round was made from, e.g.
  /// `subj-esperar`. Read from the JSON's `rule` field on a `match`
  /// question; on the other games `rule` is the display rule ([rule]).
  final String? ruleId;

  final GameType game;

  /// The phase, which is the game's phase.
  QuestionPhase get phase => game.phase;

  /// Plain-English label: Prepositions, Verb forms, Sentence structure,
  /// Calque, ... Never the answer pattern.
  final String category;

  final QuestionType type;

  /// The prompt exactly as written in the JSON, marks included:
  /// - `choose_correction`: the learner's original sentence, one span marked.
  /// - `repair`: the learner's original sentence, problem words marked (one
  ///   span or several).
  /// - `fill_gap`: a new sentence containing `___`.
  /// - `match`: a short instruction, e.g. "Match the verb to its preposition".
  /// - `order`: the correct sentence (the game shuffles the words).
  /// - `spot_error`: the sentence as shown, correct or not.
  /// - `translate`: the English version of the sentence, with the part to
  ///   translate marked.
  ///
  /// For display use [promptRuns] or [promptText], which never show the
  /// asterisks.
  final String prompt;

  /// [prompt] split into plain and marked runs. Phase 2 prompts are one
  /// plain run, except a `translate` prompt, which has one marked run.
  final List<PromptRun> promptRuns;

  /// [prompt] without its marks: the sentence as the learner sees it.
  String get promptText => promptRuns.map((r) => r.text).join();

  /// The marked words of a phase 1 or `translate` prompt, in order. Empty
  /// for the other phase 2 games.
  List<String> get markedSpans => [
    for (final run in promptRuns)
      if (run.marked) run.text,
  ];

  /// True when the prompt has marked words (phase 1, and `translate`).
  bool get hasMarks => promptRuns.any((r) => r.marked);

  /// Accepted answers:
  /// - `choose_correction`: the correct replacement(s) for the marked span.
  /// - `repair`: one or more full corrected sentences.
  /// - `fill_gap`: accepted fills.
  /// - `order`: the correct sentence, alternatives allowed.
  /// - `spot_error`: corrected sentence(s); the sentence itself if it was
  ///   already correct.
  /// - `translate`: the corrected Spanish for the marked part, as it was
  ///   saved. One answer only: no other wording is accepted (G7).
  ///
  /// Empty for `match`.
  final List<String> answers;

  /// Pairs for `match`. Empty for the other games.
  final List<MatchPair> pairs;

  /// `choose_correction` (always present) and `fill_gap` (optional: if
  /// `null` the learner types). Never includes the learner's unchanged
  /// original.
  final List<String>? options;

  /// Phase 1 only. True when the mistake is an omitted word: the marked
  /// words are the ones around the omission, and the screen says a word is
  /// missing.
  final bool missingWord;

  /// Shown after answering, in the form "pattern = meaning" where possible.
  final String explanation;

  /// Optional: the rule as a short pattern, e.g. "pensar en + infinitive".
  /// When absent a screen can split [explanation] on " = " instead.
  final String? rule;

  /// Optional: what the rule means, e.g. "to be thinking of doing something".
  final String? meaning;

  /// Optional, mainly for `repair`: a short line shown above the question
  /// naming the language point without giving the answer, e.g. "Verb form
  /// after *espero que*". `null` when absent or blank; screens fall back to
  /// [category].
  final String? focus;

  /// Optional, mainly for `repair`: shown after a wrong first try, before
  /// the second try. Nudges towards the rule without giving the answer, e.g.
  /// "Think about the subjunctive". `null` when absent or blank.
  final String? hint;

  /// Optional: the whole message the mistake came from, shown after
  /// answering for context. Not stored with the question: the app adds it
  /// from the mistake when the questions are read. `null` when there is
  /// none (for example mistakes imported from the old sheet).
  final String? context;

  /// True when there are options to choose from (always for
  /// `choose_correction`; `fill_gap` with options).
  bool get hasOptions => options != null && options!.isNotEmpty;

  /// The corrected sentence to show after checking, or `null` for games
  /// that have none (`fill_gap`, `match`, `order`):
  /// - `choose_correction`: the prompt with the marked span replaced by the
  ///   first accepted answer.
  /// - `repair` and `spot_error`: the first accepted sentence.
  String? get correctedSentence {
    if (answers.isEmpty) return null;
    return switch (game) {
      GameType.chooseCorrection => replaceMarkedSpans(answers.first),
      GameType.repair || GameType.spotError => answers.first,
      _ => null,
    };
  }

  /// The prompt text with its marked words replaced. With one marked span,
  /// [replacement] takes its place. With several (a `repair` prompt), the
  /// whole stretch from the first marked word to the last is replaced.
  String replaceMarkedSpans(String replacement) {
    final first = promptRuns.indexWhere((r) => r.marked);
    if (first < 0) return promptText;
    final last = promptRuns.lastIndexWhere((r) => r.marked);
    final out = StringBuffer();
    for (var i = 0; i < promptRuns.length; i++) {
      if (i == first) {
        out.write(replacement);
      } else if (i < first || i > last) {
        out.write(promptRuns[i].text);
      }
    }
    return out.toString();
  }

  /// Converts back to the JSON shape.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'phase': phase.number,
      'game': game.jsonValue,
      'type': type.jsonValue,
      'category': category,
      'prompt': prompt,
      'answers': game == GameType.match
          ? pairs.map((p) => p.toJson()).toList()
          : answers,
      if (options != null) 'options': options,
      if (missingWord) 'missing_word': true,
      'explanation': explanation,
      if ((ruleId ?? rule) != null) 'rule': ruleId ?? rule,
      if (meaning != null) 'meaning': meaning,
      if (focus != null) 'focus': focus,
      if (hint != null) 'hint': hint,
      if (context != null) 'context': context,
      'stage': stage.jsonValue,
      if (item != id) 'item': item,
      if (unlocksAfter != null) 'unlocks_after': unlocksAfter,
      if (fixedStart != null) 'fixed_start': fixedStart,
      if (fixedEnd != null) 'fixed_end': fixedEnd,
    };
  }

  @override
  String toString() => 'Question($id, ${game.jsonValue})';
}

/// The marker around the problem words of a phase 1 prompt.
const String promptMark = '**';

/// Splits [prompt] into plain and marked runs on `**`.
///
/// Lenient: an unclosed `**` is treated as plain text (the parser rejects
/// it separately with [promptMarkProblem]). Empty runs are dropped.
List<PromptRun> parsePromptMarks(String prompt) {
  final parts = prompt.split(promptMark);
  final closed = parts.length.isOdd;
  final runs = <PromptRun>[];
  for (var i = 0; i < parts.length; i++) {
    final marked = i.isOdd && (closed || i < parts.length - 1);
    if (parts[i].isEmpty) continue;
    runs.add(PromptRun(parts[i], marked: marked));
  }
  return runs;
}

/// Checks the `**…**` marks of a prompt for [game]. Returns a plain-English
/// problem, or `null` when the marks are as the format requires:
/// - phase 1 (`choose_correction`, `repair`): every `**` closed, no empty
///   span, at least one marked span; exactly one for `choose_correction`.
/// - `translate`: every `**` closed, no empty span, exactly one marked
///   span (the part of the English sentence to translate).
/// - the other phase 2 games: no `**` at all.
String? promptMarkProblem(String prompt, GameType game) {
  final parts = prompt.split(promptMark);
  final markCount = parts.length - 1;
  if (!game.marksPrompt) {
    return markCount == 0
        ? null
        : 'a ${game.jsonValue} "prompt" must not contain ** marks '
              '(nothing is marked in phase 2)';
  }
  if (markCount == 0) {
    return game == GameType.translate
        ? 'a translate "prompt" must mark the part to translate with **…**'
        : 'a ${game.jsonValue} "prompt" must mark the problem words '
              'with **…**';
  }
  if (markCount.isOdd) {
    return '"prompt" has an unclosed ** mark';
  }
  for (var i = 1; i < parts.length; i += 2) {
    if (parts[i].trim().isEmpty) {
      return '"prompt" has an empty ** ** mark';
    }
  }
  final spans = markCount ~/ 2;
  if ((game == GameType.chooseCorrection || game == GameType.translate) &&
      spans != 1) {
    return 'a ${game.jsonValue} "prompt" must mark exactly one span, '
        'got $spans';
  }
  return null;
}
