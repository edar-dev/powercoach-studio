import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rpe_percent_1rm.dart';
import 'package:powercoach_studio/features/workouts/domain/maximal_load_math.dart';

void main() {
  group('estimateOneRm (Epley + RIR)', () {
    test('1@RPE10 is exact weight (true max)', () {
      expect(estimateOneRm(weight: 140, reps: 1, rpe: 10), 140);
    });

    test('Epley at RPE10 matches weight*(1+reps/30)', () {
      // 5@10 → e=5 → 100*(1+5/30)=116.666…
      expect(
        estimateOneRm(weight: 100, reps: 5, rpe: 10),
        closeTo(100 * (1 + 5 / 30), 1e-9),
      );
    });

    test('lower RPE increases estimated 1RM (more RIR)', () {
      final at10 = estimateOneRm(weight: 100, reps: 5, rpe: 10);
      final at8 = estimateOneRm(weight: 100, reps: 5, rpe: 8);
      expect(at8, greaterThan(at10));
      // e = 5 + 2 = 7 → 100*(1+7/30)
      expect(at8, closeTo(100 * (1 + 7 / 30), 1e-9));
    });

    test('rejects non-positive weight', () {
      expect(
        () => estimateOneRm(weight: 0, reps: 5, rpe: 8),
        throwsArgumentError,
      );
    });

    test('rejects out-of-range reps/rpe', () {
      expect(
        () => estimateOneRm(weight: 100, reps: 0, rpe: 8),
        throwsArgumentError,
      );
      expect(
        () => estimateOneRm(weight: 100, reps: 5, rpe: 5.5),
        throwsArgumentError,
      );
    });
  });

  group('estimateLoad (inverse)', () {
    test('1@RPE10 returns the 1RM', () {
      expect(estimateLoad(oneRm: 140, reps: 1, rpe: 10), 140);
    });

    test('inverts estimateOneRm across sample sets', () {
      const samples = <({double w, int reps, double rpe})>[
        (w: 100, reps: 5, rpe: 8),
        (w: 60, reps: 8, rpe: 7.5),
        (w: 140, reps: 3, rpe: 9),
        (w: 80, reps: 10, rpe: 6),
        (w: 200, reps: 1, rpe: 9.5),
      ];
      for (final s in samples) {
        final oneRm = estimateOneRm(weight: s.w, reps: s.reps, rpe: s.rpe);
        final load = estimateLoad(oneRm: oneRm, reps: s.reps, rpe: s.rpe);
        expect(load, closeTo(s.w, 1e-9), reason: '$s');
      }
    });

    test('percentOfOneRm * oneRm equals estimateLoad', () {
      const oneRm = 150.0;
      const reps = 6;
      const rpe = 8.0;
      final pct = percentOfOneRm(reps: reps, rpe: rpe);
      final load = estimateLoad(oneRm: oneRm, reps: reps, rpe: rpe);
      expect(oneRm * pct, closeTo(load, 1e-9));
    });
  });

  group('percentOfOneRm (aligned 1@RPE≥10 validation)', () {
    test('1@RPE10 is 100% of 1RM', () {
      expect(percentOfOneRm(reps: 1, rpe: 10), 1.0);
    });

    test('1@RPE9.5 uses Epley+RIR continuous model', () {
      // e = 1 + 0.5 = 1.5 → 1/(1+1.5/30)
      expect(
        percentOfOneRm(reps: 1, rpe: 9.5),
        closeTo(1.0 / (1.0 + 1.5 / 30.0), 1e-12),
      );
    });

    test('matches estimateLoad for 1@RPE in {9, 9.5, 10}', () {
      const oneRm = 140.0;
      for (final rpe in <double>[9.0, 9.5, 10.0]) {
        final pct = percentOfOneRm(reps: 1, rpe: rpe);
        final load = estimateLoad(oneRm: oneRm, reps: 1, rpe: rpe);
        expect(oneRm * pct, closeTo(load, 1e-12), reason: 'rpe=$rpe');
      }
    });

    test('rejects RPE above 10 on the 1-rep special case', () {
      expect(
        () => percentOfOneRm(reps: 1, rpe: 10.5),
        throwsArgumentError,
      );
      expect(
        () => estimateOneRm(weight: 100, reps: 1, rpe: 11),
        throwsArgumentError,
      );
      expect(
        () => estimateLoad(oneRm: 100, reps: 1, rpe: 11),
        throwsArgumentError,
      );
    });
  });

  group('validateRpeRepsInputs', () {
    test('returns null for valid inputs', () {
      expect(validateRpeRepsInputs(reps: 5, rpe: 8), isNull);
    });

    test('flags out of range', () {
      expect(validateRpeRepsInputs(reps: 21, rpe: 8), 'reps_out_of_range');
      expect(validateRpeRepsInputs(reps: 5, rpe: 10.5), 'rpe_out_of_range');
    });
  });

  group('display rounding via shared roundToIncrement', () {
    test('rounds prescribed load to 0.5 kg', () {
      final raw = estimateLoad(oneRm: 140, reps: 5, rpe: 8);
      final rounded = roundToIncrement(raw, 0.5);
      expect(rounded % 0.5, 0);
      expect((rounded - raw).abs(), lessThanOrEqualTo(0.25));
    });
  });
}
