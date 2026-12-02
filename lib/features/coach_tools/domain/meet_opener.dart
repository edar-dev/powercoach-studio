/// Meet-day opener / 2nd / 3rd attempt planner from a 1RM or recent best.
///
/// ## Default scheme (v1)
///
/// - Opener % is the user buffer (typically 90–92% of the reference max).
/// - Risk profile spaces 2nd and 3rd between the opener and ~100% (or a light
///   PR attempt when aggressive).
/// - Loads round to the nearest **2.5 kg** bar step.
library;

import '../../workouts/domain/maximal_load_math.dart';

/// Competition lift used only for labeling in the UI.
enum MeetLift {
  squat,
  bench,
  deadlift,
}

/// How aggressively 2nd / 3rd jump toward (or past) the reference max.
enum MeetOpenerRiskProfile {
  conservative,
  balanced,
  aggressive,
}

/// Risk band shown under each attempt (UI maps to localized copy).
enum MeetAttemptRiskBand {
  low,
  medium,
  high,
  maximal,
}

/// One attempt in the three-attempt plan.
class MeetAttempt {
  const MeetAttempt({
    required this.attemptNumber,
    required this.loadKg,
    required this.percentOfMax,
    required this.riskBand,
  });

  /// 1 = opener, 2 = second, 3 = third.
  final int attemptNumber;

  /// Rounded load in kilograms.
  final double loadKg;

  /// Percent of the reference max before rounding (0–110+).
  final double percentOfMax;

  final MeetAttemptRiskBand riskBand;
}

/// Full opener plan for a single lift.
class MeetOpenerPlan {
  const MeetOpenerPlan({
    required this.attempts,
    required this.incrementKg,
  });

  final List<MeetAttempt> attempts;
  final double incrementKg;

  MeetAttempt get opener => attempts[0];
  MeetAttempt get second => attempts[1];
  MeetAttempt get third => attempts[2];
}

/// Soft reference-max bounds accepted by the calculator UI (kg).
const double kMinMeetOpenerMaxKg = 0;
const double kMaxMeetOpenerMaxKg = 1000;

/// Opener buffer % bounds (of reference max).
const double kMinMeetOpenerBufferPercent = 85;
const double kMaxMeetOpenerBufferPercent = 97;

/// Default opener buffer for balanced meet openers.
const double kDefaultMeetOpenerBufferPercent = 91;

/// Plate-friendly rounding for meet attempts.
const double kDefaultMeetOpenerIncrementKg = 2.5;

/// Suggested buffer presets for the UI.
const List<double> kMeetOpenerBufferPresets = [
  88,
  90,
  91,
  92,
  93,
  95,
];

/// Linear interpolation helper.
double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Percent-of-max triple for [bufferPercent] under [risk].
///
/// Balanced + 91% → ~91 / 96 / 100 (matches Stitch opener mock).
({double opener, double second, double third}) meetOpenerPercents({
  required double bufferPercent,
  required MeetOpenerRiskProfile risk,
}) {
  switch (risk) {
    case MeetOpenerRiskProfile.conservative:
      return (
        opener: bufferPercent,
        second: _lerp(bufferPercent, 100, 0.40),
        third: _lerp(bufferPercent, 100, 0.75),
      );
    case MeetOpenerRiskProfile.balanced:
      return (
        opener: bufferPercent,
        second: _lerp(bufferPercent, 100, 0.55),
        third: 100,
      );
    case MeetOpenerRiskProfile.aggressive:
      return (
        opener: bufferPercent,
        second: _lerp(bufferPercent, 100, 0.70),
        third: 100 + (100 - bufferPercent) * 0.25,
      );
  }
}

MeetAttemptRiskBand _riskBandForAttempt({
  required int attemptNumber,
  required MeetOpenerRiskProfile risk,
  required double percentOfMax,
}) {
  if (attemptNumber == 1) return MeetAttemptRiskBand.low;
  if (attemptNumber == 2) return MeetAttemptRiskBand.medium;
  if (percentOfMax >= 100 || risk == MeetOpenerRiskProfile.aggressive) {
    return MeetAttemptRiskBand.maximal;
  }
  return MeetAttemptRiskBand.high;
}

/// Validates opener inputs. Returns a stable error code or `null` when OK.
///
/// Codes: `max_out_of_range`, `buffer_out_of_range`.
String? validateMeetOpenerInputs({
  required double maxKg,
  required double bufferPercent,
}) {
  if (!maxKg.isFinite ||
      maxKg <= kMinMeetOpenerMaxKg ||
      maxKg > kMaxMeetOpenerMaxKg) {
    return 'max_out_of_range';
  }
  if (!bufferPercent.isFinite ||
      bufferPercent < kMinMeetOpenerBufferPercent ||
      bufferPercent > kMaxMeetOpenerBufferPercent) {
    return 'buffer_out_of_range';
  }
  return null;
}

/// Builds opener / 2nd / 3rd from [maxKg] (1RM or recent best).
///
/// Throws [ArgumentError] when inputs fail [validateMeetOpenerInputs].
MeetOpenerPlan buildMeetOpenerPlan({
  required double maxKg,
  double bufferPercent = kDefaultMeetOpenerBufferPercent,
  MeetOpenerRiskProfile risk = MeetOpenerRiskProfile.balanced,
  double incrementKg = kDefaultMeetOpenerIncrementKg,
}) {
  final error = validateMeetOpenerInputs(
    maxKg: maxKg,
    bufferPercent: bufferPercent,
  );
  if (error != null) {
    throw ArgumentError.value(
      (maxKg, bufferPercent),
      'meetOpenerInputs',
      error,
    );
  }

  final percents = meetOpenerPercents(
    bufferPercent: bufferPercent,
    risk: risk,
  );
  final rawPercents = [percents.opener, percents.second, percents.third];

  final attempts = <MeetAttempt>[];
  double? previousLoad;
  for (var i = 0; i < rawPercents.length; i++) {
    final percent = rawPercents[i];
    var load = roundToIncrement(
      applyPercentOfMaximal(maximalKg: maxKg, percent: percent),
      incrementKg,
    );
    // Keep the sequence strictly ascending when rounding collapses neighbors.
    if (previousLoad != null && load <= previousLoad) {
      load = roundToIncrement(previousLoad + incrementKg, incrementKg);
    }
    previousLoad = load;
    final attemptNumber = i + 1;
    attempts.add(
      MeetAttempt(
        attemptNumber: attemptNumber,
        loadKg: load,
        percentOfMax: percent,
        riskBand: _riskBandForAttempt(
          attemptNumber: attemptNumber,
          risk: risk,
          percentOfMax: percent,
        ),
      ),
    );
  }

  return MeetOpenerPlan(attempts: attempts, incrementKg: incrementKg);
}
