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

double _clampBodyweight({
  required double bodyweightKg,
  required double minKg,
  required double maxKg,
}) {
  return bodyweightKg.clamp(minKg, maxKg).toDouble();
}

/// IPF GL Points (classic powerlifting coefficients, May 2020).
double calculateIpfGlPoints({
  required double bodyweightKg,
  required double totalKg,
  required StrengthDivision division,
}) {
  _ensureValid(bodyweightKg: bodyweightKg, totalKg: totalKg);

  final double a;
  final double b;
  final double c;
  switch (division) {
    case StrengthDivision.male:
      a = 1199.72839;
      b = 1025.18162;
      c = 0.00921;
    case StrengthDivision.female:
      a = 610.32796;
      b = 1045.59282;
      c = 0.03048;
  }

  final denom = a - b * math.exp(-c * bodyweightKg);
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

  final double a;
  final double b;
  final double c;
  final double d;
  final double e;
  final double minKg;
  final double maxKg;
  switch (division) {
    case StrengthDivision.male:
      a = -0.000001093;
      b = 0.0007391293;
      c = -0.1918759221;
      d = 24.0900756;
      e = -307.75076;
      minKg = kDotsMaleMinKg;
      maxKg = kDotsMaleMaxKg;
    case StrengthDivision.female:
      a = -0.0000010706;
      b = 0.0005158568;
      c = -0.1126655495;
      d = 13.6175032;
      e = -57.96288;
      minKg = kDotsFemaleMinKg;
      maxKg = kDotsFemaleMaxKg;
  }

  final bw = _clampBodyweight(
    bodyweightKg: bodyweightKg,
    minKg: minKg,
    maxKg: maxKg,
  );
  final poly = (((a * bw + b) * bw + c) * bw + d) * bw + e;
  if (!poly.isFinite || poly == 0) {
    throw StateError('DOTS polynomial is not usable for $bw kg');
  }
  return totalKg * 500.0 / poly;
}

/// Classic Wilks points (original coefficients; not Wilks 2020).
double calculateWilksPoints({
  required double bodyweightKg,
  required double totalKg,
  required StrengthDivision division,
}) {
  _ensureValid(bodyweightKg: bodyweightKg, totalKg: totalKg);

  final double a;
  final double b;
  final double c;
  final double d;
  final double e;
  final double f;
  final double minKg;
  final double maxKg;
  switch (division) {
    case StrengthDivision.male:
      a = -216.0475144;
      b = 16.2606339;
      c = -0.002388645;
      d = -0.00113732;
      e = 0.00000701863;
      f = -0.00000001291;
      minKg = kWilksMaleMinKg;
      maxKg = kWilksMaleMaxKg;
    case StrengthDivision.female:
      a = 594.31747775582;
      b = -27.23842536447;
      c = 0.82112226871;
      d = -0.00930733913;
      e = 0.00004731582;
      f = -0.00000009054;
      minKg = kWilksFemaleMinKg;
      maxKg = kWilksFemaleMaxKg;
  }

  final bw = _clampBodyweight(
    bodyweightKg: bodyweightKg,
    minKg: minKg,
    maxKg: maxKg,
  );
  final poly =
      a + b * bw + c * bw * bw + d * math.pow(bw, 3) + e * math.pow(bw, 4) + f * math.pow(bw, 5);
  if (!poly.isFinite || poly == 0) {
    throw StateError('Wilks polynomial is not usable for $bw kg');
  }
  return totalKg * 500.0 / poly;
}

double _roundToDecimals(double value, int decimals) {
  final factor = math.pow(10, decimals).toDouble();
  return (value * factor).roundToDouble() / factor;
}
