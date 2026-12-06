import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/enums/language.dart';
import '../../../core/services/walkthrough_service.dart';
import '../../../shared/design/app_colors.dart';
import '../../corrections/application/correction_repository_controller.dart';
import '../../corrections/application/correction_service.dart';
import '../../conversation/presentation/partner_settings_screen.dart';
import '../../corrections/application/submit_correction_use_case.dart';
import '../../history/presentation/history_screen.dart';
import '../../history/presentation/open_chat_feedback.dart';
import '../../conversation/application/chat_services.dart';
import '../../conversation/application/greeting_notifications.dart';
import '../../conversation/data/chat_microphone_settings_store.dart';
import '../../home/presentation/home_screen.dart';
import '../../learn/presentation/learn_screen.dart';
import '../../learn/presentation/portuguese_learn_screen.dart';
import '../../practice/application/practice_reminders.dart';
import '../../practice/presentation/practice_reminder_settings_screen.dart';
import '../../practice/application/practice_copies.dart';
import '../../practice/data/practice_database.dart';
import '../../profile/application/profile_repository.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../saved/application/save_correction_use_case.dart';
import '../../saved/presentation/saved_screen.dart';
import '../../write/application/transcription_service.dart';
import '../../write/presentation/check_a_phrase_page.dart';
import '../../write/presentation/write_screen.dart';
import '../application/new_items_marker.dart';

const _keySkipLanguageSelection = 'skip_language_selection';

class AppShell extends StatefulWidget {
  const AppShell({
    required this.correctionService,
    required this.repositoryController,
    required this.transcriptionService,
    required this.walkthroughService,
    required this.newItemsMarker,
    required this.profileRepository,
    this.practiceCopies,
    this.practiceDatabase,
    this.chatServices,
    this.greetingNotifications,
    this.practiceReminders,
    required this.language,
    required this.onChangeLanguage,
    super.key,
  });

  final CorrectionService correctionService;
  final CorrectionRepositoryController repositoryController;
  final TranscriptionService transcriptionService;
  final WalkthroughService walkthroughService;

  /// Decides when History and Saved show the dot for something new
  /// (task 1.4b).
  final NewItemsMarker newItemsMarker;

  /// Where the learner's interests are kept, for the profile screen
  /// (task 1.5).
  final ProfileRepository profileRepository;

  /// Where the games' copy of each saved point is written (step P.6). None
  /// means no copy is made.
  final PracticeCopies? practiceCopies;

  /// The games' database, for the games' start screen in Learn (steps L.1
  /// and L.2). None means Learn shows only how to save mistakes.
  final PracticeDatabase? practiceDatabase;

  /// What chats need: their store, the partner and the phone's speech
  /// recognition (step 3.4). None means Home lists no chats.
  final ChatServices? chatServices;

  /// Sets the phone's greeting notifications when the partner settings
  /// change (step 5.2). None means no notifications are set.
  final GreetingNotifications? greetingNotifications;

  /// The daily practice reminder (step L.7): its setting is reached from
  /// the settings sheet, and a tap on a reminder brings the bar to Learn.
  /// None means there is no reminder.
  final PracticeReminders? practiceReminders;
  final Language language;
  final VoidCallback onChangeLanguage;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// Learn's place in the bottom bar.
  static const _learnIndex = 3;

  int _selectedIndex = 0;

  /// True from a tap on a greeting until Home has opened its chat (step
  /// 5.3). The bar and the icons at the top are hidden meanwhile.
  bool _greetingOpening = false;
  bool _skipLanguageSelection = false;

