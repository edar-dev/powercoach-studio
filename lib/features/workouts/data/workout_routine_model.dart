// In-memory model for Workout Builder. Serializable via [workout_routine_json_codec.dart].

import '../domain/exercise_prescription_scope.dart';
import '../domain/maximal_ref.dart';
import '../domain/session_execution.dart';
import '../domain/workout_routine_json_codec.dart';

/// A named section in the mobility routine (e.g. Upper Body, Lower Body). User can add, edit, delete.
class MobilitySection {
  const MobilitySection({
    required this.id,
    required this.name,
    this.scheduleHint = '',
  });

  final String id;
  final String name;

  /// Optional cadence hint for PDF (e.g. "Giorni pari 2, 4, 6").
  final String scheduleHint;

  Map<String, dynamic> toJson() => encodeMobilitySection(this);

  static MobilitySection fromJson(Map<String, dynamic> json) =>
      decodeMobilitySection(json);

  MobilitySection copyWith({String? id, String? name, String? scheduleHint}) =>
      MobilitySection(
        id: id ?? this.id,
        name: name ?? this.name,
        scheduleHint: scheduleHint ?? this.scheduleHint,
      );
}

/// Stable id for the synthetic phase created when decoding legacy flat `weeks`.
const String kDefaultPhaseId = 'phase_default';

/// Stable English name for the default/legacy phase (UI localizes via l10n).
const String kDefaultPhaseName = 'General';

/// Locates a week inside [WorkoutRoutine.phases] using a global week index.
class PhaseWeekLocation {
  const PhaseWeekLocation({
    required this.phaseIndex,
    required this.weekIndexInPhase,
  });

  final int phaseIndex;
  final int weekIndexInPhase;
}

/// Structural training phase (mesocycle) containing ordered weeks.
class Phase {
  const Phase({
    required this.id,
    required this.name,
    this.objective,
    required this.weeks,
  });

  final String id;
  final String name;
  final String? objective;
  final List<Week> weeks;

  Map<String, dynamic> toJson() => encodePhase(this);

  static Phase fromJson(Map<String, dynamic> json) => decodePhase(json);

  Phase copyWith({
    String? id,
    String? name,
    String? objective,
    bool clearObjective = false,
    List<Week>? weeks,
  }) =>
      Phase(
        id: id ?? this.id,
        name: name ?? this.name,
        objective: clearObjective ? null : (objective ?? this.objective),
        weeks: weeks ?? this.weeks,
      );
}

class WorkoutRoutine {
  WorkoutRoutine({
    required this.name,
    required this.mobilitySections,
    required this.mobilityItems,
    required this.phases,
    this.startDate,
    this.endDate,
    this.currentWeek,
    this.includesMobilityTab = false,
    this.sessionCompletionByKey = const {},
    this.sessionSkippedByKey = const {},
    this.sessionOverrides = const {},
    this.sessionExecutions = const {},
  });

  final String name;
  final List<MobilitySection> mobilitySections;
  final List<MobilityItem> mobilityItems;
  final List<Phase> phases;

  /// When false, the builder hides the mobility tab (training + details only).
  final bool includesMobilityTab;

  /// Calendar start of the plan; persisted as a top-level workoutPlan field.
  final DateTime? startDate;

  /// Optional explicit end date for the assignment window.
  final DateTime? endDate;

  /// Coach-facing progress marker (1-based week index when set).
  final int? currentWeek;

  /// Keys `weekIndex-dayIndex` → completed session (global week index).
  final Map<String, bool> sessionCompletionByKey;

  /// Keys `weekIndex-dayIndex` → skipped session (global week index).
  final Map<String, bool> sessionSkippedByKey;

  /// Keys `weekIndex-dayIndex-yyyy-MM-dd` → occurrence-level override.
  final Map<String, SessionOverride> sessionOverrides;

  /// Keys `weekIndex-dayIndex` → session execution log (global week index).
  final Map<String, SessionExecution> sessionExecutions;

  /// Flattened weeks across all phases (calendar / session keys / exports).
  List<Week> flattenWeeks() => [
        for (final phase in phases) ...phase.weeks,
      ];

  /// Convenience alias for [flattenWeeks] used by calendar/session/export paths.
  List<Week> get weeks => flattenWeeks();

  /// Global week index for `[phaseIndex][weekInPhase]`, or null if out of range.
  int? globalWeekIndex(int phaseIndex, int weekInPhase) {
    if (phaseIndex < 0 || phaseIndex >= phases.length) return null;
    if (weekInPhase < 0 || weekInPhase >= phases[phaseIndex].weeks.length) {
      return null;
    }
    var offset = 0;
    for (var i = 0; i < phaseIndex; i++) {
      offset += phases[i].weeks.length;
    }
    return offset + weekInPhase;
  }

