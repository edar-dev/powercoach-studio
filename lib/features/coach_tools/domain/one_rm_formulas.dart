/// Side-by-side classic 1RM formulas (reps-only, no RPE).
///
/// ## Formulas
///
/// - **Epley:** \(w \times (1 + r/30)\)
/// - **Brzycki:** \(w \times 36 / (37 - r)\) (requires \(r < 37\); UI caps at 10)
/// - **Lombardi:** \(w \times r^{0.10}\)
/// - **Average:** arithmetic mean of the three (Stitch "MEDIA PONDERATA")
///
/// Display uses one decimal (no `roundToIncrement` 0.5). Example: 100 kg × 5
/// → Epley 116.7, Brzycki 112.5, Lombardi ~117.5, avg ~115.5.
library;

import 'dart:math' as math;

/// Classic 1RM formula variants (reps-only).
enum OneRmFormulaKind {
  epley,
  brzycki,
  lombardi,
}

/// Inclusive rep bounds for the formulas calculator UI/domain.
const int kMinOneRmFormulaReps = 1;
const int kMaxOneRmFormulaReps = 10;

/// Soft weight bounds (kg). Must be &gt; [kMinOneRmFormulaWeightKg].
const double kMinOneRmFormulaWeightKg = 0;
const double kMaxOneRmFormulaWeightKg = 1000;

/// Aggregated estimates for one lifted set.
class OneRmFormulasResult {
  const OneRmFormulasResult({
    required this.epley,
    required this.brzycki,
    required this.lombardi,
    required this.average,
    required this.weightKg,
    required this.deltaKg,
    required this.percentOfAverage,
  });

  /// Epley estimate (kg).
  final double epley;

  /// Brzycki estimate (kg).
  final double brzycki;

  /// Lombardi estimate (kg).
  final double lombardi;

  /// Arithmetic mean of the three estimates (kg).
  final double average;

  /// Entered working load (kg).
  final double weightKg;

  /// `average − weightKg`.
  final double deltaKg;

  /// Entered load as percent of [average] (`100 * weightKg / average`).
  final double percentOfAverage;
}

/// Validates formula inputs. Returns a stable error code or `null` when OK.
///
/// Codes: `weight_out_of_range`, `reps_out_of_range`.
String? validateOneRmFormulaInputs({
  required double weightKg,
  required int reps,
}) {
  if (!weightKg.isFinite ||
      weightKg <= kMinOneRmFormulaWeightKg ||
      weightKg > kMaxOneRmFormulaWeightKg) {
    return 'weight_out_of_range';
  }
  if (reps < kMinOneRmFormulaReps || reps > kMaxOneRmFormulaReps) {
    return 'reps_out_of_range';
  }
  return null;
}

void _ensureValid({required double weightKg, required int reps}) {
  final error = validateOneRmFormulaInputs(weightKg: weightKg, reps: reps);
  if (error != null) {
    throw ArgumentError.value(
      (weightKg: weightKg, reps: reps),
      'weightKg/reps',
      error,
    );
  }
}

/// Single-formula estimate in kilograms.
double estimateOneRmFormula({
  required OneRmFormulaKind kind,
  required double weightKg,
  required int reps,
}) {
  _ensureValid(weightKg: weightKg, reps: reps);
  switch (kind) {
    case OneRmFormulaKind.epley:
      return weightKg * (1 + reps / 30);
    case OneRmFormulaKind.brzycki:
      return weightKg * 36 / (37 - reps);
    case OneRmFormulaKind.lombardi:
      return weightKg * math.pow(reps, 0.10).toDouble();
  }
}

/// Computes all three formulas plus average / delta vs load.
OneRmFormulasResult calculateOneRmFormulas({
  required double weightKg,
  required int reps,
}) {
  final epley = estimateOneRmFormula(
    kind: OneRmFormulaKind.epley,
    weightKg: weightKg,
    reps: reps,
  );
  final brzycki = estimateOneRmFormula(
    kind: OneRmFormulaKind.brzycki,
    weightKg: weightKg,
    reps: reps,
  );
  final lombardi = estimateOneRmFormula(
    kind: OneRmFormulaKind.lombardi,
    weightKg: weightKg,
    reps: reps,
  );
  final average = (epley + brzycki + lombardi) / 3;
  return OneRmFormulasResult(
    epley: epley,
    brzycki: brzycki,
    lombardi: lombardi,
    average: average,
    weightKg: weightKg,
    deltaKg: average - weightKg,
    percentOfAverage: average > 0 ? 100 * weightKg / average : 0,
  );
}

/// Formats a display-friendly number (1 decimal, trim trailing zeros).
String formatOneRmFormulaNumber(double value, {int maxDecimals = 1}) {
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
