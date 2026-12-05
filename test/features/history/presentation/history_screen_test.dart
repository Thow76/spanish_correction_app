import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_repository_controller.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_service.dart';
import 'package:spanish_correction_app/features/corrections/application/prompt_phrase_translation.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_input_mode.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_item.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_response.dart';
import 'package:spanish_correction_app/features/corrections/domain/error_category.dart';
import 'package:spanish_correction_app/features/corrections/presentation/corrections_screen.dart';
import 'package:spanish_correction_app/features/history/domain/correction_submission.dart';
import 'package:spanish_correction_app/features/history/presentation/chat_card_screen.dart';
import 'package:spanish_correction_app/features/history/presentation/history_screen.dart';
import 'package:spanish_correction_app/features/practice/application/practice_copies.dart';
import 'package:spanish_correction_app/features/practice/domain/practice_subcategory.dart';
import 'package:spanish_correction_app/features/saved/application/save_correction_use_case.dart';
import 'package:spanish_correction_app/features/saved/domain/saved_correction.dart';
import 'package:spanish_correction_app/features/saved/domain/saved_explanation.dart';
import 'package:spanish_correction_app/shared/widgets/category_filter_row.dart';

import '../../navigation/in_memory_correction_repository.dart';

// Build step 4.3: History cards (decisions B3 and C1).

/// Saving a point asks for an explanation and a prompt phrase; these come
/// back at once, with no AI call.
class _OfflineCorrectionService implements CorrectionService {
  @override
  Future<SavedExplanation> generateStructuredExplanation(
    CorrectionItem correction,
    Language language,
  ) async =>
      const SavedExplanation(whyItsWrong: '', inContext: '', alternatives: []);

  @override
  Future<PromptPhraseTranslation> generatePromptPhrase({
    required String correctedSentence,
    required String correctedPhrase,
    required Language language,
  }) async => const PromptPhraseTranslation(text: '');

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// Records the games' copies (step P.6), to show saving from History goes
/// through the usual path.
class _RecordingPracticeCopies implements PracticeCopies {
  final copies =
      <({SavedCorrection saved, String contextText, String? chatId})>[];

  @override
  Future<void> copySaved(
    SavedCorrection saved, {
    required String contextText,
    String? chatId,
    CorrectionInputMode inputMode = CorrectionInputMode.typed,
    PracticeSubcategory? subcategory,
  }) async {
    copies.add((saved: saved, contextText: contextText, chatId: chatId));
  }