  /// Reverse lookup of a flattened week index into phase + week-in-phase.
  PhaseWeekLocation? locateWeek(int globalWeekIndex) {
    if (globalWeekIndex < 0) return null;
    var remaining = globalWeekIndex;
    for (var phaseIndex = 0; phaseIndex < phases.length; phaseIndex++) {
      final count = phases[phaseIndex].weeks.length;
      if (remaining < count) {
        return PhaseWeekLocation(
          phaseIndex: phaseIndex,
          weekIndexInPhase: remaining,
        );
      }
      remaining -= count;
    }
    return null;
  }

  /// Replaces the week at [globalWeekIndex]; returns null if out of range.
  WorkoutRoutine? replaceWeekAt(int globalWeekIndex, Week week) {
    final loc = locateWeek(globalWeekIndex);
    if (loc == null) return null;
    return replacePhaseWeeks(
      loc.phaseIndex,
      List<Week>.from(phases[loc.phaseIndex].weeks)
        ..[loc.weekIndexInPhase] = week,
    );
  }

  /// Replaces the weeks list of [phaseIndex]; returns null if out of range.
  WorkoutRoutine? replacePhaseWeeks(int phaseIndex, List<Week> weeks) {
    if (phaseIndex < 0 || phaseIndex >= phases.length) return null;
    final next = List<Phase>.from(phases);
    next[phaseIndex] = next[phaseIndex].copyWith(weeks: weeks);
    return copyWith(phases: next);
  }

  /// Maps every week across all phases (preserves phase boundaries).
  WorkoutRoutine mapWeeks(Week Function(Week week) map) {
    return copyWith(
      phases: [
        for (final phase in phases)
          phase.copyWith(weeks: phase.weeks.map(map).toList()),
      ],
    );
  }

  static String sessionKey(int weekIndex, int dayIndex) =>
      '$weekIndex-$dayIndex';

  /// Remaps session maps when global week indices shift.
  /// [newWeekIndex] returns null to drop that week’s keys.
  WorkoutRoutine remapSessionWeekIndices(
    int? Function(int oldWeekIndex) newWeekIndex,
  ) {
    Map<String, V> remapSimple<V>(Map<String, V> source) {
      if (source.isEmpty) return source;
      final next = <String, V>{};
      for (final entry in source.entries) {
        final parts = entry.key.split('-');
        if (parts.length < 2) continue;
        final oldWeek = int.tryParse(parts[0]);
        final day = int.tryParse(parts[1]);
        if (oldWeek == null || day == null) continue;
        final mapped = newWeekIndex(oldWeek);
        if (mapped == null) continue;
        next[sessionKey(mapped, day)] = entry.value;
      }
      return next;
    }

    Map<String, SessionOverride> remapOverrides() {
      if (sessionOverrides.isEmpty) return sessionOverrides;
      final next = <String, SessionOverride>{};
      for (final entry in sessionOverrides.entries) {
        // Keys: weekIndex-dayIndex-yyyy-MM-dd
        final parts = entry.key.split('-');
        if (parts.length < 3) continue;
        final oldWeek = int.tryParse(parts[0]);
        final day = int.tryParse(parts[1]);
        if (oldWeek == null || day == null) continue;
        final mapped = newWeekIndex(oldWeek);
        if (mapped == null) continue;
        final dateSuffix = parts.sublist(2).join('-');
        next['$mapped-$day-$dateSuffix'] = entry.value;
      }
      return next;
    }

    Map<String, SessionExecution> remapExecutions() {
      if (sessionExecutions.isEmpty) return sessionExecutions;
      final next = <String, SessionExecution>{};
      for (final entry in sessionExecutions.entries) {
        final parts = entry.key.split('-');
        if (parts.length < 2) continue;
        final oldWeek = int.tryParse(parts[0]);
        final day = int.tryParse(parts[1]);
        if (oldWeek == null || day == null) continue;
        final mapped = newWeekIndex(oldWeek);
        if (mapped == null) continue;
        final key = sessionKey(mapped, day);
        next[key] = entry.value.copyWith(sessionKey: key);
      }
      return next;
    }

    return copyWith(
      sessionCompletionByKey: remapSimple(sessionCompletionByKey),
      sessionSkippedByKey: remapSimple(sessionSkippedByKey),
      sessionOverrides: remapOverrides(),
      sessionExecutions: remapExecutions(),
    );
  }

  Map<String, dynamic> toJson() => encodeWorkoutRoutine(this);

