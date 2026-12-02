/// Reads the Test Review tab of the old Spanish Games sheet, exported as a
/// CSV file, into plain rows (practice track, step P.11; decision G8).
///
/// A CSV file is a spreadsheet saved as plain text, one line per row with
/// commas between the cells. Nothing here touches the practice database:
/// `data/test_review_importer.dart` writes what this file reads.
///
/// The columns are found by their header names, never by their position,
/// as the sheet's own script found them (`reviewColumns_` in
/// `docs/games_port_source/test_review.gs.txt`). A row that cannot be read
/// is listed with its reason and never guessed at.
library;

import 'practice_subcategory.dart';
import 'question_builder.dart';
import 'stage_ladder.dart';

/// Splits CSV text into rows of cells.
///
/// A cell in double quotes may hold commas, line breaks and, written twice,
/// double quotes. Lines may end the Windows or the Unix way. A mark some
/// programs put at the very start of a file is dropped. Rows whose cells
/// are all empty are kept, so that row numbers match the spreadsheet's.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  var cellWasQuoted = false;

  void endCell() {
    row.add(cellWasQuoted ? cell.toString() : cell.toString().trim());
    cell.clear();
    cellWasQuoted = false;
  }

  void endRow() {
    endCell();
    rows.add(row);
    row = <String>[];
  }

  final source = text.startsWith('﻿') ? text.substring(1) : text;
  for (var i = 0; i < source.length; i++) {
    final character = source[i];
    if (quoted) {
      if (character == '"') {
        if (i + 1 < source.length && source[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(character);
      }
    } else if (character == '"' && cell.toString().trim().isEmpty) {
      cell.clear();
      quoted = true;
      cellWasQuoted = true;
    } else if (character == ',') {
      endCell();
    } else if (character == '\n') {
      endRow();
    } else if (character == '\r') {
      if (i + 1 < source.length && source[i + 1] == '\n') i++;
      endRow();
    } else {
      cell.write(character);
    }
  }
  if (cell.isNotEmpty || cellWasQuoted || row.isNotEmpty) endRow();
  return rows;
}

/// One mistake read from the Test Review file.
class TestReviewRow {
  const TestReviewRow({
    required this.rowNumber,
    required this.itemId,
    required this.original,
    required this.corrected,
    required this.originalPhrase,
    required this.correctedPhrase,
    required this.explanation,
    required this.source,
    required this.label,
    required this.category,
    required this.subcategory,
    required this.ladderStage,
    required this.lockedStage,
    required this.retired,
  });

  /// The row's number in the spreadsheet (the header row is row 1).
  final int rowNumber;

  /// The sheet's own id for the mistake, for example "FB-0012". A second
  /// import recognises the mistake by it.
  final String itemId;

  /// The text as written and as corrected.
  final String original;
  final String corrected;

  /// The words that differ between the two, found by step P.7's rules.
  final String originalPhrase;
  final String correctedPhrase;

  /// The explanation, or empty when the sheet has none.
  final String explanation;

  /// Where the sheet says the mistake came from, or empty.
  final String source;

  /// The sheet's own category label, with its "Grammar error ·" or
  /// "Language note ·" opening taken off.
  final String label;

  /// One of Corregir's four categories.
  final String category;

  /// The subcategory from decision G4's list. A Grammar mistake always has
  /// one: when its label is in neither table it is Sentence structure, the
  /// broad one. None for Natural phrasing, and for Word Choice when the
  /// label names no subcategory.
  final PracticeSubcategory? subcategory;

  /// Where the mistake stands on the ladder, as step P.2's rank.
  final int ladderStage;

  /// The stage it dropped back from, as a rank, or 0.
  final int lockedStage;

  /// Whether the mistake is finished.
  final bool retired;
}

/// A row of the file that could not be read, and why.
class UnreadableRow {
  const UnreadableRow(this.rowNumber, this.reason, {this.itemId = ''});

  /// The row's number in the spreadsheet (the header row is row 1).
  final int rowNumber;
  final String reason;

  /// The row's Item ID when it has one.
  final String itemId;

  @override
  String toString() =>
      'Row $rowNumber${itemId.isEmpty ? '' : ' ($itemId)'}: $reason';
}

/// What was read from a Test Review file.
class TestReviewFile {
  const TestReviewFile({
    required this.rows,
    required this.unreadable,
    required this.labelsNotInTable,
    this.keyLanguageSkipped = 0,
    this.problem,
  });

  /// The file as a whole could not be used, for the reason given.
  const TestReviewFile.unusable(String this.problem)
    : rows = const [],
      unreadable = const [],
      labelsNotInTable = const [],
      keyLanguageSkipped = 0;

  /// The mistakes that were read, in the file's order.
  final List<TestReviewRow> rows;

  /// The rows that could not be read, each with its reason.
  final List<UnreadableRow> unreadable;

  /// The sheet's category labels that are in neither table, in the order
  /// first met. A Grammar mistake with such a label is read as Sentence
  /// structure, the broad subcategory; any other has no subcategory. The
  /// list is kept so the tables can be completed later.
  final List<String> labelsNotInTable;

  /// How many rows were passed over because their Source Type is "Key
  /// Language": a phrase with an example sentence, not a mistake.
  final int keyLanguageSkipped;

  /// Why the whole file could not be used (a needed column is missing, or
  /// the file is empty), or null when it could.
  final String? problem;
}

/// The header names each column is known by, compared without regard to
/// capitals or spacing. The first of each list is the name the sheet uses
/// today; the others are older or likely names.
const Map<String, List<String>> testReviewHeaders = {
  'itemId': ['item id'],
  'original': ['original phrase', 'original', 'original text', 'your wording'],
  'corrected': [
    'corrected phrase',
    'corrected',
    'corrected text',
    'correction',
  ],
  'label': [
    'error type / language note',
    'error type',
    'category',
    'language point',
  ],
  'explanation': ['explanation', 'correction / explanation', 'rule', 'note'],
  'source': ['source', 'source type', 'session', 'session/topic'],
  // Read on its own as well, to tell Key Language rows from mistakes.
  'sourceType': ['source type'],
  'stage': ['stage'],
  'lockedStage': ['locked stage'],
  'retired': ['retired'],
  'recallComplete': ['recall complete'],
};

/// The sheet's category labels and the subcategory each one maps to
/// (decision G8, point 2). The labels are written as [_plain] leaves them:
/// small letters, with anything that is not a letter or a digit turned
/// into one space. A label that is not here is tried by its opening words.
const Map<String, PracticeSubcategory> testReviewSubcategories = {
  // Grammar: Agreement.
  'agreement': PracticeSubcategory.agreement,
  'noun gender': PracticeSubcategory.agreement,
  'gender': PracticeSubcategory.agreement,
  'gender agreement': PracticeSubcategory.agreement,
  'number agreement': PracticeSubcategory.agreement,
  'gender and number': PracticeSubcategory.agreement,
  'gender and number agreement': PracticeSubcategory.agreement,
  'adjective agreement': PracticeSubcategory.agreement,
  'article agreement': PracticeSubcategory.agreement,
  'noun adjective agreement': PracticeSubcategory.agreement,
  'subject verb agreement': PracticeSubcategory.agreement,
  'verb agreement': PracticeSubcategory.agreement,
  'plural': PracticeSubcategory.agreement,
  'plurals': PracticeSubcategory.agreement,
  // Grammar: Prepositions.
  'preposition': PracticeSubcategory.prepositions,
  'prepositions': PracticeSubcategory.prepositions,
  'wrong preposition': PracticeSubcategory.prepositions,
  'missing preposition': PracticeSubcategory.prepositions,
  'extra preposition': PracticeSubcategory.prepositions,
  'unnecessary preposition': PracticeSubcategory.prepositions,
  'por and para': PracticeSubcategory.prepositions,
  'por vs para': PracticeSubcategory.prepositions,
  'por para': PracticeSubcategory.prepositions,
  'personal a': PracticeSubcategory.prepositions,
  'verb preposition': PracticeSubcategory.prepositions,
  'verb and preposition': PracticeSubcategory.prepositions,
  'verbs with prepositions': PracticeSubcategory.prepositions,
  'preposition after verb': PracticeSubcategory.prepositions,
  // Grammar: Verb forms and tenses.
  'verb form': PracticeSubcategory.verbFormsAndTenses,
  'verb forms': PracticeSubcategory.verbFormsAndTenses,
  'verb forms and tenses': PracticeSubcategory.verbFormsAndTenses,
  'verb tense': PracticeSubcategory.verbFormsAndTenses,
  'verb tenses': PracticeSubcategory.verbFormsAndTenses,
  'tense': PracticeSubcategory.verbFormsAndTenses,
  'tenses': PracticeSubcategory.verbFormsAndTenses,
  'past tense': PracticeSubcategory.verbFormsAndTenses,
  'past tenses': PracticeSubcategory.verbFormsAndTenses,
  'preterite': PracticeSubcategory.verbFormsAndTenses,
  'imperfect': PracticeSubcategory.verbFormsAndTenses,
  'preterite and imperfect': PracticeSubcategory.verbFormsAndTenses,
  'preterite vs imperfect': PracticeSubcategory.verbFormsAndTenses,
  'future tense': PracticeSubcategory.verbFormsAndTenses,
  'conditional': PracticeSubcategory.verbFormsAndTenses,
  'present perfect': PracticeSubcategory.verbFormsAndTenses,
  'conjugation': PracticeSubcategory.verbFormsAndTenses,
  'verb conjugation': PracticeSubcategory.verbFormsAndTenses,
  'irregular verbs': PracticeSubcategory.verbFormsAndTenses,
  'infinitive': PracticeSubcategory.verbFormsAndTenses,
  'gerund': PracticeSubcategory.verbFormsAndTenses,
  'imperative': PracticeSubcategory.verbFormsAndTenses,
  // Grammar: Subjunctive.
  'subjunctive': PracticeSubcategory.subjunctive,
  'present subjunctive': PracticeSubcategory.subjunctive,
  'imperfect subjunctive': PracticeSubcategory.subjunctive,
  'subjunctive mood': PracticeSubcategory.subjunctive,
  // Grammar: Ser and estar.
  'ser and estar': PracticeSubcategory.serAndEstar,
  'ser vs estar': PracticeSubcategory.serAndEstar,
  'ser estar': PracticeSubcategory.serAndEstar,
  // Grammar: Articles.
  'article': PracticeSubcategory.articles,
  'articles': PracticeSubcategory.articles,
  'definite article': PracticeSubcategory.articles,
  'indefinite article': PracticeSubcategory.articles,
  'missing article': PracticeSubcategory.articles,
  'extra article': PracticeSubcategory.articles,
  'unnecessary article': PracticeSubcategory.articles,
  'al and del': PracticeSubcategory.articles,
  'contractions': PracticeSubcategory.articles,
  // Grammar: Pronouns.
  'pronoun': PracticeSubcategory.pronouns,
  'pronouns': PracticeSubcategory.pronouns,
  'object pronoun': PracticeSubcategory.pronouns,
  'object pronouns': PracticeSubcategory.pronouns,
  'direct object pronouns': PracticeSubcategory.pronouns,
  'indirect object pronouns': PracticeSubcategory.pronouns,
  'pronoun placement': PracticeSubcategory.pronouns,
  'reflexive verbs': PracticeSubcategory.pronouns,
  'reflexive pronouns': PracticeSubcategory.pronouns,
  'subject pronouns': PracticeSubcategory.pronouns,
  'redundant pronoun': PracticeSubcategory.pronouns,
  'se': PracticeSubcategory.pronouns,
  // Grammar: Sentence structure.
  'sentence structure': PracticeSubcategory.sentenceStructure,
  'word order': PracticeSubcategory.sentenceStructure,
  'question words': PracticeSubcategory.sentenceStructure,
  'comparisons': PracticeSubcategory.sentenceStructure,
  'comparatives': PracticeSubcategory.sentenceStructure,
  'relative clauses': PracticeSubcategory.sentenceStructure,
  'relative pronouns': PracticeSubcategory.sentenceStructure,
  'negation': PracticeSubcategory.sentenceStructure,
  'conjunctions': PracticeSubcategory.sentenceStructure,
  // Spelling.
  'accent': PracticeSubcategory.writtenAccents,
  'accents': PracticeSubcategory.writtenAccents,
  'written accent': PracticeSubcategory.writtenAccents,
  'written accents': PracticeSubcategory.writtenAccents,
  'accent marks': PracticeSubcategory.writtenAccents,
  'missing accent': PracticeSubcategory.writtenAccents,
  'spelling': PracticeSubcategory.letters,
  'letters': PracticeSubcategory.letters,
  'typo': PracticeSubcategory.letters,
  'punctuation': PracticeSubcategory.punctuationAndCapitals,
  'capitals': PracticeSubcategory.punctuationAndCapitals,
  'capitalisation': PracticeSubcategory.punctuationAndCapitals,
  'capitalization': PracticeSubcategory.punctuationAndCapitals,
  'punctuation and capitals': PracticeSubcategory.punctuationAndCapitals,
  // Word Choice.
  'false friend': PracticeSubcategory.falseFriends,
  'false friends': PracticeSubcategory.falseFriends,
  'false cognate': PracticeSubcategory.falseFriends,
  'false cognates': PracticeSubcategory.falseFriends,
  'mixed up pairs': PracticeSubcategory.mixedUpPairs,
  'confused pair': PracticeSubcategory.mixedUpPairs,
  'confused pairs': PracticeSubcategory.mixedUpPairs,
  'saber and conocer': PracticeSubcategory.mixedUpPairs,
  'saber vs conocer': PracticeSubcategory.mixedUpPairs,
  'pedir and preguntar': PracticeSubcategory.mixedUpPairs,
  'pedir vs preguntar': PracticeSubcategory.mixedUpPairs,
};

/// Labels that name one of the four categories without naming a
/// subcategory. They are known, so they are not reported as missing from
/// the table.
const Map<String, String> testReviewCategories = {
  'grammar': PracticeCategory.grammar,
  'word choice': PracticeCategory.wordChoice,
  'vocabulary': PracticeCategory.wordChoice,
  'natural phrasing': PracticeCategory.naturalPhrasing,
  'natural language': PracticeCategory.naturalPhrasing,
  'collocation': PracticeCategory.naturalPhrasing,
  'collocations': PracticeCategory.naturalPhrasing,
  'idiom': PracticeCategory.naturalPhrasing,
  'idioms': PracticeCategory.naturalPhrasing,
  'set phrase': PracticeCategory.naturalPhrasing,
  'set phrases': PracticeCategory.naturalPhrasing,
  'literal translation': PracticeCategory.naturalPhrasing,
  'calque': PracticeCategory.naturalPhrasing,
};

/// The opening word or words of a Spanish label, and the subcategory they
/// map to. Used only when the whole label is not in
/// [testReviewSubcategories]: the sheet's labels often name the general
/// point and then the particular case, as in "Género: la cárcel" or
/// "Subjuntivo tras querer que". Written as [_plain] leaves them, so
/// without capitals or accents. Where two openings both fit, the longer
/// one decides.
const Map<String, PracticeSubcategory> testReviewSubcategoryOpenings = {
  // Grammar: Agreement.
  'genero': PracticeSubcategory.agreement,
  'concordancia': PracticeSubcategory.agreement,
  // Grammar: Prepositions.
  'a personal': PracticeSubcategory.prepositions,
  'preposicion': PracticeSubcategory.prepositions,
  'preposiciones': PracticeSubcategory.prepositions,
  'regimen': PracticeSubcategory.prepositions,
  // Grammar: Subjunctive.
  'subjuntivo': PracticeSubcategory.subjunctive,
  // Grammar: Articles.
  'articulo': PracticeSubcategory.articles,
  // Grammar: Pronouns.
  'pronombre': PracticeSubcategory.pronouns,
  'verbo pronominal': PracticeSubcategory.pronouns,
  // Grammar: Verb forms and tenses.
  'conjugacion': PracticeSubcategory.verbFormsAndTenses,
  'infinitivo': PracticeSubcategory.verbFormsAndTenses,
  'imperfecto': PracticeSubcategory.verbFormsAndTenses,
  'preterito': PracticeSubcategory.verbFormsAndTenses,
  'gerundio': PracticeSubcategory.verbFormsAndTenses,
  'verbo conjugado': PracticeSubcategory.verbFormsAndTenses,
  // Grammar: Ser and estar.
  'ser estar': PracticeSubcategory.serAndEstar,
  // Grammar: Sentence structure.
  'locucion': PracticeSubcategory.sentenceStructure,
  'construccion': PracticeSubcategory.sentenceStructure,
  'relativa': PracticeSubcategory.sentenceStructure,
  'interrogativa': PracticeSubcategory.sentenceStructure,
  'interrogativo': PracticeSubcategory.sentenceStructure,
};

/// The opening word or words of a Spanish label that name one of the four
/// categories without naming a subcategory. Used like
/// [testReviewSubcategoryOpenings].
const Map<String, String> testReviewCategoryOpenings = {
  'vocabulario': PracticeCategory.wordChoice,
};

/// The entry of [openings] whose key is the whole of [plainLabel] or its
/// opening words, or null when there is none. The longest key that fits
/// decides.
T? _byOpening<T>(Map<String, T> openings, String plainLabel) {
  String? best;
  for (final opening in openings.keys) {
    if (plainLabel != opening && !plainLabel.startsWith('$opening ')) {
      continue;
    }
    if (best == null || opening.length > best.length) best = opening;
  }
  return best == null ? null : openings[best];
}

/// Written accents and the two dots on "ü" taken off, and "ñ" kept.
const Map<String, String> _withoutAccents = {
  'á': 'a',
  'é': 'e',
  'í': 'i',
  'ó': 'o',
  'ú': 'u',
  'ü': 'u',
};

/// Small letters without written accents, with every run of anything that
/// is not a letter or a digit turned into one space. Labels are compared
/// in this form, so capitals, accents and punctuation do not matter.
String _plain(String value) => value
    .toLowerCase()
    .split('')
    .map((letter) => _withoutAccents[letter] ?? letter)
    .join()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

/// A header as it is compared: small letters, single spaces.
String _header(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

bool _yes(String value) =>
    const {'yes', 'y', 'true', '1'}.contains(value.trim().toLowerCase());

/// A Stage or Locked Stage cell as a rank in Corregir's ladder, or null
/// when the cell holds something else.
///
/// The sheet wrote 1 to 5, C for consolidation and R for retired, and left
/// the cell empty for a mistake not on the ladder yet. Corregir's ladder
/// has a sixth stage before consolidation (step P.10), so C and R sit one
/// rank higher here than in the sheet's script.
int? testReviewRank(String cell) {
  final text = cell.trim().toLowerCase();
  if (text.isEmpty) return notOnLadderRank;
  if (RegExp(r'^[1-5](\.0+)?$').hasMatch(text)) {
    return int.parse(text.substring(0, 1));
  }
  if (text == 'c' || text == 'consolidation') return consolidationRank;
  if (text == 'r' || text == 'retired') return retiredRank;
  return null;
}

/// Reads the text of a Test Review CSV file.
TestReviewFile readTestReview(String csvText) {
  final table = parseCsv(csvText);
  if (table.isEmpty || table.first.every((cell) => cell.isEmpty)) {
    return const TestReviewFile.unusable(
      'The file is empty or has no header row.',
    );
  }
  final headers = [for (final cell in table.first) _header(cell)];
  int column(String key) {
    for (final name in testReviewHeaders[key]!) {
      final at = headers.indexOf(name);
      if (at >= 0) return at;
    }
    return -1;
  }

  final columns = {for (final key in testReviewHeaders.keys) key: column(key)};
  // The sheet has three columns headed "Passed"; the one that belongs to
  // the recall is the column straight after "Recall Complete".
  final recallPassed = columns['recallComplete']! >= 0
      ? columns['recallComplete']! + 1
      : -1;

  final missing = [
    for (final key in const ['itemId', 'original', 'corrected'])
      if (columns[key]! < 0) '"${testReviewHeaders[key]!.first}"',
  ];
  if (missing.isNotEmpty) {
    final found = [
      for (final cell in table.first)
        if (cell.trim().isNotEmpty) '"${cell.trim()}"',
    ];
    return TestReviewFile.unusable(
      'The file has no column headed ${missing.join(' or ')} (capitals do '
      'not matter). The headers found were: ${found.join(', ')}.',
    );
  }

  final rows = <TestReviewRow>[];
  final unreadable = <UnreadableRow>[];
  final labelsNotInTable = <String>[];
  final seenIds = <String>{};
  var keyLanguageSkipped = 0;

  for (var index = 1; index < table.length; index++) {
    final cells = table[index];
    if (cells.every((cell) => cell.trim().isEmpty)) continue;
    final rowNumber = index + 1;
    String cell(String key) {
      final at = columns[key]!;
      return at >= 0 && at < cells.length ? cells[at].trim() : '';
    }

    // A Key Language row is a phrase with an example sentence, not a
    // mistake, so it is passed over before anything else is asked of it.
    if (_plain(cell('sourceType')) == 'key language') {
      keyLanguageSkipped++;
      continue;
    }

    final itemId = cell('itemId');
    void reject(String reason) =>
        unreadable.add(UnreadableRow(rowNumber, reason, itemId: itemId));

    if (itemId.isEmpty) {
      reject('it has no Item ID');
      continue;
    }
    if (!seenIds.add(itemId)) {
      reject('its Item ID is already used by an earlier row');
      continue;
    }
    final original = cell('original');
    final corrected = cell('corrected');
    if (original.isEmpty) {
      reject('it has no original text');
      continue;
    }
    if (corrected.isEmpty) {
      reject('it has no corrected text');
      continue;
    }
    final change = findChange(
      QuestionSource(
        id: itemId,
        originalSentence: original,
        correctedSentence: corrected,
      ),
    );
    if (change == null) {
      reject('its original and corrected text do not differ in any word');
      continue;
    }

    final stage = testReviewRank(cell('stage'));
    if (stage == null) {
      reject('its Stage, "${cell('stage')}", is not 1 to 5, C, R or empty');
      continue;
    }
    final locked = testReviewRank(cell('lockedStage'));
    if (locked == null || locked == 1 || locked > 5) {
      reject(
        'its Locked Stage, "${cell('lockedStage')}", is not 2 to 5 or empty',
      );
      continue;
    }
    final recallDone =
        recallPassed >= 0 &&
        recallPassed < cells.length &&
        _yes(cells[recallPassed]);
    // Finished: marked R, or marked in a Retired column, or, as the
    // sheet's script counted it, not on the ladder with its recall passed.
    final retired =
        stage == retiredRank ||
        _yes(cell('retired')) ||
        (stage == notOnLadderRank && recallDone);

    // "Grammar error · Noun gender" is the kind of point, then its label.
    final labelCell = cell('label');
    final dot = labelCell.indexOf('·');
    final kind = _plain(dot >= 0 ? labelCell.substring(0, dot) : labelCell);
    final label = dot >= 0 ? labelCell.substring(dot + 1).trim() : labelCell;
    final isNote = kind.startsWith('language note') || kind == 'suggestion';
    final plainLabel = _plain(label);
    // The whole label first; failing that, its opening word or words, in
    // Spanish and then in English. The English openings are the whole
    // labels of the first table, so a label that joins two points goes by
    // the first: "Articles and agreement" is read as Articles.
    final matched =
        testReviewSubcategories[plainLabel] ??
        (testReviewCategories.containsKey(plainLabel)
            ? null
            : _byOpening(testReviewSubcategoryOpenings, plainLabel) ??
                  _byOpening(testReviewSubcategories, plainLabel));
    final namedCategory =
        testReviewCategories[plainLabel] ??
        _byOpening(testReviewCategoryOpenings, plainLabel);
    var subcategory = matched;
    final String category;
    if (matched != null) {
      category = matched.category;
    } else if (namedCategory != null) {
      category = namedCategory;
    } else {
      category = isNote
          ? PracticeCategory.naturalPhrasing
          : PracticeCategory.grammar;
      final onlyTheKind =
          dot < 0 && (isNote || kind.startsWith('grammar error'));
      if (plainLabel.isNotEmpty &&
          !onlyTheKind &&
          !labelsNotInTable.contains(label)) {
        labelsNotInTable.add(label);
      }
      // A Grammar mistake whose label matches nothing goes to the broad
      // subcategory, which decision G4 defines as taking any other grammar
      // point (Andrew, 2 Dec 2026, for the moment). Its label stays on the
      // list above.
      if (!isNote) subcategory = PracticeSubcategory.sentenceStructure;
    }

    rows.add(
      TestReviewRow(
        rowNumber: rowNumber,
        itemId: itemId,
        original: original,
        corrected: corrected,
        originalPhrase: change.writtenStretch.join(' '),
        correctedPhrase: change.correctedStretch.join(' '),
        explanation: cell('explanation'),
        source: cell('source'),
        label: label,
        category: category,
        subcategory: subcategory,
        ladderStage: retired ? retiredRank : stage,
        lockedStage: retired ? notOnLadderRank : locked,
        retired: retired,
      ),
    );
  }

  return TestReviewFile(
    rows: rows,
    unreadable: unreadable,
    labelsNotInTable: labelsNotInTable,
    keyLanguageSkipped: keyLanguageSkipped,
  );
}

/// What was read from a Feedback file: the explanation of each mistake, by
/// its Item ID where the file has that column, and by the learner's own
/// wording.
class FeedbackExplanations {
  const FeedbackExplanations({
    this.byItemId = const {},
    this.byWording = const {},
  }) : problem = null;

  /// The file could not be used, for the reason given.
  const FeedbackExplanations.unusable(String this.problem)
    : byItemId = const {},
      byWording = const {};

  /// Each Item ID that has an explanation, and that explanation. Empty
  /// when the file has no Item ID column.
  final Map<String, String> byItemId;

  /// Each wording that has an explanation, and that explanation. The
  /// wording is kept as [_wordingKey] leaves it.
  final Map<String, String> byWording;

  /// Why the file could not be used, or null when it could.
  final String? problem;

  /// The explanation for the mistake with this Item ID and this original
  /// text, or null when the file has none. The Item ID is tried first.
  /// The wording counts only when it is the same, letter for letter, as
  /// the mistake's original text; nothing is matched by likeness.
  String? explanationFor({required String itemId, required String original}) =>
      byItemId[itemId] ?? byWording[_wordingKey(original)];
}

/// A wording as it is compared: outer spaces taken off and each run of
/// spaces made one. Capitals, accents and punctuation all count.
String _wordingKey(String value) =>
    value.replaceAll(RegExp(r'\s+'), ' ').trim();

/// The header names the Feedback file's columns are known by, compared
/// without regard to capitals or spacing.
const Map<String, List<String>> feedbackHeaders = {
  'itemId': ['item id'],
  'wording': ['your wording', 'original phrase', 'original'],
  'explanation': [
    'correction / explanation',
    'correction/explanation',
    'explanation',
  ],
};

/// Reads the text of a Feedback CSV file (an export of the Feedback tab of
/// the old sheet) for the explanation of each mistake.
///
/// The columns are found by their header names. The file needs the
/// explanation column and at least one column to match on: "Item ID", or
/// "Your wording". A row with no explanation is passed over. When an Item
/// ID or a wording appears on more than one row, the first row that has an
/// explanation is the one kept.
FeedbackExplanations readFeedbackExplanations(String csvText) {
  final table = parseCsv(csvText);
  if (table.isEmpty || table.first.every((cell) => cell.isEmpty)) {
    return const FeedbackExplanations.unusable(
      'The Feedback file is empty or has no header row.',
    );
  }
  final headers = [for (final cell in table.first) _header(cell)];
  int column(String key) {
    for (final name in feedbackHeaders[key]!) {
      final at = headers.indexOf(name);
      if (at >= 0) return at;
    }
    return -1;
  }

  final idAt = column('itemId');
  final wordingAt = column('wording');
  final explanationAt = column('explanation');
  if (explanationAt < 0) {
    return const FeedbackExplanations.unusable(
      'The Feedback file has no column headed "Correction / explanation" '
      'or "Explanation" (capitals do not matter).',
    );
  }
  if (idAt < 0 && wordingAt < 0) {
    return const FeedbackExplanations.unusable(
      'The Feedback file has no column headed "Item ID" and none headed '
      '"Your wording" (capitals do not matter), so its explanations cannot '
      'be matched to the mistakes.',
    );
  }

  final byItemId = <String, String>{};
  final byWording = <String, String>{};
  for (final cells in table.skip(1)) {
    String cell(int at) => at >= 0 && at < cells.length ? cells[at].trim() : '';
    final explanation = cell(explanationAt);
    if (explanation.isEmpty) continue;
    final itemId = cell(idAt);
    if (itemId.isNotEmpty) byItemId.putIfAbsent(itemId, () => explanation);
    final wording = _wordingKey(cell(wordingAt));
    if (wording.isNotEmpty) byWording.putIfAbsent(wording, () => explanation);
  }
  return FeedbackExplanations(byItemId: byItemId, byWording: byWording);
}

/// A Feedback explanation with the correction taken off its front.
///
/// The Feedback tab writes the correction and then the explanation in one
/// cell, as in "lasaña al horno. «Al horno» describes the cooking method."
/// When the cell opens with [corrected], the mistake's corrected text,
/// that opening and the full stop after it are removed, so the explanation
/// does not begin by giving the answer. A cell that does not open with it
/// is returned as it is. A cell that holds the correction and nothing else
/// gives an empty explanation.
String explanationWithoutCorrection(String explanation, String corrected) {
  final text = explanation.trim();
  var opening = corrected.trim();
  while (opening.isNotEmpty && '.!?…'.contains(opening[opening.length - 1])) {
    opening = opening.substring(0, opening.length - 1).trimRight();
  }
  if (opening.isEmpty ||
      !text.toLowerCase().startsWith(opening.toLowerCase())) {
    return text;
  }
  final rest = text.substring(opening.length);
  // The correction must end there: the next thing is a sentence end, not
  // the middle of a longer sentence.
  if (rest.isNotEmpty && !'.!?…'.contains(rest[0])) return text;
  return rest.replaceFirst(RegExp(r'^[.!?…\s]+'), '');
}
