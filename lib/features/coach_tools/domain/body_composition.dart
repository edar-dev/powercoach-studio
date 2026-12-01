/// BMI / FFMI / Tanner–MacDougall-style body-composition estimates.
///
/// ## Formulas (v1)
///
/// - **BMI** = bodyweightKg / heightM²
/// - **Fat-free mass (FFM)** = bodyweightKg × (1 − bodyFatPercent / 100)
/// - **Fat mass** = bodyweightKg − FFM
/// - **FFMI** = FFM / heightM²
/// - **Normalized FFMI** (Kouri et al. height adjustment to 1.8 m) =
///   FFMI + 6.1 × (1.8 − heightM)
/// - **FMI** = fatMassKg / heightM² (equivalently BMI − FFMI)
///
/// ### Body-fat % source
///
/// Prefer a measured / coach-entered body-fat %. When omitted, an optional
/// **estimate path** uses the adult Deurenberg et al. (1991) BMI + age + sex
/// equation:
///
/// `BF% = 1.20·BMI + 0.23·age − 10.8·sex − 5.4`
/// (sex = 1 male, 0 female). Estimates are labeled in the result and must not
/// be presented as clinical measurements.
///
/// ### Tanner–MacDougall-style band
///
/// Product name for a **conservative coaching band** on normalized FFMI
/// (sex-aware). These are rough heuristic labels for gym coaching context —
/// **not** a medical diagnosis, lab method, or claim of natural limits.
///
/// Soft bounds match other coach tools (bodyweight 20–400 kg) plus height and
/// body-fat / age ranges suitable for adult calculator UI.
library;

import 'strength_points.dart' show StrengthDivision, kMinBodyweightKg, kMaxBodyweightKg;

export 'strength_points.dart' show StrengthDivision, kMinBodyweightKg, kMaxBodyweightKg;

/// Soft height bounds accepted by the calculator UI (cm).
const double kMinHeightCm = 120.0;
const double kMaxHeightCm = 230.0;

/// Soft body-fat bounds accepted by the calculator UI (%).
const double kMinBodyFatPercent = 1.0;
const double kMaxBodyFatPercent = 60.0;

/// Soft age bounds for the Deurenberg estimate path (years).
const double kMinBodyCompAgeYears = 16.0;
const double kMaxBodyCompAgeYears = 80.0;

/// How body-fat % was obtained for FFMI / band outputs.
enum BodyFatSource {
  /// Coach-entered / measured body-fat %.
  measured,

  /// Deurenberg BMI + age + sex estimate.
  estimated,
}

/// Rough WHO-style adult BMI category labels (coaching shorthand only).
enum BmiCategory {
  underweight,
  normal,
  overweight,
  obese,
}

/// Conservative normalized-FFMI coaching bands (Tanner–MacDougall-style).
enum FfmiBand {
  belowAverage,
  average,
  aboveAverage,
  athletic,
  advanced,
  uncommon,
}

/// Computed body-composition estimates.
class BodyCompositionResult {
  const BodyCompositionResult({
    required this.heightCm,
    required this.bodyweightKg,
    required this.division,
    required this.bmi,
    required this.bmiCategory,
    required this.bodyFatPercent,
    required this.bodyFatSource,
    required this.fatFreeMassKg,
    required this.fatMassKg,
    required this.ffmi,
    required this.normalizedFfmi,
    required this.fmi,
    required this.ffmiBand,
  });

  final double heightCm;
  final double bodyweightKg;
  final StrengthDivision division;
  final double bmi;
  final BmiCategory bmiCategory;
  final double bodyFatPercent;
  final BodyFatSource bodyFatSource;
  final double fatFreeMassKg;
  final double fatMassKg;
  final double ffmi;
  final double normalizedFfmi;
  final double fmi;
  final FfmiBand ffmiBand;
}

/// BMI-only result when body-fat % (and estimate age) are unavailable.
class BodyCompositionBmiOnlyResult {
  const BodyCompositionBmiOnlyResult({
    required this.heightCm,
    required this.bodyweightKg,
    required this.division,
    required this.bmi,
    required this.bmiCategory,
  });

