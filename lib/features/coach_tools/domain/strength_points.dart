/// Relative strength scoring for the IPF / DOTS / Wilks coach tool.
///
/// ## Formula versions (v1)
///
/// - **IPF GL Points** — GOODLIFT / IPF GL coefficients for **classic
///   (raw) powerlifting**, published May 2020. Points =
///   `total × round(100 / (A − B·e^(−C·BW)), 6 decimals)`.
///   Men: A=1199.72839, B=1025.18162, C=0.00921.
///   Women: A=610.32796, B=1045.59282, C=0.03048.
///
/// - **DOTS** — Tim Konertz DOTS (BVDK / OpenPowerlifting). Points =
///   `total × 500 / (a·BW⁴ + b·BW³ + c·BW² + d·BW + e)`. Bodyweight is
///   clamped to the published valid range (men 40–210 kg, women 40–150 kg).
///
/// - **Wilks (classic)** — original Robert Wilks coefficients (pre-2020),
///   **not** Wilks Formula 2 / Wilks 2020. Points =
///   `total × 500 / (a + b·BW + c·BW² + d·BW³ + e·BW⁴ + f·BW⁵)`. Bodyweight
///   is clamped (men 40–201.9 kg, women 26.51–154.53 kg). Classic is labeled
///   in the UI so it is not confused with Wilks 2020 (600-point scale).
///
/// Inputs are bodyweight (kg), sex/division, and competition **total** (kg).
/// Single-lift breakdown is out of scope for v1.
library;

import 'dart:math' as math;

/// Sex / Open division used by the scoring formulas.
enum StrengthDivision {
  male,
  female,
}

/// Soft bodyweight bounds accepted by the calculator UI (kg).
const double kMinBodyweightKg = 20.0;
const double kMaxBodyweightKg = 400.0;

/// Soft total bounds accepted by the calculator UI (kg).
const double kMinTotalKg = 0.0;
const double kMaxTotalKg = 2000.0;

/// DOTS bodyweight clamp — men (kg).
const double kDotsMaleMinKg = 40.0;
const double kDotsMaleMaxKg = 210.0;

/// DOTS bodyweight clamp — women (kg).
const double kDotsFemaleMinKg = 40.0;
const double kDotsFemaleMaxKg = 150.0;

/// Classic Wilks bodyweight clamp — men (kg).
const double kWilksMaleMinKg = 40.0;
const double kWilksMaleMaxKg = 201.9;

/// Classic Wilks bodyweight clamp — women (kg).
const double kWilksFemaleMinKg = 26.51;
const double kWilksFemaleMaxKg = 154.53;

class _IpfGlCoeffs {
  const _IpfGlCoeffs(this.a, this.b, this.c);
  final double a;
  final double b;
  final double c;
}

/// Polynomial coefficients in ascending power order + bodyweight clamp.
class _PolyScoreModel {
  const _PolyScoreModel({
    required this.ascendingCoeffs,
    required this.minKg,
    required this.maxKg,
    required this.scale,
    required this.label,
  });

  final List<double> ascendingCoeffs;
  final double minKg;
  final double maxKg;
  final double scale;
  final String label;
}

const _ipfGlMale = _IpfGlCoeffs(1199.72839, 1025.18162, 0.00921);
const _ipfGlFemale = _IpfGlCoeffs(610.32796, 1045.59282, 0.03048);

// DOTS published tables are high-power-first; store ascending for Horner eval.
const _dotsMale = _PolyScoreModel(
  ascendingCoeffs: [
    -307.75076,
    24.0900756,
    -0.1918759221,
    0.0007391293,
    -0.000001093,
  ],
  minKg: kDotsMaleMinKg,
  maxKg: kDotsMaleMaxKg,
  scale: 500,
  label: 'DOTS',
);
const _dotsFemale = _PolyScoreModel(
  ascendingCoeffs: [
    -57.96288,
    13.6175032,
    -0.1126655495,
    0.0005158568,
    -0.0000010706,
  ],
  minKg: kDotsFemaleMinKg,
  maxKg: kDotsFemaleMaxKg,
  scale: 500,
  label: 'DOTS',
);

