import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/points_compare.dart';
import 'package:powercoach_studio/features/coach_tools/domain/strength_points.dart';

void main() {
  group('validatePointsCompareAthlete', () {
    test('returns null for valid inputs', () {
      expect(
        validatePointsCompareAthlete(bodyweightKg: 90, totalKg: 600),
        isNull,
      );
    });

    test('flags bodyweight out of range', () {
      expect(
        validatePointsCompareAthlete(bodyweightKg: 10, totalKg: 600),
        'bodyweight_out_of_range',
      );
    });

    test('flags total out of range', () {
      expect(
        validatePointsCompareAthlete(bodyweightKg: 90, totalKg: 0),
        'total_out_of_range',
      );
    });
  });

  group('compareStrengthPoints', () {
    test('scores one athlete across default formulas', () {
      final result = compareStrengthPoints(
        athleteA: const PointsCompareAthlete(
          bodyweightKg: 100,
          totalKg: 700,
          division: StrengthDivision.male,
        ),
      );

      expect(result.hasAthleteB, isFalse);
      expect(result.rows, hasLength(kPointsCompareFormulas.length));
      expect(
        kPointsCompareFormulas,
        containsAll(<StrengthPointsFormula>[
          StrengthPointsFormula.ipfGl,
          StrengthPointsFormula.dots,
          StrengthPointsFormula.wilksClassic,
          StrengthPointsFormula.wilks2020,
        ]),
      );
      expect(result.rows.map((r) => r.formula).toList(), kPointsCompareFormulas);
      expect(result.rows.first.formula, StrengthPointsFormula.ipfGl);
      expect(result.rows.first.pointsB, isNull);
      expect(result.rows.first.delta, isNull);

      final ipf = calculateIpfGlPoints(
        bodyweightKg: 100,
        totalKg: 700,
        division: StrengthDivision.male,
      );
      expect(result.rows.first.pointsA, closeTo(ipf, 1e-6));

      final wilksClassicRow = result.rows.firstWhere(
        (r) => r.formula == StrengthPointsFormula.wilksClassic,
      );
      final wilks2020Row = result.rows.firstWhere(
        (r) => r.formula == StrengthPointsFormula.wilks2020,
      );
      expect(
        wilksClassicRow.pointsA,
        closeTo(
          calculateWilksPoints(
            bodyweightKg: 100,
            totalKg: 700,
            division: StrengthDivision.male,
          ),
          1e-9,
        ),
      );
      expect(
        wilks2020Row.pointsA,
        closeTo(
          calculateWilks2020Points(
            bodyweightKg: 100,
            totalKg: 700,
            division: StrengthDivision.male,
          ),
          1e-9,
        ),
      );
      // Different scales — classic (~500) vs 2020 (~600) must diverge.
      expect(wilksClassicRow.pointsA, isNot(closeTo(wilks2020Row.pointsA, 1.0)));
    });

    test('computes delta as A minus B', () {
      final result = compareStrengthPoints(
        athleteA: const PointsCompareAthlete(
          bodyweightKg: 90,
          totalKg: 650,
          division: StrengthDivision.male,
        ),
        athleteB: const PointsCompareAthlete(
          bodyweightKg: 90,
          totalKg: 600,
          division: StrengthDivision.male,
        ),
      );

      expect(result.hasAthleteB, isTrue);
      for (final row in result.rows) {
        expect(row.pointsB, isNotNull);
        expect(row.delta, closeTo(row.pointsA - row.pointsB!, 1e-9));
        expect(row.delta! > 0, isTrue);
      }
    });

    test('rejects invalid athlete A', () {
      expect(
        () => compareStrengthPoints(
          athleteA: const PointsCompareAthlete(
            bodyweightKg: 0,
            totalKg: 500,
            division: StrengthDivision.male,
          ),
        ),
        throwsArgumentError,
      );
    });
  });
}