  final double heightCm;
  final double bodyweightKg;
  final StrengthDivision division;
  final double bmi;
  final BmiCategory bmiCategory;
}

/// Validates height / weight inputs shared by BMI and full estimates.
///
/// Codes: `height_out_of_range`, `bodyweight_out_of_range`.
String? validateBodyCompositionSizeInputs({
  required double heightCm,
  required double bodyweightKg,
}) {
  if (heightCm < kMinHeightCm || heightCm > kMaxHeightCm) {
    return 'height_out_of_range';
  }
  if (bodyweightKg < kMinBodyweightKg || bodyweightKg > kMaxBodyweightKg) {
    return 'bodyweight_out_of_range';
  }
  return null;
}

/// Validates optional body-fat % and age for the estimate path.
///
/// When [bodyFatPercent] is provided it is the lean source and [ageYears] is
/// ignored (no age range check). Age is validated only for the Deurenberg
/// estimate path (BF% omitted).
///
/// Codes: `body_fat_out_of_range`, `age_out_of_range`,
/// `body_fat_or_age_required`.
String? validateBodyCompositionLeanInputs({
  double? bodyFatPercent,
  double? ageYears,
  required bool requireLeanInputs,
}) {
  if (bodyFatPercent != null) {
    if (bodyFatPercent < kMinBodyFatPercent ||
        bodyFatPercent > kMaxBodyFatPercent) {
      return 'body_fat_out_of_range';
    }
    return null;
  }
  if (ageYears != null) {
    if (ageYears < kMinBodyCompAgeYears || ageYears > kMaxBodyCompAgeYears) {
      return 'age_out_of_range';
    }
  }
  if (requireLeanInputs && ageYears == null) {
    return 'body_fat_or_age_required';
  }
  return null;
}

/// Combined validation for the full calculator.
String? validateBodyCompositionInputs({
  required double heightCm,
  required double bodyweightKg,
  double? bodyFatPercent,
  double? ageYears,
  bool requireLeanInputs = false,
}) {
  final size = validateBodyCompositionSizeInputs(
    heightCm: heightCm,
    bodyweightKg: bodyweightKg,
  );
  if (size != null) return size;
  return validateBodyCompositionLeanInputs(
    bodyFatPercent: bodyFatPercent,
    ageYears: ageYears,
    requireLeanInputs: requireLeanInputs,
  );
}

/// Adult BMI category from a BMI value (WHO adult cut-points, coaching labels).
BmiCategory classifyBmi(double bmi) {
  if (bmi < 18.5) return BmiCategory.underweight;
  if (bmi < 25.0) return BmiCategory.normal;
  if (bmi < 30.0) return BmiCategory.overweight;
  return BmiCategory.obese;
}

/// Conservative sex-aware band on **normalized** FFMI.
FfmiBand classifyNormalizedFfmiBand({
  required double normalizedFfmi,
  required StrengthDivision division,
}) {
  switch (division) {
    case StrengthDivision.male:
      if (normalizedFfmi < 18.0) return FfmiBand.belowAverage;
      if (normalizedFfmi < 20.0) return FfmiBand.average;
      if (normalizedFfmi < 22.0) return FfmiBand.aboveAverage;
      if (normalizedFfmi < 23.0) return FfmiBand.athletic;
      if (normalizedFfmi < 25.0) return FfmiBand.advanced;
      return FfmiBand.uncommon;
    case StrengthDivision.female:
      if (normalizedFfmi < 15.0) return FfmiBand.belowAverage;
      if (normalizedFfmi < 17.0) return FfmiBand.average;
      if (normalizedFfmi < 18.0) return FfmiBand.aboveAverage;
      if (normalizedFfmi < 20.0) return FfmiBand.athletic;
      if (normalizedFfmi < 22.0) return FfmiBand.advanced;
      return FfmiBand.uncommon;
  }
}

