import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/settings/settings_prefs_keys.dart';
import '../../exercise_library/data/custom_exercise_repository.dart';

bool _orphanParentIdRepairInFlight = false;

/// One-shot nulling of live customExercise.parentId values that point at a
/// missing / soft-deleted parent.
///
/// Prefs-gated so it runs once per install / prefs wipe after catalog
/// soft-deletes (e.g. PowerCoach dupe cleanup) left dangling parent refs.
///
/// Failures (offline / auth) are swallowed so unawaited callers do not surface
/// unhandled async errors; the prefs gate stays unset so the next open retries.
Future<int> ensureOrphanParentIdRepair({
  required CustomExerciseRepository exerciseRepo,
  SharedPreferences? prefs,
}) async {
  final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
  if (resolvedPrefs.getBool(
        SettingsPrefsKeys.exerciseLibraryOrphanParentIdRepairV1,
      ) ==
      true) {
    return 0;
  }
  if (_orphanParentIdRepairInFlight) return 0;
  _orphanParentIdRepairInFlight = true;

  try {
    final cleared = await exerciseRepo.clearOrphanParentIds();
    await resolvedPrefs.setBool(
      SettingsPrefsKeys.exerciseLibraryOrphanParentIdRepairV1,
      true,
    );
    return cleared;
  } catch (e, st) {
    debugPrint('orphan parentId repair failed: $e\n$st');
    return 0;
  } finally {
    _orphanParentIdRepairInFlight = false;
  }
}

/// Test-only: reset the in-flight mutex between cases.
@visibleForTesting
void resetOrphanParentIdRepairInFlightForTest() {
  _orphanParentIdRepairInFlight = false;
}
