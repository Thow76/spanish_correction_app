import 'package:flutter/foundation.dart';

import '../../../core/enums/language.dart';
import '../../../core/models/walkthrough_activity.dart';
import '../../history/domain/correction_submission.dart';
import '../domain/correction_response.dart';
import '../../practice/application/practice_copies.dart';
import '../../saved/domain/saved_correction.dart';
import 'correction_repository.dart';

class CorrectionRepositoryController extends ChangeNotifier {
  CorrectionRepositoryController(
    this._repository, {
    PracticeCopies? practiceCopies,
  }) : _practiceCopies = practiceCopies;

  final CorrectionRepository _repository;

  /// The games' copies of saved points (step P.6). Removing a point from
  /// Saved removes its copy here. None means there are no copies to remove.
  final PracticeCopies? _practiceCopies;

  List<CorrectionSubmission> _recentSubmissions = const [];
  List<SavedCorrection> _savedCorrections = const [];
  List<WalkthroughActivity> _walkthroughActivities = const [];
  bool _isLoadingHistory = false;
  Language? _activeLanguage;

  List<CorrectionSubmission> get recentSubmissions => _recentSubmissions;
  List<SavedCorrection> get savedCorrections => _savedCorrections;
  List<WalkthroughActivity> get walkthroughActivities => _walkthroughActivities;
  bool get isLoadingHistory => _isLoadingHistory;
  Language? get activeLanguage => _activeLanguage;

  Future<void> setActiveLanguage(Language language) async {
    _activeLanguage = language;
    await Future.wait([
      _refreshRecentSubmissions(),
      _refreshSavedCorrections(),
      _refreshWalkthroughActivities(),
    ]);
    notifyListeners();
  }

  Future<void> loadHistory() async {
    _isLoadingHistory = true;
    notifyListeners();

    try {
      _recentSubmissions = await _repository.getRecentSubmissions(
        language: _activeLanguage,
      );
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> addSubmission(CorrectionSubmission submission) async {
    await _repository.addSubmission(submission);
    _recentSubmissions = await _repository.getRecentSubmissions(
      language: _activeLanguage,
    );
    notifyListeners();
  }

  /// Adds the check of one sitting to the History card of the chat with
  /// [chatId], making the card if the chat has none yet (build step 4.1).
  /// A chat has one card, whatever language History is showing.
  Future<CorrectionSubmission> addChatSitting({
    required String chatId,
    required Language language,
    required CorrectionResponse sitting,
    required DateTime at,
  }) async {
    final card = await chatCard(chatId);
    final next = card == null || card.sittings.isEmpty
        ? CorrectionSubmission.ofChat(
            chatId: chatId,
            language: language,
            sittings: [sitting],
            createdAt: at,
          )
        : card.withSitting(sitting, at: at);
    await addSubmission(next);
    return next;
  }

  /// The History card of the chat with [chatId], whatever language History
  /// is showing, or null if the chat has none (yet).
  Future<CorrectionSubmission?> chatCard(String chatId) async {
    for (final stored in await _repository.getRecentSubmissions()) {
      if (stored.chatId == chatId) return stored;
    }
    return null;
  }

  Future<void> removeSubmission(String id) async {
    await _repository.removeSubmission(id);
    _recentSubmissions = await _repository.getRecentSubmissions(
      language: _activeLanguage,
    );
    notifyListeners();
  }

  Future<void> loadSavedCorrections() async {
    _savedCorrections = await _repository.getSavedCorrections(
      language: _activeLanguage,
    );
    notifyListeners();
  }

  Future<void> addSavedCorrection(SavedCorrection correction) async {
    await _repository.addSavedCorrection(correction);
    _savedCorrections = await _repository.getSavedCorrections(
      language: _activeLanguage,
    );
    notifyListeners();
  }

  Future<void> removeSavedCorrection(String id) async {
    await _repository.removeSavedCorrection(id);
    // The games' copy goes with it, and everything kept under it (decision
    // G4, point 5). If the practice database cannot be written, the point
    // has still gone from Saved.
    try {
      await _practiceCopies?.removeCopyOf(id);
    } catch (_) {
      // Nothing to do: Saved is as the learner asked.
    }
    _savedCorrections = await _repository.getSavedCorrections(
      language: _activeLanguage,
    );
    notifyListeners();
  }

  Future<void> loadWalkthroughActivities() async {
    _walkthroughActivities = await _repository.getWalkthroughActivities(
      language: _activeLanguage,
    );
    notifyListeners();
  }

  Future<void> addWalkthroughActivity(WalkthroughActivity activity) async {
    await _repository.addWalkthroughActivity(activity);
    _walkthroughActivities = await _repository.getWalkthroughActivities(
      language: _activeLanguage,
    );
    notifyListeners();
  }

  Future<void> removeWalkthroughActivity(String sourcePhraseId) async {
    await _repository.removeWalkthroughActivity(sourcePhraseId);
    _walkthroughActivities = await _repository.getWalkthroughActivities(
      language: _activeLanguage,
    );
    notifyListeners();
  }

  Future<void> _refreshRecentSubmissions() async {
    _recentSubmissions = await _repository.getRecentSubmissions(
      language: _activeLanguage,
    );
  }

  Future<void> _refreshSavedCorrections() async {
    _savedCorrections = await _repository.getSavedCorrections(
      language: _activeLanguage,
    );
  }

  Future<void> _refreshWalkthroughActivities() async {
    _walkthroughActivities = await _repository.getWalkthroughActivities(
      language: _activeLanguage,
    );
  }
}
