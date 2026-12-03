/// Side-by-side relative-strength scoring across IPF GL / DOTS / Wilks
/// classic / Wilks 2020.
///
/// Reuses [calculateStrengthPoints] — does not reimplement formula math.
/// Default order is [kPointsCompareFormulas] (classic Wilks ~500 scale,
/// Wilks 2020 ~600 scale — not comparable to each other).
library;

import 'strength_points.dart';

export 'strength_points.dart'
    show StrengthDivision, StrengthPointsFormula, validateStrengthPointsInputs;

/// One athlete input for the points-compare tool.
class PointsCompareAthlete {
  const PointsCompareAthlete({
    required this.bodyweightKg,
    required this.totalKg,
    required this.division,
  });

  final double bodyweightKg;
  final double totalKg;
  final StrengthDivision division;
}

/// One formula row in the compare result.
class PointsCompareRow {
  const PointsCompareRow({
    required this.formula,
    required this.pointsA,
    this.pointsB,
    this.delta,
  });

  final StrengthPointsFormula formula;
  final double pointsA;
  final double? pointsB;

  /// `pointsA − pointsB` when athlete B is present.
  final double? delta;
}

/// Full compare outcome for the selected formulas.
class PointsCompareResult {
  const PointsCompareResult({
    required this.rows,
    required this.hasAthleteB,
  });

  final List<PointsCompareRow> rows;
  final bool hasAthleteB;
}

/// Default formulas order for the compare UI.
const List<StrengthPointsFormula> kPointsCompareFormulas = [
  StrengthPointsFormula.ipfGl,
  StrengthPointsFormula.dots,
  StrengthPointsFormula.wilksClassic,
  StrengthPointsFormula.wilks2020,
];

/// Validates one athlete via [validateStrengthPointsInputs].
String? validatePointsCompareAthlete({
  required double bodyweightKg,
  required double totalKg,
}) {
  return validateStrengthPointsInputs(
    bodyweightKg: bodyweightKg,
    totalKg: totalKg,
  );
}

/// Scores athlete A (and optional B) across [formulas].
///
/// Throws [ArgumentError] with a machine-readable code when validation fails.
PointsCompareResult compareStrengthPoints({
  required PointsCompareAthlete athleteA,
  PointsCompareAthlete? athleteB,
  List<StrengthPointsFormula> formulas = kPointsCompareFormulas,
}) {
  final errorA = validatePointsCompareAthlete(
    bodyweightKg: athleteA.bodyweightKg,
    totalKg: athleteA.totalKg,
  );
  if (errorA != null) {
    throw ArgumentError.value(
      (athleteA.bodyweightKg, athleteA.totalKg),
      'athleteA',
      errorA,
    );
  }
  if (athleteB != null) {
    final errorB = validatePointsCompareAthlete(
      bodyweightKg: athleteB.bodyweightKg,
      totalKg: athleteB.totalKg,
    );
    if (errorB != null) {
      throw ArgumentError.value(
        (athleteB.bodyweightKg, athleteB.totalKg),
        'athleteB',
        errorB,
      );
    }
  }

  final rows = <PointsCompareRow>[];
  for (final formula in formulas) {
    final pointsA = calculateStrengthPoints(
      formula: formula,
      bodyweightKg: athleteA.bodyweightKg,
      totalKg: athleteA.totalKg,
      division: athleteA.division,
    );
    double? pointsB;
    double? delta;
    if (athleteB != null) {
      pointsB = calculateStrengthPoints(
        formula: formula,
        bodyweightKg: athleteB.bodyweightKg,
        totalKg: athleteB.totalKg,
        division: athleteB.division,
      );
      delta = pointsA - pointsB;
    }
    rows.add(
      PointsCompareRow(
        formula: formula,
        pointsA: pointsA,
        pointsB: pointsB,
        delta: delta,
      ),
    );
  }

  return PointsCompareResult(
    rows: rows,
    hasAthleteB: athleteB != null,
  );
}
