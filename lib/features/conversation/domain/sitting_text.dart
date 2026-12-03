import '../../corrections/domain/correction_input_mode.dart';
import 'chat.dart';

/// The text of one sitting as it goes to the check (decision P4, point 3;
/// build step 4.1): the learner's messages, one per line, with a note of
/// which parts were spoken.
class SittingText {
  const SittingText({
    required this.text,
    this.spokenParts = const [],
    this.inputMode = CorrectionInputMode.typed,
  });

  /// The learner's messages from [turns], joined one per line. The
  /// partner's messages and empty messages are left out.
  factory SittingText.of(List<ChatTurn> turns) {
    final text = StringBuffer();
    final spoken = <(int, int)>[];
    var messages = 0;
    for (final turn in turns) {
      final message = turn.text.trim();
      if (!turn.isLearner || message.isEmpty) continue;
      if (text.isNotEmpty) text.write('\n');
      final start = text.length;
      text.write(message);
      messages++;
      if (turn.isSpoken) spoken.add((start, text.length));
    }
    return SittingText(
      text: text.toString(),
      spokenParts: List.unmodifiable(spoken),
      inputMode: messages > 0 && spoken.length == messages
          ? CorrectionInputMode.spoken
          : CorrectionInputMode.typed,
    );
  }

  final String text;

  /// The start and end, as positions in [text], of each message the
  /// learner spoke. The check shows no Spelling points there, because the
  /// transcription wrote the spelling, not the learner (decision C3).
  final List<(int start, int end)> spokenParts;

  /// Spoken only when every message was spoken; otherwise the text is
  /// checked as typed, with [spokenParts] marking the spoken messages.
  final CorrectionInputMode inputMode;

  /// True when the learner wrote nothing in the sitting.
  bool get isEmpty => text.isEmpty;
}
