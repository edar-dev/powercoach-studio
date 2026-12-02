import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rpe_conversion_table.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rpe_percent_1rm.dart';

void main() {
  group('buildRpePercentTable', () {
    setUp(clearRpePercentTableCache);

    test('builds reps × RPE cells using percentOfOneRm', () {
      final cells = buildRpePercentTable(maxReps: 3);
      expect(cells, hasLength(3 * kRpeHalfStepOptions.length));
      expect(cells.where((c) => c.reps == 5), isEmpty);

      final at3x8 = cells.firstWhere((c) => c.reps == 3 && c.rpe == 8.0);
      expect(
        at3x8.fractionOfOneRm,
        closeTo(percentOfOneRm(reps: 3, rpe: 8), 1e-12),
      );
    });

    test('1@10 is 100%', () {
      final cells = buildRpePercentTable(maxReps: 1);
      final cell = cells.firstWhere((c) => c.reps == 1 && c.rpe == 10);
      expect(cell.percentOfOneRm, closeTo(100, 1e-9));
    });

    test('memoizes default-column tables by maxReps', () {
      final first = buildRpePercentTable(maxReps: 10);
      final second = buildRpePercentTable(maxReps: 10);
      expect(identical(first, second), isTrue);

      final other = buildRpePercentTable(maxReps: 12);
      expect(identical(first, other), isFalse);
      expect(other, hasLength(12 * kRpeHalfStepOptions.length));
    });

    test('rejects invalid maxReps', () {
      expect(
        () => buildRpePercentTable(maxReps: 0),
        throwsArgumentError,
      );
    });
  });

  group('lookupPercentFromRpeReps', () {
    test('matches percentOfOneRm', () {
      final result = lookupPercentFromRpeReps(reps: 5, rpe: 8);
      expect(
        result.fractionOfOneRm,
        closeTo(percentOfOneRm(reps: 5, rpe: 8), 1e-12),
      );
      expect(result.matchedExactly, isTrue);
    });
  });

  group('nearestRpeForPercent', () {
    test('recovers the source RPE for an exact model percent', () {
      final exact = percentOfOneRm(reps: 5, rpe: 8) * 100;
      final nearest = nearestRpeForPercent(reps: 5, targetPercent: exact);
      expect(nearest.rpe, 8.0);
      expect(nearest.matchedExactly, isTrue);
    });

    test('picks closest half-step for an in-between percent', () {
      final at8 = percentOfOneRm(reps: 5, rpe: 8) * 100;
      final at85 = percentOfOneRm(reps: 5, rpe: 8.5) * 100;
      final mid = (at8 + at85) / 2;
      final nearest = nearestRpeForPercent(reps: 5, targetPercent: mid);
      // Midpoint ties break toward the higher RPE.
      expect(nearest.rpe, anyOf(8.0, 8.5));
      expect(
        (nearest.percentOfOneRm - mid).abs(),
        lessThanOrEqualTo((at8 - mid).abs() + 1e-9),
      );
    });

    test('rejects out-of-range percent', () {
      expect(
        () => nearestRpeForPercent(reps: 5, targetPercent: 10),
        throwsArgumentError,
      );
    });
  });

  group('nearestRepsForPercent', () {
    test('recovers the source reps for an exact model percent', () {
      final exact = percentOfOneRm(reps: 6, rpe: 9) * 100;
      final nearest = nearestRepsForPercent(rpe: 9, targetPercent: exact);
      expect(nearest.reps, 6);
      expect(nearest.matchedExactly, isTrue);
    });

    test('finds nearest reps for a target percent', () {
      final nearest =
          nearestRepsForPercent(rpe: 8, targetPercent: 80, maxReps: 12);
      expect(nearest.reps, inInclusiveRange(1, 12));
      expect(nearest.rpe, 8.0);
    });
  });

  group('formatters and validation', () {
    test('formatPercentOfOneRm drops trailing .0', () {
      expect(formatPercentOfOneRm(1.0), '100');
      expect(formatPercentOfOneRm(0.856), '85.6');
    });

    test('formatRpeLabel', () {
      expect(formatRpeLabel(8), '8');
      expect(formatRpeLabel(8.5), '8.5');
    });

    test('validatePercentOfOneRmInput', () {
      expect(validatePercentOfOneRmInput(80), isNull);
      expect(validatePercentOfOneRmInput(20), 'percent_out_of_range');
      expect(validatePercentOfOneRmInput(null), 'percent_invalid');
    });
  });
}
