import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/exercise_library/data/custom_exercise_item.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_catalog_source.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_library_muscle_filter.dart';
import 'package:powercoach_studio/features/workouts/data/workout_routine_model.dart';
import 'package:powercoach_studio/features/workouts/domain/exercise_prescription_scope.dart';
import 'package:powercoach_studio/features/workouts/domain/muscle_volume_stats.dart';

final _fixedNow = DateTime(2024, 6, 1);

CustomExerciseItem _libraryItem({
  required String id,
  String? primaryMuscleGroup,
  List<String> secondaryMuscleGroups = const [],
  bool isMobility = false,
  String name = 'Library name',
}) {
  return CustomExerciseItem(
    id: id,
    name: name,
    primaryMuscleGroup: primaryMuscleGroup,
    secondaryMuscleGroups: secondaryMuscleGroups,
    isMobility: isMobility,
    createdAt: _fixedNow,
    updatedAt: _fixedNow,
    catalogSource: ExerciseCatalogSource.manual,
  );
}

Exercise _loadedExercise({
  required String id,
  required String name,
  String? customExerciseId,
  int sets = 3,
  int reps = 5,
  double loadKg = 80,
  ExercisePrescriptionScope prescriptionScope =
      ExercisePrescriptionScope.perWeek,
}) {
  final load = '${loadKg.toStringAsFixed(loadKg == loadKg.roundToDouble() ? 0 : 1)}kg';
  return Exercise(
    id: id,
    name: name,
    sets: sets.toString(),
    reps: reps.toString(),
    rpe: load,
    customExerciseId: customExerciseId,
    prescriptionScope: prescriptionScope,
    setDetails: [
      ExerciseSet(sets: sets.toString(), reps: reps.toString(), rpe: load),
    ],
  );
}

Exercise _setCountOnlyExercise({
  required String id,
  required String name,
  String? customExerciseId,
  int sets = 2,
  String reps = '8',
}) {
  return Exercise(
    id: id,
    name: name,
    sets: sets.toString(),
    reps: reps,
    rpe: '@8',
    customExerciseId: customExerciseId,
    setDetails: [
      ExerciseSet(sets: sets.toString(), reps: reps, rpe: '@8'),
    ],
  );
}

WorkoutRoutine _routineWithPhases(List<Phase> phases) {
  return WorkoutRoutine.empty().copyWith(phases: phases);
}

MuscleVolumeBucket? _bucketFor(
  MuscleVolumeStats stats,
  ExerciseLibraryMuscleGroup? group,
) {
  for (final b in stats.buckets) {
    if (b.group == group) return b;
  }
  return null;
}

