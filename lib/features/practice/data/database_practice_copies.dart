/// The games' copies of saved points, kept in the practice database
/// (practice track, step P.6; decision G4), and the questions built for
/// each copy as soon as it is made (step P.8; decision G5 as revised).
library;

import 'dart:async';

import 'package:drift/drift.dart';

import '../../corrections/domain/correction_input_mode.dart';
import '../../saved/domain/saved_correction.dart';
import '../application/practice_copies.dart';
import '../domain/practice_subcategory.dart';
import 'practice_database.dart';
import 'practice_question_store.dart';

/// Writes each copy as one practice item, and removes it again.
class DatabasePracticeCopies implements PracticeCopies {
  DatabasePracticeCopies(this._database, {PracticeQuestionStore? questions})
    : _questions = questions ?? PracticeQuestionStore(_database);

  final PracticeDatabase _database;

  /// Builds and keeps each copy's questions (step P.8).
  final PracticeQuestionStore _questions;

  /// The question building still under way.
  final Set<Future<void>> _building = {};

  /// Completes when every copy made so far has its questions. Saving never
  /// waits for this; it is here for whatever does need to know, such as the
  /// tests.
  Future<void> questionsBuilt() async {
    while (_building.isNotEmpty) {
      await Future.wait(_building.toList());
    }
  }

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

    // The copy is made; its questions are built without the save waiting
    // for them (step P.8).
    _startBuildingQuestionsFor(saved.id);
  }

  void _startBuildingQuestionsFor(String savedCorrectionId) {
    late final Future<void> building;
    building = _buildQuestionsFor(
      savedCorrectionId,
    ).whenComplete(() => _building.remove(building));
    _building.add(building);
  }

  Future<void> _buildQuestionsFor(String savedCorrectionId) async {
    try {
      final copy =
          await (_database.select(_database.practiceItems)
                ..where(
                  (row) => row.savedCorrectionId.equals(savedCorrectionId),
                )
                ..limit(1))
              .getSingleOrNull();
      // No copy means the point was removed again in the meantime.
      if (copy == null) return;
      // A copy that already has questions keeps them: this is a second
      // save of the same point, and its questions may have been played.
      if (await _questions.hasQuestions(copy.id)) return;
      await _questions.buildFor(copy.id);
    } catch (_) {
      // Nothing to do: the copy is kept, and its questions are built the
      // next time the app starts (`PracticeQuestionStore.buildMissing`).
    }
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
