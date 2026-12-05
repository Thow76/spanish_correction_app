import 'package:path_provider/path_provider.dart';

import '../features/conversation/application/chat_microphone.dart';
import '../features/conversation/application/chat_services.dart';
import '../features/conversation/application/greeting_opener.dart';
import '../features/conversation/application/recorded_speech.dart';
import '../features/conversation/application/sitting_check.dart';
import '../features/conversation/application/streamed_speech.dart';
import '../features/conversation/data/chat_microphone_settings_store.dart';
import '../features/conversation/data/file_chat_repository.dart';
import '../features/conversation/data/openai_live_speech_channel.dart';
import '../features/conversation/data/openai_speech_file_transcriber.dart';
import '../features/conversation/data/partner_client.dart';
import '../features/conversation/data/phone_mic_recorder.dart';
import '../features/corrections/application/correction_repository_controller.dart';
import '../features/corrections/data/openai_chat_completions_client.dart';
import '../features/corrections/data/suggestion_client.dart';
import 'app_config.dart';

export '../features/conversation/application/chat_services.dart'
    show ChatServices;

/// What chats use on the phone (build steps 3.4 and 3.4b): the chat file
/// beside History's, the partner on the model named in [AppConfig] (GPT-6
/// Luna to start with), and the chat microphone, which uses OpenAI in the
/// way the setting "Show my words as I speak" asks for (decision B3a).
///
/// [history] is where the check after each sitting adds its results (build
/// step 4.1). The check is the app's one Spanish check, the same one the
/// Check a phrase page uses (decision P4).
ChatServices phoneChatServices(
  AppConfig config, {
  required CorrectionRepositoryController history,
}) {
  final repository = FileChatRepository();
  final openAi = OpenAiChatCompletionsClient(apiKey: config.openAiApiKey);
  final partner = PartnerClient.openAi(
    openAi,
    model: config.openAiPartnerModel,
  );
  return ChatServices(
    repository: repository,
    partner: partner,
    // The partner's greeting chats (build step 5.3).
    greetings: GreetingOpener(repository: repository, partner: partner),
    sittingCheck: SittingCheck(
      chats: repository,
      history: history,
      check: sittingTextCheckWith(SuggestionClient.openAi(openAi)),
    ),
    speech: ChatMicrophone(
      showWordsAsISpeak: const ChatMicrophoneSettingsStore().showWordsAsISpeak,
      recorded: RecordedSpeech(
        newRecorder: PhoneMicRecorder.new,
        transcribe: OpenAiSpeechFileTranscriber(
          apiKey: config.openAiApiKey,
          model: config.openAiChatRecordedSpeechModel,
        ).transcribe,
        newRecordingPath: () async {
          final folder = await getTemporaryDirectory();
          return '${folder.path}/chat-recording-'
              '${DateTime.now().microsecondsSinceEpoch}.m4a';
        },
      ),
      asYouSpeak: StreamedSpeech(
        newRecorder: PhoneMicRecorder.new,
        connect: () =>
            OpenAiLiveSpeechChannel.connect(apiKey: config.openAiApiKey),
        model: config.openAiChatLiveSpeechModel,
      ),
    ),
  );
}
