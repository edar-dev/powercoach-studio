/// Interactive %1RM ↔ RPE ↔ reps quick-ref built on [rpe_percent_1rm].
///
/// The grid and reverse lookups use the same Epley + RIR model as the 1RM
/// and load calculators so hub numbers stay consistent.
library;

import 'rpe_percent_1rm.dart';

/// Half-step RPE columns shared by calculators and the conversion table.
const List<double> kRpeHalfStepOptions = [
  6.0,
  6.5,
  7.0,
  7.5,
  8.0,
  8.5,
  9.0,
  9.5,
  10.0,
];

/// Default max-reps presets for the reference grid filter.
const List<int> kRpeTableMaxRepOptions = [8, 10, 12, 15, 20];

/// Inclusive percent bounds (0–100 scale) accepted by reverse lookups.
const double kMinPercentOfOneRm = 30.0;
const double kMaxPercentOfOneRm = 100.0;

/// How the interactive converter maps two known values to the third.
enum RpeTableLookupMode {
  /// Fixed reps + RPE → %1RM (exact model value).
  percentFromRpeReps,

  /// Fixed reps + target %1RM → nearest half-step RPE.
  rpeFromPercentReps,

  /// Fixed RPE + target %1RM → nearest reps in 1…[kMaxReps].
  repsFromPercentRpe,
}

/// One cell in the %1RM reference grid.
class RpePercentTableCell {
  const RpePercentTableCell({
    required this.reps,
    required this.rpe,
    required this.fractionOfOneRm,
  });

  final int reps;
  final double rpe;

  /// Fraction of 1RM in `0…1` (same scale as [percentOfOneRm]).
  final double fractionOfOneRm;

  /// Percent of 1RM on the 0–100 scale.
  double get percentOfOneRm => fractionOfOneRm * 100.0;
}

/// Result of an exact or nearest-neighbor conversion.
class RpeTableLookupResult {
  const RpeTableLookupResult({
    required this.reps,
    required this.rpe,
    required this.fractionOfOneRm,
    this.matchedExactly = true,
  });

  final int reps;
  final double rpe;
  final double fractionOfOneRm;
  final bool matchedExactly;

  double get percentOfOneRm => fractionOfOneRm * 100.0;
}

/// Validates a percent-of-1RM input on the 0–100 scale; `null` when valid.
String? validatePercentOfOneRmInput(double? percent) {
  if (percent == null || !percent.isFinite) {
    return 'percent_invalid';
  }
  if (percent < kMinPercentOfOneRm || percent > kMaxPercentOfOneRm) {
    return 'percent_out_of_range';
  }
  return null;
}

/// Formats a 0–1 fraction as a display percent string (e.g. `85.6`).
String formatPercentOfOneRm(
  double fraction, {
  int decimals = 1,
}) {
  final pct = fraction * 100.0;
  if (decimals <= 0) {
    return pct.round().toString();
  }
  final fixed = pct.toStringAsFixed(decimals);
  if (decimals == 1 && fixed.endsWith('.0')) {
    return fixed.substring(0, fixed.length - 2);
  }
  return fixed;
}

/// Formats an RPE value without trailing `.0` for whole numbers.
String formatRpeLabel(double rpe) {
  if (rpe == rpe.roundToDouble()) {
    return rpe.toStringAsFixed(0);
  }
  return rpe.toStringAsFixed(1);
}

/// Cache of [buildRpePercentTable] results for the default RPE columns.
///
/// Keyed by [maxReps] only — custom [rpeColumns] bypass the cache.
final Map<int, List<RpePercentTableCell>> _rpePercentTableCache =
    <int, List<RpePercentTableCell>>{};

/// Clears the memoized grids (tests / model changes).
void clearRpePercentTableCache() => _rpePercentTableCache.clear();

