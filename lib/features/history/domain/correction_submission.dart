import '../../../core/enums/language.dart';
import '../../corrections/domain/correction_response.dart';

class CorrectionSubmission {
  const CorrectionSubmission({
    required this.id,
    required this.response,
    required this.createdAt,
    required this.language,
    this.chatId,
  });

  final String id;
  final CorrectionResponse response;
  final DateTime createdAt;
  final Language language;

  /// The id of the chat this card belongs to, or null for a checked text
  /// (the Check a phrase page and the introduction). History uses it to
  /// keep the card of a chat that is still on Home (decision D1, build
  /// step 4.4). Nothing sets it yet: the check after each sitting (step
  /// 4.1) is the first to make a chat's card.
  final String? chatId;

  CorrectionSubmission copyWith({
    String? id,
    CorrectionResponse? response,
    DateTime? createdAt,
    Language? language,
    String? chatId,
  }) {
    return CorrectionSubmission(
      id: id ?? this.id,
      response: response ?? this.response,
      createdAt: createdAt ?? this.createdAt,
      language: language ?? this.language,
      chatId: chatId ?? this.chatId,
    );
  }

  factory CorrectionSubmission.fromJson(Map<String, Object?> json) {
    final rawResponse = json['response'];

    return CorrectionSubmission(
      id: json['id'] as String? ?? '',
      response: rawResponse is Map<String, Object?>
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
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'response': response.toJson(),
      'created_at': createdAt.toIso8601String(),
      'language': language.toJson(),
      if (chatId != null) 'chat_id': chatId,
    };
  }
}
