import '../features/conversation/application/chat_services.dart';
import '../features/conversation/data/file_chat_repository.dart';
import '../features/conversation/data/partner_client.dart';
import '../features/conversation/data/phone_live_speech.dart';
import '../features/corrections/data/openai_chat_completions_client.dart';
import 'app_config.dart';

export '../features/conversation/application/chat_services.dart'
    show ChatServices;

/// What chats use on the phone (build step 3.4): the chat file beside
/// History's, the partner on the model named in [AppConfig] (GPT-6 Luna to
/// start with), and the phone's own speech recognition.
ChatServices phoneChatServices(AppConfig config) => ChatServices(
  repository: FileChatRepository(),
  partner: PartnerClient.openAi(
    OpenAiChatCompletionsClient(apiKey: config.openAiApiKey),
    model: config.openAiPartnerModel,
  ),
  speech: PhoneLiveSpeech(),
);