  @override
  Future<void> removeCopyOf(String savedCorrectionId) async {}
}

CorrectionItem _point(
  String text,
  String suggested,
  String written,
  String suggestion,
  ErrorCategory category,
) {
  final start = text.indexOf(written);
  final suggestedStart = suggested.indexOf(suggestion);
  return CorrectionItem(
    originalPhrase: written,
    correctedPhrase: suggestion,
    category: category,
    shortExplanation: 'Reason for $suggestion.',
    startIndex: start,
    endIndex: start + written.length,
    correctedStartIndex: suggestedStart,
    correctedEndIndex: suggestedStart + suggestion.length,
  );
}

const _firstText = 'Ayer yo fue al mercado y hice una decisión.';
const _firstSuggested = 'Ayer yo fui al mercado y tomé una decisión.';
final _firstSitting = CorrectionResponse(
  originalText: _firstText,
  correctedText: _firstSuggested,
  corrections: [
    _point(_firstText, _firstSuggested, 'fue', 'fui', ErrorCategory.grammar),
    _point(
      _firstText,
      _firstSuggested,
      'hice',
      'tomé',
      ErrorCategory.naturalPhrasing,
    ),
  ],
);

const _secondText = 'Manana voy en la playa.';
const _secondSuggested = 'Mañana voy a la playa.';
final _secondSitting = CorrectionResponse(
  originalText: _secondText,
  correctedText: _secondSuggested,
  corrections: [
    _point(
      _secondText,
      _secondSuggested,
      'Manana',
      'Mañana',
      ErrorCategory.spelling,
    ),
    _point(_secondText, _secondSuggested, 'en', 'a', ErrorCategory.grammar),
  ],
);

final _now = DateTime.now();

CorrectionSubmission _chatCard() => CorrectionSubmission.ofChat(
  chatId: 'chat-1',
  language: Language.spanish,
  sittings: [_firstSitting, _secondSitting],
  createdAt: _now,
);

const _checkedText = 'Estoy muy embarazada.';
CorrectionSubmission _checkedCard() => CorrectionSubmission(
  id: 'checked-1',
  response: CorrectionResponse(
    originalText: _checkedText,
    correctedText: 'Estoy muy avergonzada.',
    corrections: [
      _point(
        _checkedText,
        'Estoy muy avergonzada.',
        'embarazada',
        'avergonzada',
        ErrorCategory.wordChoice,
      ),
    ],
  ),
  createdAt: _now.subtract(const Duration(minutes: 5)),
  language: Language.spanish,
);

void main() {
  late InMemoryCorrectionRepository repository;
  late CorrectionRepositoryController controller;
  late _RecordingPracticeCopies copies;
  late SaveCorrectionUseCase saveUseCase;

  setUp(() {
    repository = InMemoryCorrectionRepository();
    controller = CorrectionRepositoryController(repository);
    copies = _RecordingPracticeCopies();
    saveUseCase = SaveCorrectionUseCase(
      correctionService: _OfflineCorrectionService(),
      repositoryController: controller,
      practiceCopies: copies,
    );
  });

  Future<void> pumpHistory(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    // Newest first, as the store keeps them.
    repository.submissions.addAll([_chatCard(), _checkedCard()]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryScreen(
            repositoryController: controller,
            saveCorrectionUseCase: saveUseCase,
            language: Language.spanish,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder chip(String cardId, ErrorCategory category) =>
      find.byKey(ValueKey('history-chip-$cardId-${category.name}'));

  String chipCount(WidgetTester tester, String cardId, ErrorCategory category) {
    final text = tester.widget<Text>(
      find.descendant(of: chip(cardId, category), matching: find.byType(Text)),
    );
    return text.data!;
  }

  Future<void> swipeRight(WidgetTester tester, String cardId) async {
    await tester.drag(find.byKey(ValueKey(cardId)), const Offset(600, 0));
    await tester.pumpAndSettle();
  }

  final chatId = CorrectionSubmission.cardIdForChat('chat-1');

  testWidgets('chats and checked texts are listed together, each card with '
      'a count on every category chip', (tester) async {
    await pumpHistory(tester);

    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Checked text'), findsOneWidget);

    expect(chipCount(tester, chatId, ErrorCategory.grammar), '2');
    expect(chipCount(tester, chatId, ErrorCategory.spelling), '1');
    expect(chipCount(tester, chatId, ErrorCategory.naturalPhrasing), '1');
    expect(chip(chatId, ErrorCategory.wordChoice), findsNothing);
    expect(chipCount(tester, 'checked-1', ErrorCategory.wordChoice), '1');
    expect(chip('checked-1', ErrorCategory.grammar), findsNothing);
  });

  testWidgets('every card has a green left edge', (tester) async {
    await pumpHistory(tester);

    for (final id in [chatId, 'checked-1']) {
      final edge = tester.widget<Container>(
        find.byKey(ValueKey('history-card-edge-$id')),
      );
      final border = (edge.decoration! as BoxDecoration).border! as Border;
      expect(border.left.color, historyCardEdgeColor);
      expect(border.left.width, greaterThan(0));
    }
  });

  testWidgets('History uses neutral wording', (tester) async {
    await pumpHistory(tester);

    for (final word in ['error', 'mistake', 'corrected', 'wrong']) {
      expect(find.textContaining(word, findRichText: true), findsNothing);
      expect(
        find.textContaining(
          word[0].toUpperCase() + word.substring(1),
          findRichText: true,
        ),
        findsNothing,
      );
    }
  });

  testWidgets('chosen chips, then a swipe right, save only those points, '
      'through the usual path', (tester) async {
    await pumpHistory(tester);

    await tester.tap(chip(chatId, ErrorCategory.grammar));
    await tester.pump();
    await swipeRight(tester, chatId);

    expect(find.byType(AlertDialog), findsNothing);
    expect(repository.saved, hasLength(2));
    expect(repository.saved.map((s) => s.category).toSet(), {
      ErrorCategory.grammar,
    });
    // Each point keeps the text of its own sitting.
    expect(repository.saved.map((s) => s.originalSentence).toSet(), {
      _firstText,
      _secondText,
    });
    // The games got their copies too (step P.6), linked to the chat.
    expect(copies.copies, hasLength(2));
    expect(copies.copies.every((c) => c.chatId == 'chat-1'), isTrue);
    expect(find.text('Saved 2 points for later'), findsOneWidget);
    // The card stays in History.
    expect(find.byKey(ValueKey(chatId)), findsOneWidget);
  });

  testWidgets('a second swipe does not save the same points twice', (
    tester,
  ) async {
    await pumpHistory(tester);

    await tester.tap(chip('checked-1', ErrorCategory.wordChoice));
    await tester.pump();
    await swipeRight(tester, 'checked-1');
    expect(repository.saved, hasLength(1));

    await tester.tap(chip('checked-1', ErrorCategory.wordChoice));
    await tester.pump();
    await swipeRight(tester, 'checked-1');
    expect(repository.saved, hasLength(1));
    expect(find.text('These are already in Saved.'), findsOneWidget);
  });

  testWidgets('a swipe right with nothing chosen asks whether to save '
      'everything', (tester) async {
    await pumpHistory(tester);

    await swipeRight(tester, chatId);
    expect(find.text('Save everything from this chat?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repository.saved, isEmpty);

    await swipeRight(tester, chatId);
    await tester.tap(find.text('Save everything'));
    await tester.pumpAndSettle();
    expect(repository.saved, hasLength(4));
    expect(copies.copies, hasLength(4));
    expect(find.byKey(ValueKey(chatId)), findsOneWidget);
  });

  testWidgets('a checked text asks about "this text"', (tester) async {
    await pumpHistory(tester);

    await swipeRight(tester, 'checked-1');
    expect(find.text('Save everything from this text?'), findsOneWidget);
  });

  testWidgets('a swipe left still deletes the card', (tester) async {
    await pumpHistory(tester);

    await tester.drag(
      find.byKey(const ValueKey('checked-1')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete entry?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.submissions.map((s) => s.id), [chatId]);
  });

  testWidgets('an opened chat card shows each sitting as an outlined pair '
      'under the filter row', (tester) async {
    await pumpHistory(tester);

    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatCardScreen), findsOneWidget);
    expect(find.byType(CategoryFilterRow), findsOneWidget);
    final pairs = [
      find.byKey(const ValueKey('sitting-pair-0')),
      find.byKey(const ValueKey('sitting-pair-1')),
    ];
    for (final pair in pairs) {
      expect(pair, findsOneWidget);
      expect(
        find.descendant(of: pair, matching: find.text('Original')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: pair, matching: find.text('Suggested version')),
        findsOneWidget,
      );
      final box =
          tester
                  .widget<Container>(
                    find
                        .descendant(of: pair, matching: find.byType(Container))
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      expect(box.border, isNotNull);
    }
    expect(
      find.descendant(
        of: pairs[0],
        matching: find.text(_firstText, findRichText: true),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: pairs[1],
        matching: find.text(_secondSuggested, findRichText: true),
      ),
      findsOneWidget,
    );
    // The filter row sits above the pairs.
    expect(
      tester.getTopLeft(find.byType(CategoryFilterRow)).dy,
      lessThan(tester.getTopLeft(pairs[0]).dy),
    );
    // Below the pairs, the points under the two headings (decision C1).
    for (final heading in ['Issues', 'Suggestions']) {
      await tester.scrollUntilVisible(
        find.text(heading),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(heading), findsOneWidget);
    }
  });

  testWidgets('the filter row narrows the pairs to one category', (
    tester,
  ) async {
    await pumpHistory(tester);
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(CategoryFilterRow),
        matching: find.byTooltip(ErrorCategory.spelling.label),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('sitting-pair-0')), findsNothing);
    expect(find.byKey(const ValueKey('sitting-pair-1')), findsOneWidget);
  });

  testWidgets('tapping a highlighted phrase opens the sheet, and Save for '
      'Later saves that point with its sitting', (tester) async {
    await pumpHistory(tester);
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();

    final pair = find.byKey(const ValueKey('sitting-pair-1'));
    final original = tester
        .widgetList<RichText>(
          find.descendant(of: pair, matching: find.byType(RichText)),
        )
        .firstWhere((rich) => rich.text.toPlainText() == _secondText);
    var tapped = false;
    original.text.visitChildren((span) {
      if (!tapped &&
          span is TextSpan &&
          span.text == 'Manana' &&
          span.recognizer is TapGestureRecognizer) {
        (span.recognizer! as TapGestureRecognizer).onTap!();
        tapped = true;
      }
      return true;
    });
    expect(tapped, isTrue);
    await tester.pumpAndSettle();

    expect(find.text('Save for Later'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Reason for Mañana.'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Save for Later'));
    await tester.pumpAndSettle();

    expect(repository.saved, hasLength(1));
    expect(repository.saved.single.originalPhrase, 'Manana');
    expect(repository.saved.single.originalSentence, _secondText);
    expect(copies.copies.single.chatId, 'chat-1');
    expect(find.text('Saved for later'), findsOneWidget);
  });

  testWidgets('an opened checked text still shows the results screen', (
    tester,
  ) async {
    await pumpHistory(tester);
    await tester.tap(find.text('Checked text'));
    await tester.pumpAndSettle();

    expect(find.byType(CorrectionsScreen), findsOneWidget);
  });

  testWidgets('a Portuguese checked text shows in History as before', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    repository.submissions.add(
      CorrectionSubmission(
        id: 'pt-1',
        response: CorrectionResponse(
          originalText: 'Eu vai ao mercado.',
          correctedText: 'Eu vou ao mercado.',
          corrections: [
            _point(
              'Eu vai ao mercado.',
              'Eu vou ao mercado.',
              'vai',
              'vou',
              ErrorCategory.grammar,
            ),
          ],
        ),
        createdAt: _now,
        language: Language.portuguese,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HistoryScreen(
            repositoryController: controller,
            saveCorrectionUseCase: saveUseCase,
            language: Language.portuguese,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(chipCount(tester, 'pt-1', ErrorCategory.grammar), '1');
    await tester.tap(find.text('Checked text'));
    await tester.pumpAndSettle();
    expect(find.byType(CorrectionsScreen), findsOneWidget);
  });
}
