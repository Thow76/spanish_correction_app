import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/enums/language.dart';
import '../../../core/models/walkthrough_activity.dart';
import '../../history/domain/correction_submission.dart';
import '../../saved/domain/saved_correction.dart';
import '../application/correction_repository.dart';
import '../domain/error_category.dart';

class FileCorrectionRepository implements CorrectionRepository {
  /// [chatIdsOnHome] gives the ids of the chats that are still on Home. A
  /// History card that belongs to one of them is never removed to make
  /// room (decision D1). Left out, no card is protected in this way.
  FileCorrectionRepository({
    File? file,
    Future<Set<String>> Function()? chatIdsOnHome,
  }) : _file = file,
       _chatIdsOnHome = chatIdsOnHome;

  static const _fileName = 'correction_store.json';
  static const _oldFileName = 'spanish_correction_store.json';

  /// How many cards History keeps (decision D1).
  static const historyLimit = 20;

  final File? _file;
  final Future<Set<String>> Function()? _chatIdsOnHome;

  @override
  Future<List<CorrectionSubmission>> getRecentSubmissions({
    Language? language,
  }) async {
    final state = await _readState();
    final all = state.recentSubmissions;
    final filtered = language == null
        ? all
        : all.where((s) => s.language == language).toList();
    return List.unmodifiable(filtered);
  }

  /// Adds a card to History, newest first, replacing any card with the
  /// same id.
  ///
  /// History keeps [historyLimit] cards (decision D1, build step 4.4). When
  /// the new card would make one more, a card is removed:
  ///
  /// - the oldest card with at least one saved point, since saving shows
  ///   the learner has gone through it;
  /// - otherwise the oldest card.
  ///
  /// The card of a chat still on Home is never removed, because new
  /// sittings are still being added to it, and neither is the card being
  /// added. Saved is not touched: a saved point is its own full copy.
  @override
  Future<void> addSubmission(CorrectionSubmission submission) async {
    final state = await _readState();
    final nextSubmissions = [
      submission,
      ...state.recentSubmissions.where((item) => item.id != submission.id),
    ];

    if (nextSubmissions.length > historyLimit) {
      final chatIds = await _readChatIdsOnHome();
      bool mayGo(CorrectionSubmission card) =>
          card.id != submission.id &&
          (card.chatId == null || !chatIds.contains(card.chatId));

      while (nextSubmissions.length > historyLimit) {
        // The list is newest first, so the last match is the oldest.
        var index = nextSubmissions.lastIndexWhere(
          (card) => mayGo(card) && _hasSavedPoint(card, state.savedCorrections),
        );
        if (index < 0) {
          index = nextSubmissions.lastIndexWhere(mayGo);
        }
        if (index < 0) {
          // Every card left belongs to a chat still on Home. With five
          // chats at most this cannot happen at 20 cards; if it ever did,
          // History is left one over rather than losing a chat's card.
          break;
        }
        nextSubmissions.removeAt(index);
      }
    }

    await _writeState(state.copyWith(recentSubmissions: nextSubmissions));
  }

  /// The chats still on Home. If they cannot be read, every chat's card is
  /// treated as still on Home, so none is removed by mistake.
  Future<_ChatIds> _readChatIdsOnHome() async {
    final read = _chatIdsOnHome;
    if (read == null) {
      return const _ChatIds({});
    }
    try {
      return _ChatIds(await read());
    } catch (error) {
      debugPrint('Could not read the chats on Home: $error');
      return const _ChatIds(null);
    }
  }

  /// Whether at least one point of [card] is in Saved.
  ///
  /// A saved point keeps no link back to its History card (decision D1),
  /// so the two are matched by what they hold: the same language, the same
  /// checked text, and a point on the card with the same words as written
  /// and as suggested.
  static bool _hasSavedPoint(
    CorrectionSubmission card,
    List<SavedCorrection> saved,
  ) {
    // A chat's card holds one check per sitting, and a point saved from
    // it carries the text of its own sitting (step 4.1).
    final checks = card.sittings.isEmpty ? [card.response] : card.sittings;
    for (final check in checks) {
      final text = check.originalText.trim();
      for (final point in saved) {
        if (point.language != card.language ||
            point.originalSentence.trim() != text) {
          continue;
        }
        for (final item in check.corrections) {
          if (item.originalPhrase == point.originalPhrase &&
              item.correctedPhrase == point.correctedPhrase) {
            return true;
          }
        }
      }
    }
    return false;
  }

