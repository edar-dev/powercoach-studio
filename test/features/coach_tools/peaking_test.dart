import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/peaking.dart';

void main() {
  group('validatePeakingInputs', () {
    test('returns null for defaults', () {
      expect(
        validatePeakingInputs(weeksToMeet: 4, trainingMaxKg: 200),
        isNull,
      );
    });

    test('flags weeks out of range', () {
      expect(
        validatePeakingInputs(weeksToMeet: 1, trainingMaxKg: 200),
        'weeks_out_of_range',
      );
      expect(
        validatePeakingInputs(weeksToMeet: 9, trainingMaxKg: 200),
        'weeks_out_of_range',
      );
    });

    test('flags TM out of range', () {
      expect(
        validatePeakingInputs(weeksToMeet: 4, trainingMaxKg: 0),
        'tm_out_of_range',
      );
    });

    test('flags opener out of range', () {
      expect(
        validatePeakingInputs(
          weeksToMeet: 4,
          trainingMaxKg: 200,
          openerPercent: 70,
        ),
        'opener_out_of_range',
      );
    });
  });

  group('buildPeakingPlan', () {
    test('matches default 4-week skeleton', () {
      final plan = buildPeakingPlan(weeksToMeet: 4, trainingMaxKg: 200);

      expect(plan.weeks, hasLength(4));
      expect(plan.weeks.map((w) => w.weeksOut).toList(), [3, 2, 1, 0]);

      expect(plan.weeks[0].phase, PeakingPhase.intensification);
      expect(plan.weeks[0].relativeVolumePercent, 95);
      expect(plan.weeks[0].topSetPercentOfTm, 88);

      expect(plan.weeks[1].phase, PeakingPhase.deload);
      expect(plan.weeks[1].relativeVolumePercent, 65);
      expect(plan.weeks[1].topSetPercentOfTm, 85);

      expect(plan.weeks[2].phase, PeakingPhase.taper);
      expect(plan.weeks[2].relativeVolumePercent, 45);
      expect(plan.weeks[2].topSetPercentOfTm, 90);
      expect(plan.weeks[2].openerPercentOfTm, kDefaultPeakingOpenerPercent);

      expect(plan.weeks[3].phase, PeakingPhase.meetWeek);
      expect(plan.weeks[3].relativeVolumePercent, 25);
      expect(plan.weeks[3].topSetPercentOfTm, kDefaultPeakingOpenerPercent);
      expect(plan.weeks[3].openerPercentOfTm, kDefaultPeakingOpenerPercent);
    });

    test('prepends accumulation for longer peaking', () {
      final plan = buildPeakingPlan(weeksToMeet: 6, trainingMaxKg: 180);
      expect(plan.weeks, hasLength(6));
      expect(plan.weeks.first.weeksOut, 5);
      expect(plan.weeks.first.phase, PeakingPhase.accumulation);
      expect(plan.weeks.first.relativeVolumePercent, greaterThanOrEqualTo(100));
      expect(plan.weeks.first.topSetPercentOfTm, lessThanOrEqualTo(85));
      expect(
        plan.weeks.where((w) => w.phase == PeakingPhase.accumulation),
        hasLength(2),
      );
    });

    test('compresses 2-week plan to taper + meet', () {
      final plan = buildPeakingPlan(weeksToMeet: 2, trainingMaxKg: 150);
      expect(plan.weeks.map((w) => w.phase).toList(), [
        PeakingPhase.taper,
        PeakingPhase.meetWeek,
      ]);
    });

    test('peakingLoadKg rounds to 2.5', () {
      expect(peakingLoadKg(trainingMaxKg: 200, percentOfTm: 88), 175);
      expect(peakingLoadKg(trainingMaxKg: 200, percentOfTm: 91), 182.5);
    });

    test('rejects invalid inputs', () {
      expect(
        () => buildPeakingPlan(weeksToMeet: 4, trainingMaxKg: 0),
        throwsArgumentError,
      );
    });
  });
}
