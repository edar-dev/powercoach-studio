import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/weight_cut.dart';

void main() {
  group('validateWeightCutInputs', () {
    test('returns null for typical inputs', () {
      expect(
        validateWeightCutInputs(
          currentBwKg: 93,
          targetClassKg: 83,
          daysToWeighIn: 14,
        ),
        isNull,
      );
    });

    test('flags current BW out of range', () {
      expect(
        validateWeightCutInputs(
          currentBwKg: 10,
          targetClassKg: 83,
          daysToWeighIn: 7,
        ),
        'current_bw_out_of_range',
      );
    });

    test('flags target out of range', () {
      expect(
        validateWeightCutInputs(
          currentBwKg: 93,
          targetClassKg: 500,
          daysToWeighIn: 7,
        ),
        'target_out_of_range',
      );
    });

    test('flags days out of range', () {
      expect(
        validateWeightCutInputs(
          currentBwKg: 93,
          targetClassKg: 83,
          daysToWeighIn: 0,
        ),
        'days_out_of_range',
      );
      expect(
        validateWeightCutInputs(
          currentBwKg: 93,
          targetClassKg: 83,
          daysToWeighIn: 91,
        ),
        'days_out_of_range',
      );
    });
  });

  group('buildWeightCutEstimate', () {
    test('marks already on weight when target >= current', () {
      final estimate = buildWeightCutEstimate(
        currentBwKg: 83,
        targetClassKg: 83,
        daysToWeighIn: 7,
      );
      expect(estimate.alreadyOnWeight, isTrue);
      expect(estimate.deficitKg, 0);
      expect(estimate.band, WeightCutPaceBand.moderate);
      expect(estimate.daysAtModeratePace, 0);
      expect(estimate.daysAtAggressivePace, 0);
    });

    test('computes deficit, rates, and pace band', () {
      // 100 → 97 over 3 days: 3% BW total, 1%/day → aggressive
      final estimate = buildWeightCutEstimate(
        currentBwKg: 100,
        targetClassKg: 97,
        daysToWeighIn: 3,
      );
      expect(estimate.alreadyOnWeight, isFalse);
      expect(estimate.deficitKg, 3);
      expect(estimate.deficitPercentOfBw, closeTo(3, 1e-9));
      expect(estimate.dailyRateKg, 1);
      expect(estimate.dailyRatePercentOfBw, closeTo(1, 1e-9));
      expect(estimate.band, WeightCutPaceBand.aggressive);
      expect(estimate.daysAtModeratePace, 6); // ceil(3 / 0.5)
      expect(estimate.daysAtAggressivePace, 3); // ceil(3 / 1.0)
    });

    test('flags extreme pace above 1% BW/day', () {
      final estimate = buildWeightCutEstimate(
        currentBwKg: 100,
        targetClassKg: 95,
        daysToWeighIn: 2,
      );
      expect(estimate.dailyRatePercentOfBw, closeTo(2.5, 1e-9));
      expect(estimate.band, WeightCutPaceBand.extreme);
    });

    test('flags moderate pace at or under 0.5% BW/day', () {
      final estimate = buildWeightCutEstimate(
        currentBwKg: 100,
        targetClassKg: 99,
        daysToWeighIn: 7,
      );
      expect(estimate.dailyRatePercentOfBw, lessThanOrEqualTo(0.5));
      expect(estimate.band, WeightCutPaceBand.moderate);
    });

    test('rejects invalid inputs', () {
      expect(
        () => buildWeightCutEstimate(
          currentBwKg: 0,
          targetClassKg: 83,
          daysToWeighIn: 7,
        ),
        throwsArgumentError,
      );
    });
  });
}
