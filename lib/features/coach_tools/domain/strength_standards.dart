/// Approximate RAW strength standards by bodyweight / sex / lift.
///
/// Table data is Strength Level–inspired (`[kStrengthStandardsSourceId]`).
/// Loads are interpolated between BW anchors and rounded to 2.5 kg.
library;

import '../../workouts/domain/maximal_load_math.dart';
import 'strength_points.dart' show StrengthDivision;

export 'strength_points.dart' show StrengthDivision;

/// Competition lift for standards lookup.
enum StrengthStandardLift { squat, bench, deadlift }

/// Performance band (novice → elite). Untrained is omitted to keep UI tight.
enum StrengthStandardLevel { novice, intermediate, advanced, elite }

/// Soft BW bounds accepted by the calculator UI (kg).
const double kMinStrengthStandardsBwKg = 40.0;
const double kMaxStrengthStandardsBwKg = 180.0;

/// Soft load bounds for optional "your lift" classification (kg).
const double kMinStrengthStandardsLiftKg = 0.0;
const double kMaxStrengthStandardsLiftKg = 1000.0;

/// Machine-readable source id shown via l10n disclaimer.
const String kStrengthStandardsSourceId = 'strength_level_inspired_v1';

const double _kLoadIncrementKg = 2.5;

/// One level row in the standards table at the resolved bodyweight.
class StrengthStandardsRow {
  const StrengthStandardsRow({
    required this.level,
    required this.loadKg,
  });

  final StrengthStandardLevel level;

  /// Estimated standard load at the athlete bodyweight (kg).
  final double loadKg;
}

/// Full standards lookup outcome.
class StrengthStandardsResult {
  const StrengthStandardsResult({
    required this.rows,
    required this.sourceId,
    this.classifiedLevel,
    this.belowNovice = false,
  });

  final List<StrengthStandardsRow> rows;

  /// Highest level whose standard ≤ the optional user lift; null if below novice
  /// or when no lift was provided.
  final StrengthStandardLevel? classifiedLevel;

  /// True when a user lift was provided but sits below the novice standard.
  final bool belowNovice;

  final String sourceId;
}

/// Validates BW (required) and optional lift. Returns a stable error code or null.
///
/// Codes: `bodyweight_out_of_range`, `lift_out_of_range`.
String? validateStrengthStandardsInputs({
  required double bodyweightKg,
  double? liftKg,
}) {
  if (!bodyweightKg.isFinite ||
      bodyweightKg < kMinStrengthStandardsBwKg ||
      bodyweightKg > kMaxStrengthStandardsBwKg) {
    return 'bodyweight_out_of_range';
  }
  if (liftKg != null) {
    if (!liftKg.isFinite ||
        liftKg <= kMinStrengthStandardsLiftKg ||
        liftKg > kMaxStrengthStandardsLiftKg) {
      return 'lift_out_of_range';
    }
  }
  return null;
}

/// Looks up novice→elite standards, optionally classifying [liftKg].
///
/// Throws [ArgumentError] when inputs fail [validateStrengthStandardsInputs].
StrengthStandardsResult lookupStrengthStandards({
  required StrengthDivision division,
  required StrengthStandardLift lift,
  required double bodyweightKg,
  double? liftKg,
}) {
  final error = validateStrengthStandardsInputs(
    bodyweightKg: bodyweightKg,
    liftKg: liftKg,
  );
  if (error != null) {
    throw ArgumentError.value(
      (bodyweightKg, liftKg),
      'strengthStandardsInputs',
      error,
    );
  }

  final anchors = _anchorsFor(division: division, lift: lift);
  final loads = _interpolateLoads(anchors: anchors, bodyweightKg: bodyweightKg);
  final levels = StrengthStandardLevel.values;
  final rows = <StrengthStandardsRow>[
    for (var i = 0; i < levels.length; i++)
      StrengthStandardsRow(
        level: levels[i],
        loadKg: roundToIncrement(loads[i], _kLoadIncrementKg),
      ),
  ];

  StrengthStandardLevel? classified;
  var belowNovice = false;
  if (liftKg != null) {
    final roundedLift = liftKg;
    if (roundedLift < rows.first.loadKg) {
      belowNovice = true;
    } else {
      classified = StrengthStandardLevel.novice;
      for (final row in rows) {
        if (roundedLift >= row.loadKg) {
          classified = row.level;
        }
      }
    }
  }

  return StrengthStandardsResult(
    rows: rows,
    classifiedLevel: classified,
    belowNovice: belowNovice,
    sourceId: kStrengthStandardsSourceId,
  );
}

