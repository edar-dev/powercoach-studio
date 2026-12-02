import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/warmup_ladder.dart';

void main() {
  group('validateWarmupInputs', () {
    test('returns null for valid defaults', () {
      expect(
        validateWarmupInputs(
          targetKg: 140,
          setCount: kDefaultWarmupSetCount,
          startPercent: kDefaultWarmupStartPercent,
        ),
        isNull,
      );
    });

    test('flags non-positive target', () {
      expect(
        validateWarmupInputs(
          targetKg: 0,
          setCount: 5,
          startPercent: 40,
        ),
        'target_out_of_range',
      );
    });

    test('flags set count out of range', () {
      expect(
        validateWarmupInputs(targetKg: 100, setCount: 2, startPercent: 40),
        'set_count_out_of_range',
      );
      expect(
        validateWarmupInputs(targetKg: 100, setCount: 8, startPercent: 40),
        'set_count_out_of_range',
      );
    });

    test('flags start percent out of range', () {
      expect(
        validateWarmupInputs(targetKg: 100, setCount: 5, startPercent: 20),
        'start_percent_out_of_range',
      );
      expect(
        validateWarmupInputs(targetKg: 100, setCount: 5, startPercent: 60),
        'start_percent_out_of_range',
      );
    });
  });

  group('warmupPercents', () {
    test('uses classic ladder for default 5-set scheme', () {
      expect(
        warmupPercents(setCount: 5),
        kClassicWarmupPercents,
      );
    });

    test('spaces evenly for custom set counts', () {
      expect(
        warmupPercents(setCount: 3, startPercent: 40, endPercent: 90),
        [40, 65, 90],
      );
    });
  });

  group('repsForWarmupPercent', () {
    test('decreases with intensity', () {
      expect(repsForWarmupPercent(40), 8);
      expect(repsForWarmupPercent(55), 5);
      expect(repsForWarmupPercent(70), 3);
      expect(repsForWarmupPercent(80), 2);
      expect(repsForWarmupPercent(90), 1);
    });
  });

  group('buildWarmupLadder', () {
    test('builds classic 5-set ladder for 140 kg top set', () {
      final sets = buildWarmupLadder(targetKg: 140);

      expect(sets, hasLength(5));
      expect(sets.map((s) => s.percentOfTarget).toList(), [40, 55, 70, 80, 90]);
      expect(sets.map((s) => s.loadKg).toList(), [55, 77.5, 97.5, 112.5, 125]);
      expect(sets.map((s) => s.reps).toList(), [8, 5, 3, 2, 1]);
      for (final set in sets) {
        expect(set.loadKg, lessThan(140));
      }
    });

    test('rounds to 2.5 kg increments', () {
      final sets = buildWarmupLadder(targetKg: 100);
      // 40% = 40, 55% = 55, 70% = 70, 80% = 80, 90% = 90
      expect(sets.map((s) => s.loadKg).toList(), [40, 55, 70, 80, 90]);
    });

    test('respects custom set count and start percent', () {
      final sets = buildWarmupLadder(
        targetKg: 200,
        setCount: 3,
        startPercent: 50,
      );
      expect(sets, hasLength(3));
      expect(sets.map((s) => s.percentOfTarget).toList(), [50, 70, 90]);
      expect(sets.map((s) => s.loadKg).toList(), [100, 140, 180]);
      expect(sets.map((s) => s.reps).toList(), [5, 3, 1]);
    });

    test('keeps ramp ascending when rounding would collide', () {
      // Tiny target with coarse increment forces collision handling.
      final sets = buildWarmupLadder(
        targetKg: 30,
        setCount: 4,
        startPercent: 40,
        incrementKg: 5,
      );
      final loads = sets.map((s) => s.loadKg).toList();
      for (var i = 1; i < loads.length; i++) {
        expect(loads[i], greaterThan(loads[i - 1]));
      }
      for (final load in loads) {
        expect(load, lessThan(30));
      }
    });

    test('returns empty ladder when every rounded load reaches the target', () {
      final sets = buildWarmupLadder(
        targetKg: 2.5,
        setCount: 3,
        startPercent: 55,
      );
      expect(sets, isEmpty);
    });

    test('throws on invalid inputs', () {
      expect(
        () => buildWarmupLadder(targetKg: 0),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
