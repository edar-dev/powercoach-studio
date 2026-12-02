import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_mass_unit.dart';
import 'package:powercoach_studio/features/coach_tools/domain/plate_loading.dart';

void main() {
  group('coach mass unit conversion', () {
    test('kg ↔ lb round-trips with the fixed factor', () {
      expect(kgToLb(100), closeTo(220.46226218, 1e-9));
      expect(lbToKg(220.46226218), closeTo(100, 1e-9));
      expect(
        convertCoachMass(
          value: 100,
          from: CoachMassUnit.kg,
          to: CoachMassUnit.lb,
        ),
        closeTo(220.46226218, 1e-9),
      );
      expect(
        convertCoachMass(
          value: 225,
          from: CoachMassUnit.lb,
          to: CoachMassUnit.kg,
        ),
        closeTo(lbToKg(225), 1e-12),
      );
      expect(
        convertCoachMass(
          value: 90,
          from: CoachMassUnit.kg,
          to: CoachMassUnit.kg,
        ),
        90,
      );
    });

    test('parseCoachMassToKg respects unit', () {
      expect(parseCoachMassToKg('100', CoachMassUnit.kg), 100);
      expect(parseCoachMassToKg('1,5', CoachMassUnit.kg), 1.5);
      expect(
        parseCoachMassToKg('220.46226218', CoachMassUnit.lb),
        closeTo(100, 1e-9),
      );
      expect(parseCoachMassToKg('', CoachMassUnit.kg), isNull);
      expect(parseCoachMassToKg('abc', CoachMassUnit.lb), isNull);
    });

    test('formatCoachMassValue and formatCoachMassFromKg', () {
      expect(formatCoachMassValue(100), '100');
      expect(formatCoachMassValue(107.5), '107.5');
      expect(formatCoachMassFromKg(100, CoachMassUnit.kg), '100');
      expect(
        formatCoachMassFromKg(100, CoachMassUnit.lb),
        formatCoachMassValue(kgToLb(100)),
      );
    });

    test('PlateUnit ↔ CoachMassUnit mapping', () {
      expect(coachMassUnitFromPlate(PlateUnit.kg), CoachMassUnit.kg);
      expect(coachMassUnitFromPlate(PlateUnit.lb), CoachMassUnit.lb);
      expect(plateUnitFromCoachMass(CoachMassUnit.kg), PlateUnit.kg);
      expect(plateUnitFromCoachMass(CoachMassUnit.lb), PlateUnit.lb);
    });

    test('rewriteCoachMassController converts in place', () {
      var text = '100';
      rewriteCoachMassController(
        read: () => text,
        write: (v) => text = v,
        from: CoachMassUnit.kg,
        to: CoachMassUnit.lb,
      );
      expect(text, formatCoachMassValue(kgToLb(100)));
      rewriteCoachMassController(
        read: () => text,
        write: (v) => text = v,
        from: CoachMassUnit.lb,
        to: CoachMassUnit.kg,
      );
      expect(text, '100');
    });
  });
}