class _BwAnchor {
  const _BwAnchor(this.bwKg, this.levels);
  final double bwKg;

  /// [novice, intermediate, advanced, elite] loads at this BW.
  final List<double> levels;
}

List<_BwAnchor> _anchorsFor({
  required StrengthDivision division,
  required StrengthStandardLift lift,
}) {
  switch (division) {
    case StrengthDivision.male:
      switch (lift) {
        case StrengthStandardLift.squat:
          return _maleSquat;
        case StrengthStandardLift.bench:
          return _maleBench;
        case StrengthStandardLift.deadlift:
          return _maleDeadlift;
      }
    case StrengthDivision.female:
      switch (lift) {
        case StrengthStandardLift.squat:
          return _femaleSquat;
        case StrengthStandardLift.bench:
          return _femaleBench;
        case StrengthStandardLift.deadlift:
          return _femaleDeadlift;
      }
  }
}

List<double> _interpolateLoads({
  required List<_BwAnchor> anchors,
  required double bodyweightKg,
}) {
  final first = anchors.first;
  final last = anchors.last;
  if (bodyweightKg <= first.bwKg) {
    return List<double>.from(first.levels);
  }
  if (bodyweightKg >= last.bwKg) {
    return List<double>.from(last.levels);
  }

  for (var i = 0; i < anchors.length - 1; i++) {
    final lo = anchors[i];
    final hi = anchors[i + 1];
    if (bodyweightKg >= lo.bwKg && bodyweightKg <= hi.bwKg) {
      final t = (bodyweightKg - lo.bwKg) / (hi.bwKg - lo.bwKg);
      return [
        for (var j = 0; j < lo.levels.length; j++)
          lo.levels[j] + (hi.levels[j] - lo.levels[j]) * t,
      ];
    }
  }
  return List<double>.from(last.levels);
}

// --- Male anchors (BW → [novice, intermediate, advanced, elite]) ---

const _maleSquat = <_BwAnchor>[
  _BwAnchor(60, [80, 115, 155, 200]),
  _BwAnchor(75, [100, 140, 185, 235]),
  _BwAnchor(90, [115, 160, 210, 265]),
  _BwAnchor(105, [125, 175, 230, 290]),
  _BwAnchor(120, [135, 185, 245, 310]),
  _BwAnchor(140, [145, 195, 255, 325]),
];

const _maleBench = <_BwAnchor>[
  _BwAnchor(60, [55, 80, 110, 145]),
  _BwAnchor(75, [70, 100, 135, 175]),
  _BwAnchor(90, [80, 115, 155, 200]),
  _BwAnchor(105, [90, 125, 170, 220]),
  _BwAnchor(120, [95, 135, 180, 235]),
  _BwAnchor(140, [100, 140, 190, 245]),
];

const _maleDeadlift = <_BwAnchor>[
  _BwAnchor(60, [95, 135, 180, 230]),
  _BwAnchor(75, [120, 165, 215, 275]),
  _BwAnchor(90, [140, 190, 250, 315]),
  _BwAnchor(105, [155, 210, 275, 345]),
  _BwAnchor(120, [165, 225, 290, 365]),
  _BwAnchor(140, [175, 235, 305, 380]),
];

// --- Female anchors ---

const _femaleSquat = <_BwAnchor>[
  _BwAnchor(50, [45, 70, 100, 135]),
  _BwAnchor(60, [55, 85, 115, 155]),
  _BwAnchor(75, [65, 100, 135, 180]),
  _BwAnchor(90, [75, 110, 150, 200]),
  _BwAnchor(105, [80, 120, 160, 215]),
];

const _femaleBench = <_BwAnchor>[
  _BwAnchor(50, [25, 40, 60, 85]),
  _BwAnchor(60, [30, 50, 70, 95]),
  _BwAnchor(75, [40, 60, 85, 115]),
  _BwAnchor(90, [45, 70, 95, 130]),
  _BwAnchor(105, [50, 75, 105, 140]),
];

const _femaleDeadlift = <_BwAnchor>[
  _BwAnchor(50, [55, 85, 115, 150]),
  _BwAnchor(60, [65, 100, 135, 175]),
  _BwAnchor(75, [80, 120, 160, 210]),
  _BwAnchor(90, [90, 135, 180, 235]),
  _BwAnchor(105, [100, 145, 195, 250]),
];
