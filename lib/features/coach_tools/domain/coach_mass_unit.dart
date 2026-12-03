import 'plate_loading.dart';

/// Mass unit for coach calculators (UI boundary; domain math stays kg).
///
/// Preference is persisted locally in SharedPreferences by the prefs store.
enum CoachMassUnit {
  kg,
  lb,
}

/// Exact kg↔lb factor used across coach tools.
const double kKgToLbFactor = 2.2046226218;

/// Converts kilograms to pounds.
double kgToLb(double kg) => kg * kKgToLbFactor;

/// Converts pounds to kilograms.
double lbToKg(double lb) => lb / kKgToLbFactor;

/// Maps [PlateUnit] ↔ [CoachMassUnit] for shared conversion helpers.
CoachMassUnit coachMassUnitFromPlate(PlateUnit unit) =>
    unit == PlateUnit.kg ? CoachMassUnit.kg : CoachMassUnit.lb;

PlateUnit plateUnitFromCoachMass(CoachMassUnit unit) =>
    unit == CoachMassUnit.kg ? PlateUnit.kg : PlateUnit.lb;

/// Converts a value expressed in [from] into [to].
double convertCoachMass({
  required double value,
  required CoachMassUnit from,
  required CoachMassUnit to,
}) {
  if (from == to) return value;
  return from == CoachMassUnit.kg ? kgToLb(value) : lbToKg(value);
}

/// Parses a display-unit mass field into kilograms (domain SoT).
///
/// Returns `null` when [raw] is empty or not a number.
double? parseCoachMassToKg(String raw, CoachMassUnit unit) {
  final trimmed = raw.trim().replaceAll(',', '.');
  if (trimmed.isEmpty) return null;
  final value = double.tryParse(trimmed);
  if (value == null) return null;
  return unit == CoachMassUnit.kg ? value : lbToKg(value);
}

/// Formats a mass for numeric fields / results (no unit suffix).
///
/// Whole numbers omit the decimal; otherwise one decimal place.
String formatCoachMassValue(double value) {
  final asInt = value.round();
  if ((value - asInt).abs() < 1e-6) return asInt.toString();
  final oneDecimal = (value * 10).round() / 10.0;
  if ((oneDecimal - oneDecimal.roundToDouble()).abs() < 1e-9) {
    return oneDecimal.round().toString();
  }
  return oneDecimal.toStringAsFixed(1);
}

/// Formats [kg] for the active [unit] display field.
String formatCoachMassFromKg(double kg, CoachMassUnit unit) {
  final display = unit == CoachMassUnit.kg ? kg : kgToLb(kg);
  return formatCoachMassValue(display);
}

/// Rewrites a text controller value when the session unit toggles.
void rewriteCoachMassController({
  required String Function() read,
  required void Function(String) write,
  required CoachMassUnit from,
  required CoachMassUnit to,
}) {
  if (from == to) return;
  final raw = read().trim();
  if (raw.isEmpty) return;
  final value = double.tryParse(raw.replaceAll(',', '.'));
  if (value == null) return;
  final converted = convertCoachMass(value: value, from: from, to: to);
  write(formatCoachMassValue(converted));
}
