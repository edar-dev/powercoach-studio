/// Educational weigh-in / weight-cut pacing estimate.
///
/// Soft coaching heuristics only — not medical advice, water-cut protocols,
/// or individualized nutrition guidance.
library;

/// Soft pace band from daily % of bodyweight.
enum WeightCutPaceBand { moderate, aggressive, extreme }

/// Soft current / target bodyweight bounds (kg).
const double kMinWeightCutBwKg = 20;
const double kMaxWeightCutBwKg = 400;

/// Soft days-to-weigh-in bounds.
const int kMinWeightCutDays = 1;
const int kMaxWeightCutDays = 90;

/// Soft coaching pace heuristics (% of current BW per day).
const double kWeightCutModerateDailyPercent = 0.5;
const double kWeightCutAggressiveDailyPercent = 1.0;

const double _kOnWeightEpsilonKg = 1e-6;

/// Result of [buildWeightCutEstimate].
class WeightCutEstimate {
  const WeightCutEstimate({
    required this.currentBwKg,
    required this.targetClassKg,
    required this.daysToWeighIn,
    required this.deficitKg,
    required this.deficitPercentOfBw,
    required this.dailyRateKg,
    required this.dailyRatePercentOfBw,
    required this.band,
    required this.daysAtModeratePace,
    required this.daysAtAggressivePace,
    required this.alreadyOnWeight,
  });

  final double currentBwKg;
  final double targetClassKg;
  final int daysToWeighIn;
  final double deficitKg;
  final double deficitPercentOfBw;
  final double dailyRateKg;
  final double dailyRatePercentOfBw;
  final WeightCutPaceBand band;

  /// Days needed at moderate / aggressive pace (ceil, min 1 when deficit > 0).
  final int daysAtModeratePace;
  final int daysAtAggressivePace;

  /// True when [targetClassKg] ≥ [currentBwKg] (within a tiny epsilon).
  final bool alreadyOnWeight;
}

bool _inBwRange(double v) =>
    v.isFinite && v >= kMinWeightCutBwKg && v <= kMaxWeightCutBwKg;

/// Validates weight-cut inputs. Returns a stable error code or null.
///
/// Codes: `current_bw_out_of_range`, `target_out_of_range`, `days_out_of_range`.
String? validateWeightCutInputs({
  required double currentBwKg,
  required double targetClassKg,
  required int daysToWeighIn,
}) {
  if (!_inBwRange(currentBwKg)) return 'current_bw_out_of_range';
  if (!_inBwRange(targetClassKg)) return 'target_out_of_range';
  if (daysToWeighIn < kMinWeightCutDays ||
      daysToWeighIn > kMaxWeightCutDays) {
    return 'days_out_of_range';
  }
  return null;
}

WeightCutPaceBand _bandForDailyPercent(double dailyRatePercentOfBw) {
  if (dailyRatePercentOfBw <= kWeightCutModerateDailyPercent) {
    return WeightCutPaceBand.moderate;
  }
  if (dailyRatePercentOfBw <= kWeightCutAggressiveDailyPercent) {
    return WeightCutPaceBand.aggressive;
  }
  return WeightCutPaceBand.extreme;
}

int _daysAtPace({
  required double deficitPercentOfBw,
  required double dailyPercent,
}) {
  if (deficitPercentOfBw <= 0) return 0;
  final days = (deficitPercentOfBw / dailyPercent).ceil();
  return days < 1 ? 1 : days;
}

/// Builds a weight-cut pacing estimate.
///
/// Throws [ArgumentError] when inputs fail [validateWeightCutInputs].
WeightCutEstimate buildWeightCutEstimate({
  required double currentBwKg,
  required double targetClassKg,
  required int daysToWeighIn,
}) {
  final error = validateWeightCutInputs(
    currentBwKg: currentBwKg,
    targetClassKg: targetClassKg,
    daysToWeighIn: daysToWeighIn,
  );
  if (error != null) {
    throw ArgumentError.value(
      (currentBwKg, targetClassKg, daysToWeighIn),
      'weightCutInputs',
      error,
    );
  }

  final alreadyOnWeight = targetClassKg + _kOnWeightEpsilonKg >= currentBwKg;
  if (alreadyOnWeight) {
    return WeightCutEstimate(
      currentBwKg: currentBwKg,
      targetClassKg: targetClassKg,
      daysToWeighIn: daysToWeighIn,
      deficitKg: 0,
      deficitPercentOfBw: 0,
      dailyRateKg: 0,
      dailyRatePercentOfBw: 0,
      band: WeightCutPaceBand.moderate,
      daysAtModeratePace: 0,
      daysAtAggressivePace: 0,
      alreadyOnWeight: true,
    );
  }

  final deficitKg = currentBwKg - targetClassKg;
  final deficitPercentOfBw = deficitKg / currentBwKg * 100;
  final dailyRateKg = deficitKg / daysToWeighIn;
  final dailyRatePercentOfBw = dailyRateKg / currentBwKg * 100;

  return WeightCutEstimate(
    currentBwKg: currentBwKg,
    targetClassKg: targetClassKg,
    daysToWeighIn: daysToWeighIn,
    deficitKg: deficitKg,
    deficitPercentOfBw: deficitPercentOfBw,
    dailyRateKg: dailyRateKg,
    dailyRatePercentOfBw: dailyRatePercentOfBw,
    band: _bandForDailyPercent(dailyRatePercentOfBw),
    daysAtModeratePace: _daysAtPace(
      deficitPercentOfBw: deficitPercentOfBw,
      dailyPercent: kWeightCutModerateDailyPercent,
    ),
    daysAtAggressivePace: _daysAtPace(
      deficitPercentOfBw: deficitPercentOfBw,
      dailyPercent: kWeightCutAggressiveDailyPercent,
    ),
    alreadyOnWeight: false,
  );
}
