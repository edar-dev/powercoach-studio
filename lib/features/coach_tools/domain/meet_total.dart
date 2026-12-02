/// Meet total / SBD synergy calculator.
///
/// ## Default scheme (v1)
///
/// - Total = squat + bench + deadlift (all positive loads required).
/// - Each lift contributes `lift / total * 100` percent.
/// - Optional goal total yields a signed gap (`total − goal`).
/// - Synergy insight flags the dominant lift when one exceeds 40% of total.
library;

import 'meet_opener.dart';

export 'meet_opener.dart' show MeetLift;

/// Soft lift load bounds accepted by the calculator UI (kg).
const double kMinMeetTotalLiftKg = 0;
const double kMaxMeetTotalLiftKg = 1000;

/// Soft goal total bounds (kg).
const double kMinMeetTotalGoalKg = 0;
const double kMaxMeetTotalGoalKg = 3000;

/// Percent share threshold for calling a lift "dominant".
const double kMeetTotalDominantSharePercent = 40;

/// Contribution of one lift to the meet total.
class MeetTotalLiftShare {
  const MeetTotalLiftShare({
    required this.lift,
    required this.loadKg,
    required this.percentOfTotal,
  });

  final MeetLift lift;
  final double loadKg;

  /// 0–100 share of [MeetTotalResult.totalKg].
  final double percentOfTotal;
}

/// Machine-readable synergy hint for the UI to localize.
enum MeetTotalSynergyHint {
  /// No single lift above the dominant threshold.
  balanced,

  /// One lift contributes ≥ [kMeetTotalDominantSharePercent].
  squatDominant,
  benchDominant,
  deadliftDominant,
}

/// Full meet-total breakdown.
class MeetTotalResult {
  const MeetTotalResult({
    required this.totalKg,
    required this.shares,
    required this.synergyHint,
    this.goalTotalKg,
    this.gapVsGoalKg,
  });

  final double totalKg;
  final List<MeetTotalLiftShare> shares;
  final MeetTotalSynergyHint synergyHint;
  final double? goalTotalKg;

  /// `totalKg − goalTotalKg` when a goal is set; otherwise null.
  final double? gapVsGoalKg;

  MeetTotalLiftShare shareFor(MeetLift lift) =>
      shares.firstWhere((s) => s.lift == lift);
}

bool _inLiftRange(double v) =>
    v.isFinite && v > kMinMeetTotalLiftKg && v <= kMaxMeetTotalLiftKg;

/// Validates meet-total inputs. Returns a stable error code or `null` when OK.
///
/// Codes: `lift_out_of_range`, `goal_out_of_range`.
String? validateMeetTotalInputs({
  required double squatKg,
  required double benchKg,
  required double deadliftKg,
  double? goalTotalKg,
}) {
  for (final load in [squatKg, benchKg, deadliftKg]) {
    if (!_inLiftRange(load)) return 'lift_out_of_range';
  }
  if (goalTotalKg != null) {
    if (!goalTotalKg.isFinite ||
        goalTotalKg <= kMinMeetTotalGoalKg ||
        goalTotalKg > kMaxMeetTotalGoalKg) {
      return 'goal_out_of_range';
    }
  }
  return null;
}

MeetTotalSynergyHint _synergyHint(List<MeetTotalLiftShare> shares) {
  MeetTotalLiftShare? dominant;
  for (final share in shares) {
    if (share.percentOfTotal >= kMeetTotalDominantSharePercent) {
      if (dominant == null ||
          share.percentOfTotal > dominant.percentOfTotal) {
        dominant = share;
      }
    }
  }
  if (dominant == null) return MeetTotalSynergyHint.balanced;
  switch (dominant.lift) {
    case MeetLift.squat:
      return MeetTotalSynergyHint.squatDominant;
    case MeetLift.bench:
      return MeetTotalSynergyHint.benchDominant;
    case MeetLift.deadlift:
      return MeetTotalSynergyHint.deadliftDominant;
  }
}

/// Builds SBD total, % shares, and optional gap vs goal.
///
/// Throws [ArgumentError] when inputs fail [validateMeetTotalInputs].
MeetTotalResult calculateMeetTotal({
  required double squatKg,
  required double benchKg,
  required double deadliftKg,
  double? goalTotalKg,
}) {
  final error = validateMeetTotalInputs(
    squatKg: squatKg,
    benchKg: benchKg,
    deadliftKg: deadliftKg,
    goalTotalKg: goalTotalKg,
  );
  if (error != null) {
    throw ArgumentError.value(
      (squatKg, benchKg, deadliftKg, goalTotalKg),
      'meetTotalInputs',
      error,
    );
  }

  final total = squatKg + benchKg + deadliftKg;
  final shares = [
    MeetTotalLiftShare(
      lift: MeetLift.squat,
      loadKg: squatKg,
      percentOfTotal: squatKg / total * 100,
    ),
    MeetTotalLiftShare(
      lift: MeetLift.bench,
      loadKg: benchKg,
      percentOfTotal: benchKg / total * 100,
    ),
    MeetTotalLiftShare(
      lift: MeetLift.deadlift,
      loadKg: deadliftKg,
      percentOfTotal: deadliftKg / total * 100,
    ),
  ];

  return MeetTotalResult(
    totalKg: total,
    shares: shares,
    synergyHint: _synergyHint(shares),
    goalTotalKg: goalTotalKg,
    gapVsGoalKg: goalTotalKg == null ? null : total - goalTotalKg,
  );
}