const _wilksMale = _PolyScoreModel(
  ascendingCoeffs: [
    -216.0475144,
    16.2606339,
    -0.002388645,
    -0.00113732,
    0.00000701863,
    -0.00000001291,
  ],
  minKg: kWilksMaleMinKg,
  maxKg: kWilksMaleMaxKg,
  scale: 500,
  label: 'Wilks',
);
const _wilksFemale = _PolyScoreModel(
  ascendingCoeffs: [
    594.31747775582,
    -27.23842536447,
    0.82112226871,
    -0.00930733913,
    0.00004731582,
    -0.00000009054,
  ],
  minKg: kWilksFemaleMinKg,
  maxKg: kWilksFemaleMaxKg,
  scale: 500,
  label: 'Wilks',
);

/// Validates calculator inputs; returns a machine-readable error code or null.
String? validateStrengthPointsInputs({
  required double bodyweightKg,
  required double totalKg,
}) {
  if (!bodyweightKg.isFinite ||
      bodyweightKg < kMinBodyweightKg ||
      bodyweightKg > kMaxBodyweightKg) {
    return 'bodyweight_out_of_range';
  }
  if (!totalKg.isFinite || totalKg <= kMinTotalKg || totalKg > kMaxTotalKg) {
    return 'total_out_of_range';
  }
  return null;
}

void _ensureValid({
  required double bodyweightKg,
  required double totalKg,
}) {
  final error = validateStrengthPointsInputs(
    bodyweightKg: bodyweightKg,
    totalKg: totalKg,
  );
  if (error != null) {
    throw ArgumentError.value(
      (bodyweightKg: bodyweightKg, totalKg: totalKg),
      'bodyweightKg/totalKg',
      error,
    );
  }
}

_IpfGlCoeffs _ipfGlFor(StrengthDivision division) =>
    division == StrengthDivision.male ? _ipfGlMale : _ipfGlFemale;

_PolyScoreModel _dotsModel(StrengthDivision division) =>
    division == StrengthDivision.male ? _dotsMale : _dotsFemale;

_PolyScoreModel _wilksModel(StrengthDivision division) =>
    division == StrengthDivision.male ? _wilksMale : _wilksFemale;

double _evalPolyAscending(List<double> coeffs, double x) {
  var acc = 0.0;
  for (var i = coeffs.length - 1; i >= 0; i--) {
    acc = acc * x + coeffs[i];
  }
  return acc;
}

double _polyScaledPoints({
  required double bodyweightKg,
  required double totalKg,
  required _PolyScoreModel model,
}) {
  final bw = bodyweightKg.clamp(model.minKg, model.maxKg).toDouble();
  final poly = _evalPolyAscending(model.ascendingCoeffs, bw);
  if (!poly.isFinite || poly == 0) {
    throw StateError('${model.label} polynomial is not usable for $bw kg');
  }
  return totalKg * model.scale / poly;
}

/// IPF GL Points (classic powerlifting coefficients, May 2020).
double calculateIpfGlPoints({
  required double bodyweightKg,
  required double totalKg,
  required StrengthDivision division,
}) {
  _ensureValid(bodyweightKg: bodyweightKg, totalKg: totalKg);
  final c = _ipfGlFor(division);
  final denom = c.a - c.b * math.exp(-c.c * bodyweightKg);
  if (!denom.isFinite || denom == 0) {
    throw StateError('IPF GL denominator is not usable for $bodyweightKg kg');
  }
  // IPF: round equalization coefficient to 6 decimal places, then multiply.
  final coeff = _roundToDecimals(100.0 / denom, 6);
  return _roundToDecimals(totalKg * coeff, 6);
}

/// DOTS points (Konertz / OpenPowerlifting coefficients).
double calculateDotsPoints({
  required double bodyweightKg,
  required double totalKg,
  required StrengthDivision division,
}) {
  _ensureValid(bodyweightKg: bodyweightKg, totalKg: totalKg);
  return _polyScaledPoints(
    bodyweightKg: bodyweightKg,
    totalKg: totalKg,
    model: _dotsModel(division),
  );
}

/// Classic Wilks points (original coefficients; not Wilks 2020).
double calculateWilksPoints({
  required double bodyweightKg,
  required double totalKg,
  required StrengthDivision division,
}) {
  _ensureValid(bodyweightKg: bodyweightKg, totalKg: totalKg);
  return _polyScaledPoints(
    bodyweightKg: bodyweightKg,
    totalKg: totalKg,
    model: _wilksModel(division),
  );
}

double _roundToDecimals(double value, int decimals) {
  final factor = math.pow(10, decimals).toDouble();
  return (value * factor).roundToDouble() / factor;
}
