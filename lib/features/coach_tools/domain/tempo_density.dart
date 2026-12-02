/// Tempo / density calculator for a working set block.
///
/// ## Formulas (v1)
///
/// Given sets, reps, load (kg), rest between sets (sec), and either a tempo
/// string (`ecc-pause-conc-pause`, e.g. `3-1-2-0`) or an explicit TUT per set:
///
/// - **tonnage** = sets × reps × loadKg
/// - **tempoSecondsPerRep** = sum of the four tempo phases
/// - **tutPerSetSec** = tutOverride ?? reps × tempoSecondsPerRep
/// - **workTimeSec** = sets × tutPerSetSec
/// - **restTimeSec** = max(0, sets − 1) × restBetweenSetsSec
/// - **totalTimeSec** = workTimeSec + restTimeSec
/// - **workDensityKgPerMin** = tonnage / (workTimeSec / 60) — kg per minute of
///   *work only* (primary UI “Density (work)”)
/// - **sessionDensityKgPerMin** = tonnage / (totalTimeSec / 60) — kg per minute
///   of the block including rest (UI “Session (with rest)”)
/// - **workRestRatio** = workTimeSec : restTimeSec (normalized to `1 : X` when
///   work > 0; `1 : 0` when there is no rest)
///
/// Standalone coach calculator only — does **not** reintroduce workout-builder
/// density/EMOM chrome.
library;

/// Soft bounds accepted by the calculator UI.
const int kMinTempoDensitySets = 1;
const int kMaxTempoDensitySets = 20;

const int kMinTempoDensityReps = 1;
const int kMaxTempoDensityReps = 50;

const double kMinTempoDensityLoadKg = 0;
const double kMaxTempoDensityLoadKg = 1000;

const double kMinTempoDensityRestSec = 0;
const double kMaxTempoDensityRestSec = 600;

const double kMinTempoDensityTutPerSetSec = 0;
const double kMaxTempoDensityTutPerSetSec = 600;

const double kMinTempoPhaseSec = 0;
const double kMaxTempoPhaseSec = 30;

/// How the coach supplies time-under-tension for each set.
enum TempoDensityInputMode {
  /// Four-phase tempo string such as `3-1-2-0`.
  tempo,

  /// Explicit seconds of TUT per set (overrides tempo).
  tutPerSet,
}

/// Parsed four-phase tempo (`ecc`, pause after ecc, `conc`, pause after conc).
class TempoPhases {
  const TempoPhases({
    required this.eccentric,
    required this.pauseAfterEccentric,
    required this.concentric,
    required this.pauseAfterConcentric,
  });

  final double eccentric;
  final double pauseAfterEccentric;
  final double concentric;
  final double pauseAfterConcentric;

  /// Seconds per repetition.
  double get secondsPerRep =>
      eccentric + pauseAfterEccentric + concentric + pauseAfterConcentric;
}

/// Computed outputs for a set block.
class TempoDensityResult {
  const TempoDensityResult({
    required this.tonnageKg,
    required this.tutPerSetSec,
    required this.workTimeSec,
    required this.restTimeSec,
    required this.totalTimeSec,
    required this.workDensityKgPerMin,
    required this.sessionDensityKgPerMin,
    required this.workRestRatioNormalized,
  });

  /// Total volume: sets × reps × load.
  final double tonnageKg;

  /// Time under tension for one set (seconds).
  final double tutPerSetSec;

  /// Aggregate work time across all sets (seconds).
  final double workTimeSec;

  /// Aggregate rest between sets (seconds). Zero for a single set.
  final double restTimeSec;

  /// Work + rest (seconds).
  final double totalTimeSec;

  /// Tonnage per minute of **work** only (excludes rest).
  final double workDensityKgPerMin;

  /// Tonnage per minute of work + rest (session / block density).
  final double sessionDensityKgPerMin;

  /// Rest / work when work > 0 (so display is `1 : workRestRatioNormalized`).
  /// Zero when there is no rest.
  final double workRestRatioNormalized;
}

