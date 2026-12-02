/// Plate calculator: target load → plates per side (kg or lb).
///
/// ## Default scheme (v1)
///
/// - **kg**: 20 kg bar; plates 25 / 20 / 15 / 10 / 5 / 2.5 / 1.25
/// - **lb**: 45 lb bar; plates 45 / 35 / 25 / 10 / 5 / 2.5
/// - Greedy largest-first allocation **per side**
/// - Reports leftover when the target cannot be hit exactly with selected plates
library;

/// Mass unit for bar/plates (display + denomination presets).
enum PlateUnit {
  kg,
  lb,
}

/// One plate denomination on a single side (`weight × count`).
class PlateSideEntry {
  const PlateSideEntry({
    required this.weight,
    required this.count,
  });

  /// Plate weight in the active [PlateUnit].
  final double weight;

  /// How many of this plate go on **one** side.
  final int count;
}

/// Result of [calculatePlateLoading].
class PlateLoadingResult {
  const PlateLoadingResult({
    required this.platesPerSide,
    required this.loadPerSide,
    required this.achievedTotal,
    required this.remainder,
    required this.exact,
    required this.barWeight,
    required this.unit,
  });

  /// Plates on each side (largest first; only entries with [PlateSideEntry.count] > 0).
  final List<PlateSideEntry> platesPerSide;

  /// Sum of plate weight on one side.
  final double loadPerSide;

  /// Bar + plates on both sides.
  final double achievedTotal;

  /// `targetTotal - achievedTotal` (positive = shortfall / leftover needed).
  final double remainder;

  /// True when [remainder] is effectively zero.
  final bool exact;

  final double barWeight;
  final PlateUnit unit;
}

/// Default Olympic bar (kg).
const double kDefaultBarWeightKg = 20;

/// Default Olympic bar (lb).
const double kDefaultBarWeightLb = 45;

/// Common specialty bar presets (kg) — UI chips; axle ~10/20.
const List<double> kSpecialtyBarPresetsKg = [15, 20, 25, 10];

/// Common specialty bar presets (lb).
const List<double> kSpecialtyBarPresetsLb = [35, 45, 55, 25];

/// Common metric plate denominations (largest → smallest).
const List<double> kDefaultPlateDenominationsKg = [
  25,
  20,
  15,
  10,
  5,
  2.5,
  1.25,
];

/// Common imperial plate denominations (largest → smallest).
const List<double> kDefaultPlateDenominationsLb = [
  45,
  35,
  25,
  10,
  5,
  2.5,
];

/// Soft bounds for total target load.
const double kMinPlateTarget = 0;
const double kMaxPlateTarget = 2000;

/// Soft bounds for bar weight.
const double kMinBarWeight = 0;
const double kMaxBarWeight = 100;

/// Default bar for [unit].
double defaultBarWeight(PlateUnit unit) =>
    unit == PlateUnit.kg ? kDefaultBarWeightKg : kDefaultBarWeightLb;

/// Default denominations for [unit] (copy).
List<double> defaultPlateDenominations(PlateUnit unit) =>
    List<double>.from(
      unit == PlateUnit.kg
          ? kDefaultPlateDenominationsKg
          : kDefaultPlateDenominationsLb,
    );

/// Formats a plate/bar weight for labels (whole or one decimal).
String formatPlateWeight(double weight) {
  final asInt = weight.round();
  if ((weight - asInt).abs() < 1e-6) return asInt.toString();
  final oneDecimal = (weight * 10).round() / 10.0;
  if ((oneDecimal - oneDecimal.roundToDouble()).abs() < 1e-9) {
    return oneDecimal.round().toString();
  }
  // Keep 1.25-style values readable.
  final twoDecimal = (weight * 100).round() / 100.0;
  if ((twoDecimal * 100).round() % 10 == 0) {
    return twoDecimal.toStringAsFixed(1);
  }
  return twoDecimal.toStringAsFixed(2);
}

/// Validates plate calculator inputs. Returns a stable error code or `null`.
///
/// Codes: `target_out_of_range`, `bar_out_of_range`, `target_below_bar`,
/// `no_denominations`.
String? validatePlateLoadingInputs({
  required double targetTotal,
  required double barWeight,
  required List<double> denominations,
}) {
  if (targetTotal <= kMinPlateTarget || targetTotal > kMaxPlateTarget) {
    return 'target_out_of_range';
  }
  if (barWeight <= kMinBarWeight || barWeight > kMaxBarWeight) {
    return 'bar_out_of_range';
  }
  if (targetTotal < barWeight) {
    return 'target_below_bar';
  }
  final usable = _normalizeDenominations(denominations);
  if (usable.isEmpty) {
    return 'no_denominations';
  }
  return null;
}

