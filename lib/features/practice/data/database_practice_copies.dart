/// The games' copies of saved points, kept in the practice database
/// (practice track, step P.6; decision G4).
library;

import 'package:drift/drift.dart';

import '../../corrections/domain/correction_input_mode.dart';
import '../../saved/domain/saved_correction.dart';
import '../application/practice_copies.dart';
import '../domain/practice_subcategory.dart';
import 'practice_database.dart';

/// Writes each copy as one practice item, and removes it again.
class DatabasePracticeCopies implements PracticeCopies {
  const DatabasePracticeCopies(this._database);

  final PracticeDatabase _database;

  @override
  Future<void> copySaved(
    SavedCorrection saved, {
    required String contextText,
    String? chatId,
    CorrectionInputMode inputMode = CorrectionInputMode.typed,
    PracticeSubcategory? subcategory,
  }) async {
    // A subcategory belongs to one category. One that does not fit the
    // point's category is left out rather than refused, so the copy is
    // still made.
    final fittingSubcategory =
        subcategory != null && subcategory.category == saved.category.label
        ? subcategory
        : null;

    final item = PracticeItemsCompanion.insert(
      language: saved.language.name,
      originalSentence: saved.originalSentence,
      correctedSentence: saved.correctedSentence,
      originalPhrase: saved.originalPhrase,
      correctedPhrase: saved.correctedPhrase,
      originalStart: Value(saved.startIndex),
      originalEnd: Value(saved.endIndex),
      correctedStart: Value(saved.correctedStartIndex),
      correctedEnd: Value(saved.correctedEndIndex),
      explanation: Value(saved.shortExplanation),
      englishSentence: Value(saved.promptPhrase),
      englishHighlightStart: Value(saved.promptHighlightStartIndex),
      englishHighlightEnd: Value(saved.promptHighlightEndIndex),
      category: saved.category.label,
      subcategory: Value(fittingSubcategory),
      contextText: Value(contextText),
      chatId: Value(chatId),
      inputMode: switch (inputMode) {
        CorrectionInputMode.typed => PracticeInputMode.typed,
        CorrectionInputMode.spoken => PracticeInputMode.spoken,
      },
      savedCorrectionId: Value(saved.id),
      createdAt: Value(_database.now()),
      changedAt: Value(_database.now()),
    );

    // One copy per Saved point: a second copy of the same point is not
    // written.
    await _database
        .into(_database.practiceItems)
        .insert(item, mode: InsertMode.insertOrIgnore);
  }

  @override
  Future<void> removeCopyOf(String savedCorrectionId) async {
    // The database removes the item's questions, attempts and places in
    // groups with it (step P.5).
    await (_database.delete(
      _database.practiceItems,
    )..where((row) => row.savedCorrectionId.equals(savedCorrectionId))).go();
  }
}
