/// Weekly training volume (tonnage + hard-set counts).
///
/// ## Formulas (v1)
///
/// For each set \(i\) with reps \(r_i\) and load \(w_i\):
///
/// - **set tonnage** = \(r_i \times w_i\)
/// - **session tonnage** = \(\sum r_i w_i\) over counted sets
/// - **weekly tonnage** = session tonnage × [sessionsPerWeek]
/// - **hard sets (session)** = count of sets with `isHardSet == true`
/// - **hard sets (week)** = session hard sets × [sessionsPerWeek]
/// - **average intensity** = session tonnage ÷ total reps
///   (volume-load mean; kg per rep across counted sets)
///
/// When [hardSetsOnly] is `true`, tonnage / reps / intensity use **only** hard
/// sets. Hard-set counts are always based on the `isHardSet` flags (not
/// filtered away).
///
/// Standalone coach calculator — no cloud persistence.
library;

/// Soft bounds for sessions per week.
const int kMinWeeklyVolumeSessions = 1;
const int kMaxWeeklyVolumeSessions = 14;

/// Soft bounds for sets in one session entry list.
const int kMinWeeklyVolumeSets = 1;
const int kMaxWeeklyVolumeSets = 30;

/// Soft bounds for reps per set.
const int kMinWeeklyVolumeReps = 1;
const int kMaxWeeklyVolumeReps = 100;

/// Soft load bounds (kg). Must be &gt; [kMinWeeklyVolumeLoadKg].
const double kMinWeeklyVolumeLoadKg = 0;
const double kMaxWeeklyVolumeLoadKg = 1000;

/// One working set in a session (or week template).
class WeeklyVolumeSet {
  const WeeklyVolumeSet({
    required this.reps,
    required this.loadKg,
    this.isHardSet = false,
  });

  final int reps;
  final double loadKg;

  /// Coach-marked hard set (typically RPE ≥ ~8). Used for counts and optional
  /// tonnage filter — the domain does not infer RPE from load.
  final bool isHardSet;

  /// \(reps \times load\).
  double get tonnageKg => reps * loadKg;
}

/// Aggregated session + weekly volume metrics.
class WeeklyVolumeResult {
  const WeeklyVolumeResult({
    required this.sessionTonnageKg,
    required this.weeklyTonnageKg,
    required this.sessionHardSets,
    required this.weeklyHardSets,
    required this.averageIntensityKg,
    required this.sessionTotalReps,
    required this.setsCounted,
    required this.sessionsPerWeek,
  });

  /// \(\sum reps \times load\) for counted sets in one session.
  final double sessionTonnageKg;

  /// [sessionTonnageKg] × [sessionsPerWeek].
  final double weeklyTonnageKg;

  /// Hard sets in one session (flag count, unfiltered).
  final int sessionHardSets;

  /// [sessionHardSets] × [sessionsPerWeek].
  final int weeklyHardSets;

  /// Session tonnage ÷ total reps (0 when no reps counted).
  final double averageIntensityKg;

  /// \(\sum reps\) over counted sets.
  final int sessionTotalReps;

  /// Number of sets that contributed to tonnage.
  final int setsCounted;

  final int sessionsPerWeek;
}

/// Validates weekly-volume inputs. Returns a stable error code or `null`.
///
/// Codes: `sets_empty`, `sets_out_of_range`, `reps_out_of_range`,
/// `load_out_of_range`, `sessions_out_of_range`, `no_counted_sets`.
String? validateWeeklyVolumeInputs({
  required List<WeeklyVolumeSet> sets,
  required int sessionsPerWeek,
  bool hardSetsOnly = false,
}) {
  if (sets.isEmpty) return 'sets_empty';
  if (sets.length < kMinWeeklyVolumeSets ||
      sets.length > kMaxWeeklyVolumeSets) {
    return 'sets_out_of_range';
  }
  if (sessionsPerWeek < kMinWeeklyVolumeSessions ||
      sessionsPerWeek > kMaxWeeklyVolumeSessions) {
    return 'sessions_out_of_range';
  }

  var counted = 0;
  for (final set in sets) {
    if (set.reps < kMinWeeklyVolumeReps || set.reps > kMaxWeeklyVolumeReps) {
      return 'reps_out_of_range';
    }
    if (!set.loadKg.isFinite ||
        set.loadKg <= kMinWeeklyVolumeLoadKg ||
        set.loadKg > kMaxWeeklyVolumeLoadKg) {
      return 'load_out_of_range';
    }
    if (!hardSetsOnly || set.isHardSet) {
      counted++;
    }
  }
  if (counted == 0) return 'no_counted_sets';
  return null;
}

/// Computes session + weekly tonnage and hard-set metrics.
///
/// Throws [ArgumentError] when inputs fail [validateWeeklyVolumeInputs].
WeeklyVolumeResult calculateWeeklyVolume({
  required List<WeeklyVolumeSet> sets,
  required int sessionsPerWeek,
  bool hardSetsOnly = false,
}) {
  final error = validateWeeklyVolumeInputs(
    sets: sets,
    sessionsPerWeek: sessionsPerWeek,
    hardSetsOnly: hardSetsOnly,
  );
  if (error != null) {
    throw ArgumentError.value(
      (sets, sessionsPerWeek, hardSetsOnly),
      'weeklyVolumeInputs',
      error,
    );
  }

  var sessionTonnage = 0.0;
  var totalReps = 0;
  var setsCounted = 0;
  var sessionHardSets = 0;

  for (final set in sets) {
    if (set.isHardSet) sessionHardSets++;
    if (hardSetsOnly && !set.isHardSet) continue;
    sessionTonnage += set.tonnageKg;
    totalReps += set.reps;
    setsCounted++;
  }

  final weeklyTonnage = sessionTonnage * sessionsPerWeek;
  final weeklyHardSets = sessionHardSets * sessionsPerWeek;
  final avgIntensity = totalReps > 0 ? sessionTonnage / totalReps : 0.0;

  return WeeklyVolumeResult(
    sessionTonnageKg: sessionTonnage,
    weeklyTonnageKg: weeklyTonnage,
    sessionHardSets: sessionHardSets,
    weeklyHardSets: weeklyHardSets,
    averageIntensityKg: avgIntensity,
    sessionTotalReps: totalReps,
    setsCounted: setsCounted,
    sessionsPerWeek: sessionsPerWeek,
  );
}

/// Formats a display-friendly number (trim trailing zeros).
String formatWeeklyVolumeNumber(double value, {int maxDecimals = 1}) {
  if ((value - value.roundToDouble()).abs() < 1e-9) {
    return value.round().toString();
  }
  var text = value.toStringAsFixed(maxDecimals);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'0+$'), '');
    text = text.replaceFirst(RegExp(r'\.$'), '');
  }
  return text;
}
