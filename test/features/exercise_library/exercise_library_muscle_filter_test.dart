import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_catalog_source.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_muscle_filter.dart';

CustomExerciseItem _item({
  required String id,
  required String name,
  String? primaryMuscleGroup,
  List<String> secondaryMuscleGroups = const [],
  String catalogSource = ExerciseCatalogSource.manual,
  bool isMobility = false,
  List<CustomExerciseItem> children = const [],
}) {
  final now = DateTime(2026, 1, 1);
  return CustomExerciseItem(
    id: id,
    name: name,
    primaryMuscleGroup: primaryMuscleGroup,
    secondaryMuscleGroups: secondaryMuscleGroups,
    catalogSource: catalogSource,
    isMobility: isMobility,
    createdAt: now,
    updatedAt: now,
    children: children,
  );
}

void main() {
  group('guessMuscleGroupFromName', () {
    test('maps chest keywords', () {
      expect(guessMuscleGroupFromName('Panca piana'), ExerciseLibraryMuscleGroup.chest);
      expect(guessMuscleGroupFromName('Bench Press'), ExerciseLibraryMuscleGroup.chest);
      expect(guessMuscleGroupFromName('Chest Fly'), ExerciseLibraryMuscleGroup.chest);
      expect(guessMuscleGroupFromName('Petto manubri'), ExerciseLibraryMuscleGroup.chest);
    });

    test('maps back keywords including stacco', () {
      expect(guessMuscleGroupFromName('Stacco da terra'), ExerciseLibraryMuscleGroup.back);
      expect(guessMuscleGroupFromName('Trazioni'), ExerciseLibraryMuscleGroup.back);
      expect(guessMuscleGroupFromName('Rematore manubrio'), ExerciseLibraryMuscleGroup.back);
      expect(guessMuscleGroupFromName('Lat Pulldown'), ExerciseLibraryMuscleGroup.back);
      expect(guessMuscleGroupFromName('Deadlift'), ExerciseLibraryMuscleGroup.back);
      expect(guessMuscleGroupFromName('Pull-up'), ExerciseLibraryMuscleGroup.back);
    });

    test('maps legs keywords and prefers squat over bare back', () {
      expect(guessMuscleGroupFromName('Squat'), ExerciseLibraryMuscleGroup.legs);
      expect(guessMuscleGroupFromName('Back Squat'), ExerciseLibraryMuscleGroup.legs);
      expect(guessMuscleGroupFromName('Affondi'), ExerciseLibraryMuscleGroup.legs);
      expect(guessMuscleGroupFromName('Leg Press'), ExerciseLibraryMuscleGroup.legs);
      expect(guessMuscleGroupFromName('Hip Thrust glute'), ExerciseLibraryMuscleGroup.legs);
    });

    test('maps shoulders keywords', () {
      expect(
        guessMuscleGroupFromName('Military Press'),
        ExerciseLibraryMuscleGroup.shoulders,
      );
      expect(
        guessMuscleGroupFromName('Alzate laterali'),
        ExerciseLibraryMuscleGroup.shoulders,
      );
      expect(guessMuscleGroupFromName('Spalle'), ExerciseLibraryMuscleGroup.shoulders);
    });

    test('maps arms keywords', () {
      expect(guessMuscleGroupFromName('Curl bilanciere'), ExerciseLibraryMuscleGroup.arms);
      expect(guessMuscleGroupFromName('Tricipiti pushdown'), ExerciseLibraryMuscleGroup.arms);
      expect(guessMuscleGroupFromName('Bicipiti'), ExerciseLibraryMuscleGroup.arms);
    });

    test('maps core keywords', () {
      expect(guessMuscleGroupFromName('Plank'), ExerciseLibraryMuscleGroup.core);
      expect(guessMuscleGroupFromName('Crunch'), ExerciseLibraryMuscleGroup.core);
      expect(guessMuscleGroupFromName('Addome'), ExerciseLibraryMuscleGroup.core);
    });

    test('returns null when no keyword matches', () {
      expect(guessMuscleGroupFromName('Movimento generico'), isNull);
      expect(guessMuscleGroupFromName(''), isNull);
    });
  });

  group('filterExerciseRootsByMuscle', () {
    test('keeps all roots when filter is all', () {
      final roots = [
        _item(id: '1', name: 'Panca'),
        _item(id: '2', name: 'Squat'),
      ];
      expect(
        filterExerciseRootsByMuscle(roots, ExerciseLibraryMuscleGroup.all),
        same(roots),
      );
    });

    test('keeps root when child name matches muscle', () {
      final roots = [
        _item(
          id: 'family',
          name: 'Press famiglia',
          children: [
            _item(id: 'c1', name: 'Panca inclinata'),
          ],
        ),
        _item(id: 'other', name: 'Squat'),
      ];

      final filtered = filterExerciseRootsByMuscle(
        roots,
        ExerciseLibraryMuscleGroup.chest,
      );
      expect(filtered, hasLength(1));
      expect(filtered.single.id, 'family');
      expect(filtered.single.children, hasLength(1));
    });

    test('keeps root when root name matches', () {
      final roots = [
        _item(id: '1', name: 'Rematore'),
        _item(id: '2', name: 'Curl'),
      ];
      final filtered = filterExerciseRootsByMuscle(
        roots,
        ExerciseLibraryMuscleGroup.back,
      );
      expect(filtered.map((e) => e.id), ['1']);
    });

    test('prefers persisted primary over name heuristics', () {
      final roots = [
        // Name says chest (panca) but primary is back.
        _item(
          id: '1',
          name: 'Panca piana',
          primaryMuscleGroup: 'back',
        ),
        _item(id: '2', name: 'Squat'),
      ];
      final back = filterExerciseRootsByMuscle(
        roots,
        ExerciseLibraryMuscleGroup.back,
      );
      expect(back.map((e) => e.id), ['1']);

      final chest = filterExerciseRootsByMuscle(
        roots,
        ExerciseLibraryMuscleGroup.chest,
      );
      expect(chest, isEmpty);
    });

    test('matches secondary muscle groups', () {
      final roots = [
        _item(
          id: '1',
          name: 'Movimento generico',
          primaryMuscleGroup: 'chest',
          secondaryMuscleGroups: const ['shoulders', 'arms'],
        ),
      ];
      expect(
        filterExerciseRootsByMuscle(roots, ExerciseLibraryMuscleGroup.shoulders)
            .single
            .id,
        '1',
      );
      expect(
        filterExerciseRootsByMuscle(roots, ExerciseLibraryMuscleGroup.arms)
            .single
            .id,
        '1',
      );
    });

    test('falls back to name heuristics when primary unset', () {
      final roots = [
        _item(id: '1', name: 'Panca piana'),
      ];
      expect(
        filterExerciseRootsByMuscle(roots, ExerciseLibraryMuscleGroup.chest)
            .single
            .id,
        '1',
      );
    });
  });

  group('filterExercisesByMuscle', () {
    test('filters flat lists including recents', () {
      final items = [
        _item(id: '1', name: 'Panca', primaryMuscleGroup: 'chest'),
        _item(id: '2', name: 'Squat', primaryMuscleGroup: 'legs'),
        _item(id: '3', name: 'Curl'),
      ];
      final chest = filterExercisesByMuscle(
        items,
        ExerciseLibraryMuscleGroup.chest,
      );
      expect(chest.map((e) => e.id), ['1']);

      final all = filterExercisesByMuscle(items, ExerciseLibraryMuscleGroup.all);
      expect(all, hasLength(3));
    });
  });

  group('filterExercisePickerRootsByQueryAndMuscle', () {
    test('composes search then muscle filter', () {
      final roots = [
        _item(
          id: 'chest-family',
          name: 'Petto',
          primaryMuscleGroup: 'chest',
          children: [
            _item(
              id: 'bench',
              name: 'Panca piana',
              primaryMuscleGroup: 'chest',
            ),
          ],
        ),
        _item(
          id: 'leg-family',
          name: 'Gambe',
          primaryMuscleGroup: 'legs',
          children: [
            _item(id: 'squat', name: 'Squat', primaryMuscleGroup: 'legs'),
          ],
        ),
      ];

      final chestOnly = filterExercisePickerRootsByQueryAndMuscle(
        roots,
        '',
        ExerciseLibraryMuscleGroup.chest,
      );
      expect(chestOnly.map((e) => e.id), ['chest-family']);

      final searchedSquat = filterExercisePickerRootsByQueryAndMuscle(
        roots,
        'squat',
        ExerciseLibraryMuscleGroup.legs,
      );
      expect(searchedSquat.map((e) => e.id), ['leg-family']);

      final searchedWrongMuscle = filterExercisePickerRootsByQueryAndMuscle(
        roots,
        'squat',
        ExerciseLibraryMuscleGroup.chest,
      );
      expect(searchedWrongMuscle, isEmpty);
    });
  });

  group('parseExerciseMuscleGroup', () {
    test('parses known groups and rejects all/unknown', () {
      expect(parseExerciseMuscleGroup('chest'), ExerciseLibraryMuscleGroup.chest);
      expect(parseExerciseMuscleGroup('BACK'), ExerciseLibraryMuscleGroup.back);
      expect(parseExerciseMuscleGroup('all'), isNull);
      expect(parseExerciseMuscleGroup(''), isNull);
      expect(parseExerciseMuscleGroup('unknown'), isNull);
    });
  });

  group('filterUntaggedManualExercises', () {
    test('keeps only manual rows without usable primary', () {
      final items = [
        _item(id: 'a', name: 'Zebra press'),
        _item(id: 'b', name: 'Alpha curl', primaryMuscleGroup: 'arms'),
        _item(
          id: 'c',
          name: 'PowerCoach squat',
          catalogSource: ExerciseCatalogSource.powercoach,
        ),
        _item(id: 'd', name: 'Beta fly', primaryMuscleGroup: 'all'),
        _item(id: 'e', name: 'Mobility hip', isMobility: true),
      ];

      final untagged = filterUntaggedManualExercises(items);
      expect(untagged.map((e) => e.id), ['d', 'e', 'a']);

      final strengthOnly = filterUntaggedManualExercises(items, mobility: false);
      expect(strengthOnly.map((e) => e.id), ['d', 'a']);

      final mobilityOnly = filterUntaggedManualExercises(items, mobility: true);
      expect(mobilityOnly.map((e) => e.id), ['e']);
    });

    test('isExercisePrimaryMuscleUnset treats blank/all as unset', () {
      expect(
        isExercisePrimaryMuscleUnset(_item(id: '1', name: 'x')),
        isTrue,
      );
      expect(
        isExercisePrimaryMuscleUnset(
          _item(id: '2', name: 'x', primaryMuscleGroup: 'chest'),
        ),
        isFalse,
      );
      expect(
        isExercisePrimaryMuscleUnset(
          _item(id: '3', name: 'x', primaryMuscleGroup: 'all'),
        ),
        isTrue,
      );
    });
  });
}
