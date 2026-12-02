/// The subcategory wording of the two-step check's first step (build steps
/// P.12a and P.12b; decisions G4 and G5 as revised).
///
/// Step 1 already names each point's category. With this wording it also
/// names one subcategory from the fixed list in
/// `lib/features/practice/domain/practice_subcategory.dart`, in the same
/// call. Step 2 (Natural phrasing) is unchanged and has no subcategories.
///
/// The wording was built and measured in the test program
/// (`test/two_step_suggestions_prompt_harness.dart`, step P.12a; figures in
/// `docs/two_step_subcategory_results.md`) and moved here word for word in
/// step P.12b. The test program now reads it from here, so what is measured
/// and what the app sends cannot drift apart.
library;

import '../../../features/practice/domain/practice_subcategory.dart';
import 'correction_prompt.dart';

/// The broad subcategory of each category, which takes whatever fits none
/// of the others (P.12). Word Choice has only two and no broad one.
const Map<String, PracticeSubcategory> broadSubcategories = {
  PracticeCategory.grammar: PracticeSubcategory.sentenceStructure,
  PracticeCategory.spelling: PracticeSubcategory.letters,
};

/// The subcategories of [category] in the order the prompt lists them: as
/// decision G4 lists them, with the broad one moved to the end.
List<PracticeSubcategory> promptSubcategoriesFor(String category) {
  final broad = broadSubcategories[category];
  final all = PracticeSubcategory.forCategory(category);
  return [
    for (final subcategory in all)
      if (subcategory != broad) subcategory,
    ?broad,
  ];
}

/// Every name step 1 may put in "subcategory".
List<String> get twoStepSubcategoryNames => [
  for (final category in twoStepIssueCategories)
    for (final subcategory in promptSubcategoriesFor(category))
      subcategory.label,
];

/// The paragraph that tells step 1 about subcategories, built from the
/// app's fixed list so the two cannot drift apart.
String get twoStepSubcategoryInstructions {
  final b = StringBuffer(
    'Each item also names one subcategory. Choose it from the list for '
    'the item\'s category, and use the name exactly as written here. '
    'Never invent a new name.\n',
  );
  for (final category in twoStepIssueCategories) {
    final listed = promptSubcategoriesFor(category);
    b.writeln(
      '- $category: ${[for (final s in listed) '${s.label} (${_lowerFirst(s.covers)})'].join('; ')}',
    );
  }
  b.write(
    'If no other subcategory fits, use '
    '"${broadSubcategories[PracticeCategory.grammar]!.label}" for Grammar '
    'and "${broadSubcategories[PracticeCategory.spelling]!.label}" for '
    'Spelling. For ${PracticeCategory.wordChoice}, choose the closer of its '
    'two.\n',
  );
  return b.toString();
}

String _lowerFirst(String text) {
  final trimmed = text.endsWith('.')
      ? text.substring(0, text.length - 1)
      : text;
  return trimmed.isEmpty
      ? trimmed
      : trimmed[0].toLowerCase() + trimmed.substring(1);
}

const String _fourFields = 'exactly four fields';
const String _categoryField =
    '- "category": one of the allowed categories named above.\n';
const String _subcategoryField =
    '- "subcategory": one of the subcategory names listed above for the '
    'item\'s category.\n';
const String _allowedCategoriesLine =
    'The allowed categories are: Spelling, Grammar, Word Choice.\n';

/// Step 1's prompt as the app sends it (GPT-6 Luna): the Issues prompt
/// ([twoStepIssuesPromptSpanish]) word for word, with one paragraph listing
/// the subcategories and a fifth field in the item shape. Nothing else
/// differs.
String get twoStepIssuesWithSubcategoryPromptSpanish {
  for (final anchor in [_fourFields, _categoryField, _allowedCategoriesLine]) {
    if (anchor.allMatches(twoStepIssuesPromptSpanish).length != 1) {
      throw StateError(
        'The step 1 prompt no longer holds "$anchor" exactly once, so the '
        'subcategory wording cannot be placed.',
      );
    }
  }
  return twoStepIssuesPromptSpanish
      .replaceFirst(
        _allowedCategoriesLine,
        '$_allowedCategoriesLine\n$twoStepSubcategoryInstructions',
      )
      .replaceFirst(_fourFields, 'exactly five fields')
      .replaceFirst(_categoryField, '$_categoryField$_subcategoryField');
}

/// Step 1's reply shape with the fifth field. The service only accepts a
/// name from [twoStepSubcategoryNames]; whether it belongs to the item's
/// own category is settled afterwards ([subcategoryForIssue]).
Map<String, Object?> twoStepSubcategoryResponseFormat(
  List<String> categories,
) => {
  'type': 'json_schema',
  'json_schema': {
    'name': 'suggestion_items_with_subcategory_response',
    'strict': true,
    'schema': {
      'type': 'object',
      'additionalProperties': false,
      'required': ['items'],
      'properties': {
        'items': {
          'type': 'array',
          'items': {
            'type': 'object',
            'additionalProperties': false,
            'required': [
              'written',
              'suggestion',
              'category',
              'subcategory',
              'reason',
            ],
            'properties': {
              'written': {'type': 'string'},
              'suggestion': {'type': 'string'},
              'category': {'type': 'string', 'enum': categories},
              'subcategory': {
                'type': 'string',
                'enum': twoStepSubcategoryNames,
              },
              'reason': {'type': 'string'},
            },
          },
        },
      },
    },
  },
};

/// The subcategory the app keeps for a point of [category] (one of the four
/// category names) when step 1 named [name].
///
/// A name on the list for that category is kept. A missing name, a name
/// that is not on the list, or a name that belongs to another category
/// falls back to the broad subcategory of the category (Grammar: Sentence
/// structure; Spelling: Letters). Word Choice has no broad one, so there a
/// name that cannot be used leaves the subcategory empty. Natural phrasing
/// has no subcategories at all.
PracticeSubcategory? subcategoryForIssue(String category, String? name) {
  final wanted = name?.trim() ?? '';
  for (final subcategory in PracticeSubcategory.forCategory(category)) {
    if (subcategory.label == wanted) return subcategory;
  }
  return broadSubcategories[category];
}
