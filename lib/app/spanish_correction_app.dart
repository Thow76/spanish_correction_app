import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/enums/language.dart';
import '../core/services/walkthrough_service.dart';
import '../features/conversation/application/greeting_notifications.dart';
import '../features/conversation/data/file_chat_repository.dart';
import '../features/conversation/data/local_greeting_notifier.dart';
import '../features/corrections/application/correction_repository_controller.dart';
import '../features/corrections/application/correction_service.dart';
import '../features/corrections/application/submit_correction_use_case.dart';
import '../features/corrections/data/file_correction_repository.dart';
import '../features/corrections/data/open_ai_correction_service.dart';
import '../features/introduction/content/introduction_content.dart';
import '../features/introduction/data/history_introduction_feedback.dart';
import '../features/introduction/data/record_voice_recorder.dart';
import '../features/introduction/data/url_launcher_link_opener.dart';
import '../features/introduction/presentation/introduction_screen.dart';
import '../features/language_selection/language_selection_screen.dart';
import '../features/navigation/application/new_items_marker.dart';
import '../features/navigation/presentation/app_shell.dart';
import '../features/corrections/data/openai_chat_completions_client.dart';
import '../features/practice/application/ai_question_writer.dart';
import '../features/practice/application/guided_practice.dart';
import '../features/practice/application/practice_copies.dart';
import '../features/practice/application/practice_reminders.dart';
import '../features/practice/data/database_practice_copies.dart';
import '../features/practice/data/practice_database.dart';
import '../features/practice/data/practice_question_store.dart';
import '../features/profile/application/profile_repository.dart';
import '../features/profile/data/file_profile_repository.dart';
import '../features/saved/application/save_correction_use_case.dart';
import '../features/write/application/transcription_service.dart';
import '../features/write/data/open_ai_whisper_transcription_service.dart';
import '../shared/design/app_colors.dart';
import 'app_config.dart';
import 'app_theme.dart';
import 'phone_chat_services.dart';

const _keySkipLanguageSelection = 'skip_language_selection';
const _keyLastSelectedLanguage = 'last_selected_language';

class SpanishCorrectionApp extends StatefulWidget {
  const SpanishCorrectionApp({
    this.config,
    this.greetingNotifications,
    this.practiceReminders,
    super.key,
  });

  /// The key and model names. Null reads them from the build settings only.
  final AppConfig? config;

  /// The phone's greeting notifications (build step 5.2). Null uses the
  /// phone's own; tests pass a pretend one.
  final GreetingNotifications? greetingNotifications;

  /// The daily practice reminder (build step L.7). Null uses the phone's
  /// own; tests pass a pretend one.
  final PracticeReminders? practiceReminders;

  @override
  State<SpanishCorrectionApp> createState() => _SpanishCorrectionAppState();
}

class _SpanishCorrectionAppState extends State<SpanishCorrectionApp> {
  late final CorrectionService _correctionService;
  late final CorrectionRepositoryController _repositoryController;
  late final TranscriptionService _transcriptionService;
  late final WalkthroughService _walkthroughService;
  late final ProfileRepository _profileRepository;
  late final NewItemsMarker _newItemsMarker;

  /// The games' database (step P.5), and the copies of saved points kept in
  /// it (step P.6). The file is only opened the first time a point is saved
  /// or removed.
  late final PracticeDatabase _practiceDatabase;
  late final PracticeCopies _practiceCopies;

  /// The chat store, the partner and the phone's speech recognition
  /// (build step 3.4).
  late final ChatServices _chatServices;

  /// Keeps the phone's greeting notifications in step with the partner
  /// settings (build step 5.2).
  late final GreetingNotifications _greetingNotifications;

  /// Keeps the phone's daily practice reminder in step with its setting
  /// and with the games' groups (build step L.7).
  late final PracticeReminders _practiceReminders;
  Language? _selectedLanguage;
  bool _isInitialising = true;

  /// Whether the introduction has been finished on this install (task 1.3).
  /// Once it has, it never shows again, including after a language switch.
  bool _introductionComplete = false;

  /// Whether "Stop for now" took the learner to the app this session. The
  /// introduction then waits for the next launch to resume.
  bool _introductionStoppedThisSession = false;

  @override
  void initState() {
    super.initState();

    final config = widget.config ?? AppConfig.fromEnvironment();
    _correctionService = OpenAiCorrectionService(
      apiKey: config.openAiApiKey,
      model: config.openAiCorrectionModel,
    );
    _transcriptionService = OpenAiWhisperTranscriptionService(
      apiKey: config.openAiApiKey,
    );
    _walkthroughService = WalkthroughService(
      apiKey: config.openAiApiKey,
      model: config.openAiWalkthroughModel,
    );
    _practiceDatabase = PracticeDatabase.onPhone();
    // The games' questions are written by one AI call per mistake (step
    // L.8b; decision G14). Without a key they fall back to the fixed rules.
    final practiceQuestions = PracticeQuestionStore(
      _practiceDatabase,
      writer: config.openAiApiKey.trim().isEmpty
          ? null
          : AiQuestionWriter.openAi(
              OpenAiChatCompletionsClient(apiKey: config.openAiApiKey),
              model: config.openAiCorrectionModel,
            ),
    );
    _practiceCopies = DatabasePracticeCopies(
      _practiceDatabase,
      questions: practiceQuestions,
    );
    // Any mistake the games hold without questions written by the AI gets
    // them now (step L.8b), including those the old fixed rules built.
    // Nothing waits for it, and a failure is tried again at the next start.
    unawaited(practiceQuestions.buildMissing().then((_) {}, onError: (_) {}));
    _repositoryController = CorrectionRepositoryController(
      FileCorrectionRepository(
        // History never removes the card of a chat still on Home (decision
        // D1, build step 4.4).
        chatIdsOnHome: () async => {
          for (final chat in await FileChatRepository().getChats()) chat.id,
        },
      ),
      practiceCopies: _practiceCopies,
    );
    // The greetings and the practice reminder share the phone's one
    // notifications object (build steps 5.2 and L.7).
    final notifier = LocalGreetingNotifier();
    _profileRepository = FileProfileRepository();
    _newItemsMarker = NewItemsMarker(
      repositoryController: _repositoryController,
    );
    _chatServices = phoneChatServices(config, history: _repositoryController);
    _greetingNotifications =
        widget.greetingNotifications ??
        GreetingNotifications(notifier: notifier);
    final guidedPractice = GuidedPractice(_practiceDatabase);
    _practiceReminders =
        widget.practiceReminders ??
        PracticeReminders(
          notifier: notifier,
          readGroups: () => readPracticeGroupTimes(guidedPractice),
        );

    _init();
  }

