import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the chat microphone's setting, "Show my words as I speak"
/// (decision B3a), on the phone with the app's other settings. It is off
/// until the learner switches it on.
class ChatMicrophoneSettingsStore {
  const ChatMicrophoneSettingsStore();

  static const keyShowWordsAsISpeak = 'chat_show_words_as_i_speak';

  Future<bool> showWordsAsISpeak() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyShowWordsAsISpeak) ?? false;
  }

  Future<void> setShowWordsAsISpeak(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyShowWordsAsISpeak, value);
  }
}