  @override
  Future<void> removeSubmission(String id) async {
    final state = await _readState();
    final nextSubmissions = state.recentSubmissions
        .where((submission) => submission.id != id)
        .toList();

    if (nextSubmissions.length == state.recentSubmissions.length) {
      return;
    }

    await _writeState(state.copyWith(recentSubmissions: nextSubmissions));
  }

  @override
  Future<List<SavedCorrection>> getSavedCorrections({
    Language? language,
  }) async {
    final state = await _readState();
    final all = state.savedCorrections;
    final filtered = language == null
        ? all
        : all.where((c) => c.language == language).toList();
    return List.unmodifiable(filtered);
  }

  @override
  Future<void> addSavedCorrection(SavedCorrection correction) async {
    final state = await _readState();
    final nextSaved = [
      correction,
      ...state.savedCorrections.where((item) => item.id != correction.id),
    ];

    await _writeState(state.copyWith(savedCorrections: nextSaved));
  }

  @override
  Future<void> removeSavedCorrection(String id) async {
    final state = await _readState();
    final nextSaved = state.savedCorrections
        .where((correction) => correction.id != id)
        .toList();

    if (nextSaved.length == state.savedCorrections.length) {
      return;
    }

    await _writeState(state.copyWith(savedCorrections: nextSaved));
  }

  @override
  Future<List<WalkthroughActivity>> getWalkthroughActivities({
    Language? language,
  }) async {
    final state = await _readState();
    final all = state.walkthroughActivities;
    final filtered = language == null
        ? all
        : all.where((a) => a.language == language).toList();
    return List.unmodifiable(filtered);
  }

  @override
  Future<void> addWalkthroughActivity(WalkthroughActivity activity) async {
    final state = await _readState();
    final nextActivities = [
      activity,
      ...state.walkthroughActivities.where(
        (item) => item.sourcePhraseId != activity.sourcePhraseId,
      ),
    ];

    await _writeState(state.copyWith(walkthroughActivities: nextActivities));
  }

  @override
  Future<void> removeWalkthroughActivity(String sourcePhraseId) async {
    final state = await _readState();
    final nextActivities = state.walkthroughActivities
        .where((activity) => activity.sourcePhraseId != sourcePhraseId)
        .toList();

    if (nextActivities.length == state.walkthroughActivities.length) {
      return;
    }

    await _writeState(state.copyWith(walkthroughActivities: nextActivities));
  }

  @override
  Future<void> clear() async {
    await _writeState(const _CorrectionStoreState.empty());
  }

  Future<_CorrectionStoreState> _readState() async {
    final file = await _resolveFile();
    if (!await file.exists()) {
      return const _CorrectionStoreState.empty();
    }

    final content = await file.readAsString();
    if (content.trim().isEmpty) {
      return const _CorrectionStoreState.empty();
    }

    final decoded = jsonDecode(content);
    if (decoded is! Map<String, Object?>) {
      return const _CorrectionStoreState.empty();
    }

    final state = _CorrectionStoreState.fromJson(decoded);

    // One-time rename of the categories (decision C3, build step 2.2): a file
    // written by an earlier version may still hold "Word Choice", "Natural
    // Language" or "Other". Reading already files them under the new names;
    // writing the file back straight away makes the rename permanent, so
    // this happens once and the file never holds the old names again.
    if (_holdsLegacyCategory(decoded)) {
      await _writeState(state);
    }

    return state;
  }

