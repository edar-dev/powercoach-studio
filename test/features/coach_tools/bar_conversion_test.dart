import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/bar_conversion.dart';

void main() {
  group('defaultBarFactor', () {
    test('straight is identity', () {
      expect(defaultBarFactor(BarVariant.straight), 1.0);
    });

    test('covers every variant with positive defaults', () {
      for (final variant in BarVariant.values) {
        final factor = defaultBarFactor(variant);
        expect(factor, greaterThan(0));
        expect(kDefaultBarFactors[variant], factor);
      }
    });
  });

  group('formatBarFactor', () {
    test('trims whole and one-decimal values', () {
      expect(formatBarFactor(1.0), '1');
      expect(formatBarFactor(1.1), '1.1');
      expect(formatBarFactor(0.92), '0.92');
    });
  });

  group('validateBarConversionInputs', () {
    test('accepts typical coach inputs', () {
      expect(
        validateBarConversionInputs(
          sourceLoad: 100,
          sourceFactor: 1.0,
          targetFactor: 1.1,
        ),
        isNull,
      );
    });

    test('rejects non-positive or oversized load', () {
      expect(
        validateBarConversionInputs(
          sourceLoad: 0,
          sourceFactor: 1.0,
          targetFactor: 1.0,
        ),
        'load_out_of_range',
      );
      expect(
        validateBarConversionInputs(
          sourceLoad: 2001,
          sourceFactor: 1.0,
          targetFactor: 1.0,
        ),
        'load_out_of_range',
      );
    });

    test('rejects out-of-range factors', () {
      expect(
        validateBarConversionInputs(
          sourceLoad: 100,
          sourceFactor: 0.05,
          targetFactor: 1.0,
        ),
        'source_factor_out_of_range',
      );
      expect(
        validateBarConversionInputs(
          sourceLoad: 100,
          sourceFactor: 1.0,
          targetFactor: 3.5,
        ),
        'target_factor_out_of_range',
      );
    });
  });

  group('convertBarLoad', () {
    test('same bar with default factors is identity (rounded)', () {
      final result = convertBarLoad(
        sourceLoad: 100,
        sourceVariant: BarVariant.straight,
        targetVariant: BarVariant.straight,
      );
      expect(result.targetLoad, 100);
      expect(result.straightEquivalent, 100);
      expect(result.sourceFactor, 1.0);
      expect(result.targetFactor, 1.0);
    });

    test('straight 100 → SSB uses default 1.10 factor', () {
      // straightEquiv = 100 * 1.0; target = 100 / 1.10 ≈ 90.909 → 91.0 @ 0.5
      final result = convertBarLoad(
        sourceLoad: 100,
        sourceVariant: BarVariant.straight,
        targetVariant: BarVariant.safetySquat,
      );
      expect(result.targetLoad, 91.0);
      expect(result.straightEquivalent, 100);
      expect(result.targetFactor, 1.10);
    });

    test('SSB 100 → straight uses default 1.10 factor', () {
      // straightEquiv = 100 * 1.10 = 110; target = 110 / 1.0 = 110
      final result = convertBarLoad(
        sourceLoad: 100,
        sourceVariant: BarVariant.safetySquat,
        targetVariant: BarVariant.straight,
      );
      expect(result.targetLoad, 110);
      expect(result.straightEquivalent, 110);
    });

    test('trap → cambered uses default table', () {
      // straightEquiv = 100 * 0.92 = 92; target = 92 / 1.08 ≈ 85.185 → 85.0
      final result = convertBarLoad(
        sourceLoad: 100,
        sourceVariant: BarVariant.trapHex,
        targetVariant: BarVariant.cambered,
      );
      expect(result.sourceFactor, 0.92);
      expect(result.targetFactor, 1.08);
      expect(result.straightEquivalent, 92.0);
      expect(result.targetLoad, 85.0);
    });

    test('honors session override factors', () {
      final result = convertBarLoad(
        sourceLoad: 100,
        sourceVariant: BarVariant.straight,
        targetVariant: BarVariant.safetySquat,
        sourceFactor: 1.0,
        targetFactor: 1.25,
      );
      // 100 / 1.25 = 80
      expect(result.targetLoad, 80);
      expect(result.targetFactor, 1.25);
    });

    test('round-trip with overrides stays close after rounding', () {
      final toSsb = convertBarLoad(
        sourceLoad: 140,
        sourceVariant: BarVariant.straight,
        targetVariant: BarVariant.swissFootball,
        sourceFactor: 1.0,
        targetFactor: 0.97,
      );
      final back = convertBarLoad(
        sourceLoad: toSsb.targetLoad,
        sourceVariant: BarVariant.swissFootball,
        targetVariant: BarVariant.straight,
        sourceFactor: 0.97,
        targetFactor: 1.0,
      );
      expect((back.targetLoad - 140).abs(), lessThanOrEqualTo(0.5));
    });

    test('throws ArgumentError on invalid inputs', () {
      expect(
        () => convertBarLoad(
          sourceLoad: -10,
          sourceVariant: BarVariant.straight,
          targetVariant: BarVariant.trapHex,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
