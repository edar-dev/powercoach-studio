import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/settings/settings_prefs_keys.dart';
import '../../exercise_library/data/custom_exercise_item.dart';
import '../../exercise_library/data/custom_exercise_repository.dart';
import '../data/workout_plan_repository.dart';
import 'exercise_picker_index_helpers.dart';

/// One-shot soft-delete of duplicate PowerCoach catalog rows.
///
/// Mirrors picker dedupe keep rules (oldest [createdAt], then smaller id) and
/// only touches `catalogSource == powercoach`. Prefs-gated so it runs once per
/// install / prefs wipe.
///
/// Pass [rawRoots] when the caller already loaded the tree so we avoid a
/// second round-trip before computing delete ids.
///
/// When [planRepo] is provided (defaults to a new [WorkoutPlanRepository]),
/// plan soft-refs pointing at deleted catalog rows are cleared after soft-delete
/// (keeps display names; expense: one remote upsert per touched plan).
bool _powercoachDedupeCleanupInFlight = false;

/// Failures (offline / auth) are swallowed so unawaited callers do not surface
/// unhandled async errors; the prefs gate stays unset so the next open retries.
Future<int> ensurePowercoachCatalogDedupeCleanup({
  required CustomExerciseRepository exerciseRepo,
  SharedPreferences? prefs,
  List<CustomExerciseItem>? rawRoots,
  WorkoutPlanRepository? planRepo,
}) async {
  final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
  if (resolvedPrefs.getBool(
        SettingsPrefsKeys.exerciseLibraryPowercoachDedupeCleanupV1,
      ) ==
      true) {
    return 0;
  }
  if (_powercoachDedupeCleanupInFlight) return 0;
  _powercoachDedupeCleanupInFlight = true;

  try {
    final roots = rawRoots ?? await exerciseRepo.getTree();
    final toDelete = powercoachIdsToSoftDelete(roots);
    // Manual (and any kept) children of rows we are about to soft-delete must
    // not keep a dangling parentId — that floods data-health as orphan_reference.
    if (toDelete.isNotEmpty) {
      await exerciseRepo.nullParentIdsPointingAt(toDelete);
    }
    for (final id in toDelete) {
      await exerciseRepo.delete(id);
    }
    // Clear plan/mobility/history soft-refs to deleted catalog rows so scanners
    // do not flag orphan customExerciseId after dedupe soft-delete.
    // Isolated from catalog deletes: a plan-scrub failure must not roll back
    // the soft-delete / prefs gate (tests also inject a no-op [planRepo]).
    if (toDelete.isNotEmpty) {
      try {
        await (planRepo ?? WorkoutPlanRepository())
            .clearCustomExerciseRefsPointingAt(
          toDelete,
          exerciseRepo: exerciseRepo,
        );
      } catch (e, st) {
        debugPrint(
          'powercoach catalog dedupe plan-ref scrub failed: $e\n$st',
        );
      }
    }

    await resolvedPrefs.setBool(
      SettingsPrefsKeys.exerciseLibraryPowercoachDedupeCleanupV1,
      true,
    );
    return toDelete.length;
  } catch (e, st) {
    debugPrint('powercoach catalog dedupe cleanup failed: $e\n$st');
    return 0;
  } finally {
    _powercoachDedupeCleanupInFlight = false;
  }
}

/// Test-only: reset the in-flight mutex between cases.
@visibleForTesting
void resetPowercoachCatalogDedupeCleanupInFlightForTest() {
  _powercoachDedupeCleanupInFlight = false;
}