  @override
  void dispose() {
    _greetingNotifications.chatWanted.removeListener(_onGreetingTapped);
    _practiceDatabase.close();
    super.dispose();
  }

  Future<void> _init() async {
    // Before the introduction can send anything, so its two answers count
    // as new and bring the dot on History (task 1.4b).
    await _newItemsMarker.load();
    final profile = await _profileRepository.getProfile();
    _introductionComplete = profile.introduction.isComplete;
    final prefs = await SharedPreferences.getInstance();
    final skip = prefs.getBool(_keySkipLanguageSelection) ?? false;
    if (skip) {
      final langCode = prefs.getString(_keyLastSelectedLanguage);
      if (langCode != null) {
        _selectedLanguage = Language.fromJson(langCode);
      }
    }
    // A tap on a greeting goes straight to the greeting chat, past the
    // language choice: greetings are Spanish, as chats are (step 5.3).
    if (_selectedLanguage == null &&
        await _greetingNotifications.greetingTapPending()) {
      _selectedLanguage = Language.spanish;
    }
    _greetingNotifications.chatWanted.addListener(_onGreetingTapped);
    if (mounted) {
      setState(() => _isInitialising = false);
    }
    // Each time the app starts, the greeting notifications are set up again
    // from the settings (build step 5.2). Not waited for: it must never
    // hold the app up.
    _greetingNotifications.refresh();
    // The same for the daily practice reminder (build step L.7). If a tap
    // on a reminder is what opened the app, this is also where the app
    // learns of it and shows Learn.
    _practiceReminders.refresh();
  }

  /// A greeting was tapped while the app was open on the language choice:
  /// Spanish is chosen, and Home opens the greeting chat (step 5.3).
  void _onGreetingTapped() {
    if (!_greetingNotifications.chatWanted.value ||
        _selectedLanguage == Language.spanish ||
        !mounted) {
      return;
    }
    setState(() => _selectedLanguage = Language.spanish);
  }

  Future<void> _onLanguageSelected(Language lang) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLastSelectedLanguage, lang.toJson());
    if (mounted) {
      setState(() => _selectedLanguage = lang);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitialising) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const Scaffold(backgroundColor: AppColors.background),
      );
    }

    final selectedLanguage = _selectedLanguage;

    if (selectedLanguage == null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Corrector de Espanol',
        theme: buildAppTheme(),
        home: LanguageSelectionScreen(onLanguageSelected: _onLanguageSelected),
      );
    }

    if (_shouldShowIntroduction(selectedLanguage)) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Corrector de Espanol',
        theme: buildAppTheme(),
        home: IntroductionScreen(
          language: selectedLanguage,
          profileRepository: _profileRepository,
          transcriptionService: _transcriptionService,
          recorderFactory: RecordVoiceRecorder.new,
          linkOpener: const UrlLauncherLinkOpener(),
          feedback: HistoryIntroductionFeedback(
            submitCorrectionUseCase: SubmitCorrectionUseCase(
              correctionService: _correctionService,
              repositoryController: _repositoryController,
            ),
            saveCorrectionUseCase: SaveCorrectionUseCase(
              correctionService: _correctionService,
              repositoryController: _repositoryController,
              practiceCopies: _practiceCopies,
            ),
            repositoryController: _repositoryController,
          ),
          onDone: (completed) => setState(() {
            if (completed) {
              _introductionComplete = true;
            } else {
              _introductionStoppedThisSession = true;
            }
          }),
        ),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Corrector de Espanol',
      theme: buildAppTheme(),
      home: AppShell(
        correctionService: _correctionService,
        repositoryController: _repositoryController,
        transcriptionService: _transcriptionService,
        walkthroughService: _walkthroughService,
        newItemsMarker: _newItemsMarker,
        profileRepository: _profileRepository,
        practiceCopies: _practiceCopies,
        practiceDatabase: _practiceDatabase,
        chatServices: _chatServices,
        greetingNotifications: _greetingNotifications,
        practiceReminders: _practiceReminders,
        language: selectedLanguage,
        onChangeLanguage: () => setState(() => _selectedLanguage = null),
      ),
    );
  }

  /// The introduction shows once per install, between the language choice
  /// and the app (task 1.3). It is skipped once it is complete, after "Stop
  /// for now" this session, and for a language with no introduction content
  /// yet (Portuguese in slice 1, decision F1).
  bool _shouldShowIntroduction(Language language) =>
      !_introductionComplete &&
      !_introductionStoppedThisSession &&
      IntroductionContent.hasContentFor(language);
}
