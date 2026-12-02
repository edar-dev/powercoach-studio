/// Meet-day attempt sequence planner (SBD or single lift) with deltas + day total.
///
/// ## Default scheme (v1)
///
/// - Each lift has up to three attempt loads (opener / 2nd / 3rd).
/// - Delta for attempt *n* is `attempt_n − opener` (opener delta is always 0).
/// - Per-lift "best predicted" is the highest positive attempt entered.
/// - Day total is the sum of best predicted across included lifts.
/// - Optional goal total yields a signed gap (`dayTotal − goal`).
library;

import 'meet_opener.dart';

export 'meet_opener.dart' show MeetLift;

/// Scope of the planner: full SBD card or a single competition lift.
enum AttemptPlannerMode {
  sbd,
  singleLift,
}

/// Soft attempt load bounds accepted by the calculator UI (kg).
const double kMinAttemptLoadKg = 0;
const double kMaxAttemptLoadKg = 1000;

/// Soft goal total bounds (kg).
const double kMinAttemptGoalKg = 0;
const double kMaxAttemptGoalKg = 3000;

/// One attempt cell with delta vs opener.
class AttemptPlannerSlot {
  const AttemptPlannerSlot({
    required this.attemptNumber,
    required this.loadKg,
    required this.deltaFromOpenerKg,
  });

  /// 1 = opener, 2 = second, 3 = third.
  final int attemptNumber;

  final double loadKg;

  /// `loadKg − opener`; 0 for the opener itself.
  final double deltaFromOpenerKg;
}

/// Planned attempts for one lift.
class AttemptPlannerLiftPlan {
  const AttemptPlannerLiftPlan({
    required this.lift,
    required this.slots,
    required this.bestPredictedKg,
  });

  final MeetLift lift;
  final List<AttemptPlannerSlot> slots;

  /// Highest positive attempt load (0 when no valid attempts).
  final double bestPredictedKg;
}

/// Full day projection from entered attempts.
class AttemptPlannerResult {
  const AttemptPlannerResult({
    required this.mode,
    required this.lifts,
    required this.dayTotalKg,
    this.goalTotalKg,
    this.gapVsGoalKg,
  });

  final AttemptPlannerMode mode;
  final List<AttemptPlannerLiftPlan> lifts;
  final double dayTotalKg;
  final double? goalTotalKg;

  /// `dayTotalKg − goalTotalKg` when a goal is set; otherwise null.
  final double? gapVsGoalKg;
}

/// Triple of attempt loads for one lift (null / non-positive = empty).
class AttemptLiftInputs {
  const AttemptLiftInputs({
    this.openerKg,
    this.secondKg,
    this.thirdKg,
  });

  final double? openerKg;
  final double? secondKg;
  final double? thirdKg;

  bool get hasAnyPositive {
    return _positive(openerKg) || _positive(secondKg) || _positive(thirdKg);
  }
}

bool _positive(double? v) => v != null && v.isFinite && v > 0;

bool _inLoadRange(double? v) {
  if (v == null) return true;
  if (!v.isFinite) return false;
  return v > kMinAttemptLoadKg && v <= kMaxAttemptLoadKg;
}

/// Validates planner inputs. Returns a stable error code or `null` when OK.
///
/// Codes: `no_attempts`, `load_out_of_range`, `goal_out_of_range`,
/// `sequence_not_ascending`, `opener_required`.
String? validateAttemptPlannerInputs({
  required AttemptPlannerMode mode,
  required MeetLift singleLift,
  required AttemptLiftInputs squat,
  required AttemptLiftInputs bench,
  required AttemptLiftInputs deadlift,
  double? goalTotalKg,
}) {
  final active = <AttemptLiftInputs>[];
  switch (mode) {
    case AttemptPlannerMode.sbd:
      active.addAll([squat, bench, deadlift]);
    case AttemptPlannerMode.singleLift:
      switch (singleLift) {
        case MeetLift.squat:
          active.add(squat);
        case MeetLift.bench:
          active.add(bench);
        case MeetLift.deadlift:
          active.add(deadlift);
      }
  }

  if (!active.any((lift) => lift.hasAnyPositive)) {
    return 'no_attempts';
  }

  for (final lift in active) {
    for (final load in [lift.openerKg, lift.secondKg, lift.thirdKg]) {
      if (load != null && load > 0 && !_inLoadRange(load)) {
        return 'load_out_of_range';
      }
    }
    final laterWithoutOpener =
        !_positive(lift.openerKg) &&
        (_positive(lift.secondKg) || _positive(lift.thirdKg));
    if (laterWithoutOpener) {
      return 'opener_required';
    }
    final sequenceError = _sequenceNotAscending(lift);
    if (sequenceError != null) return sequenceError;
  }

  if (goalTotalKg != null) {
    if (!goalTotalKg.isFinite ||
        goalTotalKg <= kMinAttemptGoalKg ||
        goalTotalKg > kMaxAttemptGoalKg) {
      return 'goal_out_of_range';
    }
  }

  return null;
}