/// Builds the reference grid for reps `1…[maxReps]` × [rpeColumns].
///
/// When [rpeColumns] is the shared [kRpeHalfStepOptions] list, results are
/// memoized by [maxReps] so UI rebuilds (percent keystrokes) reuse the grid.
List<RpePercentTableCell> buildRpePercentTable({
  int maxReps = kMaxReps,
  List<double> rpeColumns = kRpeHalfStepOptions,
}) {
  if (maxReps < kMinReps || maxReps > kMaxReps) {
    throw ArgumentError.value(maxReps, 'maxReps', 'reps_out_of_range');
  }
  if (rpeColumns.isEmpty) {
    throw ArgumentError.value(rpeColumns, 'rpeColumns', 'must not be empty');
  }

  final useCache = identical(rpeColumns, kRpeHalfStepOptions);
  if (useCache) {
    final cached = _rpePercentTableCache[maxReps];
    if (cached != null) return cached;
  }

  final cells = <RpePercentTableCell>[];
  for (var reps = kMinReps; reps <= maxReps; reps++) {
    for (final rpe in rpeColumns) {
      cells.add(
        RpePercentTableCell(
          reps: reps,
          rpe: rpe,
          fractionOfOneRm: percentOfOneRm(reps: reps, rpe: rpe),
        ),
      );
    }
  }

  if (useCache) {
    _rpePercentTableCache[maxReps] = List<RpePercentTableCell>.unmodifiable(
      cells,
    );
    return _rpePercentTableCache[maxReps]!;
  }
  return cells;
}

/// Exact %1RM for [reps] @ [rpe] (same model as the load / 1RM tools).
RpeTableLookupResult lookupPercentFromRpeReps({
  required int reps,
  required double rpe,
}) {
  final fraction = percentOfOneRm(reps: reps, rpe: rpe);
  return RpeTableLookupResult(
    reps: reps,
    rpe: rpe,
    fractionOfOneRm: fraction,
  );
}

/// Nearest half-step RPE whose model %1RM is closest to [targetPercent] (0–100).
RpeTableLookupResult nearestRpeForPercent({
  required int reps,
  required double targetPercent,
  List<double> rpeOptions = kRpeHalfStepOptions,
}) {
  final error = validateRpeRepsInputs(reps: reps, rpe: kMaxRpe);
  if (error != null) {
    throw ArgumentError.value(reps, 'reps', error);
  }
  final percentError = validatePercentOfOneRmInput(targetPercent);
  if (percentError != null) {
    throw ArgumentError.value(targetPercent, 'targetPercent', percentError);
  }
  if (rpeOptions.isEmpty) {
    throw ArgumentError.value(rpeOptions, 'rpeOptions', 'must not be empty');
  }

  final targetFraction = targetPercent / 100.0;
  double? bestDelta;
  late RpeTableLookupResult best;

  for (final rpe in rpeOptions) {
    final fraction = percentOfOneRm(reps: reps, rpe: rpe);
    final delta = (fraction - targetFraction).abs();
    if (bestDelta == null ||
        delta < bestDelta - 1e-12 ||
        (delta - bestDelta).abs() <= 1e-12 && rpe > best.rpe) {
      bestDelta = delta;
      best = RpeTableLookupResult(
        reps: reps,
        rpe: rpe,
        fractionOfOneRm: fraction,
        matchedExactly: delta <= 1e-9,
      );
    }
  }
  return best;
}

/// Nearest reps whose model %1RM is closest to [targetPercent] (0–100) at [rpe].
RpeTableLookupResult nearestRepsForPercent({
  required double rpe,
  required double targetPercent,
  int minReps = kMinReps,
  int maxReps = kMaxReps,
}) {
  final error = validateRpeRepsInputs(reps: minReps, rpe: rpe);
  if (error != null) {
    throw ArgumentError.value((minReps: minReps, rpe: rpe), 'reps/rpe', error);
  }
  if (maxReps < minReps || maxReps > kMaxReps) {
    throw ArgumentError.value(maxReps, 'maxReps', 'reps_out_of_range');
  }
  final percentError = validatePercentOfOneRmInput(targetPercent);
  if (percentError != null) {
    throw ArgumentError.value(targetPercent, 'targetPercent', percentError);
  }

  final targetFraction = targetPercent / 100.0;
  double? bestDelta;
  late RpeTableLookupResult best;

  for (var reps = minReps; reps <= maxReps; reps++) {
    final fraction = percentOfOneRm(reps: reps, rpe: rpe);
    final delta = (fraction - targetFraction).abs();
    if (bestDelta == null ||
        delta < bestDelta - 1e-12 ||
        (delta - bestDelta).abs() <= 1e-12 && reps < best.reps) {
      bestDelta = delta;
      best = RpeTableLookupResult(
        reps: reps,
        rpe: rpe,
        fractionOfOneRm: fraction,
        matchedExactly: delta <= 1e-9,
      );
    }
  }
  return best;
}
