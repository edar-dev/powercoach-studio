import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/meet_timer.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rest_timer.dart';

void main() {
  group('MeetTimerMode defaults and presets', () {
    test('defaults match mode', () {
      expect(
        defaultMeetTimerSecFor(MeetTimerMode.platformCall),
        kDefaultMeetCallSec,
      );
      expect(
        defaultMeetTimerSecFor(MeetTimerMode.attemptInterval),
        kDefaultMeetIntervalSec,
      );
      expect(kDefaultMeetCallSec, 60);
      expect(kDefaultMeetIntervalSec, 180);
    });

    test('presets match mode', () {
      expect(
        meetTimerPresetsFor(MeetTimerMode.platformCall),
        kMeetCallPresetSec,
      );
      expect(
        meetTimerPresetsFor(MeetTimerMode.attemptInterval),
        kMeetIntervalPresetSec,
      );
      expect(kMeetCallPresetSec, [30, 60, 90]);
      expect(kMeetIntervalPresetSec, [60, 120, 180, 300]);
    });

    test('bounds reuse rest timer limits', () {
      expect(kMinMeetTimerSec, kMinRestTimerSec);
      expect(kMaxMeetTimerSec, kMaxRestTimerSec);
      expect(kMinMeetTimerSec, 1);
      expect(kMaxMeetTimerSec, 3600);
    });
  });

  group('validateMeetTimerDurationSec', () {
    test('accepts presets and bounds', () {
      for (final preset in [
        ...kMeetCallPresetSec,
        ...kMeetIntervalPresetSec,
      ]) {
        expect(validateMeetTimerDurationSec(preset), isNull);
      }
      expect(validateMeetTimerDurationSec(kMinMeetTimerSec), isNull);
      expect(validateMeetTimerDurationSec(kMaxMeetTimerSec), isNull);
    });

    test('rejects out of range with rest-timer error code', () {
      expect(validateMeetTimerDurationSec(0), 'duration_out_of_range');
      expect(validateMeetTimerDurationSec(-5), 'duration_out_of_range');
      expect(
        validateMeetTimerDurationSec(kMaxMeetTimerSec + 1),
        'duration_out_of_range',
      );
    });
  });

  group('remaining / complete / format wrappers', () {
    test('remainingMeetTimerSeconds delegates', () {
      expect(
        remainingMeetTimerSeconds(durationSec: 60, elapsedMs: 0),
        remainingRestTimerSeconds(durationSec: 60, elapsedMs: 0),
      );
      expect(
        remainingMeetTimerSeconds(durationSec: 10, elapsedMs: 1500),
        9,
      );
      expect(
        remainingMeetTimerSeconds(durationSec: 10, elapsedMs: 10000),
        0,
      );
    });

    test('isMeetTimerComplete delegates', () {
      expect(
        isMeetTimerComplete(durationSec: 30, elapsedMs: 29999),
        isFalse,
      );
      expect(
        isMeetTimerComplete(durationSec: 30, elapsedMs: 30000),
        isTrue,
      );
    });

    test('formatMeetTimerMmSs delegates', () {
      expect(formatMeetTimerMmSs(0), '0:00');
      expect(formatMeetTimerMmSs(60), '1:00');
      expect(formatMeetTimerMmSs(180), '3:00');
      expect(formatMeetTimerMmSs(300), '5:00');
      expect(formatMeetTimerMmSs(-12), '0:00');
    });
  });
}
