// Offline tests for the subcategory the Spanish check names for each point
// (build step P.12b): the wording step 1 sends, reading the fifth field,
// the fall-back to the broad subcategory, and keeping the subcategory with
// the point in History. Canned replies only; nothing is sent anywhere.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/services/prompts/correction_prompt.dart';
import 'package:spanish_correction_app/core/services/prompts/two_step_subcategory_prompt.dart';
import 'package:spanish_correction_app/features/corrections/data/suggestion_client.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_corrected_range_calculator.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_item.dart';
import 'package:spanish_correction_app/features/corrections/domain/error_category.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';

Map<String, Object?> _item(
  String written,
  String suggestion,
  String category, {
  String? subcategory,
}) => {
  'written': written,
  'suggestion': suggestion,
  'category': category,
  'subcategory': ?subcategory,
  'reason': 'A short reason.',
};

String _reply(List<Map<String, Object?>> items) => jsonEncode({'items': items});

class _Call {
  _Call(this.model, this.systemPrompt, this.responseFormat);
  final String model;
  final String systemPrompt;
  final Map<String, Object?>? responseFormat;
}

/// A check that answers step 1 with [issues] and step 2 with [suggestions],
/// and notes what it was sent.
SuggestionClient _client(
  List<_Call> calls, {
  required List<Map<String, Object?>> issues,
  List<Map<String, Object?>> suggestions = const [],
}) => SuggestionClient(
  call:
      ({
        required String model,
        required String systemPrompt,
        required String userText,
        String stageLabel = '',
        Map<String, Object?>? responseFormat,
      }) async {
        calls.add(_Call(model, systemPrompt, responseFormat));
        return _reply(calls.length == 1 ? issues : suggestions);
      },
);