/// Greedy largest-first plates-per-side for [targetTotal].
///
/// When [maxCountPerSide] is provided, each denomination is capped at that
/// many plates **per side** (missing keys = unlimited). Caps may leave a
/// larger remainder when inventory is exhausted.
///
/// Throws [ArgumentError] when inputs fail [validatePlateLoadingInputs].
PlateLoadingResult calculatePlateLoading({
  required double targetTotal,
  required double barWeight,
  required PlateUnit unit,
  List<double>? denominations,
  Map<double, int>? maxCountPerSide,
}) {
  final dens = denominations ?? defaultPlateDenominations(unit);
  final error = validatePlateLoadingInputs(
    targetTotal: targetTotal,
    barWeight: barWeight,
    denominations: dens,
  );
  if (error != null) {
    throw ArgumentError.value(
      (targetTotal, barWeight, dens),
      'plateLoadingInputs',
      error,
    );
  }

  final sorted = _normalizeDenominations(dens);
  var remainingPerSide = (targetTotal - barWeight) / 2.0;
  // Guard tiny float noise so empty-bar targets stay exact.
  if (remainingPerSide.abs() < 1e-9) {
    remainingPerSide = 0;
  }

  final entries = <PlateSideEntry>[];
  for (final weight in sorted) {
    if (remainingPerSide + 1e-9 < weight) continue;
    var count = remainingPerSide ~/ weight;
    if (count <= 0) continue;
    final cap = _capForWeight(weight, maxCountPerSide);
    if (cap != null) {
      if (cap <= 0) continue;
      if (count > cap) count = cap;
    }
    if (count <= 0) continue;
    entries.add(PlateSideEntry(weight: weight, count: count));
    remainingPerSide -= count * weight;
    if (remainingPerSide.abs() < 1e-9) {
      remainingPerSide = 0;
      break;
    }
  }

  final loadPerSide = entries.fold<double>(
    0,
    (sum, e) => sum + e.weight * e.count,
  );
  final achievedTotal = barWeight + 2 * loadPerSide;
  var remainder = targetTotal - achievedTotal;
  if (remainder.abs() < 1e-9) {
    remainder = 0;
  }

  return PlateLoadingResult(
    platesPerSide: entries,
    loadPerSide: loadPerSide,
    achievedTotal: achievedTotal,
    remainder: remainder,
    exact: remainder == 0,
    barWeight: barWeight,
    unit: unit,
  );
}

List<double> _normalizeDenominations(List<double> raw) {
  final positive = raw.where((w) => w > 0).toList();
  // Unique by rounded hundredths so 2.5 / 2.50 collapse.
  final seen = <int>{};
  final unique = <double>[];
  for (final w in positive) {
    final key = (w * 100).round();
    if (seen.add(key)) unique.add(w);
  }
  unique.sort((a, b) => b.compareTo(a));
  return unique;
}

/// Nearest loads that [calculatePlateLoading] can hit exactly.
class NearestExactPlateTargets {
  const NearestExactPlateTargets({
    this.below,
    this.above,
  });

  /// Closest exact total at or below the requested target (`null` if none).
  final double? below;

  /// Closest exact total above the requested target (`null` if none).
  final double? above;

  bool get hasSuggestion => below != null || above != null;
}

/// Searches below/above [targetTotal] for exact bar+plate totals.
///
/// Steps by `2 × smallest denomination` (symmetric plate pairs). Returns the
/// nearest exact load on each side within [maxSteps] increments.
NearestExactPlateTargets findNearestExactPlateTargets({
  required double targetTotal,
  required double barWeight,
  required PlateUnit unit,
  List<double>? denominations,
  Map<double, int>? maxCountPerSide,
  int maxSteps = 200,
}) {
  final dens = denominations ?? defaultPlateDenominations(unit);
  final error = validatePlateLoadingInputs(
    targetTotal: targetTotal,
    barWeight: barWeight,
    denominations: dens,
  );
  if (error != null) {
    return const NearestExactPlateTargets();
  }

  final sorted = _normalizeDenominations(dens);
  if (sorted.isEmpty) return const NearestExactPlateTargets();
  final smallest = sorted.last;
  final step = 2 * smallest;
  if (step <= 0) return const NearestExactPlateTargets();

  final current = calculatePlateLoading(
    targetTotal: targetTotal,
    barWeight: barWeight,
    unit: unit,
    denominations: dens,
    maxCountPerSide: maxCountPerSide,
  );
  if (current.exact) {
    return NearestExactPlateTargets(below: current.achievedTotal);
  }

  // Walk the plate-pair grid from the bar so suggestions stay aligned to
  // achievable totals (searching ±step from an inexact target can miss them).
  double? below;
  double? above;
  var candidate = barWeight;
  for (var i = 0; i <= maxSteps; i++) {
    if (candidate > kMaxPlateTarget) break;
    final result = calculatePlateLoading(
      targetTotal: candidate,
      barWeight: barWeight,
      unit: unit,
      denominations: dens,
      maxCountPerSide: maxCountPerSide,
    );
    if (result.exact) {
      if (candidate <= targetTotal + 1e-9) {
        below = result.achievedTotal;
      } else {
        above = result.achievedTotal;
        break;
      }
    }
    candidate = barWeight + (i + 1) * step;
  }

  return NearestExactPlateTargets(below: below, above: above);
}

int? _capForWeight(double weight, Map<double, int>? caps) {
  if (caps == null || caps.isEmpty) return null;
  final key = (weight * 100).round();
  for (final e in caps.entries) {
    if ((e.key * 100).round() == key) return e.value;
  }
  return null;
}
