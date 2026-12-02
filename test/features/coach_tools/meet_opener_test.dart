import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/meet_opener.dart';

void main() {
  group('validateMeetOpenerInputs', () {
    test('returns null for valid defaults', () {
      expect(
        validateMeetOpenerInputs(
          maxKg: 200,
          bufferPercent: kDefaultMeetOpenerBufferPercent,
        ),
        isNull,
      );
    });

    test('flags non-positive max', () {
      expect(
        validateMeetOpenerInputs(maxKg: 0, bufferPercent: 91),
        'max_out_of_range',
      );
    });

    test('flags buffer out of range', () {
      expect(
        validateMeetOpenerInputs(maxKg: 200, bufferPercent: 80),
        'buffer_out_of_range',
      );
      expect(
        validateMeetOpenerInputs(maxKg: 200, bufferPercent: 98),
        'buffer_out_of_range',
      );
    });
  });

  group('meetOpenerPercents', () {
    test('balanced 91% matches Stitch opener mock percents', () {
      final p = meetOpenerPercents(
        bufferPercent: 91,
        risk: MeetOpenerRiskProfile.balanced,
      );
      expect(p.opener, 91);
      expect(p.second, closeTo(95.95, 1e-9));
      expect(p.third, 100);
    });

    test('conservative keeps third under 100%', () {
      final p = meetOpenerPercents(
        bufferPercent: 91,
        risk: MeetOpenerRiskProfile.conservative,
      );
      expect(p.third, lessThan(100));
      expect(p.second, lessThan(p.third));
    });

    test('aggressive allows third above 100%', () {
      final p = meetOpenerPercents(
        bufferPercent: 91,
        risk: MeetOpenerRiskProfile.aggressive,
      );
      expect(p.third, greaterThan(100));
    });
  });

  group('buildMeetOpenerPlan', () {
    test('builds balanced plan for 200 kg @ 91%', () {
      final plan = buildMeetOpenerPlan(
        maxKg: 200,
        bufferPercent: 91,
        risk: MeetOpenerRiskProfile.balanced,
      );

      expect(plan.attempts, hasLength(3));
      expect(plan.opener.loadKg, 182.5);
      expect(plan.second.loadKg, 192.5);
      expect(plan.third.loadKg, 200);
      expect(plan.opener.riskBand, MeetAttemptRiskBand.low);
      expect(plan.second.riskBand, MeetAttemptRiskBand.medium);
      expect(plan.third.riskBand, MeetAttemptRiskBand.maximal);
      expect(plan.incrementKg, 2.5);
    });

    test('keeps attempts strictly ascending after rounding', () {
      final plan = buildMeetOpenerPlan(
        maxKg: 100,
        bufferPercent: 95,
        risk: MeetOpenerRiskProfile.conservative,
      );
      expect(plan.opener.loadKg, lessThan(plan.second.loadKg));
      expect(plan.second.loadKg, lessThan(plan.third.loadKg));
    });

    test('rejects invalid inputs', () {
      expect(
        () => buildMeetOpenerPlan(maxKg: 0),
        throwsArgumentError,
      );
    });
  });
}
