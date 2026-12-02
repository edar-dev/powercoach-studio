/// BMI / FFMI / Tanner–MacDougall-style body-composition estimates.
///
/// ## Formulas (v1+)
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
/// Prefer a measured / coach-entered body-fat %. When omitted, estimate paths:
///
/// - **Deurenberg** (1991, default): `BF% = 1.20·BMI + 0.23·age − 10.8·sex − 5.4`
///   (sex = 1 male, 0 female).
/// - **US Navy / DoD** circumference method (cm):
///   Male: `495/(1.0324 − 0.19077·log10(waist−neck) + 0.15456·log10(height)) − 450`
///   Female: `495/(1.29579 − 0.35004·log10(waist+hip−neck) + 0.22100·log10(height)) − 450`
/// - **Jackson–Pollock 3-site** + Siri: body density from sex-specific skinfolds
///   (mm) + age, then `BF% = 495/BD − 450`.
///
/// Estimates are labeled in the result and must not be presented as clinical
/// measurements.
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

import 'dart:math' as math;

import 'strength_points.dart' show StrengthDivision, kMinBodyweightKg, kMaxBodyweightKg;

export 'strength_points.dart' show StrengthDivision, kMinBodyweightKg, kMaxBodyweightKg;

/// Soft height bounds accepted by the calculator UI (cm).
const double kMinHeightCm = 120.0;
const double kMaxHeightCm = 230.0;

/// Soft body-fat bounds accepted by the calculator UI (%).
const double kMinBodyFatPercent = 1.0;
const double kMaxBodyFatPercent = 60.0;

/// Soft age bounds for estimate paths (years).
const double kMinBodyCompAgeYears = 16.0;
const double kMaxBodyCompAgeYears = 80.0;

/// Soft circumference bounds for Navy method (cm).
const double kMinCircumferenceCm = 20.0;
const double kMaxCircumferenceCm = 200.0;

/// Soft skinfold bounds for Jackson–Pollock (mm).
const double kMinSkinfoldMm = 1.0;
const double kMaxSkinfoldMm = 80.0;

/// How body-fat % was obtained for FFMI / band outputs.
enum BodyFatSource {
  /// Coach-entered / measured body-fat %.
  measured,

  /// Estimated via Deurenberg / Navy / Jackson–Pollock.
  estimated,
}

/// Body-fat estimation method selected in the UI.
enum BodyFatEstimationMethod {
  /// Coach-entered BF%.
  measured,

  /// Deurenberg BMI + age + sex (default when measured BF omitted).
  deurenberg,

  /// US Navy / DoD circumference method.
  navy,

  /// Jackson–Pollock 3-site skinfolds + Siri.
  jacksonPollock3,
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

/// Circumference inputs for the Navy method (cm).
class NavyCircumferenceInputs {
  const NavyCircumferenceInputs({
    required this.neckCm,
    required this.waistCm,
    this.hipCm,
  });

  final double neckCm;
  final double waistCm;

  /// Required for female; ignored for male.
  final double? hipCm;
}

/// Skinfold inputs for Jackson–Pollock 3-site (mm).
///
/// Male sites: chest, abdomen, thigh. Female sites: triceps, suprailiac, thigh.
class JacksonPollock3Inputs {
  const JacksonPollock3Inputs({
    required this.site1Mm,
    required this.site2Mm,
    required this.thighMm,
  });

  /// Male chest / female triceps.
  final double site1Mm;

  /// Male abdomen / female suprailiac.
  final double site2Mm;

  final double thighMm;

