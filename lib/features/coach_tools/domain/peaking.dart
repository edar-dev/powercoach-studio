/// Educational meet peaking / taper template from a training max.
///
/// Relative volume and top-set % of TM follow a fixed weekly skeleton
/// (accumulation → intensification → deload → taper → meet week). Not
/// individualized programming advice.
library;

import '../../workouts/domain/maximal_load_math.dart';

export '../../workouts/domain/maximal_load_math.dart'
    show applyPercentOfMaximal, roundToIncrement;

/// Phase label for one peaking week.
enum PeakingPhase {
  accumulation,
  intensification,
  deload,
  taper,
  meetWeek,
}

/// Soft weeks-to-meet bounds.
const int kMinPeakingWeeks = 2;
const int kMaxPeakingWeeks = 8;
const int kDefaultPeakingWeeks = 4;

/// Soft training-max bounds (kg). Must be &gt; 0.
const double kMinPeakingTmKg = 0;
const double kMaxPeakingTmKg = 1000;

/// Default opener suggestion as % of training max.
const double kDefaultPeakingOpenerPercent = 91.0;

const double _kLoadIncrementKg = 2.5;

/// Soft opener % bounds for the optional field.
const double kMinPeakingOpenerPercent = 80.0;
const double kMaxPeakingOpenerPercent = 100.0;

/// One week in the peaking plan (ordered farthest-out → meet week).
class PeakingWeek {
  const PeakingWeek({
    required this.weeksOut,
    required this.phase,
    required this.relativeVolumePercent,
    required this.topSetPercentOfTm,
    this.openerPercentOfTm,
  });

  /// e.g. 4 = four weeks before meet; 0 = meet week.
  final int weeksOut;
  final PeakingPhase phase;

  /// Suggested volume vs normal training volume (percent).
  final double relativeVolumePercent;

  /// Suggested top work as % of training max.
  final double topSetPercentOfTm;

  /// Opener % preview (taper) or meet-day opener (meet week).
  final double? openerPercentOfTm;
}

/// Full peaking plan for [trainingMaxKg].
class PeakingPlan {
  const PeakingPlan({
    required this.weeks,
    required this.trainingMaxKg,
  });

  /// Ordered from farthest out → meet week.
  final List<PeakingWeek> weeks;
  final double trainingMaxKg;
}

/// Validates peaking inputs. Returns a stable error code or null.
///
/// Codes: `weeks_out_of_range`, `tm_out_of_range`, `opener_out_of_range`.
String? validatePeakingInputs({
  required int weeksToMeet,
  required double trainingMaxKg,
  double? openerPercent,
}) {
  if (weeksToMeet < kMinPeakingWeeks || weeksToMeet > kMaxPeakingWeeks) {
    return 'weeks_out_of_range';
  }
  if (!trainingMaxKg.isFinite ||
      trainingMaxKg <= kMinPeakingTmKg ||
      trainingMaxKg > kMaxPeakingTmKg) {
    return 'tm_out_of_range';
  }
  if (openerPercent != null) {
    if (!openerPercent.isFinite ||
        openerPercent < kMinPeakingOpenerPercent ||
        openerPercent > kMaxPeakingOpenerPercent) {
      return 'opener_out_of_range';
    }
  }
  return null;
}

/// Builds a peaking week list for [weeksToMeet] (2–8).
///
/// Throws [ArgumentError] when inputs fail [validatePeakingInputs].
PeakingPlan buildPeakingPlan({
  required int weeksToMeet,
  required double trainingMaxKg,
  double openerPercent = kDefaultPeakingOpenerPercent,
}) {
  final error = validatePeakingInputs(
    weeksToMeet: weeksToMeet,
    trainingMaxKg: trainingMaxKg,
    openerPercent: openerPercent,
  );
  if (error != null) {
    throw ArgumentError.value(
      (weeksToMeet, trainingMaxKg, openerPercent),
      'peakingInputs',
      error,
    );
  }

  final weeks = <PeakingWeek>[
    for (var weeksOut = weeksToMeet - 1; weeksOut >= 0; weeksOut--)
      _weekFor(
        weeksOut: weeksOut,
        weeksToMeet: weeksToMeet,
        openerPercent: openerPercent,
      ),
  ];

  return PeakingPlan(weeks: weeks, trainingMaxKg: trainingMaxKg);
}

/// Suggested load for a % of TM, rounded to 2.5 kg.
double peakingLoadKg({
  required double trainingMaxKg,
  required double percentOfTm,
}) {
  return roundToIncrement(
    applyPercentOfMaximal(maximalKg: trainingMaxKg, percent: percentOfTm),
    _kLoadIncrementKg,
  );
}

PeakingWeek _weekFor({
  required int weeksOut,
  required int weeksToMeet,
  required double openerPercent,
}) {
  if (weeksOut == 0) {
    return PeakingWeek(
      weeksOut: 0,
      phase: PeakingPhase.meetWeek,
      relativeVolumePercent: 25,
      topSetPercentOfTm: openerPercent,
      openerPercentOfTm: openerPercent,
    );
  }
  if (weeksOut == 1) {
    return PeakingWeek(
      weeksOut: 1,
      phase: PeakingPhase.taper,
      relativeVolumePercent: 45,
      topSetPercentOfTm: 90,
      openerPercentOfTm: openerPercent,
    );
  }
  if (weeksOut == 2) {
    return const PeakingWeek(
      weeksOut: 2,
      phase: PeakingPhase.deload,
      relativeVolumePercent: 65,
      topSetPercentOfTm: 85,
    );
  }
  if (weeksOut == 3) {
    return const PeakingWeek(
      weeksOut: 3,
      phase: PeakingPhase.intensification,
      relativeVolumePercent: 95,
      topSetPercentOfTm: 88,
    );
  }

  // weeksOut >= 4: accumulation (only present when weeksToMeet >= 5).
  final farthest = weeksToMeet - 1;
  final nearestAccum = 4;
  final span = (farthest - nearestAccum).clamp(0, 100);
  final t = span == 0
      ? 0.5
      : (farthest - weeksOut) / span; // 0 at farthest, 1 at weeksOut==4
  final volume = 105 - 5 * t; // 105 → 100
  final topSet = 80 + 5 * t; // 80 → 85
  return PeakingWeek(
    weeksOut: weeksOut,
    phase: PeakingPhase.accumulation,
    relativeVolumePercent: volume,
    topSetPercentOfTm: topSet,
  );
}