  static WorkoutRoutine fromJson(Map<String, dynamic> json) =>
      decodeWorkoutRoutine(json);

  static List<Week> defaultWeeks() => defaultWorkoutWeeks();

  static Phase defaultPhase({List<Week> weeks = const []}) => Phase(
        id: kDefaultPhaseId,
        name: kDefaultPhaseName,
        weeks: weeks,
      );

  /// Empty routine for creating a new workout from scratch (one default mobility section).
  static WorkoutRoutine empty() {
    final n = DateTime.now();
    return WorkoutRoutine(
      name: '',
      mobilitySections: [const MobilitySection(id: 'sec_1', name: '')],
      mobilityItems: [],
      phases: [],
      startDate: DateTime(n.year, n.month, n.day),
    );
  }

  WorkoutRoutine copyWith({
    String? name,
    List<MobilitySection>? mobilitySections,
    List<MobilityItem>? mobilityItems,
    List<Phase>? phases,
    /// Test/legacy helper: replaces all phases with one General phase.
    List<Week>? weeks,
    DateTime? startDate,
    DateTime? endDate,
    int? currentWeek,
    bool? includesMobilityTab,
    Map<String, bool>? sessionCompletionByKey,
    Map<String, bool>? sessionSkippedByKey,
    Map<String, SessionOverride>? sessionOverrides,
    Map<String, SessionExecution>? sessionExecutions,
  }) {
    assert(
      phases == null || weeks == null,
      'Pass either phases or weeks to copyWith, not both',
    );
    final resolvedPhases = phases ??
        (weeks != null
            ? [WorkoutRoutine.defaultPhase(weeks: weeks)]
            : null);
    return WorkoutRoutine(
      name: name ?? this.name,
      mobilitySections: mobilitySections ?? this.mobilitySections,
      mobilityItems: mobilityItems ?? this.mobilityItems,
      phases: resolvedPhases ?? this.phases,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      currentWeek: currentWeek ?? this.currentWeek,
      includesMobilityTab: includesMobilityTab ?? this.includesMobilityTab,
      sessionCompletionByKey:
          sessionCompletionByKey ?? this.sessionCompletionByKey,
      sessionSkippedByKey: sessionSkippedByKey ?? this.sessionSkippedByKey,
      sessionOverrides: sessionOverrides ?? this.sessionOverrides,
      sessionExecutions: sessionExecutions ?? this.sessionExecutions,
    );
  }
}

enum SessionOverrideKind { skipped, moved }

class SessionOverride {
  const SessionOverride.skipped()
    : kind = SessionOverrideKind.skipped,
      movedToDate = null;

  SessionOverride.moved(DateTime date)
    : kind = SessionOverrideKind.moved,
      movedToDate = DateTime(date.year, date.month, date.day);

  final SessionOverrideKind kind;
  final DateTime? movedToDate;

  Map<String, dynamic> toJson() => encodeSessionOverride(this);

  static SessionOverride fromJson(Map<String, dynamic> json) =>
      decodeSessionOverride(json);
}

