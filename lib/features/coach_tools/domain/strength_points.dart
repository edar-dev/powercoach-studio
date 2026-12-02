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
/// - **Wilks (classic)** — original Robert Wilks coefficients (pre-2020).
///   Points = `total × 500 / (a + b·BW + c·BW² + d·BW³ + e·BW⁴ + f·BW⁵)`.
///   Bodyweight clamped (men 40–201.9 kg, women 26.51–154.53 kg).
///
/// - **Wilks 2020** — Wilks Formula 2 (600-point scale). Points =
///   `total × 600 / (a + b·BW + c·BW² + d·BW³ + e·BW⁴ + f·BW⁵)`. Coefficients
///   match OpenPowerlifting / Powerlifting Australia Formula 2. Bodyweight
///   clamped (men 40–200.95 kg, women 40–150.95 kg). Not comparable to classic.
///
/// Inputs are bodyweight (kg), sex/division, and competition **total** (kg).
/// Optional per-lift breakdown via [calculateStrengthPointsBreakdown] scores
/// squat / bench / deadlift individually and sums points (total kg = sum of
/// entered lifts when provided).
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

/// Soft target-points bounds accepted by the points-target calculator UI.
const double kMinTargetPoints = 1.0;
const double kMaxTargetPoints = 2000.0;

/// Scoring formula selectable in the points / points-target tools.
enum StrengthPointsFormula {
  ipfGl,
  dots,
  wilksClassic,
  wilks2020,
}

/// Published (or soft UI) bodyweight clamp for [formula] + [division].
({double minKg, double maxKg}) strengthPointsBodyweightClamp({
  required StrengthPointsFormula formula,
  required StrengthDivision division,
}) {
  switch (formula) {
    case StrengthPointsFormula.ipfGl:
      // IPF GL has no published BW clamp; reuse the calculator soft bounds.
      return (minKg: kMinBodyweightKg, maxKg: kMaxBodyweightKg);
    case StrengthPointsFormula.dots:
      return division == StrengthDivision.male
          ? (minKg: kDotsMaleMinKg, maxKg: kDotsMaleMaxKg)
          : (minKg: kDotsFemaleMinKg, maxKg: kDotsFemaleMaxKg);
    case StrengthPointsFormula.wilksClassic:
      return division == StrengthDivision.male
          ? (minKg: kWilksMaleMinKg, maxKg: kWilksMaleMaxKg)
          : (minKg: kWilksFemaleMinKg, maxKg: kWilksFemaleMaxKg);
    case StrengthPointsFormula.wilks2020:
      return division == StrengthDivision.male
          ? (minKg: kWilks2020MaleMinKg, maxKg: kWilks2020MaleMaxKg)
          : (minKg: kWilks2020FemaleMinKg, maxKg: kWilks2020FemaleMaxKg);
  }
}

/// Dispatches to IPF GL / DOTS / Wilks classic / Wilks 2020 for a single points value.
double calculateStrengthPoints({
  required StrengthPointsFormula formula,
  required double bodyweightKg,
  required double totalKg,
  required StrengthDivision division,
}) {
  switch (formula) {
    case StrengthPointsFormula.ipfGl:
      return calculateIpfGlPoints(
        bodyweightKg: bodyweightKg,
        totalKg: totalKg,
        division: division,
      );
    case StrengthPointsFormula.dots:
      return calculateDotsPoints(
        bodyweightKg: bodyweightKg,
        totalKg: totalKg,
        division: division,
      );
    case StrengthPointsFormula.wilksClassic:
      return calculateWilksPoints(
        bodyweightKg: bodyweightKg,
        totalKg: totalKg,
        division: division,
      );
    case StrengthPointsFormula.wilks2020:
      return calculateWilks2020Points(
        bodyweightKg: bodyweightKg,
        totalKg: totalKg,
        division: division,
      );
  }
}

/// Validates target-points input; returns a machine-readable error code or null.
String? validateTargetPointsInput(double targetPoints) {
  if (!targetPoints.isFinite ||
      targetPoints < kMinTargetPoints ||
      targetPoints > kMaxTargetPoints) {
    return 'target_points_out_of_range';
  }
  return null;
}

