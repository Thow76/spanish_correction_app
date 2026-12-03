import 'package:characters/characters.dart';

import '../../../core/enums/language.dart';
import '../../corrections/domain/correction_item.dart';
import '../../corrections/domain/correction_note.dart';
import '../../corrections/domain/correction_response.dart';

class CorrectionSubmission {
  const CorrectionSubmission({
    required this.id,
    required this.response,
    required this.createdAt,
    required this.language,
    this.chatId,
    this.sittings = const [],
  });

  /// The card of a chat, holding the checks of its [sittings], oldest
  /// first (build step 4.1). The card's [response] is all of them
  /// together, so History shows every point found in the chat.
  factory CorrectionSubmission.ofChat({
    required String chatId,
    required Language language,
    required List<CorrectionResponse> sittings,
    required DateTime createdAt,
  }) {
    return CorrectionSubmission(
      id: cardIdForChat(chatId),
      response: combineSittings(sittings),
      createdAt: createdAt,
      language: language,
      chatId: chatId,
      sittings: List.unmodifiable(sittings),
    );
  }

  /// The id of the one History card a chat has.
  static String cardIdForChat(String chatId) => 'chat-card-$chatId';

  final String id;
  final CorrectionResponse response;
  final DateTime createdAt;
  final Language language;

  /// The id of the chat this card belongs to, or null for a checked text
  /// (the Check a phrase page and the introduction). History uses it to
  /// keep the card of a chat that is still on Home (decision D1, build
  /// step 4.4). The check after each sitting (step 4.1) sets it.
  final String? chatId;

  /// For a chat's card, the check of each sitting, oldest first: one
  /// Original and suggested version per sitting (decision B3, point 5).
  /// Empty for a checked text, whose one check is [response].
  final List<CorrectionResponse> sittings;

  /// This chat's card with one more sitting, checked at [at]. The card
  /// takes that time, so it counts as new in History.
  CorrectionSubmission withSitting(
    CorrectionResponse sitting, {
    required DateTime at,
  }) {
    final next = [...sittings, sitting];
    return CorrectionSubmission(
      id: id,
      response: combineSittings(next),
      createdAt: at,
      language: language,
      chatId: chatId,
      sittings: List.unmodifiable(next),
    );
  }

  /// Where [point], one of the points of [response], came from: the check
  /// it belongs to, and the point as it stands in that check. For a
  /// checked text that is [response] and [point] themselves. For a chat's
  /// card it is the sitting the point was found in, so that a saved point
  /// keeps the text of its own sitting and not of the whole chat.
  ({CorrectionResponse check, CorrectionItem point}) sourceOf(
    CorrectionItem point,
  ) {
    if (sittings.isEmpty) {
      return (check: response, point: point);
    }
    var index = response.corrections.indexWhere(
      (item) => identical(item, point),
    );
    if (index < 0) {
      index = response.corrections.indexWhere(
        (item) =>
            item.originalPhrase == point.originalPhrase &&
            item.correctedPhrase == point.correctedPhrase &&
            item.startIndex == point.startIndex,
      );
    }
    if (index >= 0) {
      for (final sitting in sittings) {
        if (index < sitting.corrections.length) {
          return (check: sitting, point: sitting.corrections[index]);
        }
        index -= sitting.corrections.length;
      }
    }
    return (check: response, point: point);
  }

  CorrectionSubmission copyWith({
    String? id,
    CorrectionResponse? response,
    DateTime? createdAt,
    Language? language,
    String? chatId,
    List<CorrectionResponse>? sittings,
  }) {
    return CorrectionSubmission(
      id: id ?? this.id,
      response: response ?? this.response,
      createdAt: createdAt ?? this.createdAt,
      language: language ?? this.language,
      chatId: chatId ?? this.chatId,
      sittings: sittings ?? this.sittings,
    );
  }

  factory CorrectionSubmission.fromJson(Map<String, Object?> json) {
    final rawResponse = json['response'];
    final rawSittings = json['sittings'];
    final sittings = rawSittings is List
        ? [
            for (final sitting in rawSittings.whereType<Map<String, Object?>>())
              CorrectionResponse.fromJson(sitting),
          ]
        : const <CorrectionResponse>[];

    return CorrectionSubmission(
      id: json['id'] as String? ?? '',
      // A chat's card is always its sittings put together, so that each
      // point on the card can be traced back to its sitting.
      response: sittings.isNotEmpty
          ? combineSittings(sittings)
          : rawResponse is Map<String, Object?>
          ? CorrectionResponse.fromJson(rawResponse)
          : const CorrectionResponse(
              originalText: '',
              correctedText: '',
              corrections: [],
            ),
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      language: Language.fromJson(json['language'] as String?),
      chatId: json['chat_id'] as String?,
      sittings: List.unmodifiable(sittings),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'response': response.toJson(),
      'created_at': createdAt.toIso8601String(),
      'language': language.toJson(),
      if (chatId != null) 'chat_id': chatId,
      if (sittings.isNotEmpty)
        'sittings': [for (final sitting in sittings) sitting.toJson()],
    };
  }
}

/// What is put between two sittings when a chat's card shows them as one
/// text: an empty line.
const sittingGap = '\n\n';

/// The checks of a chat's sittings as one check, oldest first: the texts
/// one after another with an empty line between, and every point with its
/// position moved to where its words now are. One sitting is returned as
/// it is.
CorrectionResponse combineSittings(List<CorrectionResponse> sittings) {
  if (sittings.length == 1) {
    return sittings.single;
  }
  final original = StringBuffer();
  final suggested = StringBuffer();
  // Positions are counted in letters as the learner sees them, which is
  // what CorrectionItem uses.
  var originalLength = 0;
  var suggestedLength = 0;
  final points = <CorrectionItem>[];
  final notes = <CorrectionNote>[];
  for (final sitting in sittings) {
    if (original.isNotEmpty || suggested.isNotEmpty) {
      original.write(sittingGap);
      suggested.write(sittingGap);
      originalLength += sittingGap.length;
      suggestedLength += sittingGap.length;
    }
    for (final point in sitting.corrections) {
      points.add(
        point.movedBy(original: originalLength, suggested: suggestedLength),
      );
    }
    notes.addAll(sitting.notes);
    original.write(sitting.originalText);
    suggested.write(sitting.correctedText);
    originalLength += sitting.originalText.characters.length;
    suggestedLength += sitting.correctedText.characters.length;
  }
  return CorrectionResponse(
    originalText: original.toString(),
    correctedText: suggested.toString(),
    corrections: points,
    notes: notes,
  );
}
