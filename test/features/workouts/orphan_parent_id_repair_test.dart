import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/core/settings/settings_prefs_keys.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_repository.dart';
import 'package:powercoach_studio/features/workouts/domain/orphan_parent_id_repair.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRepo extends CustomExerciseRepository {
  int clearCalls = 0;
  int clearResult = 3;

  @override
  Future<List<CustomExerciseItem>> listFlat({
    bool? mobility,
    String? catalogSource,
  }) async =>
      const [];

  @override
  Future<int> clearOrphanParentIds({Set<String>? onlyEntityIds}) async {
    clearCalls++;
    return clearResult;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetOrphanParentIdRepairInFlightForTest();
  });

  test('runs once, sets prefs gate, and skips on second call', () async {
    final repo = _FakeRepo();
    final cleared = await ensureOrphanParentIdRepair(exerciseRepo: repo);
    expect(cleared, 3);
    expect(repo.clearCalls, 1);

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getBool(SettingsPrefsKeys.exerciseLibraryOrphanParentIdRepairV1),
      isTrue,
    );

    final second = await ensureOrphanParentIdRepair(exerciseRepo: repo);
    expect(second, 0);
    expect(repo.clearCalls, 1);
  });

  test('skips when prefs gate already set', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      SettingsPrefsKeys.exerciseLibraryOrphanParentIdRepairV1: true,
    });
    final repo = _FakeRepo();
    final cleared = await ensureOrphanParentIdRepair(exerciseRepo: repo);
    expect(cleared, 0);
    expect(repo.clearCalls, 0);
  });
}
