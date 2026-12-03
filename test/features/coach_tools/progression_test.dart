import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/progression.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rpe_percent_1rm.dart';

void main() {
  group('validateProgressionInputs', () {
    test('accepts a valid working-set progression', () {
      expect(
        validateProgressionInputs(
          basis: ProgressionBasis.workingSet,
          currentLoadKg: 100,
          reps: 6,
          nextReps: 6,
          currentRpe: 8,
          targetRpe: 8,
          incrementPercent: 2.5,
        ),
        isNull,
      );
    });

    test('accepts a valid %1RM progression', () {
      expect(
        validateProgressionInputs(
          basis: ProgressionBasis.percentOfOneRm,
          oneRmKg: 140,
          currentPercentOfOneRm: 80,
          targetPercentOfOneRm: 82.5,
          incrementPercent: 2.5,
        ),
        isNull,
      );
    });

    test('flags out-of-range inputs', () {
      expect(
        validateProgressionInputs(
          basis: ProgressionBasis.workingSet,
          currentLoadKg: 0,
          reps: 6,
          currentRpe: 8,
          targetRpe: 8,
          incrementPercent: 2.5,
        ),
        'load_out_of_range',
      );
      expect(
        validateProgressionInputs(
          basis: ProgressionBasis.workingSet,
          currentLoadKg: 100,
          reps: 6,
          currentRpe: 8,
          targetRpe: 8,
          incrementPercent: 25,
        ),
        'increment_out_of_range',
      );
      expect(
        validateProgressionInputs(
          basis: ProgressionBasis.percentOfOneRm,
          oneRmKg: 140,
          currentPercentOfOneRm: 20,
          targetPercentOfOneRm: 80,
          incrementPercent: 2.5,
        ),
        'percent_out_of_range',
      );
    });
  });

  group('calculateProgression (working set)', () {
    test('same RPE+reps equals load × (1 + %/100) before rounding', () {
      final result = calculateProgression(
        basis: ProgressionBasis.workingSet,
        currentLoadKg: 100,
        reps: 6,
        nextReps: 6,
        currentRpe: 8,
        targetRpe: 8,
        incrementPercent: 2.5,
      );
      expect(result.nextLoadKg, 102.5);
      expect(result.deltaKg, 2.5);
      expect(result.deltaPercent, closeTo(2.5, 1e-9));
    });

    test('matches Stitch example 100 kg × 2.5% → 102.5 kg', () {
      final result = calculateProgression(
        basis: ProgressionBasis.workingSet,
        currentLoadKg: 100,
        reps: 6,
        currentRpe: 8,
        targetRpe: 8,
        incrementPercent: 2.5,
      );
      expect(result.nextLoadKg, 102.5);
    });

    test('higher target RPE raises next-week load for same increment', () {
      final easier = calculateProgression(
        basis: ProgressionBasis.workingSet,
        currentLoadKg: 100,
        reps: 5,
        currentRpe: 8,
        targetRpe: 7,
        incrementPercent: 0,
      );
      final harder = calculateProgression(
        basis: ProgressionBasis.workingSet,
        currentLoadKg: 100,
        reps: 5,
        currentRpe: 8,
        targetRpe: 9,
        incrementPercent: 0,
      );
      expect(harder.nextLoadKg, greaterThan(easier.nextLoadKg));
    });

    test('is consistent with estimateOneRm / estimateLoad pipeline', () {
      const load = 100.0;
      const reps = 5;
      const rpe = 8.0;
      const increment = 5.0;
      final oneRm = estimateOneRm(weight: load, reps: reps, rpe: rpe);
      final progressed = oneRm * (1 + increment / 100);
      final expectedRaw = estimateLoad(oneRm: progressed, reps: reps, rpe: rpe);
      final result = calculateProgression(
        basis: ProgressionBasis.workingSet,
        currentLoadKg: load,
        reps: reps,
        currentRpe: rpe,
        targetRpe: rpe,
        incrementPercent: increment,
      );
      expect(result.nextLoadKg, roundToIncrement(expectedRaw, 0.5));
    });
  });

  group('calculateProgression (%1RM)', () {
    test('bumps 1RM then applies target percent', () {
      // 140 × 1.025 = 143.5 → 80% = 114.8 → round 0.5 = 115
      final result = calculateProgression(
        basis: ProgressionBasis.percentOfOneRm,
        oneRmKg: 140,
        currentPercentOfOneRm: 80,
        targetPercentOfOneRm: 80,
        incrementPercent: 2.5,
      );
      expect(result.progressedOneRmKg, closeTo(143.5, 1e-9));
      expect(result.nextLoadKg, 115);
      expect(result.referenceLoadKg, closeTo(112, 1e-9));
    });
  });
}