/// Competition total required to hit [targetPoints] at a fixed bodyweight.
///
/// Inverts `points = total × coefficient(BW)` using the same coefficient path
/// as [calculateStrengthPoints] (unit-total probe).
double requiredTotalForTargetPoints({
  required double bodyweightKg,
  required double targetPoints,
  required StrengthDivision division,
  required StrengthPointsFormula formula,
}) {
  final bwError = validateStrengthPointsInputs(
    bodyweightKg: bodyweightKg,
    totalKg: 1.0,
  );
  if (bwError == 'bodyweight_out_of_range') {
    throw ArgumentError.value(bodyweightKg, 'bodyweightKg', bwError);
  }
  final pointsError = validateTargetPointsInput(targetPoints);
  if (pointsError != null) {
    throw ArgumentError.value(targetPoints, 'targetPoints', pointsError);
  }

  final unitPoints = calculateStrengthPoints(
    formula: formula,
    bodyweightKg: bodyweightKg,
    totalKg: 1.0,
    division: division,
  );
  if (!unitPoints.isFinite || unitPoints <= 0) {
    throw StateError('Points coefficient is not usable for $bodyweightKg kg');
  }
  return targetPoints / unitPoints;
}

/// Outcome of solving bodyweight for a target points score at fixed total.
class BodyweightSolveResult {
  const BodyweightSolveResult._({this.bodyweightKg, this.errorCode});

  const BodyweightSolveResult.ok(double bodyweightKg)
      : this._(bodyweightKg: bodyweightKg);

  const BodyweightSolveResult.error(String errorCode)
      : this._(errorCode: errorCode);

  final double? bodyweightKg;
  final String? errorCode;

  bool get isOk => bodyweightKg != null && errorCode == null;
}