/// Deurenberg et al. (1991) adult body-fat % estimate from BMI, age, and sex.
double estimateBodyFatPercentDeurenberg({
  required double bmi,
  required double ageYears,
  required StrengthDivision division,
}) {
  final sex = division == StrengthDivision.male ? 1.0 : 0.0;
  return 1.20 * bmi + 0.23 * ageYears - 10.8 * sex - 5.4;
}

/// BMI from metric height (cm) and bodyweight (kg).
double calculateBmi({
  required double heightCm,
  required double bodyweightKg,
}) {
  final error = validateBodyCompositionSizeInputs(
    heightCm: heightCm,
    bodyweightKg: bodyweightKg,
  );
  if (error != null) {
    throw ArgumentError.value(
      (heightCm, bodyweightKg),
      'bodyCompositionSizeInputs',
      error,
    );
  }
  final heightM = heightCm / 100.0;
  return bodyweightKg / (heightM * heightM);
}

/// BMI-only estimate (no lean-mass outputs).
BodyCompositionBmiOnlyResult calculateBodyCompositionBmiOnly({
  required double heightCm,
  required double bodyweightKg,
  required StrengthDivision division,
}) {
  final bmi = calculateBmi(heightCm: heightCm, bodyweightKg: bodyweightKg);
  return BodyCompositionBmiOnlyResult(
    heightCm: heightCm,
    bodyweightKg: bodyweightKg,
    division: division,
    bmi: bmi,
    bmiCategory: classifyBmi(bmi),
  );
}

/// Full BMI + FFMI + Tanner–MacDougall-style band estimate.
///
/// Provide [bodyFatPercent] when known. Otherwise provide [ageYears] to use the
/// Deurenberg estimate path. Throws [ArgumentError] with a stable code message
/// when inputs fail validation.
BodyCompositionResult calculateBodyComposition({
  required double heightCm,
  required double bodyweightKg,
  required StrengthDivision division,
  double? bodyFatPercent,
  double? ageYears,
}) {
  final error = validateBodyCompositionInputs(
    heightCm: heightCm,
    bodyweightKg: bodyweightKg,
    bodyFatPercent: bodyFatPercent,
    ageYears: ageYears,
    requireLeanInputs: true,
  );
  if (error != null) {
    throw ArgumentError.value(
      (heightCm, bodyweightKg, bodyFatPercent, ageYears, division),
      'bodyCompositionInputs',
      error,
    );
  }

  final heightM = heightCm / 100.0;
  final bmi = bodyweightKg / (heightM * heightM);

  late final double resolvedBf;
  late final BodyFatSource source;
  if (bodyFatPercent != null) {
    resolvedBf = bodyFatPercent;
    source = BodyFatSource.measured;
  } else {
    resolvedBf = estimateBodyFatPercentDeurenberg(
      bmi: bmi,
      ageYears: ageYears!,
      division: division,
    );
    source = BodyFatSource.estimated;
    if (resolvedBf < kMinBodyFatPercent || resolvedBf > kMaxBodyFatPercent) {
      throw ArgumentError.value(
        resolvedBf,
        'estimatedBodyFatPercent',
        'body_fat_out_of_range',
      );
    }
  }

  final ffm = bodyweightKg * (1.0 - resolvedBf / 100.0);
  final fatMass = bodyweightKg - ffm;
  final ffmi = ffm / (heightM * heightM);
  final normalizedFfmi = ffmi + 6.1 * (1.8 - heightM);
  final fmi = fatMass / (heightM * heightM);

  return BodyCompositionResult(
    heightCm: heightCm,
    bodyweightKg: bodyweightKg,
    division: division,
    bmi: bmi,
    bmiCategory: classifyBmi(bmi),
    bodyFatPercent: resolvedBf,
    bodyFatSource: source,
    fatFreeMassKg: ffm,
    fatMassKg: fatMass,
    ffmi: ffmi,
    normalizedFfmi: normalizedFfmi,
    fmi: fmi,
    ffmiBand: classifyNormalizedFfmiBand(
      normalizedFfmi: normalizedFfmi,
      division: division,
    ),
  );
}

/// Formats a display-friendly number (trim trailing zeros).
String formatBodyCompositionNumber(double value, {int maxDecimals = 1}) {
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
