import '../../../core/enums/language.dart';
import '../../corrections/application/correction_repository_controller.dart';
import '../../corrections/application/correction_service.dart';
import '../../corrections/application/prompt_phrase_translation.dart';
import '../../corrections/domain/correction_input_mode.dart';
import '../../corrections/domain/correction_item.dart';
import '../../practice/application/practice_copies.dart';
import '../domain/saved_correction.dart';

class SaveCorrectionUseCase {
  const SaveCorrectionUseCase({
    required CorrectionService correctionService,
    required CorrectionRepositoryController repositoryController,
    PracticeCopies? practiceCopies,
  }) : _correctionService = correctionService,
       _repositoryController = repositoryController,
       _practiceCopies = practiceCopies;

  final CorrectionService _correctionService;
  final CorrectionRepositoryController _repositoryController;

  /// Where the games' copy of each saved point is written (step P.6). None
  /// means no copy is made.
  final PracticeCopies? _practiceCopies;

  /// Saves one point into Saved, and gives the games their own copy of it.
  ///
  /// The last three are for the games' copy only, and change nothing in
  /// Saved: [contextText] is the learner's whole message or checked text
  /// (when left out, [originalSentence] is used, which on the Check a
  /// phrase page and in History is the whole checked text); [chatId] is
  /// the chat the point came from, or none; [inputMode] says whether the
  /// text was typed or spoken.
  Future<SavedCorrection> call({
    required CorrectionItem correction,
    required String originalSentence,
    required String correctedSentence,
    required Language language,
    String? contextText,
    String? chatId,
    CorrectionInputMode inputMode = CorrectionInputMode.typed,
  }) async {
    final explanation = await _correctionService.generateStructuredExplanation(
      correction,
      language,
    );
    var promptPhraseTranslation = const PromptPhraseTranslation(text: '');
    try {
      promptPhraseTranslation = await _correctionService.generatePromptPhrase(
        correctedSentence: correctedSentence,
        correctedPhrase: correction.correctedPhrase,
        language: language,
      );
    } catch (_) {
      promptPhraseTranslation = const PromptPhraseTranslation(text: '');
    }

    final savedCorrection = SavedCorrection(
      id: 'saved-${DateTime.now().microsecondsSinceEpoch}',
      category: correction.category,
      shortExplanation: correction.shortExplanation,
      originalSentence: originalSentence,
      explanation: explanation,
      savedAt: DateTime.now(),
      correctedPhrase: correction.correctedPhrase,
      originalPhrase: correction.originalPhrase,
      correctedSentence: correctedSentence,
      promptPhrase: promptPhraseTranslation.text,
      language: language,
      startIndex: correction.startIndex,
      endIndex: correction.endIndex,
      correctedStartIndex: correction.correctedStartIndex,
      correctedEndIndex: correction.correctedEndIndex,
      promptHighlightStartIndex: promptPhraseTranslation.highlightStartIndex,
      promptHighlightEndIndex: promptPhraseTranslation.highlightEndIndex,
    );

    await _repositoryController.addSavedCorrection(savedCorrection);

    // The games' copy is written after the point is safely in Saved. If the
    // practice database cannot be written, Saved has still saved and the
    // learner is not shown an error for something they did not ask for.
    try {
      await _practiceCopies?.copySaved(
        savedCorrection,
        contextText: contextText ?? originalSentence,
        chatId: chatId,
        inputMode: inputMode,
        // Named by the check (step P.12b); none for a point checked before
        // that step, for Natural phrasing and for Portuguese.
        subcategory: correction.subcategory,
      );
    } catch (_) {
      // Nothing to do: the point is in Saved, only the games' copy is
      // missing.
    }

    return savedCorrection;
  }
}
