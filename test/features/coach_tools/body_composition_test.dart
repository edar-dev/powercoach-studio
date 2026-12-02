import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/body_composition.dart';

void main() {
  group('validateBodyCompositionInputs', () {
    test('accepts valid height and weight', () {
      expect(
        validateBodyCompositionSizeInputs(
          heightCm: 178,
          bodyweightKg: 80,
        ),
        isNull,
      );
    });

    test('flags out-of-range size inputs', () {
      expect(
        validateBodyCompositionSizeInputs(
          heightCm: 100,
          bodyweightKg: 80,
        ),
        'height_out_of_range',
      );
      expect(
        validateBodyCompositionSizeInputs(
          heightCm: 178,
          bodyweightKg: 10,
        ),
        'bodyweight_out_of_range',
      );
    });

    test('flags lean input ranges and requireLeanInputs', () {
      expect(
        validateBodyCompositionLeanInputs(
          bodyFatPercent: 0.5,
          requireLeanInputs: false,
        ),
        'body_fat_out_of_range',
      );
      expect(
        validateBodyCompositionLeanInputs(
          ageYears: 90,
          requireLeanInputs: false,
        ),
        'age_out_of_range',
      );
      expect(
        validateBodyCompositionLeanInputs(
          requireLeanInputs: true,
        ),
        'body_fat_or_age_required',
      );
      expect(
        validateBodyCompositionLeanInputs(
          bodyFatPercent: 15,
          requireLeanInputs: true,
        ),
        isNull,
      );
      // Measured BF% wins — out-of-range age is ignored.
      expect(
        validateBodyCompositionLeanInputs(
          bodyFatPercent: 15,
          ageYears: 90,
          requireLeanInputs: true,
        ),
        isNull,
      );
    });
  });

  group('calculateBmi / classifyBmi', () {
    test('computes BMI and categories', () {
      final bmi = calculateBmi(heightCm: 180, bodyweightKg: 81);
      expect(bmi, closeTo(25.0, 0.01));
      expect(classifyBmi(18.0), BmiCategory.underweight);
      expect(classifyBmi(22.0), BmiCategory.normal);
      expect(classifyBmi(27.0), BmiCategory.overweight);
      expect(classifyBmi(32.0), BmiCategory.obese);
    });

    test('throws on invalid size', () {
      expect(
        () => calculateBmi(heightCm: 50, bodyweightKg: 80),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('calculateBodyComposition', () {
    test('measured body fat yields FFMI and normalized FFMI', () {
      // 80 kg @ 15% BF, 175 cm → FFM 68; FFMI ≈ 22.204; norm ≈ 22.509
      final result = calculateBodyComposition(
        heightCm: 175,
        bodyweightKg: 80,
        division: StrengthDivision.male,
        bodyFatPercent: 15,
      );

      expect(result.bmi, closeTo(26.122, 0.01));
      expect(result.bodyFatSource, BodyFatSource.measured);
      expect(result.estimationMethod, BodyFatEstimationMethod.measured);
      expect(result.fatFreeMassKg, closeTo(68.0, 0.01));
      expect(result.fatMassKg, closeTo(12.0, 0.01));
      expect(result.ffmi, closeTo(22.204, 0.01));
      expect(result.normalizedFfmi, closeTo(22.509, 0.01));
      expect(result.fmi, closeTo(result.bmi - result.ffmi, 0.001));
      expect(result.ffmiBand, FfmiBand.athletic);
    });

    test('Deurenberg estimate path when BF% omitted', () {
      final result = calculateBodyComposition(
        heightCm: 180,
        bodyweightKg: 80,
        division: StrengthDivision.male,
        ageYears: 30,
      );

      expect(result.bodyFatSource, BodyFatSource.estimated);
      expect(result.estimationMethod, BodyFatEstimationMethod.deurenberg);
      // BMI ≈ 24.691 → BF% ≈ 1.20*24.691 + 0.23*30 - 10.8 - 5.4 ≈ 20.330
      expect(result.bodyFatPercent, closeTo(20.330, 0.05));
      expect(result.ffmi, greaterThan(15));
      expect(result.normalizedFfmi, closeTo(result.ffmi, 0.01));
    });

    test('Navy male circumference estimate feeds FFMI pipeline', () {
      // Known-ish midrange male: 180 cm, neck 38, waist 85 → BF roughly teens–20s.
      final bf = estimateBodyFatPercentNavy(
        heightCm: 180,
        division: StrengthDivision.male,
        inputs: const NavyCircumferenceInputs(neckCm: 38, waistCm: 85),
      );
      expect(bf, greaterThan(5));
      expect(bf, lessThan(35));

      final result = calculateBodyCompositionForMethod(
        heightCm: 180,
        bodyweightKg: 80,
        division: StrengthDivision.male,
        method: BodyFatEstimationMethod.navy,
        navy: const NavyCircumferenceInputs(neckCm: 38, waistCm: 85),
      );
      expect(result.estimationMethod, BodyFatEstimationMethod.navy);
      expect(result.bodyFatSource, BodyFatSource.estimated);
      expect(result.bodyFatPercent, closeTo(bf, 0.001));
      expect(result.ffmi, greaterThan(15));
    });

    test('Jackson-Pollock 3-site male estimate feeds FFMI pipeline', () {
      final bf = estimateBodyFatPercentJacksonPollock3(
        division: StrengthDivision.male,
        ageYears: 30,
        inputs: const JacksonPollock3Inputs(
          site1Mm: 10,
          site2Mm: 20,
          thighMm: 15,
        ),
      );
      expect(bf, greaterThan(5));
      expect(bf, lessThan(30));

      final result = calculateBodyCompositionForMethod(
        heightCm: 180,
        bodyweightKg: 80,
        division: StrengthDivision.male,
        method: BodyFatEstimationMethod.jacksonPollock3,
        ageYears: 30,
        jacksonPollock3: const JacksonPollock3Inputs(
          site1Mm: 10,
          site2Mm: 20,
          thighMm: 15,
        ),
      );
      expect(result.estimationMethod, BodyFatEstimationMethod.jacksonPollock3);
      expect(result.bodyFatPercent, closeTo(bf, 0.001));
    });

    test('female band thresholds differ', () {
      final result = calculateBodyComposition(
        heightCm: 165,
        bodyweightKg: 60,
        division: StrengthDivision.female,
        bodyFatPercent: 22,
      );
      expect(result.ffmiBand, isNot(FfmiBand.uncommon));
      expect(
        classifyNormalizedFfmiBand(
          normalizedFfmi: 22.5,
          division: StrengthDivision.female,
        ),
        FfmiBand.uncommon,
      );
      expect(
        classifyNormalizedFfmiBand(
          normalizedFfmi: 22.5,
          division: StrengthDivision.male,
        ),
        FfmiBand.athletic,
      );
    });

    test('requires body fat or age for full result', () {
      expect(
        () => calculateBodyComposition(
          heightCm: 178,
          bodyweightKg: 80,
          division: StrengthDivision.male,
        ),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            'body_fat_or_age_required',
          ),
        ),
      );
    });
  });

  group('calculateBodyCompositionBmiOnly', () {
    test('returns BMI without lean metrics', () {
      final result = calculateBodyCompositionBmiOnly(
        heightCm: 170,
        bodyweightKg: 65,
        division: StrengthDivision.female,
      );
      expect(result.bmi, closeTo(22.491, 0.01));
      expect(result.bmiCategory, BmiCategory.normal);
    });
  });

  group('formatBodyCompositionNumber', () {
    test('trims trailing zeros', () {
      expect(formatBodyCompositionNumber(22.0), '22');
      expect(formatBodyCompositionNumber(22.50), '22.5');
      expect(formatBodyCompositionNumber(22.54, maxDecimals: 2), '22.54');
    });
  });
}
