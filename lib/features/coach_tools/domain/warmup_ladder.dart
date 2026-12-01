/// Warm-up ladder from a top-set or 1RM target load.
///
/// ## Default scheme (v1)
///
/// Builds an ascending % ladder of the **target** load (top set or 1RM —
/// same math either way). Defaults:
///
/// - **5 sets** at **40 / 55 / 70 / 80 / 90%** of target (classic ramp)
/// - Custom set count / start % use even spacing up to 90%
/// - Reps decrease with intensity (see [repsForWarmupPercent])
/// - Loads rounded to the nearest **2.5 kg** (plate-friendly)
///
/// Optional tweaks: set count (3–7) and start % (30–55). End % stays at 90 so
/// the last ramp set stays below a typical top set.
library;

import '../../workouts/domain/maximal_load_math.dart';

/// One warm-up set in the ladder.
class WarmupSet {
  const WarmupSet({
    required this.loadKg,
    required this.reps,
    required this.percentOfTarget,
  });

  /// Rounded load in kilograms.
  final double loadKg;

  /// Suggested repetitions for this ramp set.
  final int reps;

  /// Percent of the target load used before rounding (0–100).
  final double percentOfTarget;
}

/// Whether the numeric input is interpreted as a top set or a 1RM.
///
/// Math is identical; the basis only affects labels/copy in the UI.
enum WarmupTargetBasis {
  topSet,
  oneRm,
}

/// Default ladder length.
const int kDefaultWarmupSetCount = 5;

/// Default first-set intensity (% of target).
const double kDefaultWarmupStartPercent = 40;

/// Last ramp set intensity (% of target) — kept below a typical top set.
const double kDefaultWarmupEndPercent = 90;

/// Plate-friendly rounding for warm-up loads.
const double kDefaultWarmupIncrementKg = 2.5;

const int kMinWarmupSetCount = 3;
const int kMaxWarmupSetCount = 7;

const double kMinWarmupStartPercent = 30;
const double kMaxWarmupStartPercent = 55;

/// Soft target bounds accepted by the calculator UI (kg).
const double kMinWarmupTargetKg = 0;
const double kMaxWarmupTargetKg = 1000;

/// Suggested start-% options for the UI dropdown.
const List<double> kWarmupStartPercentOptions = [
  30,
  35,
  40,
  45,
  50,
  55,
];

/// Coach-friendly reps for a given intensity (% of target).
int repsForWarmupPercent(double percent) {
  if (percent <= 45) return 8;
  if (percent <= 55) return 5;
  if (percent <= 70) return 3;
  if (percent <= 80) return 2;
  return 1;
}

/// Validates ladder inputs. Returns a stable error code or `null` when OK.
///
/// Codes: `target_out_of_range`, `set_count_out_of_range`,
/// `start_percent_out_of_range`.
String? validateWarmupInputs({
  required double targetKg,
  required int setCount,
  required double startPercent,
  double endPercent = kDefaultWarmupEndPercent,
}) {
  if (targetKg <= kMinWarmupTargetKg || targetKg > kMaxWarmupTargetKg) {
    return 'target_out_of_range';
  }
  if (setCount < kMinWarmupSetCount || setCount > kMaxWarmupSetCount) {
    return 'set_count_out_of_range';
  }
  if (startPercent < kMinWarmupStartPercent ||
      startPercent > kMaxWarmupStartPercent) {
    return 'start_percent_out_of_range';
  }
  if (endPercent <= startPercent || endPercent > 100) {
    return 'start_percent_out_of_range';
  }
  return null;
}

/// Classic 5-set ladder percents (40 → 90) used when defaults are selected.
const List<double> kClassicWarmupPercents = [40, 55, 70, 80, 90];

/// Percents from [startPercent] to [endPercent] for [setCount] sets.
///
/// Uses [kClassicWarmupPercents] when the default 5-set / 40→90 scheme is
/// selected; otherwise spaces evenly inclusive of both ends.
List<double> warmupPercents({
  required int setCount,
  double startPercent = kDefaultWarmupStartPercent,
  double endPercent = kDefaultWarmupEndPercent,
}) {
  if (setCount == kDefaultWarmupSetCount &&
      startPercent == kDefaultWarmupStartPercent &&
      endPercent == kDefaultWarmupEndPercent) {
    return List<double>.from(kClassicWarmupPercents);
  }
  if (setCount <= 1) return [startPercent];
  final step = (endPercent - startPercent) / (setCount - 1);
  return [
    for (var i = 0; i < setCount; i++) startPercent + step * i,
  ];
}

/// Builds an ordered warm-up ladder for [targetKg].
///
/// Throws [ArgumentError] when inputs fail [validateWarmupInputs].
List<WarmupSet> buildWarmupLadder({
  required double targetKg,
  int setCount = kDefaultWarmupSetCount,
  double startPercent = kDefaultWarmupStartPercent,
  double endPercent = kDefaultWarmupEndPercent,
  double incrementKg = kDefaultWarmupIncrementKg,
}) {
  final error = validateWarmupInputs(
    targetKg: targetKg,
    setCount: setCount,
    startPercent: startPercent,
    endPercent: endPercent,
  );
  if (error != null) {
    throw ArgumentError.value(
      (targetKg, setCount, startPercent, endPercent),
      'warmupInputs',
      error,
    );
  }

  final percents = warmupPercents(
    setCount: setCount,
    startPercent: startPercent,
    endPercent: endPercent,
  );

  final sets = <WarmupSet>[];
  double? previousLoad;
  for (final percent in percents) {
    var load = roundToIncrement(
      applyPercentOfMaximal(maximalKg: targetKg, percent: percent),
      incrementKg,
    );
    // Keep the ramp strictly ascending when rounding collapses neighboring %.
    if (previousLoad != null && load <= previousLoad) {
      load = roundToIncrement(previousLoad + incrementKg, incrementKg);
    }
    // Never prescribe a warm-up at or above the target itself.
    if (load >= targetKg) {
      continue;
    }
    previousLoad = load;
    sets.add(
      WarmupSet(
        loadKg: load,
        reps: repsForWarmupPercent(percent),
        percentOfTarget: percent,
      ),
    );
  }
  return sets;
}
