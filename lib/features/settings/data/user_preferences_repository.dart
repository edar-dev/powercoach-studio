import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/backup/material_write_notifier.dart';
import '../../../core/settings/settings_prefs_keys.dart';
import '../../exercise_library/data/pinned_exercises_store.dart';
import '../../exercise_library/data/recent_exercises_store.dart';

/// Default hours before a session when calendar reminders fire.
const kDefaultCalendarReminderLeadHours = 24;

/// Default kg rounding increment for %‑of‑maximal load math (olympic plates).
const kDefaultMaximalWeightRoundingKg = 2.5;

/// Allowed coach-global rounding increments (kg).
const kAllowedMaximalWeightRoundingIncrements = <double>[0.5, 1.0, 2.5];

/// Normalizes a stored/imported rounding value to an allowed increment.
///
/// Invalid or unknown values fall back to [kDefaultMaximalWeightRoundingKg].
double normalizeMaximalWeightRoundingKg(num value) {
  final asDouble = value.toDouble();
  for (final allowed in kAllowedMaximalWeightRoundingIncrements) {
    if ((asDouble - allowed).abs() < 0.001) return allowed;
  }
  return kDefaultMaximalWeightRoundingKg;
}

/// Snapshot of coach app preferences stored in SharedPreferences.
class UserPreferences {
  const UserPreferences({
    required this.localeCode,
    required this.notificationsEnabled,
    required this.calendarRemindersEnabled,
    required this.calendarReminderLeadHours,
    this.workoutBuilderCompactAdd,
    this.workoutBuilderIncludeMobilityDefault = false,
    this.maximalWeightRoundingKg = kDefaultMaximalWeightRoundingKg,
  });

  final String localeCode;
  final bool notificationsEnabled;
  final bool calendarRemindersEnabled;
  final int calendarReminderLeadHours;

  /// When non-null, overrides auto compact-add detection in the workout builder.
  final bool? workoutBuilderCompactAdd;

  /// Default mobility tab visibility for newly created workout plans.
  final bool workoutBuilderIncludeMobilityDefault;

  /// Coach-global kg rounding for %‑of‑maximal load math.
  final double maximalWeightRoundingKg;
}

/// Reads and writes settings-scoped SharedPreferences keys.
class UserPreferencesRepository {
  UserPreferencesRepository._();

  static final UserPreferencesRepository instance =
      UserPreferencesRepository._();

  Future<String> getLocaleCode({String defaultValue = 'it'}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(SettingsPrefsKeys.appLocaleCode) ?? defaultValue;
  }

