import '../../exercise_library/data/custom_exercise_item.dart';
import '../../exercise_library/domain/exercise_library_muscle_filter.dart';
import '../data/workout_routine_model.dart';
import 'exercise_prescription_scope.dart';
import 'workout_diary_metrics.dart';

/// Aggregation window for prescribed volume-by-muscle stats.
enum MuscleVolumeScope {
  day,
  week,
  block,
  plan,
}

/// Why [MuscleVolumeStats.isEmpty] — used for honest empty-state copy.
enum MuscleVolumeEmptyReason {
  /// Day/week scope needs [globalWeekIndex] (e.g. unset "settimana corrente").
  missingWeek,

  /// Day scope needs a valid [dayIndex] inside the selected week.
  missingDay,

  /// Block scope needs a resolvable phase index.
  missingPhase,

  /// Scope walk found training slots but no force exercises (or only mobility).
  noTrainingExercises,

  /// Generic fallback when empty for another reason.
  none,
}

/// One muscle (or unassigned) bucket in a [MuscleVolumeStats] result.
class MuscleVolumeBucket {
  const MuscleVolumeBucket({
    required this.group,
    required this.tonnageKg,
    required this.setCount,
    required this.shareOfPrimary,
  });

  /// Null means unresolved / "other".
  final ExerciseLibraryMuscleGroup? group;

  /// Weighted tonnage contribution (kg).
  final double tonnageKg;

  /// Weighted working-set contribution.
  final double setCount;

  /// Share of the UI primary metric in `[0, 1]` (0 when total is zero).
  final double shareOfPrimary;
}

/// Result of [MuscleVolumeAggregator.aggregate].
class MuscleVolumeStats {
  const MuscleVolumeStats({
    required this.scope,
    required this.includeSecondary,
    required this.buckets,
    required this.totalTonnageKg,
    required this.totalSetCount,
    required this.hasParsableTonnage,
    required this.hasPartialParse,
    this.emptyReason = MuscleVolumeEmptyReason.none,
    this.collectedExerciseCount = 0,
  });

  final MuscleVolumeScope scope;
  final bool includeSecondary;

  /// Non-zero buckets, sorted by primary metric descending.
  final List<MuscleVolumeBucket> buckets;

  final double totalTonnageKg;
  final double totalSetCount;

  /// True when at least one set row contributed tonnage.
  final bool hasParsableTonnage;

  /// True when some set rows lacked parseable load/reps and fell back to sets.
  final bool hasPartialParse;

  /// Populated when [isEmpty]; otherwise [MuscleVolumeEmptyReason.none].
  final MuscleVolumeEmptyReason emptyReason;

  /// Training-track exercises walked before muscle attribution (0 if scope OOB).
  final int collectedExerciseCount;

  /// Prefer tonnage when any load parsed; otherwise working-set count.
  double get primaryTotal =>
      hasParsableTonnage ? totalTonnageKg : totalSetCount;

  bool get isEmpty => buckets.isEmpty;
}

/// Pure aggregator: prescribed volume by primary/secondary muscle groups.
///
/// Metric: prefer `sets × reps × kg` when load + reps parse; else set-count.
/// Secondary attribution defaults to weight `0.5` (toggleable via
/// [includeSecondary]). Mobility track is never walked.
abstract final class MuscleVolumeAggregator {
  static const double defaultSecondaryWeight = 0.5;

