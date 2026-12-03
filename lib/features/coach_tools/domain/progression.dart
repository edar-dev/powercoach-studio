/// Week-to-week set/load progression for the next training week.
///
/// ## Formulas (v1)
///
/// Shared rounding: next-week load is rounded with [roundToIncrement] at
/// [kProgressionLoadIncrementKg] (0.5 kg), matching the 1RM / load tools.
///
/// ### Working-set basis (`ProgressionBasis.workingSet`)
///
/// Uses the same **Epley + RIR** model as `/tools/one-rm` and `/tools/load`
/// (`estimateOneRm` / `estimateLoad`):
///
/// 1. \(\widehat{1\mathrm{RM}} = \mathrm{estimateOneRm}(w, \mathrm{reps}, \mathrm{rpe}_\mathrm{current})\)
/// 2. \(\widehat{1\mathrm{RM}}' = \widehat{1\mathrm{RM}} \times (1 + p/100)\)
///    where \(p\) is [incrementPercent]
/// 3. \(w' = \mathrm{estimateLoad}(\widehat{1\mathrm{RM}}', \mathrm{reps}_\mathrm{next}, \mathrm{rpe}_\mathrm{target})\)
/// 4. Round \(w'\) to 0.5 kg
///
/// When \(\mathrm{rpe}_\mathrm{current} = \mathrm{rpe}_\mathrm{target}\) and
/// \(\mathrm{reps} = \mathrm{reps}_\mathrm{next}\), steps 1–3 simplify exactly to
/// \(w' = w \times (1 + p/100)\) (continuous inverse).
///
/// ### %1RM basis (`ProgressionBasis.percentOfOneRm`)
///
/// 1. \(\widehat{1\mathrm{RM}}' = 1\mathrm{RM} \times (1 + p/100)\)
/// 2. \(w' = \widehat{1\mathrm{RM}}' \times (\%_\mathrm{target}/100)\)
/// 3. Round \(w'\) to 0.5 kg
///
/// Delta vs the reference working load (current load, or \(1\mathrm{RM} \times \%_\mathrm{current}/100\)):
/// \(\Delta\mathrm{kg} = w'_\mathrm{rounded} - w_\mathrm{ref}\),
/// \(\Delta\% = 100 \times \Delta\mathrm{kg} / w_\mathrm{ref}\) when \(w_\mathrm{ref} > 0\).
library;

import '../../workouts/domain/maximal_load_math.dart';
import 'rpe_percent_1rm.dart';

export '../../workouts/domain/maximal_load_math.dart' show roundToIncrement;

/// How the coach supplies the current set / intensity.
enum ProgressionBasis {
  /// Current load + reps + RPE → next week at target RPE (Epley+RIR).
  workingSet,

  /// Known 1RM + current/target %1RM → next week load after 1RM bump.
  percentOfOneRm,
}

/// Soft load bounds (kg). Must be &gt; [kMinProgressionLoadKg].
const double kMinProgressionLoadKg = 0;
const double kMaxProgressionLoadKg = 1000;

/// Soft 1RM bounds (kg). Must be &gt; [kMinProgressionOneRmKg].
const double kMinProgressionOneRmKg = 0;
const double kMaxProgressionOneRmKg = 1000;

/// Soft %1RM bounds (scale 0–100).
const double kMinProgressionPercentOfOneRm = 30;
const double kMaxProgressionPercentOfOneRm = 100;

/// Soft weekly increment % bounds (may be negative for deload).
const double kMinProgressionIncrementPercent = -20;
const double kMaxProgressionIncrementPercent = 20;

/// Display / prescription rounding for next-week load.
const double kProgressionLoadIncrementKg = 0.5;

/// Computed next-week prescription.
class ProgressionResult {
  const ProgressionResult({
    required this.nextLoadKg,
    required this.deltaKg,
    required this.deltaPercent,
    required this.progressedOneRmKg,
    required this.referenceLoadKg,
  });

  /// Rounded next-week working load (kg).
  final double nextLoadKg;

  /// `nextLoadKg − referenceLoadKg`.
  final double deltaKg;

  /// Percent change vs [referenceLoadKg] (`100 * deltaKg / referenceLoadKg`).
  final double deltaPercent;

  /// 1RM after applying the increment % (before prescribing the set).
  final double progressedOneRmKg;

  /// Load used as the delta baseline (current set load or current % of 1RM).
  final double referenceLoadKg;
}

