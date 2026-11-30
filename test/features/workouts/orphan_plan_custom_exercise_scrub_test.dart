import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/dashboard/domain/plan_calendar_event.dart';
import 'package:powercoach_studio/features/workouts/data/workout_routine_model.dart';
import 'package:powercoach_studio/features/workouts/domain/orphan_plan_custom_exercise_scrub.dart';
import 'package:powercoach_studio/features/workouts/domain/session_execution.dart';

WorkoutRoutine _routineWithOrphans() {
  return WorkoutRoutine(
    name: 'Plan',
    mobilitySections: WorkoutRoutine.empty().mobilitySections,
    mobilityItems: const [
      MobilityItem(
        id: 'mob-1',
        title: 'Hip opener',
        subtitle: '',
        sectionId: 'sec_1',
        customExerciseId: 'gone-mob',
      ),
      MobilityItem(
        id: 'mob-2',
        title: 'Live mobility',
        subtitle: '',
        sectionId: 'sec_1',
        customExerciseId: 'live-1',
      ),
    ],
    phases: [
      WorkoutRoutine.defaultPhase(
        weeks: [
          const Week(
            id: 'w0',
            name: 'Week 1',
            days: [
              Day(
                id: 'd0',
                name: 'Day 1',
                exercises: [
                  Exercise(
                    id: 'ex-1',
                    name: 'Squat',
                    sets: '3',
                    reps: '5',
                    rpe: '',
                    customExerciseId: 'gone-day',
                  ),
                  Exercise(
                    id: 'ex-2',
                    name: 'Bench',
                    sets: '3',
                    reps: '8',
                    rpe: '',
                    customExerciseId: 'live-2',
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
    sessionExecutions: {
      '0-0': SessionExecution(
        sessionKey: '0-0',
        weekIndex: 0,
        dayIndex: 0,
        sessionDate: DateTime(2026, 1, 1),
        status: PlanSessionStatus.completed,
        exercises: const [
          ExecutedExercise(
            exerciseId: 'ex-1',
            name: 'Squat logged',
            customExerciseId: 'gone-session',
          ),
          ExecutedExercise(
            exerciseId: 'ex-2',
            name: 'Bench logged',
            customExerciseId: 'live-2',
          ),
        ],
      ),
    },
  );
}

void main() {
  group('scrubOrphanCustomExerciseIds', () {
    test('clears orphan mobility, day, and session refs; keeps names and live ids',
        () {
      final live = {'live-1', 'live-2'};
      final result = scrubOrphanCustomExerciseIds(_routineWithOrphans(), live);

      expect(result.clearedRefCount, 3);

      final mobility = result.routine.mobilityItems;
      expect(mobility[0].title, 'Hip opener');
      expect(mobility[0].customExerciseId, isNull);
      expect(mobility[1].customExerciseId, 'live-1');

      final dayEx = result.routine.weeks.single.days.single.exercises;
      expect(dayEx[0].name, 'Squat');
      expect(dayEx[0].customExerciseId, isNull);
      expect(dayEx[1].customExerciseId, 'live-2');

      final logged = result.routine.sessionExecutions['0-0']!.exercises;
      expect(logged[0].name, 'Squat logged');
      expect(logged[0].customExerciseId, isNull);
      expect(logged[1].customExerciseId, 'live-2');
    });

    test('onlyDeletedIds clears matching refs even if not in live set logic', () {
      final live = {'live-1', 'live-2'};
      final result = scrubOrphanCustomExerciseIds(
        _routineWithOrphans(),
        live,
        onlyDeletedIds: {'gone-mob', 'gone-day'},
      );

      expect(result.clearedRefCount, 2);
      expect(result.routine.mobilityItems[0].customExerciseId, isNull);
      expect(
        result.routine.weeks.single.days.single.exercises[0].customExerciseId,
        isNull,
      );
      // Session orphan not in onlyDeletedIds — left alone.
      expect(
        result.routine.sessionExecutions['0-0']!.exercises[0].customExerciseId,
        'gone-session',
      );
    });

    test('returns zero when all refs are live', () {
      final routine = WorkoutRoutine(
        name: 'Clean',
        mobilitySections: WorkoutRoutine.empty().mobilitySections,
        mobilityItems: const [
          MobilityItem(
            id: 'm',
            title: 'Stretch',
            subtitle: '',
            sectionId: 'sec_1',
            customExerciseId: 'live-1',
          ),
        ],
        phases: [
          WorkoutRoutine.defaultPhase(
            weeks: [
              const Week(
                id: 'w0',
                name: 'W1',
                days: [
                  Day(
                    id: 'd0',
                    name: 'D1',
                    exercises: [
                      Exercise(
                        id: 'e',
                        name: 'Curl',
                        sets: '3',
                        reps: '10',
                        rpe: '',
                        customExerciseId: 'live-1',
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final result = scrubOrphanCustomExerciseIds(routine, {'live-1'});
      expect(result.clearedRefCount, 0);
      expect(identical(result.routine, routine), isTrue);
    });
  });
}
