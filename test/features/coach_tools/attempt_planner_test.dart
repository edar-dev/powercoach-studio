import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/attempt_planner.dart';

void main() {
  group('validateAttemptPlannerInputs', () {
    test('returns null for valid SBD card', () {
      expect(
        validateAttemptPlannerInputs(
          mode: AttemptPlannerMode.sbd,
          singleLift: MeetLift.squat,
          squat: const AttemptLiftInputs(
            openerKg: 180,
            secondKg: 190,
            thirdKg: 200,
          ),
          bench: const AttemptLiftInputs(
            openerKg: 120,
            secondKg: 127.5,
            thirdKg: 135,
          ),
          deadlift: const AttemptLiftInputs(
            openerKg: 200,
            secondKg: 210,
            thirdKg: 220,
          ),
          goalTotalKg: 560,
        ),
        isNull,
      );
    });

    test('flags empty attempts', () {
      expect(
        validateAttemptPlannerInputs(
          mode: AttemptPlannerMode.sbd,
          singleLift: MeetLift.squat,
          squat: const AttemptLiftInputs(),
          bench: const AttemptLiftInputs(),
          deadlift: const AttemptLiftInputs(),
        ),
        'no_attempts',
      );
    });

    test('flags descending sequence', () {
      expect(
        validateAttemptPlannerInputs(
          mode: AttemptPlannerMode.singleLift,
          singleLift: MeetLift.squat,
          squat: const AttemptLiftInputs(
            openerKg: 200,
            secondKg: 190,
          ),
          bench: const AttemptLiftInputs(),
          deadlift: const AttemptLiftInputs(),
        ),
        'sequence_not_ascending',
      );
    });

    test('flags 2nd/3rd without opener', () {
      expect(
        validateAttemptPlannerInputs(
          mode: AttemptPlannerMode.singleLift,
          singleLift: MeetLift.squat,
          squat: const AttemptLiftInputs(secondKg: 190),
          bench: const AttemptLiftInputs(),
          deadlift: const AttemptLiftInputs(),
        ),
        'opener_required',
      );
    });

    test('flags goal out of range', () {
      expect(
        validateAttemptPlannerInputs(
          mode: AttemptPlannerMode.singleLift,
          singleLift: MeetLift.bench,
          squat: const AttemptLiftInputs(),
          bench: const AttemptLiftInputs(openerKg: 100),
          deadlift: const AttemptLiftInputs(),
          goalTotalKg: 0,
        ),
        'goal_out_of_range',
      );
    });
  });

  group('buildAttemptPlannerResult', () {
    test('sums best predicted for SBD day total and gap', () {
      final result = buildAttemptPlannerResult(
        mode: AttemptPlannerMode.sbd,
        squat: const AttemptLiftInputs(
          openerKg: 180,
          secondKg: 190,
          thirdKg: 200,
        ),
        bench: const AttemptLiftInputs(
          openerKg: 120,
          secondKg: 127.5,
          thirdKg: 135,
        ),
        deadlift: const AttemptLiftInputs(
          openerKg: 200,
          secondKg: 210,
          thirdKg: 220,
        ),
        goalTotalKg: 560,
      );

      expect(result.lifts, hasLength(3));
      expect(result.dayTotalKg, 555);
      expect(result.gapVsGoalKg, -5);

      final squat = result.lifts.firstWhere((l) => l.lift == MeetLift.squat);
      expect(squat.bestPredictedKg, 200);
      expect(squat.slots[0].deltaFromOpenerKg, 0);
      expect(squat.slots[1].deltaFromOpenerKg, 10);
      expect(squat.slots[2].deltaFromOpenerKg, 20);
    });

    test('single-lift mode only includes selected lift', () {
      final result = buildAttemptPlannerResult(
        mode: AttemptPlannerMode.singleLift,
        singleLift: MeetLift.deadlift,
        squat: const AttemptLiftInputs(openerKg: 180),
        bench: const AttemptLiftInputs(openerKg: 120),
        deadlift: const AttemptLiftInputs(
          openerKg: 200,
          secondKg: 210,
          thirdKg: 220,
        ),
      );

      expect(result.lifts, hasLength(1));
      expect(result.lifts.single.lift, MeetLift.deadlift);
      expect(result.dayTotalKg, 220);
      expect(result.gapVsGoalKg, isNull);
    });

    test('rejects invalid inputs', () {
      expect(
        () => buildAttemptPlannerResult(mode: AttemptPlannerMode.sbd),
        throwsArgumentError,
      );
    });
  });
}
