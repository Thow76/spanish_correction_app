/// The games' own copy of a saved point (practice track, step P.6; decision
/// G4, "two tracks").
///
/// Saved and History stay exactly as they are. When a point is saved the
/// app also hands the games a copy of it, holding what only the games need,
/// and when the point is removed from Saved the copy goes too. This file is
/// the small doorway between the two: the saving code talks to
/// [PracticeCopies] and knows nothing about the practice database behind
/// it.
library;

import '../../corrections/domain/correction_input_mode.dart';
import '../../saved/domain/saved_correction.dart';
import '../domain/practice_subcategory.dart';

/// Makes and removes the games' copies of saved points.
abstract class PracticeCopies {
  /// Writes the games' copy of [saved].
  ///
  /// [contextText] is the learner's whole message or checked text, kept so
  /// that "Show context" still works after a chat has gone. [chatId] is the
  /// chat the point came from, or none. [inputMode] says whether the text
  /// was typed or spoken, so the games never ask for the spelling of
  /// something only ever said aloud. [subcategory] comes from the check
  /// once step P.12b is built; until then it is none.
  Future<void> copySaved(
    SavedCorrection saved, {
    required String contextText,
    String? chatId,
    CorrectionInputMode inputMode = CorrectionInputMode.typed,
    PracticeSubcategory? subcategory,
  });

  /// Removes the games' copy of the Saved point with this id, and everything
  /// kept under it (its questions, its attempts and its places in groups).
  /// Does nothing when there is no copy.
  Future<void> removeCopyOf(String savedCorrectionId);
}
