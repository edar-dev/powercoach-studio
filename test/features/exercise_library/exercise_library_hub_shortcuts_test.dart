import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_hub_shortcuts.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_muscle_filter.dart';

CustomExerciseItem _item(
  String id,
  String name, {
  String? primaryMuscleGroup,
  List<CustomExerciseItem> children = const [],
}) {
  final now = DateTime(2026, 3, 4);
  return CustomExerciseItem(
    id: id,
    name: name,
    primaryMuscleGroup: primaryMuscleGroup,
    createdAt: now,
    updatedAt: now,
    children: children,
  );
}

void main() {
  group('resolveExerciseLibraryHubShortcuts', () {
    test('returns empty when no pins or recents', () {
      final roots = [_item('a', 'Squat')];
      final result = resolveExerciseLibraryHubShortcuts(
        roots: roots,
        pinnedIds: {},
        recentIds: const [],
      );
      expect(result.isEmpty, isTrue);
    });

    test('resolves pinned A-Z and recent in store order, deduped', () {
      final roots = [
        _item('z', 'Zebra'),
        _item('a', 'Alpha'),
        _item('b', 'Bravo'),
        _item('c', 'Charlie'),
      ];
      final result = resolveExerciseLibraryHubShortcuts(
        roots: roots,
        pinnedIds: {'z', 'a'},
        recentIds: const ['c', 'a', 'b'],
      );

      expect(result.pinned.map((e) => e.id), ['a', 'z']);
      // `a` already pinned → omitted from recent; order preserved for rest.
      expect(result.recent.map((e) => e.id), ['c', 'b']);
    });

    test('resolves nested variants by id', () {
      final roots = [
        _item(
          'parent',
          'Squat',
          children: [_item('child', 'Low bar')],
        ),
      ];
      final result = resolveExerciseLibraryHubShortcuts(
        roots: roots,
        pinnedIds: {'child'},
        recentIds: const ['child'],
      );
      expect(result.pinned.single.id, 'child');
      expect(result.recent, isEmpty);
    });

    test('applies muscle filter and caps', () {
      final roots = [
        for (var i = 0; i < 10; i++)
          _item('p$i', 'Pin $i', primaryMuscleGroup: 'chest'),
        for (var i = 0; i < 10; i++)
          _item('r$i', 'Recent $i', primaryMuscleGroup: 'back'),
        _item('other', 'Other', primaryMuscleGroup: 'legs'),
      ];

      final pinnedIds = {for (var i = 0; i < 10; i++) 'p$i'};
      final recentIds = [
        for (var i = 0; i < 10; i++) 'r$i',
        'other',
      ];

      final chest = resolveExerciseLibraryHubShortcuts(
        roots: roots,
        pinnedIds: pinnedIds,
        recentIds: recentIds,
        muscleFilter: ExerciseLibraryMuscleGroup.chest,
      );
      expect(chest.pinned.length, kExerciseLibraryHubMaxPinned);
      expect(chest.recent, isEmpty);

      final back = resolveExerciseLibraryHubShortcuts(
        roots: roots,
        pinnedIds: pinnedIds,
        recentIds: recentIds,
        muscleFilter: ExerciseLibraryMuscleGroup.back,
      );
      expect(back.pinned, isEmpty);
      expect(back.recent.length, kExerciseLibraryHubMaxRecent);
      expect(back.recent.first.id, 'r0');
    });

    test('skips orphan ids missing from tree', () {
      final roots = [_item('live', 'Live')];
      final result = resolveExerciseLibraryHubShortcuts(
        roots: roots,
        pinnedIds: {'ghost', 'live'},
        recentIds: const ['ghost', 'live'],
      );
      expect(result.pinned.single.id, 'live');
      expect(result.recent, isEmpty);
    });
  });
}
