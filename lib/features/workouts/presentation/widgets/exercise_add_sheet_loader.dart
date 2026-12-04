import 'dart:async';

import '../../../exercise_library/data/custom_exercise_item.dart';
import '../../../exercise_library/data/custom_exercise_repository.dart';
import '../../../exercise_library/data/pinned_exercises_store.dart';
import '../../../exercise_library/data/recent_exercises_store.dart';
import '../../../exercise_library/domain/default_exercise_catalog_seeder.dart';
import '../../../exercise_library/domain/powercoach_muscle_groups_backfill.dart';
import '../../domain/exercise_picker_index_helpers.dart';
import '../../domain/orphan_parent_id_repair.dart';
import '../../domain/powercoach_catalog_dedupe_cleanup.dart';

/// Loaded exercise picker state for the add-exercise sheet.
class ExerciseAddSheetPickerData {
  const ExerciseAddSheetPickerData({
    required this.exerciseOptions,
    required this.treeRoots,
    required this.recentExercises,
    required this.pinnedExerciseIds,
    required this.exerciseDepth,
    required this.exerciseParentName,
  });

  final List<CustomExerciseItem> exerciseOptions;

  /// Deduped / pruned forest for the visual tree body.
  final List<CustomExerciseItem> treeRoots;
  final List<CustomExerciseItem> recentExercises;
  final Set<String> pinnedExerciseIds;
  final Map<String, int> exerciseDepth;
  final Map<String, String> exerciseParentName;
}

class ExerciseAddSheetLoader {
  ExerciseAddSheetLoader({
    CustomExerciseRepository? customExerciseRepo,
    RecentExercisesStore? recentStore,
    PinnedExercisesStore? pinnedStore,
  })  : _customExerciseRepo = customExerciseRepo ?? CustomExerciseRepository(),
        _recentStore = recentStore ?? RecentExercisesStore.instance,
        _pinnedStore = pinnedStore ?? PinnedExercisesStore.instance;

  final CustomExerciseRepository _customExerciseRepo;
  final RecentExercisesStore _recentStore;
  final PinnedExercisesStore _pinnedStore;

  Future<ExerciseAddSheetPickerData> loadPickerData() async {
    await DefaultExerciseCatalogSeeder(
      exerciseRepo: _customExerciseRepo,
    ).ensureSeeded();
    final items = await _customExerciseRepo.getTree();
    // Client-side collapse makes the picker correct immediately; soft-delete
    // of residual powercoach dupes runs in the background (can be hundreds
    // of remote deletes on first open for heavily duplicated libraries).
    // Dedupe first (nulls children of rows about to soft-delete), then one-shot
    // orphan parentId repair for leftovers from earlier cleanup runs.
    unawaited(
      ensurePowercoachCatalogDedupeCleanup(
        exerciseRepo: _customExerciseRepo,
        rawRoots: items,
      ).then((_) async {
        await ensureOrphanParentIdRepair(exerciseRepo: _customExerciseRepo);
        await ensurePowercoachMuscleGroupsBackfill(
          exerciseRepo: _customExerciseRepo,
        );
      }),
    );
    final index = buildExercisePickerIndex(items);
    final recentIds = await _recentStore.getRecentIds();
    final pinnedIds = await _pinnedStore.getPinnedIds();
    final byId = {for (final e in index.flat) e.id: e};
    final recent = recentIds
        .map((id) => byId[id])
        .whereType<CustomExerciseItem>()
        .toList();
    final sorted = sortExercisePickerOptions(
      flat: index.flat,
      pinnedIds: pinnedIds,
      recentIds: recentIds,
      displayName: (e) => exercisePickerDisplayName(
        e,
        index.parentNameById,
      ),
    );
    final treeRoots = sortExercisePickerTree(
      index.treeRoots,
      pinnedIds: pinnedIds,
    );
    return ExerciseAddSheetPickerData(
      exerciseOptions: sorted,
      treeRoots: treeRoots,
      recentExercises: recent.take(6).toList(),
      pinnedExerciseIds: pinnedIds,
      exerciseDepth: Map<String, int>.from(index.depthById),
      exerciseParentName: Map<String, String>.from(index.parentNameById),
    );
  }
}
