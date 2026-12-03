import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/one_rm_formulas.dart';

void main() {
  group('validateOneRmFormulaInputs', () {
    test('accepts in-range weight and reps', () {
      expect(
        validateOneRmFormulaInputs(weightKg: 100, reps: 5),
        isNull,
      );
    });

    test('rejects non-positive or oversized weight', () {
      expect(
        validateOneRmFormulaInputs(weightKg: 0, reps: 5),
        'weight_out_of_range',
      );
      expect(
        validateOneRmFormulaInputs(weightKg: -10, reps: 5),
        'weight_out_of_range',
      );
      expect(
        validateOneRmFormulaInputs(weightKg: 1001, reps: 5),
        'weight_out_of_range',
      );
    });

    test('rejects reps outside 1–10', () {
      expect(
        validateOneRmFormulaInputs(weightKg: 100, reps: 0),
        'reps_out_of_range',
      );
      expect(
        validateOneRmFormulaInputs(weightKg: 100, reps: 11),
        'reps_out_of_range',
      );
    });
  });

  group('calculateOneRmFormulas 100×5 golden', () {
    late OneRmFormulasResult result;

    setUp(() {
      result = calculateOneRmFormulas(weightKg: 100, reps: 5);
    });

    test('matches Stitch example estimates', () {
      expect(result.epley, closeTo(116.6666666667, 1e-9));
      expect(result.brzycki, closeTo(112.5, 1e-9));
      expect(result.lombardi, closeTo(117.4618943088, 1e-9));
      expect(result.average, closeTo(115.5428536585, 1e-9));
    });

    test('formats to one decimal like Stitch', () {
      expect(formatOneRmFormulaNumber(result.epley), '116.7');
      expect(formatOneRmFormulaNumber(result.brzycki), '112.5');
      expect(formatOneRmFormulaNumber(result.lombardi), '117.5');
      expect(formatOneRmFormulaNumber(result.average), '115.5');
    });

    test('average is arithmetic mean and delta/% track load', () {
      expect(
        result.average,
        closeTo((result.epley + result.brzycki + result.lombardi) / 3, 1e-12),
      );
      expect(result.deltaKg, closeTo(result.average - 100, 1e-12));
      expect(
        result.percentOfAverage,
        closeTo(100 * 100 / result.average, 1e-12),
      );
      expect(formatOneRmFormulaNumber(result.percentOfAverage), '86.5');
    });

    test('estimateOneRmFormula matches aggregate fields', () {
      expect(
        estimateOneRmFormula(
          kind: OneRmFormulaKind.epley,
          weightKg: 100,
          reps: 5,
        ),
        result.epley,
      );
      expect(
        estimateOneRmFormula(
          kind: OneRmFormulaKind.brzycki,
          weightKg: 100,
          reps: 5,
        ),
        result.brzycki,
      );
      expect(
        estimateOneRmFormula(
          kind: OneRmFormulaKind.lombardi,
          weightKg: 100,
          reps: 5,
        ),
        result.lombardi,
      );
    });
  });
}