class MobilityItem {
  const MobilityItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.sectionId,
    this.shortTitle = '',
    this.categoryIndex = 0,
    this.customExerciseId,
    this.sets = '',
    this.reps = '',
    this.rpe = '',
    this.setDetails,
    this.prescriptionScope = ExercisePrescriptionScope.perWeek,
    this.maximalRef,
  });

  final String id;

  /// Display name — maps to [Exercise.name] in session presentation.
  final String title;

  /// Free-form note — maps to [Exercise.note] in session presentation.
  final String subtitle;

  /// Compact title for dense PDF rows when [title] is long.
  /// Maps to [Exercise.shortName].
  final String shortTitle;

  /// Id of the [MobilitySection] this item belongs to.
  final String sectionId;

  /// Kept for backward compatibility when reading old JSON.
  final int categoryIndex;

  /// When set, this item is linked to the user's custom exercise library entry.
  final String? customExerciseId;

  /// Legacy / summary set count (kept in sync with [setDetails] when present).
  final String sets;

  /// Legacy / summary reps or scheme text.
  final String reps;

  /// Load / RPE summary field (often empty when encoded from setDetails).
  final String rpe;

  /// Structured set prescriptions (same shape as [Exercise.setDetails]).
  final List<ExerciseSet>? setDetails;

  final ExercisePrescriptionScope prescriptionScope;

  /// Optional link to a massimale (same shape as [Exercise.maximalRef]).
  final MaximalRef? maximalRef;

  Map<String, dynamic> toJson() => encodeMobilityItem(this);

  static MobilityItem fromJson(
    Map<String, dynamic> json, [
    List<MobilitySection>? sections,
  ]) =>
      decodeMobilityItem(json, sections);

  /// True when structured or top-level sets/reps prescription is present.
  bool get hasStructuredPrescription =>
      (setDetails != null && setDetails!.isNotEmpty) ||
      sets.trim().isNotEmpty ||
      reps.trim().isNotEmpty;

  /// Effective set rows for UI/PDF (mirrors [Exercise.effectiveSetDetails]).
  ///
  /// When neither [setDetails] nor top-level sets/reps exist, returns a single
  /// empty row so shared set-table widgets still have a seed row.
  List<ExerciseSet> get effectiveSetDetails {
    if (setDetails != null && setDetails!.isNotEmpty) return setDetails!;
    if (sets.trim().isNotEmpty || reps.trim().isNotEmpty) {
      return [
        ExerciseSet(
          sets: sets.trim().isEmpty ? '1' : sets,
          reps: reps,
          rpe: rpe,
        ),
      ];
    }
    return const [ExerciseSet()];
  }

  MobilityItem copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? shortTitle,
    String? sectionId,
    int? categoryIndex,
    String? customExerciseId,
    String? sets,
    String? reps,
    String? rpe,
    List<ExerciseSet>? setDetails,
    ExercisePrescriptionScope? prescriptionScope,
    MaximalRef? maximalRef,
    bool clearMaximalRef = false,
    bool clearCustomExerciseId = false,
  }) => MobilityItem(
    id: id ?? this.id,
    title: title ?? this.title,
    subtitle: subtitle ?? this.subtitle,
    shortTitle: shortTitle ?? this.shortTitle,
    sectionId: sectionId ?? this.sectionId,
    categoryIndex: categoryIndex ?? this.categoryIndex,
    customExerciseId: clearCustomExerciseId
        ? null
        : (customExerciseId ?? this.customExerciseId),
    sets: sets ?? this.sets,
    reps: reps ?? this.reps,
    rpe: rpe ?? this.rpe,
    setDetails: setDetails ?? this.setDetails,
    prescriptionScope: prescriptionScope ?? this.prescriptionScope,
    maximalRef: clearMaximalRef ? null : (maximalRef ?? this.maximalRef),
  );

  String get pdfTitle {
    final compact = shortTitle.trim();
    return compact.isNotEmpty ? compact : title.trim();
  }
}

class Week {
  const Week({required this.id, required this.name, required this.days});

  final String id;
  final String name;
  final List<Day> days;

  Map<String, dynamic> toJson() => encodeWeek(this);

  static Week fromJson(Map<String, dynamic> json) => decodeWeek(json);

  Week copyWith({String? id, String? name, List<Day>? days}) =>
      Week(id: id ?? this.id, name: name ?? this.name, days: days ?? this.days);
}

class Day {
  const Day({
    required this.id,
    required this.name,
    required this.exercises,
    this.scheduledWeekday,
  });

  final String id;
  final String name;
  final List<Exercise> exercises;

  /// Optional ISO weekday: 1=Mon ... 7=Sun.
  final int? scheduledWeekday;

  Map<String, dynamic> toJson() => encodeDay(this);

  static Day fromJson(Map<String, dynamic> json) => decodeDay(json);

  Day copyWith({
    String? id,
    String? name,
    List<Exercise>? exercises,
    int? scheduledWeekday,
    bool clearScheduledWeekday = false,
  }) => Day(
    id: id ?? this.id,
    name: name ?? this.name,
    exercises: exercises ?? this.exercises,
    scheduledWeekday: clearScheduledWeekday
        ? null
        : (scheduledWeekday ?? this.scheduledWeekday),
  );
}

/// Partitions exercises into standalone (single) and superset groups.
/// Returns list of [Exercise] (standalone) or [List<Exercise>] (group).
List<Object> partitionExercisesBySuperset(List<Exercise> exercises) {
  final result = <Object>[];
  final seenGroupIds = <String>{};
  for (final e in exercises) {
    if (e.supersetGroupId == null || e.supersetGroupId!.isEmpty) {
      result.add(e);
    } else {
      if (!seenGroupIds.contains(e.supersetGroupId)) {
        seenGroupIds.add(e.supersetGroupId!);
        final group = exercises
            .where((x) => x.supersetGroupId == e.supersetGroupId)
            .toList();
        result.add(group);
      }
    }
  }
  return result;
}

/// Single set prescription: combo of sets × reps (e.g. 1×3 75kg, 3×3 60kg).
/// [line] optional free-form; when empty, display uses [sets]×[reps] + [rpe] (load).
class ExerciseSet {
  const ExerciseSet({
    this.line = '',
    this.sets = '1',
    this.reps = '',
    this.rpe = '',
    this.note = '',
  });

