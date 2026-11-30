import 'package:flutter/services.dart';

class AppConfig {
  const AppConfig({
    required this.openAiApiKey,
    required this.openAiCorrectionModel,
    required this.openAiWalkthroughModel,
    this.openAiPartnerModel = defaultPartnerModel,
    this.openAiChatRecordedSpeechModel = defaultChatRecordedSpeechModel,
    this.openAiChatLiveSpeechModel = defaultChatLiveSpeechModel,
  });

  /// The model the chat partner runs on unless the build command names
  /// another (decision E2). This is the one place to change it.
  static const defaultPartnerModel = 'gpt-6-luna';

  /// The model that writes out a finished recording in a chat, used when
  /// "Show my words as I speak" is off (decision B3a). This is the one
  /// place to change it.
  static const defaultChatRecordedSpeechModel = 'gpt-transcribe';

  /// The model that writes out speech while the learner is still speaking
  /// in a chat, used when "Show my words as I speak" is on (decision B3a).
  /// This is the one place to change it.
  static const defaultChatLiveSpeechModel = 'gpt-live-transcribe';

  factory AppConfig.fromEnvironment() {
    const openAiCorrectionModel = String.fromEnvironment(
      'OPENAI_CORRECTION_MODEL',
      defaultValue: 'gpt-5.5',
    );

    return AppConfig(
      openAiApiKey: const String.fromEnvironment(
        'OPENAI_API_KEY',
        defaultValue: '',
      ),
      openAiCorrectionModel: openAiCorrectionModel,
      // Falls back to the correction model when unset, mirroring the prompt
      // validation harness (OPENAI_WALKTHROUGH_MODEL -> OPENAI_CORRECTION_MODEL).
      openAiWalkthroughModel: const String.fromEnvironment(
        'OPENAI_WALKTHROUGH_MODEL',
        defaultValue: openAiCorrectionModel,
      ),
      openAiPartnerModel: const String.fromEnvironment(
        'OPENAI_PARTNER_MODEL',
        defaultValue: defaultPartnerModel,
      ),
      openAiChatRecordedSpeechModel: const String.fromEnvironment(
        'OPENAI_CHAT_RECORDED_SPEECH_MODEL',
        defaultValue: defaultChatRecordedSpeechModel,
      ),
      openAiChatLiveSpeechModel: const String.fromEnvironment(
        'OPENAI_CHAT_LIVE_SPEECH_MODEL',
        defaultValue: defaultChatLiveSpeechModel,
      ),
    );
  }

  /// Where the app looks for the OpenAI key when none was given at build
  /// time. Put the key in this file on the Mac, either on its own or as
  /// `OPENAI_API_KEY=...` (a copy of `.env` works). It goes into the app
  /// when it is built, and git ignores it, so it never reaches GitHub.
  static const keyFileAsset = 'secrets/openai_key.txt';

  /// The settings, with the key taken from the build command if one was
  /// given, otherwise from [keyFileAsset]. A plain `flutter run` then works.
  static Future<AppConfig> load({AssetBundle? bundle}) async {
    final fromBuild = AppConfig.fromEnvironment();
    if (fromBuild.openAiApiKey.trim().isNotEmpty) {
      return fromBuild;
    }
    String contents;
    try {
      contents = await (bundle ?? rootBundle).loadString(keyFileAsset);
    } catch (_) {
      return fromBuild;
    }
    return AppConfig(
      openAiApiKey: parseKeyFile(contents),
      openAiCorrectionModel: fromBuild.openAiCorrectionModel,
      openAiWalkthroughModel: fromBuild.openAiWalkthroughModel,
      openAiPartnerModel: fromBuild.openAiPartnerModel,
      openAiChatRecordedSpeechModel: fromBuild.openAiChatRecordedSpeechModel,
      openAiChatLiveSpeechModel: fromBuild.openAiChatLiveSpeechModel,
    );
  }

  /// The key in a key file: the `OPENAI_API_KEY=` line if there is one,
  /// otherwise the first line that is not blank or a comment.
  static String parseKeyFile(String contents) {
    final lines = contents
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('#'))
        .toList();
    for (final line in lines) {
      if (line.startsWith('OPENAI_API_KEY=')) {
        return _unquote(line.substring('OPENAI_API_KEY='.length).trim());
      }
    }
    if (lines.isEmpty || lines.first.contains('=')) {
      return '';
    }
    return _unquote(lines.first);
  }

  static String _unquote(String value) {
    if (value.length >= 2 &&
        (value.startsWith('"') && value.endsWith('"') ||
            value.startsWith("'") && value.endsWith("'"))) {
      return value.substring(1, value.length - 1);
    }
    return value;
  }

  final String openAiApiKey;
  final String openAiCorrectionModel;
  final String openAiWalkthroughModel;

  /// The model for the chat partner's replies, sign-off, titles and
  /// summaries (decision E2): GPT-6 Luna to start with.
  final String openAiPartnerModel;

  /// The chat microphone's model for a finished recording (decision B3a).
  final String openAiChatRecordedSpeechModel;

  /// The chat microphone's model for words as the learner speaks
  /// (decision B3a).
  final String openAiChatLiveSpeechModel;
}
