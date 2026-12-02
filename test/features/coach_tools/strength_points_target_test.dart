import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/strength_points.dart';

void main() {
  group('requiredTotalForTargetPoints', () {
    test('inverts male DOTS at 100 kg BW', () {
      const bw = 100.0;
      const total = 700.0;
      final target = calculateDotsPoints(
        bodyweightKg: bw,
        totalKg: total,
        division: StrengthDivision.male,
      );
      final required = requiredTotalForTargetPoints(
        bodyweightKg: bw,
        targetPoints: target,
        division: StrengthDivision.male,
        formula: StrengthPointsFormula.dots,
      );
      expect(required, closeTo(total, 1e-6));
    });

    test('inverts female IPF GL at 63 kg BW', () {
      const bw = 63.0;
      const total = 400.0;
      final target = calculateIpfGlPoints(
        bodyweightKg: bw,
        totalKg: total,
        division: StrengthDivision.female,
      );
      final required = requiredTotalForTargetPoints(
        bodyweightKg: bw,
        targetPoints: target,
        division: StrengthDivision.female,
        formula: StrengthPointsFormula.ipfGl,
      );
      expect(required, closeTo(total, 1e-4));
    });

    test('inverts male Wilks 2020 at 100 kg BW', () {
      const bw = 100.0;
      const total = 700.0;
      final target = calculateWilks2020Points(
        bodyweightKg: bw,
        totalKg: total,
        division: StrengthDivision.male,
      );
      final required = requiredTotalForTargetPoints(
        bodyweightKg: bw,
        targetPoints: target,
        division: StrengthDivision.male,
        formula: StrengthPointsFormula.wilks2020,
      );
      expect(required, closeTo(total, 1e-6));
    });

    test('inverts male classic Wilks at 100 kg BW', () {
      const bw = 100.0;
      const total = 700.0;
      final target = calculateWilksPoints(
        bodyweightKg: bw,
        totalKg: total,
        division: StrengthDivision.male,
      );
      final required = requiredTotalForTargetPoints(
        bodyweightKg: bw,
        targetPoints: target,
        division: StrengthDivision.male,
        formula: StrengthPointsFormula.wilksClassic,
      );
      expect(required, closeTo(total, 1e-6));
    });

    test('rejects invalid target points', () {
      expect(
        () => requiredTotalForTargetPoints(
          bodyweightKg: 90,
          targetPoints: 0,
          division: StrengthDivision.male,
          formula: StrengthPointsFormula.dots,
        ),
        throwsArgumentError,
      );
    });
  });

  group('solveBodyweightForTargetPoints', () {
    test('recovers male DOTS bodyweight for known total/points', () {
      const bw = 100.0;
      const total = 700.0;
      final target = calculateDotsPoints(
        bodyweightKg: bw,
        totalKg: total,
        division: StrengthDivision.male,
      );
      final solved = solveBodyweightForTargetPoints(
        totalKg: total,
        targetPoints: target,
        division: StrengthDivision.male,
        formula: StrengthPointsFormula.dots,
      );
      expect(solved.isOk, isTrue);
      expect(solved.bodyweightKg, closeTo(bw, 1e-3));
    });

    test('recovers female Wilks bodyweight for known total/points', () {
      const bw = 63.0;
      const total = 400.0;
      final target = calculateWilksPoints(
        bodyweightKg: bw,
        totalKg: total,
        division: StrengthDivision.female,
      );
      final solved = solveBodyweightForTargetPoints(
        totalKg: total,
        targetPoints: target,
        division: StrengthDivision.female,
        formula: StrengthPointsFormula.wilksClassic,
      );
      expect(solved.isOk, isTrue);
      expect(solved.bodyweightKg, closeTo(bw, 1e-3));
    });

    test('recovers male IPF GL bodyweight for known total/points', () {
      const bw = 100.0;
      const total = 700.0;
      final target = calculateIpfGlPoints(
        bodyweightKg: bw,
        totalKg: total,
        division: StrengthDivision.male,
      );
      final solved = solveBodyweightForTargetPoints(
        totalKg: total,
        targetPoints: target,
        division: StrengthDivision.male,
        formula: StrengthPointsFormula.ipfGl,
      );
      expect(solved.isOk, isTrue);
      expect(solved.bodyweightKg, closeTo(bw, 1e-2));
    });

    test('flags unreachable high points (too light)', () {
      final solved = solveBodyweightForTargetPoints(
        totalKg: 200,
        targetPoints: 800,
        division: StrengthDivision.male,
        formula: StrengthPointsFormula.dots,
      );
      expect(solved.isOk, isFalse);
      expect(solved.errorCode, 'unreachable_too_light');
    });

    test('flags unreachable low points (too heavy)', () {
      final solved = solveBodyweightForTargetPoints(
        totalKg: 900,
        targetPoints: 50,
        division: StrengthDivision.male,
        formula: StrengthPointsFormula.dots,
      );
      expect(solved.isOk, isFalse);
      expect(solved.errorCode, 'unreachable_too_heavy');
    });
  });

  group('strengthPointsBodyweightClamp', () {
    test('DOTS male uses published 40–210 kg', () {
      final clamp = strengthPointsBodyweightClamp(
        formula: StrengthPointsFormula.dots,
        division: StrengthDivision.male,
      );
      expect(clamp.minKg, kDotsMaleMinKg);
      expect(clamp.maxKg, kDotsMaleMaxKg);
    });

    test('Wilks female uses published classic clamp', () {
      final clamp = strengthPointsBodyweightClamp(
        formula: StrengthPointsFormula.wilksClassic,
        division: StrengthDivision.female,
      );
      expect(clamp.minKg, kWilksFemaleMinKg);
      expect(clamp.maxKg, kWilksFemaleMaxKg);
    });
  });
}
