/// Bar / specialty-variant load conversion with editable relative factors.
///
/// ## Model
///
/// Each [BarVariant] has a **straight-bar equivalent factor** `F`:
/// `1 kg on that bar ≈ F kg on a straight Olympic bar` for a similar
/// effort/stimulus. Straight bar is always `1.0`.
///
/// Convert source → target via a straight-bar pivot:
///
/// ```
/// straightEquiv = sourceLoad * sourceFactor
/// targetLoad    = straightEquiv / targetFactor
/// ```
///
/// ## Default factors (coach estimates — not absolute science)
///
/// | Variant              | Factor | Rationale (heuristic)                          |
/// |----------------------|--------|------------------------------------------------|
/// | Straight / Olympic   | 1.00   | Reference                                      |
/// | Safety squat (SSB)   | 1.10   | Often ~10% harder than straight                |
/// | Trap / hex           | 0.92   | Often allows more load / feels easier          |
/// | Cambered             | 1.08   | Slightly harder path / leverage                |
/// | Swiss / football     | 0.97   | Neutral-grip specialty; mild ease for many     |
///
/// Factors default from [kDefaultBarFactors]. The UI may override them and
/// persist last-used factors / named profiles via local SharedPreferences
/// (device prefs only — not cloud / coach_entities).
library;

import '../../workouts/domain/maximal_load_math.dart';

/// Supported bars / specialty variants for conversion.
enum BarVariant {
  straight,
  safetySquat,
  trapHex,
  cambered,
  swissFootball,
}

/// Result of [convertBarLoad].
class BarConversionResult {
  const BarConversionResult({
    required this.sourceLoad,
    required this.targetLoad,
    required this.straightEquivalent,
    required this.sourceVariant,
    required this.targetVariant,
    required this.sourceFactor,
    required this.targetFactor,
    required this.roundIncrement,
  });

  final double sourceLoad;
  final double targetLoad;
  final double straightEquivalent;
  final BarVariant sourceVariant;
  final BarVariant targetVariant;
  final double sourceFactor;
  final double targetFactor;
  final double roundIncrement;
}

/// Soft bounds for source load (kg).
const double kMinBarConvertLoad = 0;
const double kMaxBarConvertLoad = 2000;

/// Soft bounds for relative factors.
const double kMinBarConvertFactor = 0.1;
const double kMaxBarConvertFactor = 3.0;

/// Default display / gym rounding for converted loads (kg).
const double kDefaultBarConvertRoundIncrement = 0.5;

/// Default straight-bar equivalent factors (see library docs).
const Map<BarVariant, double> kDefaultBarFactors = {
  BarVariant.straight: 1.0,
  BarVariant.safetySquat: 1.10,
  BarVariant.trapHex: 0.92,
  BarVariant.cambered: 1.08,
  BarVariant.swissFootball: 0.97,
};

/// Default factor for [variant].
double defaultBarFactor(BarVariant variant) => kDefaultBarFactors[variant]!;

/// Formats a factor for field / subtitle display (trim trailing zeros).
String formatBarFactor(double factor) {
  final hundredths = (factor * 100).round();
  if (hundredths % 100 == 0) return (hundredths ~/ 100).toString();
  if (hundredths % 10 == 0) {
    return (hundredths / 100.0).toStringAsFixed(1);
  }
  return (hundredths / 100.0).toStringAsFixed(2);
}

/// Validates bar conversion inputs. Returns a stable error code or `null`.
///
/// Codes: `load_out_of_range`, `source_factor_out_of_range`,
/// `target_factor_out_of_range`.
String? validateBarConversionInputs({
  required double sourceLoad,
  required double sourceFactor,
  required double targetFactor,
}) {
  if (sourceLoad <= kMinBarConvertLoad || sourceLoad > kMaxBarConvertLoad) {
    return 'load_out_of_range';
  }
  if (sourceFactor < kMinBarConvertFactor ||
      sourceFactor > kMaxBarConvertFactor) {
    return 'source_factor_out_of_range';
  }
  if (targetFactor < kMinBarConvertFactor ||
      targetFactor > kMaxBarConvertFactor) {
    return 'target_factor_out_of_range';
  }
  return null;
}

/// Converts [sourceLoad] on [sourceVariant] to an equivalent on [targetVariant].
///
/// Uses [sourceFactor] / [targetFactor] when provided; otherwise defaults.
/// Rounds the target load with [roundIncrement] (default 0.5 kg).
///
/// Throws [ArgumentError] when inputs fail [validateBarConversionInputs].
BarConversionResult convertBarLoad({
  required double sourceLoad,
  required BarVariant sourceVariant,
  required BarVariant targetVariant,
  double? sourceFactor,
  double? targetFactor,
  double roundIncrement = kDefaultBarConvertRoundIncrement,
}) {
  final srcF = sourceFactor ?? defaultBarFactor(sourceVariant);
  final tgtF = targetFactor ?? defaultBarFactor(targetVariant);
  final error = validateBarConversionInputs(
    sourceLoad: sourceLoad,
    sourceFactor: srcF,
    targetFactor: tgtF,
  );
  if (error != null) {
    throw ArgumentError.value(
      (sourceLoad, srcF, tgtF),
      'barConversionInputs',
      error,
    );
  }

  final straightEquiv = sourceLoad * srcF;
  final rawTarget = straightEquiv / tgtF;
  final roundedTarget = roundToIncrement(rawTarget, roundIncrement);
  final roundedStraight = roundToIncrement(straightEquiv, roundIncrement);

  return BarConversionResult(
    sourceLoad: sourceLoad,
    targetLoad: roundedTarget,
    straightEquivalent: roundedStraight,
    sourceVariant: sourceVariant,
    targetVariant: targetVariant,
    sourceFactor: srcF,
    targetFactor: tgtF,
    roundIncrement: roundIncrement,
  );
}
