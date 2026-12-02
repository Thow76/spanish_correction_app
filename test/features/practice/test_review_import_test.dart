// Offline tests for the one-off import of the old Test Review sheet
// (practice track, step P.11), on a small made-up CSV file and a practice
// database held in memory: nothing is written to disk, nothing is sent
// anywhere and no AI is called.
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/features/practice/data/practice_database.dart';
import 'package:spanish_correction_app/features/practice/data/practice_item_question_source.dart';
import 'package:spanish_correction_app/features/practice/data/test_review_importer.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';
import 'package:spanish_correction_app/features/practice/domain/question.dart';
import 'package:spanish_correction_app/features/practice/domain/question_builder.dart';
import 'package:spanish_correction_app/features/practice/domain/stage_ladder.dart';
import 'package:spanish_correction_app/features/practice/domain/test_review_csv.dart';

/// The sheet's header row, in the sheet's own order, with its three
/// columns headed "Passed".
const _headers =
    'Error Type / Language Note,Original Phrase,Corrected Phrase,'
    'Test 1 Complete,Passed,Needs Resit,Resit Complete,Passed,'
    'Recall Complete,Passed,Item ID,Source Type,Rule ID,Last Practised,'
    'Stage,Locked Stage,Last Result,Explanation';

/// One row in that order. Cells are quoted, so they may hold commas.
String _row({
  String label = 'Grammar error · Prepositions',
  String original = 'Estoy pensando de cambiar de trabajo.',
  String corrected = 'Estoy pensando en cambiar de trabajo.',
  String recallPassed = '',
  String id = 'FB-0001',
  String source = 'Feedback',
  String stage = '',
  String locked = '',
  String explanation = '',
}) => [
  label,
  original,
  corrected,
  '',
  '',
  '',
  '',
  '',
  '',
  recallPassed,
  id,
  source,
  '',
  '',
  stage,
  locked,
  '',
  explanation,
].map((cell) => '"${cell.replaceAll('"', '""')}"').join(',');

String _file(List<String> rows) => [_headers, ...rows].join('\n');

/// A pretend app bundle holding the given files.
class _Bundle extends CachingAssetBundle {
  _Bundle(this.files);

  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    final text = files[key];
    if (text == null) throw StateError('Unable to load asset: $key');
    return ByteData.sublistView(utf8.encode(text));
  }
}

