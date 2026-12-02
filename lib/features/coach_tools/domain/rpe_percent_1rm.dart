/// RPE ↔ %1RM model shared by the 1RM and load coach tools.
///
/// ## Formula choice
///
/// Uses **Epley** (`1RM = weight × (1 + reps/30)`) with an **RPE → RIR**
/// adjustment (Mike Tuchscherer convention: `RIR = 10 − RPE`).
///
/// Effective reps at failure:
/// `e = reps + (10 − rpe)`
///
/// Then:
/// - estimated 1RM = `weight × (1 + e/30)`
/// - prescribed load = `oneRm / (1 + e/30)`
///
/// Special case: `1` rep at RPE `10` is treated as a true max (no Epley
/// inflation), so `estimateOneRm(w, 1, 10) == w` and
/// `estimateLoad(w, 1, 10) == w`.
///
/// The two tools are exact inverses of the same continuous model (within
/// floating-point tolerance), which keeps hub/public numbers consistent.
library;

/// Inclusive RPE bounds accepted by the calculators.
const double kMinRpe = 6.0;
const double kMaxRpe = 10.0;

/// Inclusive rep bounds accepted by the calculators.
const int kMinReps = 1;
const int kMaxReps = 20;

/// Validates shared calculator inputs; returns `null` when valid.
String? validateRpeRepsInputs({
  required int reps,
  required double rpe,
}) {
  if (reps < kMinReps || reps > kMaxReps) {
    return 'reps_out_of_range';
  }
  if (rpe < kMinRpe || rpe > kMaxRpe) {
    return 'rpe_out_of_range';
  }
  return null;
}

/// Effective reps at failure = performed reps + RIR.
double effectiveRepsAtFailure({
  required int reps,
  required double rpe,
}) {
  final error = validateRpeRepsInputs(reps: reps, rpe: rpe);
  if (error != null) {
    throw ArgumentError.value(
      (reps: reps, rpe: rpe),
      'reps/rpe',
      error,
    );
  }
  return reps + (kMaxRpe - rpe);
}

void _ensureValidRpeReps({
  required int reps,
  required double rpe,
}) {
  final error = validateRpeRepsInputs(reps: reps, rpe: rpe);
  if (error != null) {
    throw ArgumentError.value(
      (reps: reps, rpe: rpe),
      'reps/rpe',
      error,
    );
  }
}

/// Fraction of 1RM for [reps] @ [rpe] (0–1), from the Epley+RIR model.
///
/// Special case `1` @ RPE `≥ 10` returns `1.0` after the same range checks as
/// [estimateOneRm] / [estimateLoad] (invalid RPE above 10 throws).
double percentOfOneRm({
  required int reps,
  required double rpe,
}) {
  if (reps == 1 && rpe >= kMaxRpe) {
    _ensureValidRpeReps(reps: reps, rpe: rpe);
    return 1.0;
  }
  final e = effectiveRepsAtFailure(reps: reps, rpe: rpe);
  return 1.0 / (1.0 + e / 30.0);
}

/// Estimates a one-rep max from a working set.
///
/// [weight] must be finite and `> 0`.
double estimateOneRm({
  required double weight,
  required int reps,
  required double rpe,
}) {
  if (!weight.isFinite || weight <= 0) {
    throw ArgumentError.value(weight, 'weight', 'must be finite and > 0');
  }
  if (reps == 1 && rpe >= kMaxRpe) {
    _ensureValidRpeReps(reps: reps, rpe: rpe);
    return weight;
  }
  final e = effectiveRepsAtFailure(reps: reps, rpe: rpe);
  return weight * (1.0 + e / 30.0);
}

/// Prescribes a working load from a known 1RM and target set.
///
/// Inverse of [estimateOneRm] under the same model. [oneRm] must be finite
/// and `> 0`.
double estimateLoad({
  required double oneRm,
  required int reps,
  required double rpe,
}) {
  if (!oneRm.isFinite || oneRm <= 0) {
    throw ArgumentError.value(oneRm, 'oneRm', 'must be finite and > 0');
  }
  if (reps == 1 && rpe >= kMaxRpe) {
    _ensureValidRpeReps(reps: reps, rpe: rpe);
    return oneRm;
  }
  final e = effectiveRepsAtFailure(reps: reps, rpe: rpe);
  return oneRm / (1.0 + e / 30.0);
}
