import '../data/workout_routine_model.dart';
import 'session_execution.dart';

/// Result of clearing orphan [customExerciseId] soft-refs on a routine.
class OrphanPlanCustomExerciseScrubResult {
  const OrphanPlanCustomExerciseScrubResult({
    required this.routine,
    required this.clearedRefCount,
  });

  final WorkoutRoutine routine;

  /// Number of mobility / day / sessionExecution refs cleared.
  final int clearedRefCount;
}

/// Clears orphan `customExerciseId` links on [routine] while keeping display
/// names (`title` / `name`).
///
/// A ref is orphan when its id is non-empty and not in [liveCustomExerciseIds].
/// When [onlyDeletedIds] is set, only ids in that set are cleared (used after
/// catalog soft-delete to avoid rewriting unrelated plans).
OrphanPlanCustomExerciseScrubResult scrubOrphanCustomExerciseIds(
  WorkoutRoutine routine,
  Set<String> liveCustomExerciseIds, {
  Set<String>? onlyDeletedIds,
}) {
  var cleared = 0;

  bool shouldClear(String? rawId) {
    final id = rawId?.trim() ?? '';
    if (id.isEmpty) return false;
    if (onlyDeletedIds != null) {
      return onlyDeletedIds.contains(id);
    }
    return !liveCustomExerciseIds.contains(id);
  }

  final nextMobility = <MobilityItem>[];
  for (final item in routine.mobilityItems) {
    if (shouldClear(item.customExerciseId)) {
      nextMobility.add(item.copyWith(clearCustomExerciseId: true));
      cleared++;
    } else {
      nextMobility.add(item);
    }
  }

  final nextPhases = <Phase>[];
  var phasesChanged = false;
  for (final phase in routine.phases) {
    final nextWeeks = <Week>[];
    var weeksChanged = false;
    for (final week in phase.weeks) {
      final nextDays = <Day>[];
      var daysChanged = false;
      for (final day in week.days) {
        final nextExercises = <Exercise>[];
        var exercisesChanged = false;
        for (final exercise in day.exercises) {
          if (shouldClear(exercise.customExerciseId)) {
            nextExercises.add(exercise.copyWith(clearCustomExerciseId: true));
            cleared++;
            exercisesChanged = true;
          } else {
            nextExercises.add(exercise);
          }
        }
        if (exercisesChanged) {
          nextDays.add(day.copyWith(exercises: nextExercises));
          daysChanged = true;
        } else {
          nextDays.add(day);
        }
      }
      if (daysChanged) {
        nextWeeks.add(week.copyWith(days: nextDays));
        weeksChanged = true;
      } else {
        nextWeeks.add(week);
      }
    }
    if (weeksChanged) {
      nextPhases.add(phase.copyWith(weeks: nextWeeks));
      phasesChanged = true;
    } else {
      nextPhases.add(phase);
    }
  }

  final nextExecutions = <String, SessionExecution>{};
  var executionsChanged = false;
  for (final entry in routine.sessionExecutions.entries) {
    final execution = entry.value;
    final nextExercises = <ExecutedExercise>[];
    var exercisesChanged = false;
    for (final exercise in execution.exercises) {
      if (shouldClear(exercise.customExerciseId)) {
        nextExercises.add(exercise.copyWith(clearCustomExerciseId: true));
        cleared++;
        exercisesChanged = true;
      } else {
        nextExercises.add(exercise);
      }
    }
    if (exercisesChanged) {
      nextExecutions[entry.key] =
          execution.copyWith(exercises: nextExercises);
      executionsChanged = true;
    } else {
      nextExecutions[entry.key] = execution;
    }
  }

  if (cleared == 0) {
    return OrphanPlanCustomExerciseScrubResult(
      routine: routine,
      clearedRefCount: 0,
    );
  }

  return OrphanPlanCustomExerciseScrubResult(
    routine: routine.copyWith(
      mobilityItems: nextMobility,
      phases: phasesChanged ? nextPhases : null,
      sessionExecutions: executionsChanged ? nextExecutions : null,
    ),
    clearedRefCount: cleared,
  );
}