void main() {
  group('reading CSV text', () {
    test('splits rows and cells, trimming cells that are not quoted', () {
      expect(parseCsv('a, b ,c\n1,2,3'), [
        ['a', 'b', 'c'],
        ['1', '2', '3'],
      ]);
    });

    test('keeps commas, line breaks and doubled quotes inside quoted '
        'cells', () {
      expect(parseCsv('"uno, dos","dijo ""hola""","línea\notra"\r\nx,y,z'), [
        ['uno, dos', 'dijo "hola"', 'línea\notra'],
        ['x', 'y', 'z'],
      ]);
    });

    test('drops the mark at the start of a file and a last empty line', () {
      expect(parseCsv('﻿a,b\n1,2\n'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('keeps empty cells', () {
      expect(parseCsv('a,,c\n,,'), [
        ['a', '', 'c'],
        ['', '', ''],
      ]);
    });
  });

  group('reading the Stage and Locked Stage cells', () {
    test('1 to 5 are the same stages, however the sheet wrote them', () {
      expect(testReviewRank('1'), 1);
      expect(testReviewRank(' 3 '), 3);
      expect(testReviewRank('5.0'), 5);
    });

    test('empty is not on the ladder yet', () {
      expect(testReviewRank(''), notOnLadderRank);
    });

    test('C is consolidation and R is retired, in Corregir\'s ranks', () {
      expect(testReviewRank('C'), consolidationRank);
      expect(testReviewRank('consolidation'), consolidationRank);
      expect(testReviewRank('r'), retiredRank);
      expect(testReviewRank('Retired'), retiredRank);
    });

    test('anything else is not read', () {
      expect(testReviewRank('6'), isNull);
      expect(testReviewRank('0'), isNull);
      expect(testReviewRank('soon'), isNull);
    });
  });

  group('reading a Test Review file', () {
    test('reads one mistake per row by the header names', () {
      final file = readTestReview(
        _file([
          _row(
            id: 'FB-0007',
            stage: '3',
            locked: '4',
            explanation: 'pensar en + infinitive',
          ),
        ]),
      );

      expect(file.problem, isNull);
      expect(file.unreadable, isEmpty);
      final row = file.rows.single;
      expect(row.rowNumber, 2);
      expect(row.itemId, 'FB-0007');
      expect(row.original, 'Estoy pensando de cambiar de trabajo.');
      expect(row.corrected, 'Estoy pensando en cambiar de trabajo.');
      expect(row.originalPhrase, 'de');
      expect(row.correctedPhrase, 'en');
      expect(row.explanation, 'pensar en + infinitive');
      expect(row.source, 'Feedback');
      expect(row.label, 'Prepositions');
      expect(row.category, PracticeCategory.grammar);
      expect(row.subcategory, PracticeSubcategory.prepositions);
      expect(row.ladderStage, 3);
      expect(row.lockedStage, 4);
      expect(row.retired, isFalse);
    });

    test('finds the columns wherever they sit and whatever their '
        'capitals', () {
      final file = readTestReview(
        'STAGE,corrected phrase,item id,Original  Phrase\n'
        '2,Tengo que irme.,FB-0002,Tengo irme.',
      );

      final row = file.rows.single;
      expect(row.itemId, 'FB-0002');
      expect(row.original, 'Tengo irme.');
      expect(row.corrected, 'Tengo que irme.');
      expect(row.ladderStage, 2);
      expect(row.explanation, '');
    });

    test('a file without a needed column is not used, and says which '
        'headers it found', () {
      final file = readTestReview('Item ID,Stage\nFB-0001,2');

      expect(file.rows, isEmpty);
      expect(file.problem, contains('"original phrase"'));
      expect(file.problem, contains('"corrected phrase"'));
      expect(file.problem, contains('"Item ID", "Stage"'));
    });

    test('an empty file is not used', () {
      expect(readTestReview('').problem, isNotNull);
      expect(readTestReview('\n').problem, isNotNull);
    });

    test('empty rows are passed over without a word', () {
      final file = readTestReview(
        '${_file([_row()])}\n,,,,,,,,,,,,,,,,,\n${_row(id: 'FB-0002')}',
      );

      expect([for (final row in file.rows) row.itemId], ['FB-0001', 'FB-0002']);
      expect(file.rows.last.rowNumber, 4);
      expect(file.unreadable, isEmpty);
    });
  });

  group('stage, locked stage and retired', () {
    TestReviewRow read(String row) => readTestReview(_file([row])).rows.single;

    test('an empty Stage is a mistake not on the ladder yet', () {
      final row = read(_row());
      expect(row.ladderStage, notOnLadderRank);
      expect(row.lockedStage, notOnLadderRank);
      expect(row.retired, isFalse);
    });

    test('C is consolidation', () {
      final row = read(_row(stage: 'C'));
      expect(row.ladderStage, consolidationRank);
      expect(row.retired, isFalse);
    });

    test('R is retired, with nothing locked', () {
      final row = read(_row(stage: 'R', locked: '3'));
      expect(row.ladderStage, retiredRank);
      expect(row.lockedStage, notOnLadderRank);
      expect(row.retired, isTrue);
    });

    test('an empty Stage with its recall passed is retired, as the sheet '
        'counted it', () {
      final row = read(_row(recallPassed: 'Yes'));
      expect(row.retired, isTrue);
      expect(row.ladderStage, retiredRank);
    });

    test('a mistake on the ladder is not retired by an old recall pass', () {
      final row = read(_row(stage: '2', recallPassed: 'Yes'));
      expect(row.retired, isFalse);
      expect(row.ladderStage, 2);
    });

    test('a Retired column, when the file has one, is read too', () {
      final file = readTestReview(
        'Item ID,Original Phrase,Corrected Phrase,Stage,Retired\n'
        'FB-0001,Tengo irme.,Tengo que irme.,4,yes\n'
        'FB-0002,Soy cansado.,Estoy cansado.,4,',
      );
      expect(file.rows[0].retired, isTrue);
      expect(file.rows[1].retired, isFalse);
      expect(file.rows[1].ladderStage, 4);
    });
  });

  group('the old category label', () {
    TestReviewRow read(String label) =>
        readTestReview(_file([_row(label: label)])).rows.single;

    test('"Noun gender", "Adjective agreement" and "Article agreement" map '
        'to Grammar: Agreement', () {
      for (final label in const [
        'Noun gender',
        'Adjective agreement',
        'Article agreement',
      ]) {
        final row = read('Grammar error · $label');
        expect(row.category, PracticeCategory.grammar, reason: label);
        expect(row.subcategory, PracticeSubcategory.agreement, reason: label);
      }
    });

    test('capitals and punctuation in the label do not matter', () {
      expect(
        read('Grammar error · SER/ESTAR').subcategory,
        PracticeSubcategory.serAndEstar,
      );
      expect(
        read('Grammar error ·  por  vs.  para ').subcategory,
        PracticeSubcategory.prepositions,
      );
    });

    test('a label that belongs to another category moves the mistake '
        'there', () {
      final accent = read('Grammar error · Accents');
      expect(accent.category, PracticeCategory.spelling);
      expect(accent.subcategory, PracticeSubcategory.writtenAccents);

      final friend = read('Language note · False friends');
      expect(friend.category, PracticeCategory.wordChoice);
      expect(friend.subcategory, PracticeSubcategory.falseFriends);
    });

    test('a label not in the table leaves the subcategory empty, and is '
        'listed once', () {
      final file = readTestReview(
        _file([
          _row(id: 'FB-0001', label: 'Grammar error · Time expressions'),
          _row(id: 'FB-0002', label: 'Grammar error · Time expressions'),
          _row(id: 'FB-0003', label: 'Language note · Register'),
        ]),
      );

      expect(file.rows[0].category, PracticeCategory.grammar);
      expect(file.rows[0].subcategory, isNull);
      expect(file.rows[2].category, PracticeCategory.naturalPhrasing);
      expect(file.rows[2].subcategory, isNull);
      expect(file.labelsNotInTable, ['Time expressions', 'Register']);
    });

    test('a label that only names a category is known and has no '
        'subcategory', () {
      final file = readTestReview(
        _file([_row(label: 'Language note · Collocations')]),
      );

      expect(file.rows.single.category, PracticeCategory.naturalPhrasing);
      expect(file.rows.single.subcategory, isNull);
      expect(file.labelsNotInTable, isEmpty);
    });

    test('with no label at all, the kind of point decides the category', () {
      expect(read('Grammar error').category, PracticeCategory.grammar);
      expect(read('Language note').category, PracticeCategory.naturalPhrasing);
      expect(read('').category, PracticeCategory.grammar);
      expect(
        readTestReview(_file([_row(label: 'Language note')])).labelsNotInTable,
        isEmpty,
      );
    });

    test('every subcategory in the table sits under its own category', () {
      for (final entry in testReviewSubcategories.entries) {
        expect(
          PracticeSubcategory.forCategory(entry.value.category),
          contains(entry.value),
          reason: entry.key,
        );
      }
    });
  });

  group('rows that cannot be read are listed, not guessed', () {
    test('each with its row number and its reason', () {
      final file = readTestReview(
        _file([
          _row(id: 'FB-0001'),
          _row(id: ''),
          _row(id: 'FB-0003', original: ''),
          _row(id: 'FB-0004', corrected: ''),
          _row(
            id: 'FB-0005',
            corrected: 'Estoy pensando de cambiar de trabajo.',
          ),
          _row(id: 'FB-0006', stage: 'soon'),
          _row(id: 'FB-0007', locked: '9'),
          _row(id: 'FB-0001', stage: '2'),
          _row(id: 'FB-0009', stage: '5'),
        ]),
      );

      expect([for (final row in file.rows) row.itemId], ['FB-0001', 'FB-0009']);
      expect(
        [for (final row in file.unreadable) row.toString()],
        [
          'Row 3: it has no Item ID',
          'Row 4 (FB-0003): it has no original text',
          'Row 5 (FB-0004): it has no corrected text',
          'Row 6 (FB-0005): its original and corrected text do not differ in '
              'any word',
          'Row 7 (FB-0006): its Stage, "soon", is not 1 to 5, C, R or empty',
          'Row 8 (FB-0007): its Locked Stage, "9", is not 2 to 5 or empty',
          'Row 9 (FB-0001): its Item ID is already used by an earlier row',
        ],
      );
      // The first row with an id keeps its own stage.
      expect(file.rows.first.ladderStage, notOnLadderRank);
    });
  });

  group('importing into the practice database', () {
    late PracticeDatabase database;
    late TestReviewImporter importer;
    final importedAt = DateTime(2026, 12, 2, 9);

    setUp(() {
      database = PracticeDatabase(
        NativeDatabase.memory(),
        clock: () => importedAt,
      );
      importer = TestReviewImporter(database);
    });

    tearDown(() => database.close());

    Future<List<PracticeItem>> items() => (database.select(
      database.practiceItems,
    )..orderBy([(row) => OrderingTerm(expression: row.id)])).get();

    final file = _file([
      _row(
        id: 'FB-0001',
        stage: '3',
        locked: '4',
        explanation: 'pensar en + infinitive',
      ),
      _row(
        id: 'FB-0002',
        label: 'Grammar error · Noun gender',
        original: 'El problema es muy seria.',
        corrected: 'El problema es muy serio.',
        stage: 'R',
      ),
      _row(
        id: 'FB-0003',
        label: 'Grammar error · Time expressions',
        original: 'Vivo aquí desde hace dos años, creo.',
        corrected: 'Vivo aquí desde hace dos años, pienso.',
      ),
      _row(id: '', original: 'Sin número.'),
    ]);

    test('writes one practice item per mistake, with its stage, locked '
        'stage and retired state', () async {
      final result = await importer.import(file);

      expect(result.imported, 3);
      expect(result.alreadyThere, 0);
      expect(result.problem, isNull);

      final stored = await items();
      expect(
        [for (final item in stored) item.id],
        ['FB-0001', 'FB-0002', 'FB-0003'],
      );

      final first = stored[0];
      expect(first.language, 'spanish');
      expect(first.originalSentence, 'Estoy pensando de cambiar de trabajo.');
      expect(first.correctedSentence, 'Estoy pensando en cambiar de trabajo.');
      expect(first.originalPhrase, 'de');
      expect(first.correctedPhrase, 'en');
      expect(first.explanation, 'pensar en + infinitive');
      expect(first.category, 'Grammar');
      expect(first.subcategory, PracticeSubcategory.prepositions);
      expect(first.contextText, 'Estoy pensando de cambiar de trabajo.');
      expect(first.savedCorrectionId, isNull);
      expect(first.chatId, isNull);
      expect(first.ladderStage, 3);
      expect(first.lockedStage, 4);
      expect(first.retired, isFalse);
      expect(first.createdAt, importedAt);
      expect(first.changedAt, importedAt);

      expect(stored[1].subcategory, PracticeSubcategory.agreement);
      expect(stored[1].ladderStage, retiredRank);
      expect(stored[1].retired, isTrue);

      expect(stored[2].subcategory, isNull);
      expect(stored[2].ladderStage, notOnLadderRank);
    });

    test('reports the rows it could not read and the labels not in the '
        'table', () async {
      final result = await importer.import(file);

      expect(result.unreadable.single.toString(), 'Row 5: it has no Item ID');
      expect(result.labelsNotInTable, ['Time expressions']);
      expect(
        result.note,
        '3 mistakes imported from Test Review.\n'
        '1 row could not be read:\n'
        'Row 5: it has no Item ID.',
      );
    });

    test('running it twice adds nothing twice', () async {
      await importer.import(file);
      final second = await importer.import(file);

      expect(second.imported, 0);
      expect(second.alreadyThere, 3);
      expect(await items(), hasLength(3));
    });

    test('a second run never overwrites progress made since the first, '
        'and adds only the new rows', () async {
      await importer.import(file);
      await (database.update(database.practiceItems)
            ..where((row) => row.id.equals('FB-0001')))
          .write(const PracticeItemsCompanion(ladderStage: Value(5)));

      final second = await importer.import(
        '$file\n${_row(id: 'FB-0010', stage: '2')}',
      );

      expect(second.imported, 1);
      expect(second.alreadyThere, 3);
      final stored = await items();
      expect(stored, hasLength(4));
      expect(stored.firstWhere((item) => item.id == 'FB-0001').ladderStage, 5);
      expect(stored.firstWhere((item) => item.id == 'FB-0010').ladderStage, 2);
    });

    test('no old question is imported, and the fixed rules can build each '
        'mistake\'s questions from what was stored', () async {
      await importer.import(file);

      expect(await database.select(database.practiceQuestions).get(), isEmpty);
      for (final item in await items()) {
        final built = buildQuestions(
          item.toQuestionSource(),
          random: Random(1),
        );
        expect(
          built.games,
          containsAll([GameType.repair, GameType.spotError, GameType.fillGap]),
          reason: item.id,
        );
        for (final question in built.questions) {
          expect(question.item, item.id);
        }
      }
    });

    test('a file that cannot be used imports nothing and says why', () async {
      final result = await importer.import('Item ID,Stage\nFB-0001,2');

      expect(result.imported, 0);
      expect(result.problem, isNotNull);
      expect(result.note, startsWith('Nothing was imported.'));
      expect(await items(), isEmpty);
    });
  });

  group('the file bundled with the app', () {
    test('is read from secrets/test_review.csv', () async {
      final bundle = _Bundle({
        testReviewCsvAsset: _file([_row()]),
      });

      expect(testReviewCsvAsset, 'secrets/test_review.csv');
      expect(await loadTestReviewCsv(bundle: bundle), _file([_row()]));
    });

    test('is nothing at all when the file is not there', () async {
      expect(await loadTestReviewCsv(bundle: _Bundle({})), isNull);
    });
  });
}