  double get sumMm => site1Mm + site2Mm + thighMm;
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
    required this.estimationMethod,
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
  final BodyFatEstimationMethod estimationMethod;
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

/// Validates Navy circumference inputs.
///
/// Codes: `circumference_out_of_range`, `hip_required`.
String? validateNavyCircumferenceInputs({
  required StrengthDivision division,
  required NavyCircumferenceInputs inputs,
}) {
  bool bad(double v) =>
      v < kMinCircumferenceCm || v > kMaxCircumferenceCm;
  if (bad(inputs.neckCm) || bad(inputs.waistCm)) {
    return 'circumference_out_of_range';
  }
  if (division == StrengthDivision.female) {
    final hip = inputs.hipCm;
    if (hip == null) return 'hip_required';
    if (bad(hip)) return 'circumference_out_of_range';
  }
  // Geometric constraint for log arguments.
  if (division == StrengthDivision.male) {
    if (inputs.waistCm - inputs.neckCm <= 0) {
      return 'circumference_out_of_range';
    }
  } else {
    final hip = inputs.hipCm!;
    if (inputs.waistCm + hip - inputs.neckCm <= 0) {
      return 'circumference_out_of_range';
    }
  }
  return null;
}

/// Validates Jackson–Pollock skinfold inputs (+ age).
///
/// Codes: `skinfold_out_of_range`, `age_out_of_range`.
String? validateJacksonPollock3Inputs({
  required JacksonPollock3Inputs inputs,
  required double ageYears,
}) {
  bool badFold(double v) => v < kMinSkinfoldMm || v > kMaxSkinfoldMm;
  if (badFold(inputs.site1Mm) ||
      badFold(inputs.site2Mm) ||
      badFold(inputs.thighMm)) {
    return 'skinfold_out_of_range';
  }
  if (ageYears < kMinBodyCompAgeYears || ageYears > kMaxBodyCompAgeYears) {
    return 'age_out_of_range';
  }
  return null;
}

/// Combined validation for the full calculator (legacy Deurenberg / measured).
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

/// US Navy / DoD circumference body-fat % (height + girths in cm).
double estimateBodyFatPercentNavy({
  required double heightCm,
  required StrengthDivision division,
  required NavyCircumferenceInputs inputs,
}) {
  final error = validateNavyCircumferenceInputs(
    division: division,
    inputs: inputs,
  );
  if (error != null) {
    throw ArgumentError.value(inputs, 'navyCircumferenceInputs', error);
  }
  final log10 = math.log(10);
  double log10Of(double v) => math.log(v) / log10;

  if (division == StrengthDivision.male) {
    final density = 1.0324 -
        0.19077 * log10Of(inputs.waistCm - inputs.neckCm) +
        0.15456 * log10Of(heightCm);
    return 495.0 / density - 450.0;
  }

  final hip = inputs.hipCm!;
  final density = 1.29579 -
      0.35004 * log10Of(inputs.waistCm + hip - inputs.neckCm) +
      0.22100 * log10Of(heightCm);
  return 495.0 / density - 450.0;
}

/// Jackson–Pollock 3-site body density → Siri BF%.
double estimateBodyFatPercentJacksonPollock3({
  required StrengthDivision division,
  required double ageYears,
  required JacksonPollock3Inputs inputs,
}) {
  final error = validateJacksonPollock3Inputs(
    inputs: inputs,
    ageYears: ageYears,
  );
  if (error != null) {
    throw ArgumentError.value(inputs, 'jacksonPollock3Inputs', error);
  }

  final sum = inputs.sumMm;
  final sumSq = sum * sum;
  final double bodyDensity;
  if (division == StrengthDivision.male) {
    // Chest, abdomen, thigh.
    bodyDensity = 1.10938 -
        (0.0008267 * sum) +
        (0.0000016 * sumSq) -
        (0.0002574 * ageYears);
  } else {
    // Triceps, suprailiac, thigh.
    bodyDensity = 1.0994921 -
        (0.0009929 * sum) +
        (0.0000023 * sumSq) -
        (0.0001392 * ageYears);
  }
  return 495.0 / bodyDensity - 450.0;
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

BodyCompositionResult _composeFromBodyFat({
  required double heightCm,
  required double bodyweightKg,
  required StrengthDivision division,
  required double bodyFatPercent,
  required BodyFatSource source,
  required BodyFatEstimationMethod method,
}) {
  if (bodyFatPercent < kMinBodyFatPercent ||
      bodyFatPercent > kMaxBodyFatPercent) {
    throw ArgumentError.value(
      bodyFatPercent,
      'bodyFatPercent',
      'body_fat_out_of_range',
    );
  }

  final heightM = heightCm / 100.0;
  final bmi = bodyweightKg / (heightM * heightM);
  final ffm = bodyweightKg * (1.0 - bodyFatPercent / 100.0);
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
    bodyFatPercent: bodyFatPercent,
    bodyFatSource: source,
    estimationMethod: method,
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

/// Full BMI + FFMI + Tanner–MacDougall-style band estimate.
///
/// Provide [bodyFatPercent] when known. Otherwise provide [ageYears] to use the
/// Deurenberg estimate path. Throws [ArgumentError] with a stable code message
/// when inputs fail validation.
///
/// Prefer [calculateBodyCompositionForMethod] when selecting Navy / JP3.
BodyCompositionResult calculateBodyComposition({
  required double heightCm,
  required double bodyweightKg,
  required StrengthDivision division,
  double? bodyFatPercent,
  double? ageYears,
}) {
  if (bodyFatPercent != null) {
    return calculateBodyCompositionForMethod(
      heightCm: heightCm,
      bodyweightKg: bodyweightKg,
      division: division,
      method: BodyFatEstimationMethod.measured,
      bodyFatPercent: bodyFatPercent,
    );
  }
  return calculateBodyCompositionForMethod(
    heightCm: heightCm,
    bodyweightKg: bodyweightKg,
    division: division,
    method: BodyFatEstimationMethod.deurenberg,
    ageYears: ageYears,
  );
}

/// Full estimate with an explicit [BodyFatEstimationMethod].
BodyCompositionResult calculateBodyCompositionForMethod({
  required double heightCm,
  required double bodyweightKg,
  required StrengthDivision division,
  required BodyFatEstimationMethod method,
  double? bodyFatPercent,
  double? ageYears,
  NavyCircumferenceInputs? navy,
  JacksonPollock3Inputs? jacksonPollock3,
}) {
  final sizeError = validateBodyCompositionSizeInputs(
    heightCm: heightCm,
    bodyweightKg: bodyweightKg,
  );
  if (sizeError != null) {
    throw ArgumentError.value(
      (heightCm, bodyweightKg),
      'bodyCompositionSizeInputs',
      sizeError,
    );
  }

  switch (method) {
    case BodyFatEstimationMethod.measured:
      final leanError = validateBodyCompositionLeanInputs(
        bodyFatPercent: bodyFatPercent,
        requireLeanInputs: true,
      );
      if (leanError != null) {
        throw ArgumentError.value(
          bodyFatPercent,
          'bodyFatPercent',
          leanError,
        );
      }
      return _composeFromBodyFat(
        heightCm: heightCm,
        bodyweightKg: bodyweightKg,
        division: division,
        bodyFatPercent: bodyFatPercent!,
        source: BodyFatSource.measured,
        method: BodyFatEstimationMethod.measured,
      );

    case BodyFatEstimationMethod.deurenberg:
      final leanError = validateBodyCompositionLeanInputs(
        ageYears: ageYears,
        requireLeanInputs: true,
      );
      if (leanError != null) {
        throw ArgumentError.value(
          ageYears,
          'ageYears',
          leanError,
        );
      }
      final bmi = calculateBmi(
        heightCm: heightCm,
        bodyweightKg: bodyweightKg,
      );
      final estimated = estimateBodyFatPercentDeurenberg(
        bmi: bmi,
        ageYears: ageYears!,
        division: division,
      );
      return _composeFromBodyFat(
        heightCm: heightCm,
        bodyweightKg: bodyweightKg,
        division: division,
        bodyFatPercent: estimated,
        source: BodyFatSource.estimated,
        method: BodyFatEstimationMethod.deurenberg,
      );

    case BodyFatEstimationMethod.navy:
      if (navy == null) {
        throw ArgumentError.value(
          navy,
          'navy',
          'circumference_out_of_range',
        );
      }
      final estimated = estimateBodyFatPercentNavy(
        heightCm: heightCm,
        division: division,
        inputs: navy,
      );
      return _composeFromBodyFat(
        heightCm: heightCm,
        bodyweightKg: bodyweightKg,
        division: division,
        bodyFatPercent: estimated,
        source: BodyFatSource.estimated,
        method: BodyFatEstimationMethod.navy,
      );

    case BodyFatEstimationMethod.jacksonPollock3:
      if (jacksonPollock3 == null || ageYears == null) {
        throw ArgumentError.value(
          (jacksonPollock3, ageYears),
          'jacksonPollock3Inputs',
          ageYears == null ? 'age_out_of_range' : 'skinfold_out_of_range',
        );
      }
      final estimated = estimateBodyFatPercentJacksonPollock3(
        division: division,
        ageYears: ageYears,
        inputs: jacksonPollock3,
      );
      return _composeFromBodyFat(
        heightCm: heightCm,
        bodyweightKg: bodyweightKg,
        division: division,
        bodyFatPercent: estimated,
        source: BodyFatSource.estimated,
        method: BodyFatEstimationMethod.jacksonPollock3,
      );
  }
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
