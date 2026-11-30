/// Puts together the words the live speech model sends back (decision B3a;
/// build step 3.4b).
///
/// The model sends words a little at a time for each stretch of sound (an
/// "item"), then the finished text of that stretch. The words so far are
/// the stretches in the order they were first heard from, each as its
/// finished text when there is one and otherwise as the pieces so far.
class LiveWords {
  final List<String> _order = [];
  final Map<String, StringBuffer> _pieces = {};
  final Map<String, String> _finished = {};

  /// A piece of text for the stretch [itemId].
  void addPiece(String itemId, String piece) {
    if (piece.isEmpty) return;
    if (!_order.contains(itemId)) _order.add(itemId);
    (_pieces[itemId] ??= StringBuffer()).write(piece);
  }

  /// The finished text of the stretch [itemId], which replaces its pieces.
  void finish(String itemId, String text) {
    if (!_order.contains(itemId)) _order.add(itemId);
    _finished[itemId] = text;
  }

  /// Everything heard so far.
  String get text => [
    for (final item in _order)
      (_finished[item] ?? _pieces[item]?.toString() ?? '').trim(),
  ].where((part) => part.isNotEmpty).join(' ');

  bool get isEmpty => text.isEmpty;
}

/// Halves the rate of plain 16-bit, one-channel sound by averaging each
/// pair of samples: the phone captures 48,000 samples a second and the
/// live model takes 24,000.
///
/// Sound arrives in pieces of any length, so bytes that do not yet make a
/// whole pair of samples are held until the next piece.
class SampleHalver {
  final List<int> _held = [];

  /// The halved sound for [piece], with whatever was held before it.
  List<int> add(List<int> piece) {
    final bytes = _held.isEmpty ? piece : [..._held, ...piece];
    final whole = bytes.length - bytes.length % 4;
    final out = List<int>.filled(whole ~/ 2, 0);
    for (var at = 0; at < whole; at += 4) {
      final mean = (_sample(bytes, at) + _sample(bytes, at + 2)) >> 1;
      out[at ~/ 2] = mean & 0xff;
      out[at ~/ 2 + 1] = (mean >> 8) & 0xff;
    }
    final rest = bytes.sublist(whole);
    _held
      ..clear()
      ..addAll(rest);
    return out;
  }

  /// One signed 16-bit sample, low byte first.
  static int _sample(List<int> bytes, int at) {
    final value = bytes[at] | (bytes[at + 1] << 8);
    return value >= 0x8000 ? value - 0x10000 : value;
  }
}
