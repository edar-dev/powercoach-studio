import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/strength_standards.dart';

void main() {
  group('validateStrengthStandardsInputs', () {
    test('returns null for valid BW', () {
      expect(
        validateStrengthStandardsInputs(bodyweightKg: 90),
        isNull,
      );
    });

    test('flags BW out of range', () {
      expect(
        validateStrengthStandardsInputs(bodyweightKg: 30),
        'bodyweight_out_of_range',
      );
      expect(
        validateStrengthStandardsInputs(bodyweightKg: 200),
        'bodyweight_out_of_range',
      );
    });

    test('flags lift out of range', () {
      expect(
        validateStrengthStandardsInputs(bodyweightKg: 90, liftKg: 0),
        'lift_out_of_range',
      );
    });
  });

  group('lookupStrengthStandards', () {
    test('returns exact male squat anchors at 90 kg', () {
      final result = lookupStrengthStandards(
        division: StrengthDivision.male,
        lift: StrengthStandardLift.squat,
        bodyweightKg: 90,
      );

      expect(result.sourceId, kStrengthStandardsSourceId);
      expect(result.rows, hasLength(4));
      expect(result.rows[0].loadKg, 115);
      expect(result.rows[1].loadKg, 160);
      expect(result.rows[2].loadKg, 210);
      expect(result.rows[3].loadKg, 265);
      expect(result.classifiedLevel, isNull);
      expect(result.belowNovice, isFalse);
    });

    test('interpolates between anchors and rounds to 2.5', () {
      final result = lookupStrengthStandards(
        division: StrengthDivision.male,
        lift: StrengthStandardLift.bench,
        bodyweightKg: 67.5,
      );
      // Midway 60→75: novice (55+70)/2 = 62.5
      expect(result.rows.first.loadKg, 62.5);
    });

    test('clamps BW below first / above last anchor', () {
      final low = lookupStrengthStandards(
        division: StrengthDivision.female,
        lift: StrengthStandardLift.deadlift,
        bodyweightKg: 40,
      );
      expect(low.rows.map((r) => r.loadKg).toList(), [55, 85, 115, 150]);

      final high = lookupStrengthStandards(
        division: StrengthDivision.female,
        lift: StrengthStandardLift.deadlift,
        bodyweightKg: 180,
      );
      expect(high.rows.map((r) => r.loadKg).toList(), [100, 145, 195, 250]);
    });

    test('classifies lift level and below-novice', () {
      final advanced = lookupStrengthStandards(
        division: StrengthDivision.male,
        lift: StrengthStandardLift.squat,
        bodyweightKg: 90,
        liftKg: 210,
      );
      expect(advanced.classifiedLevel, StrengthStandardLevel.advanced);
      expect(advanced.belowNovice, isFalse);

      final elite = lookupStrengthStandards(
        division: StrengthDivision.male,
        lift: StrengthStandardLift.squat,
        bodyweightKg: 90,
        liftKg: 300,
      );
      expect(elite.classifiedLevel, StrengthStandardLevel.elite);

      final below = lookupStrengthStandards(
        division: StrengthDivision.male,
        lift: StrengthStandardLift.squat,
        bodyweightKg: 90,
        liftKg: 100,
      );
      expect(below.classifiedLevel, isNull);
      expect(below.belowNovice, isTrue);
    });

    test('rejects invalid inputs', () {
      expect(
        () => lookupStrengthStandards(
          division: StrengthDivision.male,
          lift: StrengthStandardLift.squat,
          bodyweightKg: 10,
        ),
        throwsArgumentError,
      );
    });
  });
}
