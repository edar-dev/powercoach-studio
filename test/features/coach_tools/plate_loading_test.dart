import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/plate_loading.dart';

void main() {
  group('validatePlateLoadingInputs', () {
    test('returns null for valid kg defaults', () {
      expect(
        validatePlateLoadingInputs(
          targetTotal: 100,
          barWeight: kDefaultBarWeightKg,
          denominations: kDefaultPlateDenominationsKg,
        ),
        isNull,
      );
    });

    test('flags non-positive target', () {
      expect(
        validatePlateLoadingInputs(
          targetTotal: 0,
          barWeight: 20,
          denominations: kDefaultPlateDenominationsKg,
        ),
        'target_out_of_range',
      );
    });

    test('flags bar out of range', () {
      expect(
        validatePlateLoadingInputs(
          targetTotal: 100,
          barWeight: 0,
          denominations: kDefaultPlateDenominationsKg,
        ),
        'bar_out_of_range',
      );
    });

    test('flags target below bar', () {
      expect(
        validatePlateLoadingInputs(
          targetTotal: 15,
          barWeight: 20,
          denominations: kDefaultPlateDenominationsKg,
        ),
        'target_below_bar',
      );
    });

    test('flags empty denominations', () {
      expect(
        validatePlateLoadingInputs(
          targetTotal: 100,
          barWeight: 20,
          denominations: const [],
        ),
        'no_denominations',
      );
    });
  });

  group('calculatePlateLoading', () {
    test('loads classic 100 kg with 20 kg bar', () {
      final result = calculatePlateLoading(
        targetTotal: 100,
        barWeight: 20,
        unit: PlateUnit.kg,
      );

      expect(result.exact, isTrue);
      expect(result.remainder, 0);
      expect(result.loadPerSide, 40);
      expect(result.achievedTotal, 100);
      expect(
        result.platesPerSide.map((e) => (e.weight, e.count)).toList(),
        [(25.0, 1), (15.0, 1)],
      );
    });

    test('empty bar is exact with no plates', () {
      final result = calculatePlateLoading(
        targetTotal: 20,
        barWeight: 20,
        unit: PlateUnit.kg,
      );
      expect(result.platesPerSide, isEmpty);
      expect(result.exact, isTrue);
      expect(result.achievedTotal, 20);
    });

    test('reports remainder when plates cannot hit target', () {
      final result = calculatePlateLoading(
        targetTotal: 103,
        barWeight: 20,
        unit: PlateUnit.kg,
        denominations: const [25, 20, 15, 10, 5, 2.5],
      );
      // Per side needs 41.5 → 25+10+5+1.25 missing → 40.0 per side without 1.25
      expect(result.exact, isFalse);
      expect(result.loadPerSide, 40);
      expect(result.achievedTotal, 100);
      expect(result.remainder, 3);
    });

    test('uses 1.25 kg plates when available', () {
      final result = calculatePlateLoading(
        targetTotal: 102.5,
        barWeight: 20,
        unit: PlateUnit.kg,
      );
      expect(result.exact, isTrue);
      expect(result.loadPerSide, 41.25);
      expect(
        result.platesPerSide.map((e) => (e.weight, e.count)).toList(),
        [(25.0, 1), (15.0, 1), (1.25, 1)],
      );
    });

    test('loads lb target with 45 lb bar', () {
      final result = calculatePlateLoading(
        targetTotal: 225,
        barWeight: 45,
        unit: PlateUnit.lb,
      );
      expect(result.exact, isTrue);
      expect(result.loadPerSide, 90);
      expect(
        result.platesPerSide.map((e) => (e.weight, e.count)).toList(),
        [(45.0, 2)],
      );
    });

    test('respects toggled-off denominations', () {
      final result = calculatePlateLoading(
        targetTotal: 100,
        barWeight: 20,
        unit: PlateUnit.kg,
        denominations: const [20, 10, 5, 2.5],
      );
      expect(result.exact, isTrue);
      expect(
        result.platesPerSide.map((e) => (e.weight, e.count)).toList(),
        [(20.0, 2)],
      );
    });

    test('throws on invalid inputs', () {
      expect(
        () => calculatePlateLoading(
          targetTotal: 0,
          barWeight: 20,
          unit: PlateUnit.kg,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('findNearestExactPlateTargets', () {
    test('returns nearest exact below and above when target is inexact', () {
      final nearest = findNearestExactPlateTargets(
        targetTotal: 103,
        barWeight: 20,
        unit: PlateUnit.kg,
        denominations: const [25, 20, 15, 10, 5, 2.5],
      );
      expect(nearest.below, 100);
      expect(nearest.above, 105);
      expect(nearest.hasSuggestion, isTrue);
    });

    test('when target is already exact, below equals target', () {
      final nearest = findNearestExactPlateTargets(
        targetTotal: 100,
        barWeight: 20,
        unit: PlateUnit.kg,
      );
      expect(nearest.below, 100);
      expect(nearest.above, isNull);
    });
  });

  group('helpers', () {
    test('defaultBarWeight and denominations follow unit', () {
      expect(defaultBarWeight(PlateUnit.kg), kDefaultBarWeightKg);
      expect(defaultBarWeight(PlateUnit.lb), kDefaultBarWeightLb);
      expect(
        defaultPlateDenominations(PlateUnit.kg),
        kDefaultPlateDenominationsKg,
      );
      expect(
        defaultPlateDenominations(PlateUnit.lb),
        kDefaultPlateDenominationsLb,
      );
    });

    test('formatPlateWeight keeps quarters readable', () {
      expect(formatPlateWeight(25), '25');
      expect(formatPlateWeight(2.5), '2.5');
      expect(formatPlateWeight(1.25), '1.25');
    });
  });
}