  static MuscleVolumeStats aggregate({
    required WorkoutRoutine routine,
    required Map<String, CustomExerciseItem> libraryById,
    required MuscleVolumeScope scope,
    required bool includeSecondary,
    int? globalWeekIndex,
    int? dayIndex,
    int? phaseIndex,
    double secondaryWeight = defaultSecondaryWeight,
  }) {
    final collection = _collectExercises(
      routine: routine,
      scope: scope,
      globalWeekIndex: globalWeekIndex,
      dayIndex: dayIndex,
      phaseIndex: phaseIndex,
    );
    final exercises = collection.exercises;

    final tonnageByKey = <String, double>{};
    final setsByKey = <String, double>{};
    var totalTonnage = 0.0;
    var totalSets = 0.0;
    var hasTonnage = false;
    var hasPartial = false;
    var contributingExercises = 0;

    for (final exercise in exercises) {
      final attributions = _muscleAttributions(
        exercise: exercise,
        libraryById: libraryById,
        includeSecondary: includeSecondary,
        secondaryWeight: secondaryWeight,
      );
      if (attributions.isEmpty) continue;
      contributingExercises++;

      for (final set in exercise.effectiveSetDetails) {
        final nSets = int.tryParse(set.sets.trim()) ?? 1;
        final safeSets = nSets <= 0 ? 1 : nSets;
        final reps = parseRepsCount(set.reps);
        final load = parseLoadKg(set.rpe) ?? parseLoadKg(set.line);

        final useTonnage = reps != null && load != null;
        if (useTonnage) {
          hasTonnage = true;
        } else {
          hasPartial = true;
        }

        for (final attr in attributions) {
          final key = attr.group?.name ?? _otherKey;
          final weight = attr.weight;
          if (useTonnage) {
            final contrib = safeSets * reps * load * weight;
            tonnageByKey[key] = (tonnageByKey[key] ?? 0) + contrib;
            totalTonnage += contrib;
          }
          final setContrib = safeSets * weight;
          setsByKey[key] = (setsByKey[key] ?? 0) + setContrib;
          totalSets += setContrib;
        }
      }
    }

    final primaryTotal = hasTonnage ? totalTonnage : totalSets;
    final keys = <String>{
      ...tonnageByKey.keys,
      ...setsByKey.keys,
    };

    final buckets = <MuscleVolumeBucket>[];
    for (final key in keys) {
      final tonnage = tonnageByKey[key] ?? 0;
      final sets = setsByKey[key] ?? 0;
      if (tonnage <= 0 && sets <= 0) continue;
      final primaryValue = hasTonnage ? tonnage : sets;
      buckets.add(
        MuscleVolumeBucket(
          group: key == _otherKey ? null : parseExerciseMuscleGroup(key),
          tonnageKg: tonnage,
          setCount: sets,
          shareOfPrimary: primaryTotal <= 0 ? 0 : primaryValue / primaryTotal,
        ),
      );
    }

    buckets.sort((a, b) {
      final av = hasTonnage ? a.tonnageKg : a.setCount;
      final bv = hasTonnage ? b.tonnageKg : b.setCount;
      final cmp = bv.compareTo(av);
      if (cmp != 0) return cmp;
      return (a.group?.name ?? _otherKey)
          .compareTo(b.group?.name ?? _otherKey);
    });

    final emptyReason = buckets.isEmpty
        ? _resolveEmptyReason(
            collection: collection,
            contributingExercises: contributingExercises,
          )
        : MuscleVolumeEmptyReason.none;

    return MuscleVolumeStats(
      scope: scope,
      includeSecondary: includeSecondary,
      buckets: buckets,
      totalTonnageKg: totalTonnage,
      totalSetCount: totalSets,
      hasParsableTonnage: hasTonnage,
      hasPartialParse: hasPartial && hasTonnage,
      emptyReason: emptyReason,
      collectedExerciseCount: exercises.length,
    );
  }

  static const _otherKey = '__other__';

  static MuscleVolumeEmptyReason _resolveEmptyReason({
    required _ExerciseCollection collection,
    required int contributingExercises,
  }) {
    if (collection.contextReason != null) return collection.contextReason!;
    if (collection.exercises.isEmpty || contributingExercises == 0) {
      return MuscleVolumeEmptyReason.noTrainingExercises;
    }
    return MuscleVolumeEmptyReason.none;
  }

  static _ExerciseCollection _collectExercises({
    required WorkoutRoutine routine,
    required MuscleVolumeScope scope,
    int? globalWeekIndex,
    int? dayIndex,
    int? phaseIndex,
  }) {
    switch (scope) {
      case MuscleVolumeScope.day:
        if (globalWeekIndex == null) {
          return const _ExerciseCollection(
            exercises: [],
            contextReason: MuscleVolumeEmptyReason.missingWeek,
          );
        }
        final week = _weekAt(routine, globalWeekIndex);
        if (week == null) {
          return const _ExerciseCollection(
            exercises: [],
            contextReason: MuscleVolumeEmptyReason.missingWeek,
          );
        }
        if (dayIndex == null ||
            dayIndex < 0 ||
            dayIndex >= week.days.length) {
          return const _ExerciseCollection(
            exercises: [],
            contextReason: MuscleVolumeEmptyReason.missingDay,
          );
        }
        return _ExerciseCollection(
          exercises: List<Exercise>.from(week.days[dayIndex].exercises),
        );

      case MuscleVolumeScope.week:
        if (globalWeekIndex == null) {
          return const _ExerciseCollection(
            exercises: [],
            contextReason: MuscleVolumeEmptyReason.missingWeek,
          );
        }
        final week = _weekAt(routine, globalWeekIndex);
        if (week == null) {
          return const _ExerciseCollection(
            exercises: [],
            contextReason: MuscleVolumeEmptyReason.missingWeek,
          );
        }
        return _ExerciseCollection(
          exercises: [
            for (final day in week.days) ...day.exercises,
          ],
        );

      case MuscleVolumeScope.block:
        final pi = phaseIndex ??
            routine.locateWeek(globalWeekIndex ?? -1)?.phaseIndex;
        if (pi == null || pi < 0 || pi >= routine.phases.length) {
          return const _ExerciseCollection(
            exercises: [],
            contextReason: MuscleVolumeEmptyReason.missingPhase,
          );
        }
        return _ExerciseCollection(
          exercises: _dedupeAllWeeksAcrossWeeks(routine.phases[pi].weeks),
        );

      case MuscleVolumeScope.plan:
        // Dedupe allWeeks within each phase; re-count across phases
        // (separate mesocycles may re-prescribe the same library exercise).
        return _ExerciseCollection(
          exercises: [
            for (final phase in routine.phases)
              ..._dedupeAllWeeksAcrossWeeks(phase.weeks),
          ],
        );
    }
  }