void main() {
  group('what step 1 is sent', () {
    test('is the Issues prompt with the subcategory list and a fifth '
        'field, and nothing else changed', () {
      final prompt = twoStepIssuesWithSubcategoryPromptSpanish;

      expect(prompt, contains('exactly five fields'));
      expect(prompt, contains('Never invent a new name.'));
      expect(prompt, contains('use "Sentence structure" for Grammar'));
      expect(prompt, contains('"Letters" for Spelling'));
      for (final subcategory in PracticeSubcategory.values) {
        expect(prompt, contains(subcategory.label));
      }

      final restored = prompt
          .replaceFirst('\n$twoStepSubcategoryInstructions', '')
          .replaceFirst('exactly five fields', 'exactly four fields')
          .replaceFirst(
            '- "subcategory": one of the subcategory names listed above '
                'for the item\'s category.\n',
            '',
          );
      expect(restored, twoStepIssuesPromptSpanish);
    });

    test('lists all thirteen subcategories, the broad one last in its '
        'category', () {
      expect(twoStepSubcategoryNames, hasLength(13));
      expect(
        promptSubcategoriesFor(PracticeCategory.grammar).last,
        PracticeSubcategory.sentenceStructure,
      );
      expect(
        promptSubcategoriesFor(PracticeCategory.spelling).last,
        PracticeSubcategory.letters,
      );
    });

    test('the reply shape requires a subcategory from the list', () {
      final format = twoStepSubcategoryResponseFormat(twoStepIssueCategories);
      final schema =
          ((format['json_schema']! as Map)['schema']! as Map)['properties']!
              as Map;
      final itemSchema = (schema['items']! as Map)['items']! as Map;

      expect(itemSchema['required'], contains('subcategory'));
      expect(
        ((itemSchema['properties']! as Map)['subcategory']! as Map)['enum'],
        twoStepSubcategoryNames,
      );
    });

    test('the check sends it to step 1 only; step 2 is as it was', () async {
      final calls = <_Call>[];
      await _client(calls, issues: const []).check('Todo bien.');

      expect(calls, hasLength(2));
      expect(calls[0].systemPrompt, twoStepIssuesWithSubcategoryPromptSpanish);
      expect(
        calls[0].responseFormat,
        twoStepSubcategoryResponseFormat(twoStepIssueCategories),
      );
      expect(calls[1].systemPrompt, twoStepSuggestionsPromptSpanish);
      expect(calls[1].systemPrompt, isNot(contains('subcategory')));
      expect(
        calls[1].responseFormat,
        twoStepResponseFormat(twoStepSuggestionCategories),
      );
    });
  });

  group('reading the reply', () {
    test('the subcategory is read, and its absence is tolerated', () {
      final items = parseSuggestionStepReply(
        _reply([
          _item('cafe', 'café', 'Spelling', subcategory: 'Written accents'),
          _item('fue', 'fui', 'Grammar'),
        ]),
      );

      expect(items[0].subcategory, 'Written accents');
      expect(items[1].subcategory, isNull);
    });
  });

  group('the subcategory kept for a point', () {
    test('a name on the list for the category is kept', () {
      expect(
        subcategoryForIssue('Grammar', 'Subjunctive'),
        PracticeSubcategory.subjunctive,
      );
      expect(
        subcategoryForIssue('Spelling', ' Written accents '),
        PracticeSubcategory.writtenAccents,
      );
      expect(
        subcategoryForIssue('Word Choice', 'False friends'),
        PracticeSubcategory.falseFriends,
      );
    });

    test('a missing or unknown name falls back to the broad one for the '
        'category', () {
      expect(
        subcategoryForIssue('Grammar', null),
        PracticeSubcategory.sentenceStructure,
      );
      expect(
        subcategoryForIssue('Grammar', 'Noun gender'),
        PracticeSubcategory.sentenceStructure,
      );
      expect(subcategoryForIssue('Spelling', ''), PracticeSubcategory.letters);
    });

    test('a name from another category falls back too', () {
      expect(
        subcategoryForIssue('Grammar', 'Written accents'),
        PracticeSubcategory.sentenceStructure,
      );
    });

    test('Word Choice has no broad one, so an unusable name leaves it '
        'empty', () {
      expect(subcategoryForIssue('Word Choice', null), isNull);
      expect(subcategoryForIssue('Word Choice', 'Subjunctive'), isNull);
    });

    test('Natural phrasing never has one', () {
      expect(subcategoryForIssue('Natural phrasing', 'Subjunctive'), isNull);
      expect(subcategoryForIssue('Natural phrasing', null), isNull);
    });
  });

  group('the points the check returns', () {
    test('each Issue carries its subcategory, and a Suggestion none', () async {
      final result =
          await _client(
            <_Call>[],
            issues: [
              _item('cafe', 'café', 'Spelling', subcategory: 'Written accents'),
              _item('yo fue', 'yo fui', 'Grammar', subcategory: 'Agreement'),
              _item(
                'embarazado',
                'avergonzado',
                'Word Choice',
                subcategory: 'False friends',
              ),
            ],
            suggestions: [
              _item(
                'hice una decisión',
                'tomé una decisión',
                'Natural phrasing',
              ),
            ],
          ).check(
            'Ayer yo fue por un cafe, estaba embarazado y hice una decisión.',
          );

      expect(
        {
          for (final issue in result.issues)
            issue.originalPhrase: issue.subcategory,
        },
        {
          'cafe': PracticeSubcategory.writtenAccents,
          // Trimmed to the word that changes; the subcategory stays.
          'fue': PracticeSubcategory.agreement,
          'embarazado': PracticeSubcategory.falseFriends,
        },
      );
      expect(result.suggestions.single.subcategory, isNull);
      // Both groups as one list, as History keeps them.
      expect(
        [
          for (final point in result.toCorrectionResponse().corrections)
            point.subcategory,
        ],
        [
          PracticeSubcategory.agreement,
          PracticeSubcategory.writtenAccents,
          PracticeSubcategory.falseFriends,
          null,
        ],
      );
    });

    test('an Issue whose subcategory is missing, unknown or from another '
        'category gets the broad one', () async {
      final result = await _client(
        <_Call>[],
        issues: [
          _item('cafe', 'café', 'Spelling'),
          _item('fue', 'fui', 'Grammar', subcategory: 'Noun gender'),
          _item('ayer', 'Ayer', 'Spelling', subcategory: 'Subjunctive'),
        ],
      ).check('ayer yo fue por un cafe.');

      expect(
        {
          for (final issue in result.issues)
            issue.originalPhrase: issue.subcategory,
        },
        {
          'ayer': PracticeSubcategory.letters,
          'fue': PracticeSubcategory.sentenceStructure,
          'cafe': PracticeSubcategory.letters,
        },
      );
    });
  });

  group('keeping the subcategory with the point', () {
    const point = CorrectionItem(
      originalPhrase: 'fue',
      correctedPhrase: 'fui',
      category: ErrorCategory.grammar,
      subcategory: PracticeSubcategory.agreement,
      shortExplanation: 'r',
      startIndex: 3,
      endIndex: 6,
    );

    test('it is written to History and read back', () {
      final json = point.toJson();
      expect(json['subcategory'], 'agreement');
      expect(
        CorrectionItem.fromJson(json).subcategory,
        PracticeSubcategory.agreement,
      );
    });

    test('a point without one writes nothing, and an older entry reads as '
        'none', () {
      const plain = CorrectionItem(
        originalPhrase: 'fue',
        correctedPhrase: 'fui',
        category: ErrorCategory.grammar,
        shortExplanation: 'r',
      );
      expect(plain.toJson().containsKey('subcategory'), isFalse);
      expect(CorrectionItem.fromJson(plain.toJson()).subcategory, isNull);
    });

    test('a stored value that is not on the list reads as none, and the '
        'entry still opens', () {
      final json = point.toJson()..['subcategory'] = 'noun_gender';
      final read = CorrectionItem.fromJson(json);
      expect(read.subcategory, isNull);
      expect(read.originalPhrase, 'fue');
    });

    test('working out where the suggestion sits does not lose it', () {
      final placed = computeCorrectedRanges([point]);
      expect(placed.single.subcategory, PracticeSubcategory.agreement);
    });
  });
}
