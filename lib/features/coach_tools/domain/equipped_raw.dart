/// Rough equipped ↔ raw load / total conversion for coaching estimates.
///
/// Default boosts are adjustable averages — not federation rules or science.
library;

import '../../workouts/domain/maximal_load_math.dart';

export '../../workouts/domain/maximal_load_math.dart' show roundToIncrement;

/// Conversion direction.
enum EquippedRawDirection { equippedToRaw, rawToEquipped }

/// Lift (or total) the boost applies to.
enum EquippedRawLift { squat, bench, deadlift, total }

/// Default equipment boost % by lift (rough coaching averages).
const double kDefaultEquippedBoostSquatPercent = 8;
const double kDefaultEquippedBoostBenchPercent = 12;
const double kDefaultEquippedBoostDeadliftPercent = 5;
const double kDefaultEquippedBoostTotalPercent = 8;

const double kMinEquippedBoostPercent = 0;
const double kMaxEquippedBoostPercent = 40;

/// Soft load bounds (kg). Must be &gt; [kMinEquippedRawLoadKg].
const double kMinEquippedRawLoadKg = 0;
const double kMaxEquippedRawLoadKg = 1500;

const double _kLoadIncrementKg = 2.5;

/// Default boost percent for [lift].
double defaultEquippedBoostPercent(EquippedRawLift lift) {
  switch (lift) {
    case EquippedRawLift.squat:
      return kDefaultEquippedBoostSquatPercent;
    case EquippedRawLift.bench:
      return kDefaultEquippedBoostBenchPercent;
    case EquippedRawLift.deadlift:
      return kDefaultEquippedBoostDeadliftPercent;
    case EquippedRawLift.total:
      return kDefaultEquippedBoostTotalPercent;
  }
}

/// Validates equipped/raw inputs. Returns a stable error code or null.
///
/// Codes: `load_out_of_range`, `boost_out_of_range`.
String? validateEquippedRawInputs({
  required double loadKg,
  required double boostPercent,
}) {
  if (!loadKg.isFinite ||
      loadKg <= kMinEquippedRawLoadKg ||
      loadKg > kMaxEquippedRawLoadKg) {
    return 'load_out_of_range';
  }
  if (!boostPercent.isFinite ||
      boostPercent < kMinEquippedBoostPercent ||
      boostPercent > kMaxEquippedBoostPercent) {
    return 'boost_out_of_range';
  }
  return null;
}

/// Result of [convertEquippedRaw].
class EquippedRawConversion {
  const EquippedRawConversion({
    required this.direction,
    required this.lift,
    required this.sourceLoadKg,
    required this.boostPercent,
    required this.resultLoadKg,
  });

  final EquippedRawDirection direction;
  final EquippedRawLift lift;
  final double sourceLoadKg;
  final double boostPercent;
  final double resultLoadKg;
}

/// Converts between equipped and raw loads (rounded to 2.5 kg).
///
/// Throws [ArgumentError] when inputs fail [validateEquippedRawInputs].
EquippedRawConversion convertEquippedRaw({
  required EquippedRawDirection direction,
  required EquippedRawLift lift,
  required double loadKg,
  double? boostPercent,
}) {
  final boost = boostPercent ?? defaultEquippedBoostPercent(lift);
  final error = validateEquippedRawInputs(
    loadKg: loadKg,
    boostPercent: boost,
  );
  if (error != null) {
    throw ArgumentError.value(
      (direction, lift, loadKg, boost),
      'equippedRawInputs',
      error,
    );
  }

  final factor = 1 + boost / 100;
  final raw = switch (direction) {
    EquippedRawDirection.equippedToRaw => loadKg / factor,
    EquippedRawDirection.rawToEquipped => loadKg * factor,
  };

  return EquippedRawConversion(
    direction: direction,
    lift: lift,
    sourceLoadKg: loadKg,
    boostPercent: boost,
    resultLoadKg: roundToIncrement(raw, _kLoadIncrementKg),
  );
}
