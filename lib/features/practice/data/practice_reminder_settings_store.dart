import 'package:shared_preferences/shared_preferences.dart';

import '../../conversation/domain/partner_settings.dart' show GreetingTime;
import '../domain/practice_reminder_plan.dart';

/// Keeps the practice reminder's setting on the phone with the app's other
/// settings (build step L.7), in the same place as the partner settings.
class PracticeReminderSettingsStore {
  const PracticeReminderSettingsStore();

  static const keyOn = 'practice_reminder_on';
  static const keyTime = 'practice_reminder_time';

  /// The stored setting. With nothing stored, the reminder is on at 6 pm
  /// (decision G12). A stored time that cannot be read becomes 6 pm.
  Future<PracticeReminderSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return PracticeReminderSettings(
      on: prefs.getBool(keyOn) ?? true,
      time:
          GreetingTime.tryParse(prefs.getString(keyTime) ?? '') ??
          PracticeReminderSettings.firstTime,
    );
  }

  Future<void> save(PracticeReminderSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyOn, settings.on);
    await prefs.setString(keyTime, settings.time.toStored());
  }
}