  Future<void> setLocaleCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(SettingsPrefsKeys.appLocaleCode, code);
    MaterialWriteNotifier.notify();
  }

  Future<bool> getNotificationsEnabled({bool defaultValue = true}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(SettingsPrefsKeys.notificationsEnabled) ?? defaultValue;
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(SettingsPrefsKeys.notificationsEnabled, enabled);
    MaterialWriteNotifier.notify();
  }

  Future<bool> getCalendarRemindersEnabled({bool defaultValue = false}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(SettingsPrefsKeys.calendarRemindersEnabled) ??
        defaultValue;
  }

  Future<void> setCalendarRemindersEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(SettingsPrefsKeys.calendarRemindersEnabled, enabled);
    MaterialWriteNotifier.notify();
  }

  Future<int> getCalendarReminderLeadHours({
    int defaultValue = kDefaultCalendarReminderLeadHours,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(SettingsPrefsKeys.calendarReminderLeadHours) ??
        defaultValue;
  }

  Future<void> setCalendarReminderLeadHours(int hours) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(SettingsPrefsKeys.calendarReminderLeadHours, hours);
    MaterialWriteNotifier.notify();
  }

  Future<bool?> getWorkoutBuilderCompactAdd() async {
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey(SettingsPrefsKeys.workoutBuilderCompactAdd)) {
      return null;
    }
    return prefs.getBool(SettingsPrefsKeys.workoutBuilderCompactAdd);
  }

  Future<void> setWorkoutBuilderCompactAdd(bool? enabled) async {
    final prefs = await SharedPreferences.getInstance();
    if (enabled == null) {
      await prefs.remove(SettingsPrefsKeys.workoutBuilderCompactAdd);
      MaterialWriteNotifier.notify();
      return;
    }
    await prefs.setBool(SettingsPrefsKeys.workoutBuilderCompactAdd, enabled);
    MaterialWriteNotifier.notify();
  }

  Future<bool> getWorkoutBuilderIncludeMobilityDefault({
    bool defaultValue = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(SettingsPrefsKeys.workoutBuilderIncludeMobilityDefault) ??
        defaultValue;
  }

  Future<void> setWorkoutBuilderIncludeMobilityDefault(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(
      SettingsPrefsKeys.workoutBuilderIncludeMobilityDefault,
      enabled,
    );
    MaterialWriteNotifier.notify();
  }

  Future<double> getMaximalWeightRoundingKg({
    double defaultValue = kDefaultMaximalWeightRoundingKg,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getDouble(SettingsPrefsKeys.maximalWeightRoundingKg);
    if (raw == null) return defaultValue;
    return normalizeMaximalWeightRoundingKg(raw);
  }

  Future<void> setMaximalWeightRoundingKg(double kg) async {
    final normalized = normalizeMaximalWeightRoundingKg(kg);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(
      SettingsPrefsKeys.maximalWeightRoundingKg,
      normalized,
    );
    MaterialWriteNotifier.notify();
  }

  Future<UserPreferences> loadAll() async {
    return UserPreferences(
      localeCode: await getLocaleCode(),
      notificationsEnabled: await getNotificationsEnabled(),
      calendarRemindersEnabled: await getCalendarRemindersEnabled(),
      calendarReminderLeadHours: await getCalendarReminderLeadHours(),
      workoutBuilderCompactAdd: await getWorkoutBuilderCompactAdd(),
      workoutBuilderIncludeMobilityDefault:
          await getWorkoutBuilderIncludeMobilityDefault(),
      maximalWeightRoundingKg: await getMaximalWeightRoundingKg(),
    );
  }

  /// Map suitable for the backup JSON `preferences` object (no secrets).
  Future<Map<String, dynamic>> exportForBackup() async {
    final prefs = await loadAll();
    final map = <String, dynamic>{
      SettingsPrefsKeys.notificationsEnabled: prefs.notificationsEnabled,
      SettingsPrefsKeys.appLocaleCode: prefs.localeCode,
      SettingsPrefsKeys.calendarRemindersEnabled: prefs.calendarRemindersEnabled,
      SettingsPrefsKeys.calendarReminderLeadHours:
          prefs.calendarReminderLeadHours,
      SettingsPrefsKeys.workoutBuilderIncludeMobilityDefault:
          prefs.workoutBuilderIncludeMobilityDefault,
      SettingsPrefsKeys.maximalWeightRoundingKg: prefs.maximalWeightRoundingKg,
    };
    if (prefs.workoutBuilderCompactAdd != null) {
      map[SettingsPrefsKeys.workoutBuilderCompactAdd] =
          prefs.workoutBuilderCompactAdd;
    }

    final pinned = await PinnedExercisesStore.instance.getPinnedIds();
    // Always emit arrays (including empty) so clears propagate on replace
    // restore and multi-device merge can see an intentional empty set.
    map[SettingsPrefsKeys.pinnedExerciseIdsJson] = pinned.toList();
    final recent = await RecentExercisesStore.instance.getRecentIds();
    map[SettingsPrefsKeys.recentExerciseIdsJson] = recent;
    return map;
  }

  /// Applies backup preference keys. Missing keys keep current values.
  Future<void> applyFromBackupMap(Map<String, dynamic> prefs) async {
    final notifications = prefs[SettingsPrefsKeys.notificationsEnabled];
    if (notifications is bool) {
      await setNotificationsEnabled(notifications);
    }

    final locale = prefs[SettingsPrefsKeys.appLocaleCode]?.toString();
    if (locale != null && locale.isNotEmpty) {
      await setLocaleCode(locale);
    }

    final calendarEnabled = prefs[SettingsPrefsKeys.calendarRemindersEnabled];
    if (calendarEnabled is bool) {
      await setCalendarRemindersEnabled(calendarEnabled);
    }

    final leadHours = prefs[SettingsPrefsKeys.calendarReminderLeadHours];
    if (leadHours is int) {
      await setCalendarReminderLeadHours(leadHours);
    } else if (leadHours is num) {
      await setCalendarReminderLeadHours(leadHours.toInt());
    }

    if (prefs.containsKey(SettingsPrefsKeys.workoutBuilderCompactAdd)) {
      final compact = prefs[SettingsPrefsKeys.workoutBuilderCompactAdd];
      if (compact is bool) {
        await setWorkoutBuilderCompactAdd(compact);
      } else if (compact == null) {
        await setWorkoutBuilderCompactAdd(null);
      }
    }

    final mobility =
        prefs[SettingsPrefsKeys.workoutBuilderIncludeMobilityDefault];
    if (mobility is bool) {
      await setWorkoutBuilderIncludeMobilityDefault(mobility);
    }

    final rounding = prefs[SettingsPrefsKeys.maximalWeightRoundingKg];
    if (rounding is num) {
      await setMaximalWeightRoundingKg(rounding.toDouble());
    }

    if (prefs.containsKey(SettingsPrefsKeys.pinnedExerciseIdsJson)) {
      final raw = prefs[SettingsPrefsKeys.pinnedExerciseIdsJson];
      final ids = _parseIdList(raw);
      if (ids != null) {
        await PinnedExercisesStore.instance.replaceAll(ids.toSet());
      }
    }

    if (prefs.containsKey(SettingsPrefsKeys.recentExerciseIdsJson)) {
      final raw = prefs[SettingsPrefsKeys.recentExerciseIdsJson];
      final ids = _parseIdList(raw);
      if (ids != null) {
        await RecentExercisesStore.instance.replaceAll(ids);
      }
    }
  }

  /// Multi-device merge for pins/recents (cloud snapshot sync-on-open).
  ///
  /// - Pins: set union of local + cloud (never drop a pin from either device).
  /// - Recents: cloud-first, then local-only ids, deduped, capped at
  ///   [RecentExercisesStore.maxEntries].
  ///
  /// Missing keys leave local values unchanged. Full replace restore still
  /// uses [applyFromBackupMap].
  Future<void> mergeExerciseUsageFromBackupMap(Map<String, dynamic> prefs) async {
    if (prefs.containsKey(SettingsPrefsKeys.pinnedExerciseIdsJson)) {
      final cloud = _parseIdList(prefs[SettingsPrefsKeys.pinnedExerciseIdsJson]);
      if (cloud != null) {
        final local = await PinnedExercisesStore.instance.getPinnedIds();
        await PinnedExercisesStore.instance.replaceAll({...local, ...cloud});
      }
    }

    if (prefs.containsKey(SettingsPrefsKeys.recentExerciseIdsJson)) {
      final cloud = _parseIdList(prefs[SettingsPrefsKeys.recentExerciseIdsJson]);
      if (cloud != null) {
        final local = await RecentExercisesStore.instance.getRecentIds();
        final merged = <String>[];
        final seen = <String>{};
        for (final id in [...cloud, ...local]) {
          if (id.isEmpty || !seen.add(id)) continue;
          merged.add(id);
          if (merged.length >= RecentExercisesStore.maxEntries) break;
        }
        await RecentExercisesStore.instance.replaceAll(merged);
      }
    }
  }

  /// Last local pin/recent write time (sync watermark). Null when never set.
  Future<DateTime?> getExerciseUsageUpdatedAt() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(SettingsPrefsKeys.exerciseUsageUpdatedAt);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  List<String>? _parseIdList(Object? raw) {
    if (raw is List) {
      return raw
          .map((e) => e?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
    }
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .map((e) => e?.toString() ?? '')
              .where((id) => id.isNotEmpty)
              .toList();
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}
