import '../data/custom_exercise_item.dart';
import 'exercise_library_muscle_filter.dart';
import 'exercise_library_tree_helpers.dart';

/// Max pinned chips on the library hub shortcuts row.
const int kExerciseLibraryHubMaxPinned = 8;

/// Max recent chips on the library hub shortcuts row (picker parity).
const int kExerciseLibraryHubMaxRecent = 6;

/// Pinned + recent exercises for the library hub chips section.
class ExerciseLibraryHubShortcuts {
  const ExerciseLibraryHubShortcuts({
    required this.pinned,
    required this.recent,
  });

  final List<CustomExerciseItem> pinned;
  final List<CustomExerciseItem> recent;

  bool get isEmpty => pinned.isEmpty && recent.isEmpty;

  bool get isNotEmpty => !isEmpty;
}

/// Resolves pinned and recent exercises from [roots] for hub chips.
///
/// [roots] should already be mobility-tab filtered. Muscle filter is applied
/// per item. Pinned chips are A–Z for stable Set order; recent keep store
/// order. Recent entries already shown as pinned are omitted.
ExerciseLibraryHubShortcuts resolveExerciseLibraryHubShortcuts({
  required List<CustomExerciseItem> roots,
  required Set<String> pinnedIds,
  required List<String> recentIds,
  ExerciseLibraryMuscleGroup muscleFilter = ExerciseLibraryMuscleGroup.all,
  int maxPinned = kExerciseLibraryHubMaxPinned,
  int maxRecent = kExerciseLibraryHubMaxRecent,
}) {
  if (roots.isEmpty || (pinnedIds.isEmpty && recentIds.isEmpty)) {
    return const ExerciseLibraryHubShortcuts(pinned: [], recent: []);
  }

  final byId = <String, CustomExerciseItem>{
    for (final e in flattenExerciseTree(roots)) e.id: e,
  };

  final pinned = <CustomExerciseItem>[];
  final pinnedCandidates = pinnedIds
      .map((id) => byId[id])
      .whereType<CustomExerciseItem>()
      .where((item) => exerciseMatchesMuscleFilter(item, muscleFilter))
      .toList()
    ..sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
  for (final item in pinnedCandidates) {
    pinned.add(item);
    if (pinned.length >= maxPinned) break;
  }

  final shown = pinned.map((e) => e.id).toSet();
  final recent = <CustomExerciseItem>[];
  for (final id in recentIds) {
    if (shown.contains(id)) continue;
    final item = byId[id];
    if (item == null) continue;
    if (!exerciseMatchesMuscleFilter(item, muscleFilter)) continue;
    recent.add(item);
    if (recent.length >= maxRecent) break;
  }

  return ExerciseLibraryHubShortcuts(pinned: pinned, recent: recent);
}