/// Bodyweight (within published clamps) that yields [targetPoints] at [totalKg].
///
/// Relative-strength formulas are treated as monotonically decreasing in BW for
/// a fixed total inside the published clamp. Returns
/// `unreachable_too_light` / `unreachable_too_heavy` when the target lies
/// outside the score range at the clamp endpoints.
BodyweightSolveResult solveBodyweightForTargetPoints({
  required double totalKg,
  required double targetPoints,
  required StrengthDivision division,
  required StrengthPointsFormula formula,
}) {
  final totalError = validateStrengthPointsInputs(
    bodyweightKg: kMinBodyweightKg,
    totalKg: totalKg,
  );
  if (totalError == 'total_out_of_range') {
    return const BodyweightSolveResult.error('total_out_of_range');
  }
  final pointsError = validateTargetPointsInput(targetPoints);
  if (pointsError != null) {
    return BodyweightSolveResult.error(pointsError);
  }

  final clamp = strengthPointsBodyweightClamp(
    formula: formula,
    division: division,
  );
  final pointsAtMin = calculateStrengthPoints(
    formula: formula,
    bodyweightKg: clamp.minKg,
    totalKg: totalKg,
    division: division,
  );
  final pointsAtMax = calculateStrengthPoints(
    formula: formula,
    bodyweightKg: clamp.maxKg,
    totalKg: totalKg,
    division: division,
  );

  // Higher points at lower BW (lighter athletes score more for the same total).
  final highPoints = pointsAtMin >= pointsAtMax ? pointsAtMin : pointsAtMax;
  final lowPoints = pointsAtMin >= pointsAtMax ? pointsAtMax : pointsAtMin;
  const eps = 1e-6;

  if (targetPoints > highPoints + eps) {
    // Need a lighter BW than the clamp allows (or more total).
    return const BodyweightSolveResult.error('unreachable_too_light');
  }
  if (targetPoints < lowPoints - eps) {
    // Need a heavier BW than the clamp allows (or less total).
    return const BodyweightSolveResult.error('unreachable_too_heavy');
  }

  var lo = clamp.minKg;
  var hi = clamp.maxKg;
  final decreasing = pointsAtMin >= pointsAtMax;

  for (var i = 0; i < 80; i++) {
    final mid = (lo + hi) / 2.0;
    final midPoints = calculateStrengthPoints(
      formula: formula,
      bodyweightKg: mid,
      totalKg: totalKg,
      division: division,
    );
    if ((midPoints - targetPoints).abs() <= eps) {
      return BodyweightSolveResult.ok(mid);
    }
    if (decreasing) {
      if (midPoints > targetPoints) {
        lo = mid;
      } else {
        hi = mid;
      }
    } else {
      if (midPoints < targetPoints) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
  }

  return BodyweightSolveResult.ok((lo + hi) / 2.0);
}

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

/// Wilks 2020 bodyweight clamp — men (kg).
const double kWilks2020MaleMinKg = 40.0;
const double kWilks2020MaleMaxKg = 200.95;

/// Wilks 2020 bodyweight clamp — women (kg).
const double kWilks2020FemaleMinKg = 40.0;
const double kWilks2020FemaleMaxKg = 150.95;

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

/// Wilks Formula 2 / 2020 (OpenPowerlifting / Powerlifting Australia).
const _wilks2020Male = _PolyScoreModel(
  ascendingCoeffs: [
    47.4617885411949,
    8.47206137941125,
    0.073694103462609,
    -0.00139583381094385,
    0.00000707665973070743,
    -0.0000000120804336482315,
  ],
  minKg: kWilks2020MaleMinKg,
  maxKg: kWilks2020MaleMaxKg,
  scale: 600,
  label: 'Wilks2020',
);
const _wilks2020Female = _PolyScoreModel(
  ascendingCoeffs: [
    -125.425539779509,
    13.7121941940668,
    -0.0330725063103405,
    -0.0010504000506583,
    0.00000938773881462799,
    -0.000000023334613884954,
  ],
  minKg: kWilks2020FemaleMinKg,
  maxKg: kWilks2020FemaleMaxKg,
  scale: 600,
  label: 'Wilks2020',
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

_PolyScoreModel _wilks2020Model(StrengthDivision division) =>
    division == StrengthDivision.male ? _wilks2020Male : _wilks2020Female;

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

/// Wilks 2020 / Formula 2 points (600-point scale).
double calculateWilks2020Points({
  required double bodyweightKg,
  required double totalKg,
  required StrengthDivision division,
}) {
  _ensureValid(bodyweightKg: bodyweightKg, totalKg: totalKg);
  return _polyScaledPoints(
    bodyweightKg: bodyweightKg,
    totalKg: totalKg,
    model: _wilks2020Model(division),
  );
}

double _roundToDecimals(double value, int decimals) {
  final factor = math.pow(10, decimals).toDouble();
  return (value * factor).roundToDouble() / factor;
}

/// Per-lift relative-strength breakdown for meet-day coaching.
class StrengthPointsBreakdown {
  const StrengthPointsBreakdown({
    required this.totalKg,
    required this.totalPoints,
    this.squatKg,
    this.benchKg,
    this.deadliftKg,
    this.squatPoints,
    this.benchPoints,
    this.deadliftPoints,
  });

  /// Competition total used for scoring (sum of entered lifts, or explicit).
  final double totalKg;
  final double totalPoints;
  final double? squatKg;
  final double? benchKg;
  final double? deadliftKg;
  final double? squatPoints;
  final double? benchPoints;
  final double? deadliftPoints;

  bool get hasLiftBreakdown =>
      squatPoints != null || benchPoints != null || deadliftPoints != null;
}

/// Scores optional squat / bench / deadlift loads and a competition total.
///
/// When any lift is provided, [totalKg] defaults to the sum of entered lifts
/// (callers may still pass an explicit [totalKgOverride]). Per-lift points use
/// the same formula as the total (each lift scored as if it were the total).
StrengthPointsBreakdown calculateStrengthPointsBreakdown({
  required StrengthPointsFormula formula,
  required double bodyweightKg,
  required StrengthDivision division,
  double? squatKg,
  double? benchKg,
  double? deadliftKg,
  double? totalKgOverride,
}) {
  double? positiveOrNull(double? v) {
    if (v == null) return null;
    if (!v.isFinite || v <= 0) return null;
    return v;
  }

  final squat = positiveOrNull(squatKg);
  final bench = positiveOrNull(benchKg);
  final dead = positiveOrNull(deadliftKg);

  final liftSum = (squat ?? 0) + (bench ?? 0) + (dead ?? 0);
  final hasLifts = squat != null || bench != null || dead != null;
  final total = totalKgOverride ??
      (hasLifts ? liftSum : null);
  if (total == null) {
    throw ArgumentError.value(
      total,
      'totalKg',
      'total_out_of_range',
    );
  }

  final totalPoints = calculateStrengthPoints(
    formula: formula,
    bodyweightKg: bodyweightKg,
    totalKg: total,
    division: division,
  );

  double? pointsFor(double? lift) {
    if (lift == null) return null;
    return calculateStrengthPoints(
      formula: formula,
      bodyweightKg: bodyweightKg,
      totalKg: lift,
      division: division,
    );
  }

  return StrengthPointsBreakdown(
    totalKg: total,
    totalPoints: totalPoints,
    squatKg: squat,
    benchKg: bench,
    deadliftKg: dead,
    squatPoints: pointsFor(squat),
    benchPoints: pointsFor(bench),
    deadliftPoints: pointsFor(dead),
  );
}