  /// True when any "category" value anywhere in [json] is an old name.
  static bool _holdsLegacyCategory(Object? json) {
    if (json is Map) {
      for (final entry in json.entries) {
        final value = entry.value;
        if (entry.key == 'category' &&
            value is String &&
            ErrorCategory.isLegacyLabel(value)) {
          return true;
        }
        if (_holdsLegacyCategory(value)) {
          return true;
        }
      }
    } else if (json is List) {
      for (final value in json) {
        if (_holdsLegacyCategory(value)) {
          return true;
        }
      }
    }
    return false;
  }

  Future<void> _writeState(_CorrectionStoreState state) async {
    final file = await _resolveFile();
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString(encoder.convert(state.toJson()));
  }

  Future<File> _resolveFile() async {
    if (_file != null) {
      return _file;
    }

    final directory = await getApplicationDocumentsDirectory();
    final newFile = File('${directory.path}/$_fileName');

    if (!await newFile.exists()) {
      final oldFile = File('${directory.path}/$_oldFileName');
      if (await oldFile.exists()) {
        await oldFile.copy(newFile.path);
        await oldFile.delete();
      }
    }

    return newFile;
  }
}

/// The ids of the chats still on Home, or "not known" when they could not
/// be read, in which case every chat's card counts as still on Home.
class _ChatIds {
  const _ChatIds(this._ids);

  final Set<String>? _ids;

  bool contains(String? chatId) => _ids == null || _ids.contains(chatId);
}

class _CorrectionStoreState {
  const _CorrectionStoreState({
    required this.recentSubmissions,
    required this.savedCorrections,
    required this.walkthroughActivities,
  });

  const _CorrectionStoreState.empty()
    : recentSubmissions = const [],
      savedCorrections = const [],
      walkthroughActivities = const [];

  final List<CorrectionSubmission> recentSubmissions;
  final List<SavedCorrection> savedCorrections;
  final List<WalkthroughActivity> walkthroughActivities;

  // Deliberately does not read a `queued_submissions` key: the queued-
  // submission feature has been removed. Any such key left over in an
  // existing install's store file from before this change is simply
  // ignored here and dropped from the file on the next write, via toJson()
  // below no longer emitting it — no explicit migration needed.
  factory _CorrectionStoreState.fromJson(Map<String, Object?> json) {
    return _CorrectionStoreState(
      recentSubmissions: _readList(
        json['recent_submissions'],
        CorrectionSubmission.fromJson,
      ),
      savedCorrections: _readList(
        json['saved_corrections'],
        SavedCorrection.fromJson,
      ),
      walkthroughActivities: _readList(
        json['walkthrough_activities'],
        WalkthroughActivity.fromJson,
      ),
    );
  }

  _CorrectionStoreState copyWith({
    List<CorrectionSubmission>? recentSubmissions,
    List<SavedCorrection>? savedCorrections,
    List<WalkthroughActivity>? walkthroughActivities,
  }) {
    return _CorrectionStoreState(
      recentSubmissions: recentSubmissions ?? this.recentSubmissions,
      savedCorrections: savedCorrections ?? this.savedCorrections,
      walkthroughActivities:
          walkthroughActivities ?? this.walkthroughActivities,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'recent_submissions': recentSubmissions
          .map((submission) => submission.toJson())
          .toList(),
      'saved_corrections': savedCorrections
          .map((correction) => correction.toJson())
          .toList(),
      'walkthrough_activities': walkthroughActivities
          .map((activity) => activity.toJson())
          .toList(),
    };
  }

  static List<T> _readList<T>(
    Object? value,
    T Function(Map<String, Object?> json) fromJson,
  ) {
    if (value is! List) {
      return [];
    }

    // Skip non-map entries (as before) and, additionally, any map-shaped entry
    // whose fromJson throws. The walkthrough models parse strictly and throw on
    // bad records (e.g. an unrecognised language); without this guard a single
    // corrupt entry would fail the whole-file read and block every other record
    // type from loading. Containment matches the older types, which never throw.
    final result = <T>[];
    for (final entry in value.whereType<Map<String, Object?>>()) {
      try {
        result.add(fromJson(entry));
      } catch (error) {
        debugPrint('Skipping malformed $T record in store: $error');
      }
    }
    return result;
  }
}