/// Validates progression inputs. Returns a stable error code or `null` when OK.
///
/// Codes: `load_out_of_range`, `one_rm_out_of_range`, `reps_out_of_range`,
/// `rpe_out_of_range`, `percent_out_of_range`, `increment_out_of_range`.
String? validateProgressionInputs({
  required ProgressionBasis basis,
  double? currentLoadKg,
  int? reps,
  int? nextReps,
  double? currentRpe,
  double? targetRpe,
  double? oneRmKg,
  double? currentPercentOfOneRm,
  double? targetPercentOfOneRm,
  required double incrementPercent,
}) {
  if (incrementPercent < kMinProgressionIncrementPercent ||
      incrementPercent > kMaxProgressionIncrementPercent) {
    return 'increment_out_of_range';
  }

  switch (basis) {
    case ProgressionBasis.workingSet:
      final load = currentLoadKg;
      if (load == null ||
          !load.isFinite ||
          load <= kMinProgressionLoadKg ||
          load > kMaxProgressionLoadKg) {
        return 'load_out_of_range';
      }
      final r = reps;
      final nr = nextReps ?? reps;
      if (r == null || nr == null) return 'reps_out_of_range';
      final rpeError = validateRpeRepsInputs(reps: r, rpe: currentRpe ?? -1);
      if (rpeError != null) return rpeError;
      final targetError = validateRpeRepsInputs(reps: nr, rpe: targetRpe ?? -1);
      if (targetError != null) return targetError;
      return null;
    case ProgressionBasis.percentOfOneRm:
      final oneRm = oneRmKg;
      if (oneRm == null ||
          !oneRm.isFinite ||
          oneRm <= kMinProgressionOneRmKg ||
          oneRm > kMaxProgressionOneRmKg) {
        return 'one_rm_out_of_range';
      }
      final cur = currentPercentOfOneRm;
      final tgt = targetPercentOfOneRm;
      if (cur == null ||
          tgt == null ||
          !cur.isFinite ||
          !tgt.isFinite ||
          cur < kMinProgressionPercentOfOneRm ||
          cur > kMaxProgressionPercentOfOneRm ||
          tgt < kMinProgressionPercentOfOneRm ||
          tgt > kMaxProgressionPercentOfOneRm) {
        return 'percent_out_of_range';
      }
      return null;
  }
}

/// Computes the next-week load prescription.
///
/// Throws [ArgumentError] when inputs fail [validateProgressionInputs].
ProgressionResult calculateProgression({
  required ProgressionBasis basis,
  double? currentLoadKg,
  int? reps,
  int? nextReps,
  double? currentRpe,
  double? targetRpe,
  double? oneRmKg,
  double? currentPercentOfOneRm,
  double? targetPercentOfOneRm,
  required double incrementPercent,
  double roundIncrementKg = kProgressionLoadIncrementKg,
}) {
  final error = validateProgressionInputs(
    basis: basis,
    currentLoadKg: currentLoadKg,
    reps: reps,
    nextReps: nextReps,
    currentRpe: currentRpe,
    targetRpe: targetRpe,
    oneRmKg: oneRmKg,
    currentPercentOfOneRm: currentPercentOfOneRm,
    targetPercentOfOneRm: targetPercentOfOneRm,
    incrementPercent: incrementPercent,
  );
  if (error != null) {
    throw ArgumentError.value(
      (
        basis,
        currentLoadKg,
        reps,
        nextReps,
        currentRpe,
        targetRpe,
        oneRmKg,
        currentPercentOfOneRm,
        targetPercentOfOneRm,
        incrementPercent,
      ),
      'progressionInputs',
      error,
    );
  }

  final factor = 1.0 + incrementPercent / 100.0;

  switch (basis) {
    case ProgressionBasis.workingSet:
      final load = currentLoadKg!;
      final currentReps = reps!;
      final upcomingReps = nextReps ?? currentReps;
      final estimatedOneRm = estimateOneRm(
        weight: load,
        reps: currentReps,
        rpe: currentRpe!,
      );
      final progressedOneRm = estimatedOneRm * factor;
      final rawNext = estimateLoad(
        oneRm: progressedOneRm,
        reps: upcomingReps,
        rpe: targetRpe!,
      );
      final nextLoad = roundToIncrement(rawNext, roundIncrementKg);
      final deltaKg = nextLoad - load;
      final deltaPercent = load > 0 ? 100.0 * deltaKg / load : 0.0;
      return ProgressionResult(
        nextLoadKg: nextLoad,
        deltaKg: deltaKg,
        deltaPercent: deltaPercent,
        progressedOneRmKg: progressedOneRm,
        referenceLoadKg: load,
      );
    case ProgressionBasis.percentOfOneRm:
      final oneRm = oneRmKg!;
      final progressedOneRm = oneRm * factor;
      final referenceLoad = oneRm * (currentPercentOfOneRm! / 100.0);
      final rawNext = progressedOneRm * (targetPercentOfOneRm! / 100.0);
      final nextLoad = roundToIncrement(rawNext, roundIncrementKg);
      final deltaKg = nextLoad - referenceLoad;
      final deltaPercent =
          referenceLoad > 0 ? 100.0 * deltaKg / referenceLoad : 0.0;
      return ProgressionResult(
        nextLoadKg: nextLoad,
        deltaKg: deltaKg,
        deltaPercent: deltaPercent,
        progressedOneRmKg: progressedOneRm,
        referenceLoadKg: referenceLoad,
      );
  }
}

/// Formats a display-friendly number (trim trailing zeros).
String formatProgressionNumber(double value, {int maxDecimals = 1}) {
  if ((value - value.roundToDouble()).abs() < 1e-9) {
    return value.round().toString();
  }
  var text = value.toStringAsFixed(maxDecimals);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'0+$'), '');
    text = text.replaceFirst(RegExp(r'\.$'), '');
  }
  return text;
}
