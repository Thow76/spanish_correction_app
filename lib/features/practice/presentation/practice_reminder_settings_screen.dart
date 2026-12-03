import 'package:flutter/material.dart';

import '../../../shared/design/app_colors.dart';
import '../../../shared/design/app_spacing.dart';
import '../../conversation/domain/partner_settings.dart' show GreetingTime;
import '../application/practice_reminders.dart';
import '../data/practice_reminder_settings_store.dart';
import '../domain/practice_reminder_plan.dart';

/// Asks the learner for a time of day, starting from [initial]. Null when
/// the learner cancels. A parameter so tests can answer without the clock
/// dialog.
typedef PracticeReminderTimePicker =
    Future<GreetingTime?> Function(BuildContext context, GreetingTime initial);

/// The practice reminder's setting (decision G12; build step L.7).
///
/// Opened from "Practice reminder" in the settings sheet. One switch turns
/// the daily reminder on or off; under it the learner sets its time, 6 pm
/// to start. Every change is saved straight away, and the phone's
/// reminders are set up again to match.
class PracticeReminderSettingsScreen extends StatefulWidget {
  const PracticeReminderSettingsScreen({
    this.store = const PracticeReminderSettingsStore(),
    this.pickTime = _pickWithClockDialog,
    this.reminders,
    super.key,
  });

  final PracticeReminderSettingsStore store;
  final PracticeReminderTimePicker pickTime;

  /// Sets the phone's practice reminders from the setting. None means the
  /// setting is only saved.
  final PracticeReminders? reminders;

  @override
  State<PracticeReminderSettingsScreen> createState() =>
      _PracticeReminderSettingsScreenState();
}

Future<GreetingTime?> _pickWithClockDialog(
  BuildContext context,
  GreetingTime initial,
) async {
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
    helpText: 'Reminder time',
  );
  return picked == null ? null : GreetingTime(picked.hour, picked.minute);
}

class _PracticeReminderSettingsScreenState
    extends State<PracticeReminderSettingsScreen> {
  PracticeReminderSettings? _settings;

  /// The reminder is on but the phone is not allowed to show notifications.
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await widget.store.load();
    if (mounted) {
      setState(() => _settings = settings);
    }
    await _checkBlocked(settings);
  }

  Future<void> _apply(PracticeReminderSettings next) async {
    setState(() => _settings = next);
    await widget.store.save(next);
    await widget.reminders?.settingsChanged(next);
    await _checkBlocked(next);
  }

  Future<void> _checkBlocked(PracticeReminderSettings settings) async {
    final blocked = await widget.reminders?.isBlocked(settings) ?? false;
    if (mounted && blocked != _blocked) {
      setState(() => _blocked = blocked);
    }
  }

  Future<void> _changeTime() async {
    final picked = await widget.pickTime(context, _settings!.time);
    if (picked != null && mounted) {
      await _apply(_settings!.withTime(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        title: const Text('Practice reminder'),
      ),
      body: settings == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              children: [
                SwitchListTile(
                  key: const ValueKey('practice-reminder-switch'),
                  title: const Text(
                    'Practice reminder',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    settings.on
                        ? 'One reminder a day at the time below, only on '
                              'days when a practice group is ready to play.'
                        : 'No reminders. Your practice groups wait in Learn.',
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  value: settings.on,
                  activeThumbColor: AppColors.cyan,
                  activeTrackColor: AppColors.cyan.withValues(alpha: 0.4),
                  onChanged: (on) => _apply(settings.withOn(on)),
                ),
                if (_blocked)
                  const Padding(
                    key: ValueKey('practice-reminder-blocked'),
                    padding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.xs,
                    ),
                    child: Text(
                      'Notifications are switched off for this app in the '
                      "phone's settings, so the reminder will not appear. "
                      'Allow them there to see it.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                if (settings.on) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.xs,
                    ),
                    child: Text(
                      'Reminder time',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ListTile(
                    key: const ValueKey('practice-reminder-time'),
                    leading: const Icon(Icons.schedule, color: AppColors.cyan),
                    title: Text(
                      settings.time.toLabel(),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    onTap: _changeTime,
                  ),
                ],
              ],
            ),
    );
  }
}