  static Week? _weekAt(WorkoutRoutine routine, int? globalWeekIndex) {
    if (globalWeekIndex == null) return null;
    final weeks = routine.flattenWeeks();
    if (globalWeekIndex < 0 || globalWeekIndex >= weeks.length) return null;
    return weeks[globalWeekIndex];
  }

  /// Counts each `allWeeks` prescription once across weeks; `perWeek` every time.
  static List<Exercise> _dedupeAllWeeksAcrossWeeks(List<Week> weeks) {
    final seenAllWeeks = <String>{};
    final out = <Exercise>[];
    for (final week in weeks) {
      for (final day in week.days) {
        for (final exercise in day.exercises) {
          if (exercise.prescriptionScope ==
              ExercisePrescriptionScope.allWeeks) {
            final key = _allWeeksDedupeKey(exercise);
            if (!seenAllWeeks.add(key)) continue;
          }
          out.add(exercise);
        }
      }
    }
    return out;
  }

  static String _allWeeksDedupeKey(Exercise exercise) {
    final customId = exercise.customExerciseId?.trim() ?? '';
    if (customId.isNotEmpty) return 'cex:$customId';
    final id = exercise.id.trim();
    if (id.isNotEmpty) return 'id:$id';
    return 'name:${exercise.name.trim().toLowerCase()}';
  }

  static List<_MuscleAttribution> _muscleAttributions({
    required Exercise exercise,
    required Map<String, CustomExerciseItem> libraryById,
    required bool includeSecondary,
    required double secondaryWeight,
  }) {
    final libraryId = exercise.customExerciseId?.trim();
    CustomExerciseItem? item;
    if (libraryId != null && libraryId.isNotEmpty) {
      item = libraryById[libraryId];
    }

    // Mobility library leaves should not contribute (training track only,
    // but defend against a mobility item linked into a day).
    if (item?.isMobility == true) return const [];

    ExerciseLibraryMuscleGroup? primary;
    final secondaries = <ExerciseLibraryMuscleGroup>[];

    if (item != null) {
      primary = parseExerciseMuscleGroup(item.primaryMuscleGroup);
      if (includeSecondary) {
        for (final raw in item.secondaryMuscleGroups) {
          final g = parseExerciseMuscleGroup(raw);
          if (g == null || g == primary) continue;
          if (!secondaries.contains(g)) secondaries.add(g);
        }
      }
    }

    primary ??= guessMuscleGroupFromName(exercise.name);

    if (primary == null && secondaries.isEmpty) {
      return const [_MuscleAttribution(group: null, weight: 1.0)];
    }

    final attrs = <_MuscleAttribution>[
      if (primary != null) _MuscleAttribution(group: primary, weight: 1.0),
    ];
    if (includeSecondary) {
      final w = secondaryWeight <= 0 ? 0.0 : secondaryWeight;
      if (w > 0) {
        for (final g in secondaries) {
          attrs.add(_MuscleAttribution(group: g, weight: w));
        }
      }
    }
    if (attrs.isEmpty) {
      return const [_MuscleAttribution(group: null, weight: 1.0)];
    }
    return attrs;
  }
}

class _MuscleAttribution {
  const _MuscleAttribution({required this.group, required this.weight});

  final ExerciseLibraryMuscleGroup? group;
  final double weight;
}

class _ExerciseCollection {
  const _ExerciseCollection({
    required this.exercises,
    this.contextReason,
  });

  final List<Exercise> exercises;
  final MuscleVolumeEmptyReason? contextReason;
}
