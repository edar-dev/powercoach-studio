import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/meet_setup.dart';

void main() {
  group('validateMeetSetupHeightCm', () {
    test('allows null', () {
      expect(validateMeetSetupHeightCm(null), isNull);
    });

    test('allows bounds', () {
      expect(validateMeetSetupHeightCm(0), isNull);
      expect(validateMeetSetupHeightCm(300), isNull);
      expect(validateMeetSetupHeightCm(120.5), isNull);
    });

    test('flags out of range', () {
      expect(validateMeetSetupHeightCm(-1), 'height_out_of_range');
      expect(validateMeetSetupHeightCm(301), 'height_out_of_range');
      expect(validateMeetSetupHeightCm(double.nan), 'height_out_of_range');
    });
  });

  group('MeetSetupCard', () {
    test('empty factory and isEmpty', () {
      final empty = MeetSetupCard.empty();
      expect(empty.isEmpty, isTrue);
      expect(
        empty.copyWith(squatGrip: 'index on ring').isEmpty,
        isFalse,
      );
    });

    test('json round-trip', () {
      const card = MeetSetupCard(
        squatRackHeightCm: 120,
        benchRackHeightCm: 45.5,
        squatGrip: 'index on ring',
        benchGrip: 'pinky on ring',
        equipmentNotes: 'Belt + sleeves',
      );
      final restored = MeetSetupCard.fromJson(card.toJson());
      expect(restored.squatRackHeightCm, 120);
      expect(restored.benchRackHeightCm, 45.5);
      expect(restored.squatGrip, 'index on ring');
      expect(restored.benchGrip, 'pinky on ring');
      expect(restored.equipmentNotes, 'Belt + sleeves');
    });

    test('fromJson drops invalid heights', () {
      final restored = MeetSetupCard.fromJson({
        'squatRackHeightCm': 999,
        'benchRackHeightCm': 40,
        'squatGrip': 'ok',
      });
      expect(restored.squatRackHeightCm, isNull);
      expect(restored.benchRackHeightCm, 40);
      expect(restored.squatGrip, 'ok');
    });
  });
}