/// Parses a tempo string into four non-negative phases.
///
/// Accepts `3-1-2-0`, `3 - 1 - 2 - 0`, and decimal phases (`2.5-0-1-0`).
/// Returns `null` when the string is empty, malformed, out of phase bounds,
/// or sums to zero seconds per rep.
TempoPhases? parseTempoString(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final parts = trimmed
      .split(RegExp(r'\s*-\s*'))
      .map((p) => p.trim().replaceAll(',', '.'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.length != 4) return null;

  final values = <double>[];
  for (final part in parts) {
    final v = double.tryParse(part);
    if (v == null) return null;
    if (v < kMinTempoPhaseSec || v > kMaxTempoPhaseSec) return null;
    values.add(v);
  }

  final phases = TempoPhases(
    eccentric: values[0],
    pauseAfterEccentric: values[1],
    concentric: values[2],
    pauseAfterConcentric: values[3],
  );
  if (phases.secondsPerRep <= 0) return null;
  return phases;
}

/// Validates calculator inputs. Returns a stable error code or `null` when OK.
///
/// Codes: `sets_out_of_range`, `reps_out_of_range`, `load_out_of_range`,
/// `rest_out_of_range`, `tut_out_of_range`, `tempo_invalid`,
/// `work_time_zero`.
String? validateTempoDensityInputs({
  required int sets,
  required int reps,
  required double loadKg,
  required double restBetweenSetsSec,
  required TempoDensityInputMode mode,
  String? tempoString,
  double? tutPerSetSec,
}) {
  if (sets < kMinTempoDensitySets || sets > kMaxTempoDensitySets) {
    return 'sets_out_of_range';
  }
  if (reps < kMinTempoDensityReps || reps > kMaxTempoDensityReps) {
    return 'reps_out_of_range';
  }
  if (loadKg <= kMinTempoDensityLoadKg || loadKg > kMaxTempoDensityLoadKg) {
    return 'load_out_of_range';
  }
  if (restBetweenSetsSec < kMinTempoDensityRestSec ||
      restBetweenSetsSec > kMaxTempoDensityRestSec) {
    return 'rest_out_of_range';
  }

  switch (mode) {
    case TempoDensityInputMode.tempo:
      final phases = parseTempoString(tempoString ?? '');
      if (phases == null) return 'tempo_invalid';
      break;
    case TempoDensityInputMode.tutPerSet:
      final tut = tutPerSetSec;
      if (tut == null ||
          tut <= kMinTempoDensityTutPerSetSec ||
          tut > kMaxTempoDensityTutPerSetSec) {
        return 'tut_out_of_range';
      }
      break;
  }

  return null;
}

double _resolveTutPerSetSec({
  required int reps,
  required TempoDensityInputMode mode,
  String? tempoString,
  double? tutPerSetSec,
}) {
  switch (mode) {
    case TempoDensityInputMode.tempo:
      final phases = parseTempoString(tempoString ?? '');
      if (phases == null) {
        throw StateError('tempo_invalid');
      }
      return reps * phases.secondsPerRep;
    case TempoDensityInputMode.tutPerSet:
      return tutPerSetSec!;
  }
}

/// Computes work:rest and density metrics for a set block.
///
/// Throws [ArgumentError] when inputs fail [validateTempoDensityInputs].
TempoDensityResult calculateTempoDensity({
  required int sets,
  required int reps,
  required double loadKg,
  required double restBetweenSetsSec,
  required TempoDensityInputMode mode,
  String? tempoString,
  double? tutPerSetSec,
}) {
  final error = validateTempoDensityInputs(
    sets: sets,
    reps: reps,
    loadKg: loadKg,
    restBetweenSetsSec: restBetweenSetsSec,
    mode: mode,
    tempoString: tempoString,
    tutPerSetSec: tutPerSetSec,
  );
  if (error != null) {
    throw ArgumentError.value(
      (sets, reps, loadKg, restBetweenSetsSec, mode, tempoString, tutPerSetSec),
      'tempoDensityInputs',
      error,
    );
  }

  final tut = _resolveTutPerSetSec(
    reps: reps,
    mode: mode,
    tempoString: tempoString,
    tutPerSetSec: tutPerSetSec,
  );
  final workTimeSec = sets * tut;
  if (workTimeSec <= 0) {
    throw ArgumentError.value(workTimeSec, 'workTimeSec', 'work_time_zero');
  }

  final restTimeSec =
      sets <= 1 ? 0.0 : (sets - 1) * restBetweenSetsSec;
  final totalTimeSec = workTimeSec + restTimeSec;
  final tonnageKg = sets * reps * loadKg;
  final workDensityKgPerMin = tonnageKg / (workTimeSec / 60.0);
  final sessionDensityKgPerMin = tonnageKg / (totalTimeSec / 60.0);
  final workRestRatioNormalized =
      restTimeSec <= 0 ? 0.0 : restTimeSec / workTimeSec;

  return TempoDensityResult(
    tonnageKg: tonnageKg,
    tutPerSetSec: tut,
    workTimeSec: workTimeSec,
    restTimeSec: restTimeSec,
    totalTimeSec: totalTimeSec,
    workDensityKgPerMin: workDensityKgPerMin,
    sessionDensityKgPerMin: sessionDensityKgPerMin,
    workRestRatioNormalized: workRestRatioNormalized,
  );
}

/// Formats a display-friendly number (trim trailing zeros).
String formatTempoDensityNumber(double value, {int maxDecimals = 1}) {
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
