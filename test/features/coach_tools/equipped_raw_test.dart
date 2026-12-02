import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/equipped_raw.dart';

void main() {
  group('validateEquippedRawInputs', () {
    test('returns null for typical inputs', () {
      expect(
        validateEquippedRawInputs(loadKg: 200, boostPercent: 8),
        isNull,
      );
    });

    test('flags load out of range', () {
      expect(
        validateEquippedRawInputs(loadKg: 0, boostPercent: 8),
        'load_out_of_range',
      );
      expect(
        validateEquippedRawInputs(loadKg: 1501, boostPercent: 8),
        'load_out_of_range',
      );
    });

    test('flags boost out of range', () {
      expect(
        validateEquippedRawInputs(loadKg: 200, boostPercent: -1),
        'boost_out_of_range',
      );
      expect(
        validateEquippedRawInputs(loadKg: 200, boostPercent: 41),
        'boost_out_of_range',
      );
    });
  });

  group('defaultEquippedBoostPercent', () {
    test('matches defaults per lift', () {
      expect(defaultEquippedBoostPercent(EquippedRawLift.squat), 8);
      expect(defaultEquippedBoostPercent(EquippedRawLift.bench), 12);
      expect(defaultEquippedBoostPercent(EquippedRawLift.deadlift), 5);
      expect(defaultEquippedBoostPercent(EquippedRawLift.total), 8);
    });
  });

  group('convertEquippedRaw', () {
    test('equipped to raw divides by boost factor and rounds to 2.5', () {
      // 200 / 1.08 ≈ 185.185 → 185
      final result = convertEquippedRaw(
        direction: EquippedRawDirection.equippedToRaw,
        lift: EquippedRawLift.squat,
        loadKg: 200,
      );
      expect(result.boostPercent, 8);
      expect(result.resultLoadKg, 185);
    });

    test('raw to equipped multiplies by boost factor and rounds to 2.5', () {
      // 200 * 1.12 = 224 → 225? 224 / 2.5 = 89.6 → 90 * 2.5 = 225
      final result = convertEquippedRaw(
        direction: EquippedRawDirection.rawToEquipped,
        lift: EquippedRawLift.bench,
        loadKg: 200,
      );
      expect(result.boostPercent, 12);
      expect(result.resultLoadKg, 225);
    });

    test('uses custom boost percent', () {
      final result = convertEquippedRaw(
        direction: EquippedRawDirection.rawToEquipped,
        lift: EquippedRawLift.total,
        loadKg: 500,
        boostPercent: 10,
      );
      expect(result.resultLoadKg, 550);
    });

    test('rejects invalid inputs', () {
      expect(
        () => convertEquippedRaw(
          direction: EquippedRawDirection.equippedToRaw,
          lift: EquippedRawLift.squat,
          loadKg: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}