void main() {
  group('MuscleVolumeAggregator', () {
    test('attributes tonnage (sets×reps×kg) to primary via library customExerciseId',
        () {
      final library = {
        'cex_bench': _libraryItem(
          id: 'cex_bench',
          name: 'Bench Press',
          primaryMuscleGroup: 'chest',
        ),
      };
      final routine = _routineWithPhases([
        Phase(
          id: 'p1',
          name: 'General',
          weeks: [
            Week(
              id: 'w1',
              name: 'Week 1',
              days: [
                Day(
                  id: 'd1',
                  name: 'Day 1',
                  exercises: [
                    _loadedExercise(
                      id: 'e1',
                      name: 'Bench Press',
                      customExerciseId: 'cex_bench',
                      sets: 3,
                      reps: 5,
                      loadKg: 80,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ]);

      final stats = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.day,
        includeSecondary: false,
        globalWeekIndex: 0,
        dayIndex: 0,
      );

      expect(stats.hasParsableTonnage, isTrue);
      expect(stats.totalTonnageKg, 3 * 5 * 80.0);
      final chest = _bucketFor(stats, ExerciseLibraryMuscleGroup.chest);
      expect(chest, isNotNull);
      expect(chest!.tonnageKg, 1200.0);
      expect(chest.setCount, 3.0);
    });

    test('set-count fallback without loads; partial parse when mixed', () {
      final library = {
        'cex_row': _libraryItem(
          id: 'cex_row',
          primaryMuscleGroup: 'back',
        ),
      };
      final routine = _routineWithPhases([
        const Phase(
          id: 'p1',
          name: 'General',
          weeks: [
            Week(
              id: 'w1',
              name: 'Week 1',
              days: [
                Day(
                  id: 'd1',
                  name: 'Day 1',
                  exercises: [
                    Exercise(
                      id: 'e_no_load',
                      name: 'Row',
                      sets: '1',
                      reps: '',
                      rpe: '',
                      customExerciseId: 'cex_row',
                      setDetails: [
                        ExerciseSet(sets: '4', reps: '10', rpe: '@7'),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ]);

      final onlySets = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.day,
        includeSecondary: false,
        globalWeekIndex: 0,
        dayIndex: 0,
      );

      expect(onlySets.hasParsableTonnage, isFalse);
      expect(onlySets.hasPartialParse, isFalse);
      expect(onlySets.totalSetCount, 4.0);
      expect(onlySets.primaryTotal, 4.0);
      expect(_bucketFor(onlySets, ExerciseLibraryMuscleGroup.back)!.setCount, 4.0);

      final mixedRoutine = _routineWithPhases([
        const Phase(
          id: 'p1',
          name: 'General',
          weeks: [
            Week(
              id: 'w1',
              name: 'Week 1',
              days: [
                Day(
                  id: 'd1',
                  name: 'Day 1',
                  exercises: [
                    Exercise(
                      id: 'e_mixed',
                      name: 'Row',
                      sets: '1',
                      reps: '',
                      rpe: '',
                      customExerciseId: 'cex_row',
                      setDetails: [
                        ExerciseSet(sets: '2', reps: '5', rpe: '100kg'),
                        ExerciseSet(sets: '1', reps: '10', rpe: '@8'),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ]);

      final mixed = MuscleVolumeAggregator.aggregate(
        routine: mixedRoutine,
        libraryById: library,
        scope: MuscleVolumeScope.day,
        includeSecondary: false,
        globalWeekIndex: 0,
        dayIndex: 0,
      );

      expect(mixed.hasParsableTonnage, isTrue);
      expect(mixed.hasPartialParse, isTrue);
      expect(mixed.totalTonnageKg, 2 * 5 * 100.0);
    });

    test('secondary muscles at 0.5 weight when included; excluded when solo primari',
        () {
      final library = {
        'cex_bench': _libraryItem(
          id: 'cex_bench',
          primaryMuscleGroup: 'chest',
          secondaryMuscleGroups: const ['shoulders', 'arms'],
        ),
      };
      final routine = _routineWithPhases([
        Phase(
          id: 'p1',
          name: 'General',
          weeks: [
            Week(
              id: 'w1',
              name: 'Week 1',
              days: [
                Day(
                  id: 'd1',
                  name: 'Day 1',
                  exercises: [
                    _loadedExercise(
                      id: 'e1',
                      name: 'Bench',
                      customExerciseId: 'cex_bench',
                      sets: 3,
                      reps: 8,
                      loadKg: 60,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ]);

      final withSecondary = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.day,
        includeSecondary: true,
        globalWeekIndex: 0,
        dayIndex: 0,
      );

      const baseTonnage = 3 * 8 * 60.0;
      expect(withSecondary.totalTonnageKg, closeTo(baseTonnage * (1 + 0.5 + 0.5), 0.01));
      expect(
        _bucketFor(withSecondary, ExerciseLibraryMuscleGroup.chest)!.tonnageKg,
        baseTonnage,
      );
      expect(
        _bucketFor(withSecondary, ExerciseLibraryMuscleGroup.shoulders)!
            .tonnageKg,
        baseTonnage * 0.5,
      );
      expect(
        _bucketFor(withSecondary, ExerciseLibraryMuscleGroup.arms)!.tonnageKg,
        baseTonnage * 0.5,
      );

      final soloPrimary = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.day,
        includeSecondary: false,
        globalWeekIndex: 0,
        dayIndex: 0,
      );

      expect(soloPrimary.totalTonnageKg, baseTonnage);
      expect(
        _bucketFor(soloPrimary, ExerciseLibraryMuscleGroup.shoulders),
        isNull,
      );
      expect(_bucketFor(soloPrimary, ExerciseLibraryMuscleGroup.arms), isNull);
    });

    test('falls back to name heuristic when library link or muscles missing', () {
      final routine = _routineWithPhases([
        Phase(
          id: 'p1',
          name: 'General',
          weeks: [
            Week(
              id: 'w1',
              name: 'Week 1',
              days: [
                Day(
                  id: 'd1',
                  name: 'Day 1',
                  exercises: [
                    _setCountOnlyExercise(
                      id: 'e1',
                      name: 'Bench Press',
                      sets: 3,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ]);

      final stats = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: const {},
        scope: MuscleVolumeScope.day,
        includeSecondary: false,
        globalWeekIndex: 0,
        dayIndex: 0,
      );

      expect(_bucketFor(stats, ExerciseLibraryMuscleGroup.chest), isNotNull);
      expect(
        _bucketFor(stats, ExerciseLibraryMuscleGroup.chest)!.setCount,
        3.0,
      );
    });

    test('walks day, week, block, and plan scopes in a multi-phase routine', () {
      final library = {
        'cex_a': _libraryItem(id: 'cex_a', primaryMuscleGroup: 'legs'),
        'cex_b': _libraryItem(id: 'cex_b', primaryMuscleGroup: 'back'),
        'cex_c': _libraryItem(id: 'cex_c', primaryMuscleGroup: 'chest'),
      };

      final routine = _routineWithPhases([
        Phase(
          id: 'p1',
          name: 'Accumulation',
          weeks: [
            Week(
              id: 'w1',
              name: 'W1',
              days: [
                Day(
                  id: 'd1',
                  name: 'D1',
                  exercises: [
                    _setCountOnlyExercise(
                      id: 'e1',
                      name: 'Squat',
                      customExerciseId: 'cex_a',
                      sets: 1,
                    ),
                  ],
                ),
                Day(
                  id: 'd2',
                  name: 'D2',
                  exercises: [
                    _setCountOnlyExercise(
                      id: 'e2',
                      name: 'Row',
                      customExerciseId: 'cex_b',
                      sets: 1,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        Phase(
          id: 'p2',
          name: 'Intensification',
          weeks: [
            Week(
              id: 'w2',
              name: 'W2',
              days: [
                Day(
                  id: 'd3',
                  name: 'D3',
                  exercises: [
                    _setCountOnlyExercise(
                      id: 'e3',
                      name: 'Bench',
                      customExerciseId: 'cex_c',
                      sets: 1,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ]);

      final day = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.day,
        includeSecondary: false,
        globalWeekIndex: 0,
        dayIndex: 0,
      );
      expect(day.totalSetCount, 1.0);

      final week = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.week,
        includeSecondary: false,
        globalWeekIndex: 0,
      );
      expect(week.totalSetCount, 2.0);

      final block = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.block,
        includeSecondary: false,
        phaseIndex: 0,
      );
      expect(block.totalSetCount, 2.0);

      final plan = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.plan,
        includeSecondary: false,
      );
      expect(plan.totalSetCount, 3.0);
    });

    test('counts allWeeks prescriptions once across weeks in block and plan scopes',
        () {
      final library = {
        'cex_squat': _libraryItem(
          id: 'cex_squat',
          primaryMuscleGroup: 'legs',
        ),
      };

      final allWeeksSquat = _loadedExercise(
        id: 'e_squat',
        name: 'Back Squat',
        customExerciseId: 'cex_squat',
        sets: 3,
        reps: 5,
        loadKg: 100,
        prescriptionScope: ExercisePrescriptionScope.allWeeks,
      );

      final weekShell = Week(
        id: 'w',
        name: 'Week',
        days: [
          Day(id: 'd', name: 'Day', exercises: [allWeeksSquat]),
        ],
      );

      final routine = _routineWithPhases([
        Phase(
          id: 'p1',
          name: 'Block',
          weeks: [
            weekShell.copyWith(id: 'w1', name: 'Week 1'),
            weekShell.copyWith(id: 'w2', name: 'Week 2'),
          ],
        ),
      ]);

      final block = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.block,
        includeSecondary: false,
        phaseIndex: 0,
      );

      expect(block.totalTonnageKg, 3 * 5 * 100.0);
      expect(
        _bucketFor(block, ExerciseLibraryMuscleGroup.legs)!.tonnageKg,
        1500.0,
      );

      final perWeekClone = allWeeksSquat.copyWith(
        prescriptionScope: ExercisePrescriptionScope.perWeek,
      );
      final perWeekRoutine = _routineWithPhases([
        Phase(
          id: 'p1',
          name: 'Block',
          weeks: [
            Week(
              id: 'w1',
              name: 'Week 1',
              days: [
                Day(id: 'd', name: 'Day', exercises: [perWeekClone]),
              ],
            ),
            Week(
              id: 'w2',
              name: 'Week 2',
              days: [
                Day(id: 'd', name: 'Day', exercises: [perWeekClone]),
              ],
            ),
          ],
        ),
      ]);

      final duplicated = MuscleVolumeAggregator.aggregate(
        routine: perWeekRoutine,
        libraryById: library,
        scope: MuscleVolumeScope.block,
        includeSecondary: false,
        phaseIndex: 0,
      );
      expect(duplicated.totalTonnageKg, 2 * 3 * 5 * 100.0);
    });

    test('mobility library items contribute no volume', () {
      final library = {
        'mob_hip': _libraryItem(
          id: 'mob_hip',
          name: 'Hip CARs',
          isMobility: true,
          primaryMuscleGroup: 'legs',
        ),
      };
      final routine = _routineWithPhases([
        Phase(
          id: 'p1',
          name: 'General',
          weeks: [
            Week(
              id: 'w1',
              name: 'Week 1',
              days: [
                Day(
                  id: 'd1',
                  name: 'Day 1',
                  exercises: [
                    _loadedExercise(
                      id: 'e_mob',
                      name: 'Hip CARs',
                      customExerciseId: 'mob_hip',
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ]);

      final stats = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.day,
        includeSecondary: false,
        globalWeekIndex: 0,
        dayIndex: 0,
      );

      expect(stats.isEmpty, isTrue);
      expect(stats.totalTonnageKg, 0.0);
      expect(stats.totalSetCount, 0.0);
    });

    test('recounts allWeeks prescriptions once per phase at plan scope', () {
      final library = {
        'cex_squat': _libraryItem(
          id: 'cex_squat',
          primaryMuscleGroup: 'legs',
        ),
      };

      final allWeeksSquat = _loadedExercise(
        id: 'e_squat',
        name: 'Back Squat',
        customExerciseId: 'cex_squat',
        sets: 3,
        reps: 5,
        loadKg: 100,
        prescriptionScope: ExercisePrescriptionScope.allWeeks,
      );

      Week week(String id) => Week(
            id: id,
            name: id,
            days: [
              Day(id: 'd_$id', name: 'Day', exercises: [allWeeksSquat]),
            ],
          );

      final routine = _routineWithPhases([
        Phase(
          id: 'p1',
          name: 'Block A',
          weeks: [week('w1a'), week('w1b')],
        ),
        Phase(
          id: 'p2',
          name: 'Block B',
          weeks: [week('w2a'), week('w2b')],
        ),
      ]);

      final plan = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: library,
        scope: MuscleVolumeScope.plan,
        includeSecondary: false,
      );

      // Once per phase (not once for the whole plan across 4 weeks).
      expect(plan.totalTonnageKg, 2 * 3 * 5 * 100.0);
    });

    test('places unknown muscle into unassigned (null group) bucket', () {
      final routine = _routineWithPhases([
        Phase(
          id: 'p1',
          name: 'General',
          weeks: [
            Week(
              id: 'w1',
              name: 'Week 1',
              days: [
                Day(
                  id: 'd1',
                  name: 'Day 1',
                  exercises: [
                    _setCountOnlyExercise(
                      id: 'e1',
                      name: 'ZZZ custom pattern qx7',
                      sets: 2,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ]);

      final stats = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: const {},
        scope: MuscleVolumeScope.day,
        includeSecondary: false,
        globalWeekIndex: 0,
        dayIndex: 0,
      );

      expect(stats.buckets.length, 1);
      final other = stats.buckets.single;
      expect(other.group, isNull);
      expect(other.setCount, 2.0);
    });

    test('emptyReason missingWeek when day/week lacks globalWeekIndex', () {
      final routine = WorkoutRoutine.empty();
      final day = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: const {},
        scope: MuscleVolumeScope.day,
        includeSecondary: true,
        dayIndex: 0,
      );
      expect(day.isEmpty, isTrue);
      expect(day.emptyReason, MuscleVolumeEmptyReason.missingWeek);

      final week = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: const {},
        scope: MuscleVolumeScope.week,
        includeSecondary: true,
      );
      expect(week.emptyReason, MuscleVolumeEmptyReason.missingWeek);
    });

    test('emptyReason noTrainingExercises for empty day with week set', () {
      final routine = _routineWithPhases([
        const Phase(
          id: 'p1',
          name: 'Block',
          weeks: [
            Week(
              id: 'w1',
              name: 'W1',
              days: [
                Day(id: 'd1', name: 'D1', exercises: []),
              ],
            ),
          ],
        ),
      ]);

      final stats = MuscleVolumeAggregator.aggregate(
        routine: routine,
        libraryById: const {},
        scope: MuscleVolumeScope.day,
        includeSecondary: true,
        globalWeekIndex: 0,
        dayIndex: 0,
      );
      expect(stats.isEmpty, isTrue);
      expect(stats.emptyReason, MuscleVolumeEmptyReason.noTrainingExercises);
      expect(stats.collectedExerciseCount, 0);
    });
  });
}