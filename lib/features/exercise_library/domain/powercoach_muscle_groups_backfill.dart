import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/settings/settings_prefs_keys.dart';
import '../data/custom_exercise_repository.dart';
import '../data/default_exercise_catalog.dart';
import 'exercise_catalog_source.dart';
import 'exercise_library_muscle_filter.dart';

bool _muscleGroupsBackfillInFlight = false;

/// One-shot backfill of primary/secondary muscle groups on PowerCoach catalog
/// rows that were seeded before those JSON fields existed.
///
/// Matches by root (and child-under-root) **name** against
/// [buildDefaultExerciseCatalogJson]. Unmatched powercoach rows without a
/// primary get [guessMuscleGroupFromName] as a best-effort primary only.
/// Manual custom exercises are left untouched.
///
/// Prefs-gated; failures leave the gate unset so the next open retries.
Future<int> ensurePowercoachMuscleGroupsBackfill({
  required CustomExerciseRepository exerciseRepo,
  SharedPreferences? prefs,
}) async {
  final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
  if (resolvedPrefs.getBool(
        SettingsPrefsKeys.exerciseLibraryPowercoachMuscleGroupsV1,
      ) ==
      true) {
    return 0;
  }
  if (_muscleGroupsBackfillInFlight) return 0;
  _muscleGroupsBackfillInFlight = true;

  try {
    final defaults = buildDefaultExerciseCatalogJson();
    final defaultById = <String, Map<String, dynamic>>{
      for (final e in defaults)
        if (e['id'] != null) e['id'].toString(): e,
    };
    final rootMusclesByName = <String, ({String? primary, List<String> secondary})>{};
    for (final e in defaults) {
      if (e['parentId'] != null) continue;
      final name = e['name']?.toString();
      if (name == null || name.isEmpty) continue;
      rootMusclesByName[name] = (
        primary: e['primaryMuscleGroup']?.toString(),
        secondary: _stringList(e['secondaryMuscleGroups']),
      );
    }
    // Variant name under a known root: "rootName\u0000variantName"
    final childMusclesByPath =
        <String, ({String? primary, List<String> secondary})>{};
    for (final e in defaults) {
      final parentId = e['parentId']?.toString();
      if (parentId == null || parentId.isEmpty) continue;
      final parent = defaultById[parentId];
      final parentName = parent?['name']?.toString();
      final childName = e['name']?.toString();
      if (parentName == null || childName == null) continue;
      childMusclesByPath['$parentName\u0000$childName'] = (
        primary: e['primaryMuscleGroup']?.toString(),
        secondary: _stringList(e['secondaryMuscleGroups']),
      );
    }

    final flat = await exerciseRepo.listFlat(
      catalogSource: ExerciseCatalogSource.powercoach,
    );
    final byId = {for (final e in flat) e.id: e};
    var updated = 0;

    for (final item in flat) {
      if (item.primaryMuscleGroup != null &&
          item.primaryMuscleGroup!.trim().isNotEmpty) {
        continue;
      }

      String? primary;
      List<String> secondary = const [];

      final parentId = item.parentId;
      if (parentId == null || parentId.isEmpty) {
        final match = rootMusclesByName[item.name];
        if (match != null) {
          primary = match.primary;
          secondary = match.secondary;
        }
      } else {
        final parent = byId[parentId];
        if (parent != null) {
          final pathMatch = childMusclesByPath['${parent.name}\u0000${item.name}'];
          if (pathMatch != null) {
            primary = pathMatch.primary;
            secondary = pathMatch.secondary;
          } else {
            final rootMatch = rootMusclesByName[parent.name];
            if (rootMatch != null) {
              primary = rootMatch.primary;
              secondary = rootMatch.secondary;
            }
          }
        }
      }

      primary ??= guessMuscleGroupFromName(item.name)?.name;
      if (primary == null || primary.isEmpty) continue;

      await exerciseRepo.update(item.id, {
        'primaryMuscleGroup': primary,
        'secondaryMuscleGroups': secondary,
        'expectedRowVersion': item.rowVersion,
      });
      updated++;
    }

    await resolvedPrefs.setBool(
      SettingsPrefsKeys.exerciseLibraryPowercoachMuscleGroupsV1,
      true,
    );
    return updated;
  } catch (e, st) {
    debugPrint('powercoach muscle groups backfill failed: $e\n$st');
    return 0;
  } finally {
    _muscleGroupsBackfillInFlight = false;
  }
}

@visibleForTesting
void resetPowercoachMuscleGroupsBackfillForTest() {
  _muscleGroupsBackfillInFlight = false;
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const [];
  final out = <String>[];
  for (final e in raw) {
    final s = e?.toString().trim() ?? '';
    if (s.isNotEmpty) out.add(s);
  }
  return out;
}
