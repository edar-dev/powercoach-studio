/// Deep-link / share query prefill for public coach tools (`?w=&reps=&rpe=`).
///
/// Parses [Uri.queryParameters] into typed fields. Invalid values are ignored
/// (left null) so the calculators keep their defaults.
library;

import 'rpe_conversion_table.dart';
import 'rpe_percent_1rm.dart';

/// Parsed query prefill for coach tool screens.
class CoachToolQueryPrefill {
  const CoachToolQueryPrefill({
    this.weightKg,
    this.reps,
    this.rpe,
    this.percentOfOneRm,
    this.durationSec,
  });

  /// Mass in kilograms from `w` / `weight` (tool-specific meaning).
  final double? weightKg;

  /// Reps from `reps`.
  final int? reps;

  /// RPE from `rpe` (snapped to nearest half-step when close).
  final double? rpe;

  /// Percent of 1RM (0–100) from `pct` / `percent`.
  final double? percentOfOneRm;

  /// Rest duration seconds from `sec` / `duration`.
  final int? durationSec;

  bool get isEmpty =>
      weightKg == null &&
      reps == null &&
      rpe == null &&
      percentOfOneRm == null &&
      durationSec == null;

  /// Serializes non-null fields to compact shareable query params.
  ///
  /// Emits `w`, `reps`, `rpe`, `pct`, `sec` when set.
  Map<String, String> toQuery() {
    final map = <String, String>{};
    final w = weightKg;
    if (w != null) map['w'] = _compactQueryNumber(w);
    final r = reps;
    if (r != null) map['reps'] = r.toString();
    final pe = rpe;
    if (pe != null) map['rpe'] = _compactQueryNumber(pe);
    final pct = percentOfOneRm;
    if (pct != null) map['pct'] = _compactQueryNumber(pct);
    final sec = durationSec;
    if (sec != null) map['sec'] = sec.toString();
    return map;
  }

  /// Parses query map keys used by shareable tool URLs.
  ///
  /// Supported keys:
  /// - `w` / `weight` — positive finite kg
  /// - `reps` — integer in [kMinReps]…[kMaxReps]
  /// - `rpe` — 6…10, snapped to [kRpeHalfStepOptions]
  /// - `pct` / `percent` — 30…100
  /// - `sec` / `duration` — positive integer seconds
  factory CoachToolQueryPrefill.fromQuery(Map<String, String> query) {
    if (query.isEmpty) return const CoachToolQueryPrefill();

    return CoachToolQueryPrefill(
      weightKg: _parsePositiveMass(query['w'] ?? query['weight']),
      reps: _parseReps(query['reps']),
      rpe: _parseRpe(query['rpe']),
      percentOfOneRm: _parsePercent(query['pct'] ?? query['percent']),
      durationSec: _parsePositiveInt(query['sec'] ?? query['duration']),
    );
  }

  static double? _parsePositiveMass(String? raw) {
    final n = _parseNumber(raw);
    if (n == null || !n.isFinite || n <= 0) return null;
    return n;
  }

  static int? _parseReps(String? raw) {
    final n = _parsePositiveInt(raw);
    if (n == null) return null;
    if (n < kMinReps || n > kMaxReps) return null;
    return n;
  }

  static double? _parseRpe(String? raw) {
    final n = _parseNumber(raw);
    if (n == null || !n.isFinite) return null;
    if (n < kMinRpe || n > kMaxRpe) return null;

    double? best;
    var bestDelta = double.infinity;
    for (final option in kRpeHalfStepOptions) {
      final delta = (option - n).abs();
      if (delta < bestDelta) {
        bestDelta = delta;
        best = option;
      }
    }
    // Accept only when within a quarter-step of a half-step option.
    if (best == null || bestDelta > 0.26) return null;
    return best;
  }

  static double? _parsePercent(String? raw) {
    final n = _parseNumber(raw);
    if (n == null || !n.isFinite) return null;
    if (n < kMinPercentOfOneRm || n > kMaxPercentOfOneRm) return null;
    return n;
  }

  static int? _parsePositiveInt(String? raw) {
    final n = _parseNumber(raw);
    if (n == null || !n.isFinite) return null;
    if ((n - n.roundToDouble()).abs() > 1e-9) return null;
    final i = n.round();
    if (i <= 0) return null;
    return i;
  }

  static double? _parseNumber(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim().replaceAll(',', '.');
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed);
  }

  static String _compactQueryNumber(double value) {
    if (!value.isFinite) return value.toString();
    if ((value - value.roundToDouble()).abs() < 1e-9) {
      return value.round().toString();
    }
    var text = value.toStringAsFixed(4);
    text = text.replaceFirst(RegExp(r'0+$'), '');
    text = text.replaceFirst(RegExp(r'\.$'), '');
    return text;
  }
}
