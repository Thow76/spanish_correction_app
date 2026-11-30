import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/app/app_config.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/data/chat_microphone_settings_store.dart';
import 'package:spanish_correction_app/features/conversation/data/openai_live_speech_channel.dart';
import 'package:spanish_correction_app/features/conversation/data/openai_speech_file_transcriber.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat_speech_prompt.dart';

// Build step 3.4b: the setting, the two model names, and what is sent to
// the service for a finished recording. No AI is called.
void main() {
  group('the setting "Show my words as I speak"', () {
    test(
      'is off until the learner switches it on, and is remembered',
      () async {
        SharedPreferences.setMockInitialValues({});
        const store = ChatMicrophoneSettingsStore();

        expect(await store.showWordsAsISpeak(), isFalse);

        await store.setShowWordsAsISpeak(true);
        expect(await store.showWordsAsISpeak(), isTrue);
        await store.setShowWordsAsISpeak(false);
        expect(await store.showWordsAsISpeak(), isFalse);
      },
    );
  });

  group('the model names', () {
    test('each is one setting, with the models of decision B3a to start '
        'with', () {
      expect(AppConfig.defaultChatRecordedSpeechModel, 'gpt-transcribe');
      expect(AppConfig.defaultChatLiveSpeechModel, 'gpt-live-transcribe');
      final config = AppConfig.fromEnvironment();
      expect(config.openAiChatRecordedSpeechModel, 'gpt-transcribe');
      expect(config.openAiChatLiveSpeechModel, 'gpt-live-transcribe');
    });

    test('the live service is asked for transcription, with the model '
        'named in the session and not in the address', () {
      expect(openAiLiveSpeechUrl, contains('intent=transcription'));
      expect(openAiLiveSpeechUrl, isNot(contains('model=')));
    });
  });

  group('the guidance sent with the learner\'s speech', () {
    test('asks for the learner\'s Spanish only, with background voices, '
        'television and other languages left out', () {
      final prompt = chatSpeechPrompt(Language.spanish);
      expect(prompt, contains('Spanish'));
      expect(prompt, contains('television'));
      expect(prompt, contains('other people talking'));
      expect(prompt, contains('comes from the background and is left out'));
      expect(prompt, contains('write nothing'));
    });

    test('asks for the words exactly as spoken, so mistakes are not '
        'tidied away before the feedback', () {
      final prompt = chatSpeechPrompt(Language.spanish);
      expect(prompt, contains('exactly as spoken, mistakes included'));
      expect(prompt, contains('do not correct'));
      expect(prompt, contains('translate'));
    });

    test('English is kept in two cases only: a name or title, and a word '
        'the learner is asking about', () {
      final prompt = chatSpeechPrompt(Language.spanish);
      expect(prompt, contains('in two cases only'));
      expect(prompt, contains('a name or title that is in English'));
      expect(prompt, contains('¿Cómo se dice ... en español?'));
      expect(prompt, contains('No sé cómo se dice ...'));
      expect(prompt, contains('written in English, exactly as said'));
    });

    test('any other English counts as background, and no word is ever '
        'written in a third language', () {
      final prompt = chatSpeechPrompt(Language.spanish);
      expect(prompt, contains('Any other English'));
      expect(
        prompt,
        contains(
          'Never write a word in a language other than Spanish or '
          'English',
        ),
      );
    });
  });

  group('a finished recording', () {
    test('goes with the model, the language and the sound, and no key in '
        'the body', () {
      final body = latin1.decode(
        speechFileRequestBody(
          boundary: 'B',
          model: 'gpt-transcribe',
          languageCode: 'es',
          prompt: 'Only the learner.',
          fileName: 'chat-recording-1.m4a',
          fileBytes: [65, 66, 67],
        ),
      );
      expect(body, contains('name="model"\r\n\r\ngpt-transcribe\r\n'));
      expect(body, contains('name="language"\r\n\r\nes\r\n'));
      expect(body, contains('name="prompt"\r\n\r\nOnly the learner.\r\n'));
      expect(body, contains('filename="chat-recording-1.m4a"'));
      expect(body, contains('\r\n\r\nABC\r\n--B--\r\n'));
      expect(body, isNot(contains('Bearer')));
    });

    test('the words are read from the reply', () {
      expect(
        parseSpeechFileReply(200, '{"text":" Hoy hice pan. "}'),
        'Hoy hice pan.',
      );
    });

    test('an error, or a reply with no text, is a failure', () {
      expect(
        () => parseSpeechFileReply(
          404,
          '{"error":{"message":"The model does not exist"}}',
        ),
        throwsA(
          isA<SpeechFileTranscriptionException>().having(
            (e) => e.message,
            'message',
            allOf(contains('404'), contains('The model does not exist')),
          ),
        ),
      );
      expect(
        () => parseSpeechFileReply(200, '{"other":1}'),
        throwsA(isA<SpeechFileTranscriptionException>()),
      );
      expect(
        () => parseSpeechFileReply(500, 'not json'),
        throwsA(isA<SpeechFileTranscriptionException>()),
      );
    });

    test('without a key nothing is sent', () async {
      final transcriber = OpenAiSpeechFileTranscriber(
        apiKey: '  ',
        model: 'gpt-transcribe',
      );
      await expectLater(
        transcriber.transcribe('/nowhere.m4a', Language.spanish),
        throwsA(isA<SpeechFileTranscriptionException>()),
      );
    });
  });
}