  /// Free-form line (e.g. "1x3 75kg"). When set, used as display.
  final String line;

  /// Number of sets for this block (e.g. "1", "3").
  final String sets;
  final String reps;

  /// Load or RPE (e.g. "75kg", "@8").
  final String rpe;
  final String note;

  /// Text to show in lists/PDF: [line] if set, else "sets×reps" + optional load.
  String get displayText {
    if (line.trim().isNotEmpty) return line.trim();
    final n = sets.trim();
    final r = reps.trim();
    final p = rpe.trim();
    if (n.isEmpty && r.isEmpty && p.isEmpty) return '';
    if (n.isEmpty && r.isEmpty) return p;
    if (n.isEmpty) return r.isEmpty ? p : '$r ${p.isEmpty ? '' : p}'.trim();
    if (r.isEmpty) return n + (p.isEmpty ? '' : ' $p').trim();
    // Legacy JSON often stores full schemes in [reps] (e.g. "1x5@7"); do not prepend [sets].
    if (RegExp(r'^\d+x').hasMatch(r) || r.contains('@')) {
      return p.isEmpty ? r : '$r $p'.trim();
    }
    final combo = '${n}x$r';
    return p.isEmpty ? combo : '$combo $p';
  }

  Map<String, dynamic> toJson() => encodeExerciseSet(this);

  static ExerciseSet fromJson(Map<String, dynamic> json) =>
      decodeExerciseSet(json);

  ExerciseSet copyWith({
    String? line,
    String? sets,
    String? reps,
    String? rpe,
    String? note,
  }) => ExerciseSet(
    line: line ?? this.line,
    sets: sets ?? this.sets,
    reps: reps ?? this.reps,
    rpe: rpe ?? this.rpe,
    note: note ?? this.note,
  );
}

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.sets,
    required this.reps,
    required this.rpe,
    this.note = '',
    this.shortName = '',
    this.prescriptionScope = ExercisePrescriptionScope.perWeek,
    this.setDetails,
    this.supersetGroupId,
    this.customExerciseId,
    this.maximalRef,
  });

  final String id;
  final String name;
  final String sets;
  final String reps;
  final String rpe;
  final String note;

  /// Optional compact label for PDF tables.
  final String shortName;
  final ExercisePrescriptionScope prescriptionScope;

  /// Multiple set prescriptions (e.g. top set/backoff). When null or empty, use [sets]/[reps]/[rpe] as single prescription.
  final List<ExerciseSet>? setDetails;

  /// When non-null, exercises in the same day with the same id form a superset.
  final String? supersetGroupId;

  /// When set, this exercise is linked to the user's custom exercise library entry.
  final String? customExerciseId;

  /// Optional link from this plan exercise to a massimale (measurement 1RM or custom).
  final MaximalRef? maximalRef;

  Map<String, dynamic> toJson() => encodeExercise(this);

  static Exercise fromJson(Map<String, dynamic> json) => decodeExercise(json);

  /// Effective list of set prescriptions (never null/empty: at least one from setDetails or legacy).
  List<ExerciseSet> get effectiveSetDetails =>
      (setDetails != null && setDetails!.isNotEmpty)
      ? setDetails!
      : [ExerciseSet(sets: sets, reps: reps, rpe: rpe, note: note)];

  Exercise copyWith({
    String? id,
    String? name,
    String? sets,
    String? reps,
    String? rpe,
    String? note,
    String? shortName,
    ExercisePrescriptionScope? prescriptionScope,
    List<ExerciseSet>? setDetails,
    String? supersetGroupId,
    String? customExerciseId,
    MaximalRef? maximalRef,
    bool clearSupersetGroupId = false,
    bool clearMaximalRef = false,
    bool clearCustomExerciseId = false,
  }) => Exercise(
    id: id ?? this.id,
    name: name ?? this.name,
    sets: sets ?? this.sets,
    reps: reps ?? this.reps,
    rpe: rpe ?? this.rpe,
    note: note ?? this.note,
    shortName: shortName ?? this.shortName,
    prescriptionScope: prescriptionScope ?? this.prescriptionScope,
    setDetails: setDetails ?? this.setDetails,
    supersetGroupId: clearSupersetGroupId
        ? null
        : (supersetGroupId ?? this.supersetGroupId),
    customExerciseId: clearCustomExerciseId
        ? null
        : (customExerciseId ?? this.customExerciseId),
    maximalRef: clearMaximalRef ? null : (maximalRef ?? this.maximalRef),
  );
}
