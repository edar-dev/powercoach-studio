import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/backup/material_write_notifier.dart';
import '../../../core/settings/settings_prefs_keys.dart';

class RecentExercisesStore {
  RecentExercisesStore._();

  static final RecentExercisesStore instance = RecentExercisesStore._();
  static const int maxEntries = 20;

  Future<List<String>> getRecentIds() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(SettingsPrefsKeys.recentExerciseIdsJson);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map((e) => e?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> recordUse(String exerciseId) async {
    if (exerciseId.trim().isEmpty) return;
    final ids = List<String>.from(await getRecentIds());
    ids.remove(exerciseId);
    ids.insert(0, exerciseId);
    if (ids.length > maxEntries) {
      ids.removeRange(maxEntries, ids.length);
    }
    await _save(ids);
  }

  Future<void> removeIds(Iterable<String> ids) async {
    final remove = ids.where((id) => id.trim().isNotEmpty).toSet();
    if (remove.isEmpty) return;
    final current = await getRecentIds();
    final next = current.where((id) => !remove.contains(id)).toList();
    await _save(next);
  }

  /// Replaces the recent list (backup restore). Empty [ids] clears recents.
  Future<void> replaceAll(List<String> ids) async {
    final next = ids.where((id) => id.trim().isNotEmpty).toList();
    if (next.length > maxEntries) {
      next.removeRange(maxEntries, next.length);
    }
    await _save(next);
  }

  Future<void> _save(List<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      SettingsPrefsKeys.recentExerciseIdsJson,
      jsonEncode(ids),
    );
    await prefs.setString(
      SettingsPrefsKeys.exerciseUsageUpdatedAt,
      DateTime.now().toUtc().toIso8601String(),
    );
    MaterialWriteNotifier.notify();
  }
}
