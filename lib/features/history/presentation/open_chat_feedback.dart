import 'package:flutter/material.dart';

import '../../corrections/application/correction_repository_controller.dart';
import '../../corrections/application/correction_service_exception.dart';
import '../../saved/application/save_correction_use_case.dart';
import '../domain/correction_submission.dart';
import '../domain/history_card_points.dart';
import 'chat_card_screen.dart';

/// Opens the History card of the chat with [chatId] on top of the chat
/// (build step 4.2: See on the strip). It is the same screen History opens
/// for the card, and saving a point from it works the same way. Finishes
/// when the learner goes back to the chat. If the chat has no card, which
/// should not happen once the strip is showing, nothing opens.
Future<void> openChatFeedback(
  BuildContext context, {
  required String chatId,
  required CorrectionRepositoryController repositoryController,
  required SaveCorrectionUseCase saveCorrectionUseCase,
}) async {
  final navigator = Navigator.of(context);
  final card = await repositoryController.chatCard(chatId);
  if (card == null || card.sittings.isEmpty) return;
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (context) => ChatCardScreen(
        submission: card,
        onSavePoint: (entry) => saveCardPointWithMessage(
          context,
          saveCorrectionUseCase: saveCorrectionUseCase,
          submission: card,
          entry: entry,
        ),
      ),
    ),
  );
}

/// Saves one point tapped on an opened card, through the same path as
/// everywhere else (so the games get their copy too), and says in a short
/// message at the bottom whether it worked. On a chat's card the point is
/// saved with the text of its own sitting, not of the whole chat (step
/// 4.1).
Future<void> saveCardPointWithMessage(
  BuildContext context, {
  required SaveCorrectionUseCase saveCorrectionUseCase,
  required CorrectionSubmission submission,
  required CardPoint entry,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await saveCardPoint(
      saveCorrectionUseCase: saveCorrectionUseCase,
      submission: submission,
      entry: entry,
    );
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Saved for later')));
  } catch (error) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(saveProblemMessage(error))));
  }
}

/// Saves one point of a History card, with the text of the check it was
/// found in.
Future<void> saveCardPoint({
  required SaveCorrectionUseCase saveCorrectionUseCase,
  required CorrectionSubmission submission,
  required CardPoint entry,
}) {
  return saveCorrectionUseCase(
    correction: entry.point,
    originalSentence: entry.check.originalText,
    correctedSentence: entry.check.correctedText,
    language: submission.language,
    chatId: submission.chatId,
  );
}

/// The line shown when a point could not be saved.
String saveProblemMessage(Object error) {
  if (error is! CorrectionServiceException) {
    return 'Something went wrong. Please try again.';
  }
  return switch (error.reason) {
    CorrectionFailureReason.missingConfiguration =>
      'OpenAI API key is missing.',
    CorrectionFailureReason.networkUnavailable =>
      'No internet available. Please check your connection.',
    CorrectionFailureReason.apiFailure ||
    CorrectionFailureReason.invalidResponse =>
      'Something went wrong. Please try again.',
  };
}