String? _sequenceNotAscending(AttemptLiftInputs lift) {
  final positives = <double>[];
  for (final load in [lift.openerKg, lift.secondKg, lift.thirdKg]) {
    if (load != null && load > 0) positives.add(load);
  }
  for (var i = 1; i < positives.length; i++) {
    if (positives[i] < positives[i - 1]) {
      return 'sequence_not_ascending';
    }
  }
  return null;
}

AttemptPlannerLiftPlan _buildLiftPlan({
  required MeetLift lift,
  required AttemptLiftInputs inputs,
}) {
  final opener = (inputs.openerKg != null && inputs.openerKg! > 0)
      ? inputs.openerKg!
      : null;
  final second = (inputs.secondKg != null && inputs.secondKg! > 0)
      ? inputs.secondKg!
      : null;
  final third = (inputs.thirdKg != null && inputs.thirdKg! > 0)
      ? inputs.thirdKg!
      : null;

  final openerBase = opener ?? 0;
  final slots = <AttemptPlannerSlot>[];
  if (opener != null) {
    slots.add(
      AttemptPlannerSlot(
        attemptNumber: 1,
        loadKg: opener,
        deltaFromOpenerKg: 0,
      ),
    );
  }
  if (second != null) {
    slots.add(
      AttemptPlannerSlot(
        attemptNumber: 2,
        loadKg: second,
        deltaFromOpenerKg: second - openerBase,
      ),
    );
  }
  if (third != null) {
    slots.add(
      AttemptPlannerSlot(
        attemptNumber: 3,
        loadKg: third,
        deltaFromOpenerKg: third - openerBase,
      ),
    );
  }

  final best = [
    ?opener,
    ?second,
    ?third,
  ].fold<double>(0, (a, b) => a > b ? a : b);

  return AttemptPlannerLiftPlan(
    lift: lift,
    slots: slots,
    bestPredictedKg: best,
  );
}

/// Builds the day projection from entered attempts.
///
/// Throws [ArgumentError] when inputs fail [validateAttemptPlannerInputs].
AttemptPlannerResult buildAttemptPlannerResult({
  required AttemptPlannerMode mode,
  MeetLift singleLift = MeetLift.squat,
  AttemptLiftInputs squat = const AttemptLiftInputs(),
  AttemptLiftInputs bench = const AttemptLiftInputs(),
  AttemptLiftInputs deadlift = const AttemptLiftInputs(),
  double? goalTotalKg,
}) {
  final error = validateAttemptPlannerInputs(
    mode: mode,
    singleLift: singleLift,
    squat: squat,
    bench: bench,
    deadlift: deadlift,
    goalTotalKg: goalTotalKg,
  );
  if (error != null) {
    throw ArgumentError.value(
      (mode, singleLift, squat, bench, deadlift, goalTotalKg),
      'attemptPlannerInputs',
      error,
    );
  }

  final lifts = <AttemptPlannerLiftPlan>[];
  switch (mode) {
    case AttemptPlannerMode.sbd:
      if (squat.hasAnyPositive) {
        lifts.add(_buildLiftPlan(lift: MeetLift.squat, inputs: squat));
      }
      if (bench.hasAnyPositive) {
        lifts.add(_buildLiftPlan(lift: MeetLift.bench, inputs: bench));
      }
      if (deadlift.hasAnyPositive) {
        lifts.add(_buildLiftPlan(lift: MeetLift.deadlift, inputs: deadlift));
      }
    case AttemptPlannerMode.singleLift:
      final inputs = switch (singleLift) {
        MeetLift.squat => squat,
        MeetLift.bench => bench,
        MeetLift.deadlift => deadlift,
      };
      lifts.add(_buildLiftPlan(lift: singleLift, inputs: inputs));
  }

  final dayTotal = lifts.fold<double>(
    0,
    (sum, lift) => sum + lift.bestPredictedKg,
  );

  final gap = goalTotalKg == null ? null : dayTotal - goalTotalKg;

  return AttemptPlannerResult(
    mode: mode,
    lifts: lifts,
    dayTotalKg: dayTotal,
    goalTotalKg: goalTotalKg,
    gapVsGoalKg: gap,
  );
}