  /// The chat microphone's setting, "Show my words as I speak" (decision
  /// B3a). Off until the learner switches it on.
  bool _showWordsAsISpeak = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    widget.newItemsMarker.addListener(_onMarkerChanged);
    // A tap on a practice reminder opens Learn (step L.7): straight away if
    // the tap is what opened the app, otherwise when it comes.
    final learnWanted = widget.practiceReminders?.learnWanted;
    if (learnWanted != null) {
      if (learnWanted.value) {
        learnWanted.value = false;
        _selectedIndex = _learnIndex;
      }
      learnWanted.addListener(_onLearnWanted);
    }
    // A tap on a greeting notification brings Home to the front, and Home
    // opens the greeting chat (step 5.3).
    final chatWanted = widget.greetingNotifications?.chatWanted;
    if (chatWanted != null && chatWanted.value && _hasHome) {
      _selectedIndex = 0;
      _greetingOpening = true;
    }
    chatWanted?.addListener(_onChatWanted);
    // Load History and Saved for this language, so the dot is right as soon
    // as the app opens, before either tab has been visited.
    widget.repositoryController.setActiveLanguage(widget.language);
    widget.newItemsMarker.setOpenTab(
      _markedTabAt(_selectedIndex),
      widget.language,
    );
  }

  @override
  void dispose() {
    widget.newItemsMarker.removeListener(_onMarkerChanged);
    widget.practiceReminders?.learnWanted.removeListener(_onLearnWanted);
    widget.greetingNotifications?.chatWanted.removeListener(_onChatWanted);
    super.dispose();
  }

  /// A greeting notification was tapped: close any page opened over the
  /// bar and show Home, which opens the greeting chat and resets the flag.
  void _onChatWanted() {
    final chatWanted = widget.greetingNotifications?.chatWanted;
    if (chatWanted == null || !chatWanted.value || !mounted || !_hasHome) {
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      _selectedIndex = 0;
      _greetingOpening = true;
    });
    widget.newItemsMarker.setOpenTab(_markedTabAt(0), widget.language);
  }

  /// Home has opened the greeting chat, or found none: the bar comes back
  /// under it.
  void _onGreetingOpened() {
    if (mounted && _greetingOpening) {
      setState(() => _greetingOpening = false);
    }
  }

  /// A practice reminder was tapped: close any page opened over the bar
  /// and show Learn.
  void _onLearnWanted() {
    final learnWanted = widget.practiceReminders?.learnWanted;
    if (learnWanted == null || !learnWanted.value || !mounted) return;
    learnWanted.value = false;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _selectedIndex = _learnIndex);
    widget.newItemsMarker.setOpenTab(
      _markedTabAt(_learnIndex),
      widget.language,
    );
  }

  void _onMarkerChanged() {
    if (mounted) setState(() {});
  }

  /// Whether the first place in the bar is Home (decision B1; build step
  /// 3.1). Chats are Spanish only in the first build, and Portuguese keeps
  /// today's Write page in the bar (decision F1).
  bool get _hasHome => widget.language == Language.spanish;

  SubmitCorrectionUseCase get _submitCorrectionUseCase =>
      SubmitCorrectionUseCase(
        correctionService: widget.correctionService,
        repositoryController: widget.repositoryController,
      );

  SaveCorrectionUseCase get _saveCorrectionUseCase => SaveCorrectionUseCase(
    correctionService: widget.correctionService,
    repositoryController: widget.repositoryController,
    practiceCopies: widget.practiceCopies,
  );

  /// The bottom bar's History tab is second and Saved third.
  static MarkedTab? _markedTabAt(int index) => switch (index) {
    1 => MarkedTab.history,
    2 => MarkedTab.saved,
    _ => null,
  };

  /// The tab's icon, with a small dot while it holds something new.
  Widget _iconWithDot(IconData icon, MarkedTab tab) {
    final hasNew = widget.newItemsMarker.hasNew(tab, widget.language);
    return Badge(
      key: ValueKey('new-items-dot-${tab.name}'),
      isLabelVisible: hasNew,
      smallSize: 8,
      backgroundColor: AppColors.coral,
      child: Icon(icon),
    );
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final showWordsAsISpeak = await const ChatMicrophoneSettingsStore()
        .showWordsAsISpeak();
    if (mounted) {
      setState(() {
        _skipLanguageSelection =
            prefs.getBool(_keySkipLanguageSelection) ?? false;
        _showWordsAsISpeak = showWordsAsISpeak;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final submitCorrectionUseCase = _submitCorrectionUseCase;
    final saveCorrectionUseCase = _saveCorrectionUseCase;
    // Read above the Scaffold: here MediaQuery still carries the real keyboard
    // inset (the Scaffold zeroes it for its body), and reading it rebuilds this
    // widget when the keyboard animates in/out.
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final screens = [
      if (_hasHome)
        HomeScreen(
          onCheckAPhrase: _openCheckAPhrase,
          chatServices: widget.chatServices?.withFeedback(
            // See on the strip opens the chat's History card (step 4.2).
            (context, chatId) => openChatFeedback(
              context,
              chatId: chatId,
              repositoryController: widget.repositoryController,
              saveCorrectionUseCase: saveCorrectionUseCase,
            ),
          ),
          language: widget.language,
          greetingWanted: widget.greetingNotifications?.chatWanted,
          onGreetingOpened: _onGreetingOpened,
        )
      else
        WriteScreen(
          submitCorrectionUseCase: submitCorrectionUseCase,
          saveCorrectionUseCase: saveCorrectionUseCase,
          transcriptionService: widget.transcriptionService,
          language: widget.language,
          keyboardVisible: keyboardVisible,
        ),
      HistoryScreen(
        repositoryController: widget.repositoryController,
        saveCorrectionUseCase: saveCorrectionUseCase,
        language: widget.language,
      ),
      SavedScreen(
        repositoryController: widget.repositoryController,
        language: widget.language,
      ),
      // Learn opens on the games for Spanish (decision G9; build step
      // L.1). Portuguese has no games yet and keeps its Learn page.
      if (_hasHome)
        LearnScreen(
          database: widget.practiceDatabase,
          language: widget.language,
          practiceReminders: widget.practiceReminders,
        )
      else
        PortugueseLearnScreen(
          repositoryController: widget.repositoryController,
          transcriptionService: widget.transcriptionService,
          correctionService: widget.correctionService,
          walkthroughService: widget.walkthroughService,
        ),
    ];

    return Scaffold(
      extendBodyBehindAppBar: true,
      // While a tapped greeting opens, nothing but the background shows, so
      // the tap lands on the chat with no screen flashing first (step 5.3).
      appBar: _greetingOpening
          ? null
          : AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              actions: [
                IconButton(
                  key: const ValueKey('open-profile'),
                  tooltip: 'Your profile',
                  icon: const Icon(
                    Icons.person_outline,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: _openProfile,
                ),
                IconButton(
                  icon: const Icon(
                    Icons.settings_outlined,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: _openSettings,
                ),
              ],
            ),
      body: screens[_selectedIndex],
      bottomNavigationBar: _greetingOpening
          ? null
          : NavigationBarTheme(
              data: NavigationBarThemeData(
                backgroundColor: AppColors.background,
                indicatorColor: AppColors.cyan.withValues(alpha: 0.12),
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return TextStyle(
                    color: selected ? AppColors.cyan : AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  );
                }),
                iconTheme: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return IconThemeData(
                    color: selected ? AppColors.cyan : AppColors.textSecondary,
                    size: 22,
                  );
                }),
              ),
              child: NavigationBar(
                selectedIndex: _selectedIndex,
                onDestinationSelected: (index) {
                  setState(() => _selectedIndex = index);
                  widget.newItemsMarker.setOpenTab(
                    _markedTabAt(index),
                    widget.language,
                  );
                },
                destinations: [
                  if (_hasHome)
                    const NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home),
                      label: 'Home',
                    )
                  else
                    const NavigationDestination(
                      icon: Icon(Icons.edit_outlined),
                      selectedIcon: Icon(Icons.edit),
                      label: 'Write',
                    ),
                  NavigationDestination(
                    icon: _iconWithDot(
                      Icons.history_outlined,
                      MarkedTab.history,
                    ),
                    selectedIcon: _iconWithDot(
                      Icons.history,
                      MarkedTab.history,
                    ),
                    label: 'History',
                  ),
                  NavigationDestination(
                    icon: _iconWithDot(Icons.bookmark_border, MarkedTab.saved),
                    selectedIcon: _iconWithDot(Icons.bookmark, MarkedTab.saved),
                    label: 'Saved',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.school_outlined),
                    selectedIcon: Icon(Icons.school),
                    label: 'Learn',
                  ),
                ],
              ),
            ),
    );
  }

  /// The Check a phrase icon on Home opens today's Write page as it is,
  /// as its own page with a back arrow (decisions B2 and B5).
  void _openCheckAPhrase() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CheckAPhrasePage(
          submitCorrectionUseCase: _submitCorrectionUseCase,
          saveCorrectionUseCase: _saveCorrectionUseCase,
          transcriptionService: widget.transcriptionService,
          language: widget.language,
        ),
      ),
    );
  }

  void _openProfile() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ProfileScreen(profileRepository: widget.profileRepository),
      ),
    );
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: const Text(
                      'Change language',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: AppColors.textSecondary,
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onChangeLanguage();
                    },
                  ),
                  // Chats are Spanish only in the first build (decision F1),
                  // so the partner's settings show for Spanish only.
                  if (_hasHome)
                    ListTile(
                      key: const ValueKey('settings-partner-greetings'),
                      title: const Text(
                        'Partner greetings',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(this.context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PartnerSettingsScreen(
                              notifications: widget.greetingNotifications,
                            ),
                          ),
                        );
                      },
                    ),
                  // The daily practice reminder (decision G12; step L.7),
                  // for Spanish only, as the games are for now.
                  if (_hasHome && widget.practiceReminders != null)
                    ListTile(
                      key: const ValueKey('settings-practice-reminder'),
                      title: const Text(
                        'Practice reminder',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: AppColors.textSecondary,
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(this.context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PracticeReminderSettingsScreen(
                              reminders: widget.practiceReminders,
                            ),
                          ),
                        );
                      },
                    ),
                  // The chat microphone's setting (decision B3a), for
                  // Spanish only, as chats are.
                  if (_hasHome)
                    SwitchListTile(
                      key: const ValueKey('settings-show-words-as-i-speak'),
                      title: const Text(
                        'Show my words as I speak',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: const Text(
                        'In a chat. When off, your words are written out '
                        'after you tap stop.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      value: _showWordsAsISpeak,
                      activeThumbColor: AppColors.cyan,
                      activeTrackColor: AppColors.cyan.withValues(alpha: 0.4),
                      onChanged: (value) async {
                        setState(() => _showWordsAsISpeak = value);
                        setSheetState(() {});
                        await const ChatMicrophoneSettingsStore()
                            .setShowWordsAsISpeak(value);
                      },
                    ),
                  SwitchListTile(
                    title: const Text(
                      'Skip language selection on startup',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    value: _skipLanguageSelection,
                    activeThumbColor: AppColors.cyan,
                    activeTrackColor: AppColors.cyan.withValues(alpha: 0.4),
                    onChanged: (value) async {
                      setState(() => _skipLanguageSelection = value);
                      setSheetState(() {});
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool(_keySkipLanguageSelection, value);
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
