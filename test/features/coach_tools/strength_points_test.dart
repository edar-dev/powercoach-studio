import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/strength_points.dart';

void main() {
  group('validateStrengthPointsInputs', () {
    test('returns null for valid inputs', () {
      expect(
        validateStrengthPointsInputs(bodyweightKg: 90, totalKg: 600),
        isNull,
      );
    });

    test('flags bodyweight out of range', () {
      expect(
        validateStrengthPointsInputs(bodyweightKg: 10, totalKg: 600),
        'bodyweight_out_of_range',
      );
      expect(
        validateStrengthPointsInputs(bodyweightKg: 500, totalKg: 600),
        'bodyweight_out_of_range',
      );
    });

    test('flags non-positive total', () {
      expect(
        validateStrengthPointsInputs(bodyweightKg: 90, totalKg: 0),
        'total_out_of_range',
      );
    });
  });

  group('calculateIpfGlPoints (classic PL, May 2020)', () {
    test('male 100 kg / 700 kg total', () {
      // coeff = round(100 / (1199.72839 − 1025.18162·e^(−0.00921·100)), 6)
      // → 0.126329; points = round(700 × 0.126329, 6) = 88.4303
      expect(
        calculateIpfGlPoints(
          bodyweightKg: 100,
          totalKg: 700,
          division: StrengthDivision.male,
        ),
        closeTo(88.4303, 1e-9),
      );
    });

    test('female 63 kg / 400 kg total', () {
      expect(
        calculateIpfGlPoints(
          bodyweightKg: 63,
          totalKg: 400,
          division: StrengthDivision.female,
        ),
        closeTo(87.5132, 1e-9),
      );
    });

    test('rejects invalid inputs', () {
      expect(
        () => calculateIpfGlPoints(
          bodyweightKg: 0,
          totalKg: 700,
          division: StrengthDivision.male,
        ),
        throwsArgumentError,
      );
    });
  });

  group('calculateDotsPoints', () {
    test('male 100 kg / 700 kg total', () {
      expect(
        calculateDotsPoints(
          bodyweightKg: 100,
          totalKg: 700,
          division: StrengthDivision.male,
        ),
        closeTo(430.8610351917, 1e-9),
      );
    });

    test('female 63 kg / 400 kg total', () {
      expect(
        calculateDotsPoints(
          bodyweightKg: 63,
          totalKg: 400,
          division: StrengthDivision.female,
        ),
        closeTo(430.2059831222, 1e-9),
      );
    });

    test('clamps male bodyweight above 210 kg', () {
      final at220 = calculateDotsPoints(
        bodyweightKg: 220,
        totalKg: 800,
        division: StrengthDivision.male,
      );
      final at210 = calculateDotsPoints(
        bodyweightKg: 210,
        totalKg: 800,
        division: StrengthDivision.male,
      );
      expect(at220, closeTo(at210, 1e-12));
      expect(at220, closeTo(396.4965294306, 1e-9));
    });
  });

  group('calculateWilksPoints (classic, not 2020)', () {
    test('male 100 kg / 700 kg total', () {
      expect(
        calculateWilksPoints(
          bodyweightKg: 100,
          totalKg: 700,
          division: StrengthDivision.male,
        ),
        closeTo(426.0123503347, 1e-9),
      );
    });

    test('female 63 kg / 400 kg total', () {
      expect(
        calculateWilksPoints(
          bodyweightKg: 63,
          totalKg: 400,
          division: StrengthDivision.female,
        ),
        closeTo(429.5829742857, 1e-9),
      );
    });

    test('clamps male bodyweight above 201.9 kg', () {
      final at220 = calculateWilksPoints(
        bodyweightKg: 220,
        totalKg: 800,
        division: StrengthDivision.male,
      );
      final atClamp = calculateWilksPoints(
        bodyweightKg: 201.9,
        totalKg: 800,
        division: StrengthDivision.male,
      );
      expect(at220, closeTo(atClamp, 1e-12));
    });
  });

  group('calculateWilks2020Points (Formula 2, 600 scale)', () {
    test('male 100 kg / 700 kg total', () {
      expect(
        calculateWilks2020Points(
          bodyweightKg: 100,
          totalKg: 700,
          division: StrengthDivision.male,
        ),
        closeTo(510.5533897381, 1e-9),
      );
    });

    test('male 90 kg / 600 kg total (~460.20 reference)', () {
      expect(
        calculateWilks2020Points(
          bodyweightKg: 90,
          totalKg: 600,
          division: StrengthDivision.male,
        ),
        closeTo(460.1976374666, 1e-9),
      );
    });

    test('female 63 kg / 400 kg total', () {
      expect(
        calculateWilks2020Points(
          bodyweightKg: 63,
          totalKg: 400,
          division: StrengthDivision.female,
        ),
        closeTo(511.4488950512, 1e-9),
      );
    });

    test('clamps male bodyweight above 200.95 kg', () {
      final at220 = calculateWilks2020Points(
        bodyweightKg: 220,
        totalKg: 800,
        division: StrengthDivision.male,
      );
      final atClamp = calculateWilks2020Points(
        bodyweightKg: 200.95,
        totalKg: 800,
        division: StrengthDivision.male,
      );
      expect(at220, closeTo(atClamp, 1e-12));
    });

    test('dispatch via calculateStrengthPoints', () {
      expect(
        calculateStrengthPoints(
          formula: StrengthPointsFormula.wilks2020,
          bodyweightKg: 100,
          totalKg: 700,
          division: StrengthDivision.male,
        ),
        closeTo(
          calculateWilks2020Points(
            bodyweightKg: 100,
            totalKg: 700,
            division: StrengthDivision.male,
          ),
          1e-12,
        ),
      );
    });
  });

  group('calculateStrengthPointsBreakdown', () {
    test('sums lifts into total and scores per-lift points', () {
      final breakdown = calculateStrengthPointsBreakdown(
        formula: StrengthPointsFormula.ipfGl,
        bodyweightKg: 100,
        division: StrengthDivision.male,
        squatKg: 250,
        benchKg: 150,
        deadliftKg: 300,
      );

      expect(breakdown.totalKg, 700);
      expect(breakdown.hasLiftBreakdown, isTrue);
      expect(
        breakdown.totalPoints,
        closeTo(
          calculateIpfGlPoints(
            bodyweightKg: 100,
            totalKg: 700,
            division: StrengthDivision.male,
          ),
          1e-12,
        ),
      );
      expect(
        breakdown.squatPoints,
        closeTo(
          calculateIpfGlPoints(
            bodyweightKg: 100,
            totalKg: 250,
            division: StrengthDivision.male,
          ),
          1e-12,
        ),
      );
      expect(breakdown.benchPoints, isNotNull);
      expect(breakdown.deadliftPoints, isNotNull);
    });

    test('keeps explicit total when lifts omitted', () {
      final breakdown = calculateStrengthPointsBreakdown(
        formula: StrengthPointsFormula.dots,
        bodyweightKg: 90,
        division: StrengthDivision.male,
        totalKgOverride: 600,
      );
      expect(breakdown.totalKg, 600);
      expect(breakdown.hasLiftBreakdown, isFalse);
      expect(
        breakdown.totalPoints,
        closeTo(
          calculateDotsPoints(
            bodyweightKg: 90,
            totalKg: 600,
            division: StrengthDivision.male,
          ),
          1e-12,
        ),
      );
    });
  });
}
