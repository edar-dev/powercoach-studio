import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/rest_timer.dart';

void main() {
  group('validateRestTimerDurationSec', () {
    test('accepts presets and bounds', () {
      for (final preset in kRestTimerPresetSec) {
        expect(validateRestTimerDurationSec(preset), isNull);
      }
      expect(validateRestTimerDurationSec(kMinRestTimerSec), isNull);
      expect(validateRestTimerDurationSec(kMaxRestTimerSec), isNull);
    });

    test('rejects out of range', () {
      expect(validateRestTimerDurationSec(0), 'duration_out_of_range');
      expect(validateRestTimerDurationSec(-5), 'duration_out_of_range');
      expect(
        validateRestTimerDurationSec(kMaxRestTimerSec + 1),
        'duration_out_of_range',
      );
    });
  });

  group('remainingRestTimerSeconds', () {
    test('starts at full duration', () {
      expect(
        remainingRestTimerSeconds(durationSec: 90, elapsedMs: 0),
        90,
      );
    });

    test('ceils fractional remaining milliseconds', () {
      expect(
        remainingRestTimerSeconds(durationSec: 10, elapsedMs: 1500),
        9,
      );
      expect(
        remainingRestTimerSeconds(durationSec: 10, elapsedMs: 9999),
        1,
      );
      expect(
        remainingRestTimerSeconds(durationSec: 10, elapsedMs: 10000),
        0,
      );
    });

    test('clamps at zero and ignores negative elapsed', () {
      expect(
        remainingRestTimerSeconds(durationSec: 60, elapsedMs: 120000),
        0,
      );
      expect(
        remainingRestTimerSeconds(durationSec: 60, elapsedMs: -500),
        60,
      );
    });
  });

  group('isRestTimerComplete', () {
    test('false while time remains', () {
      expect(
        isRestTimerComplete(durationSec: 30, elapsedMs: 29999),
        isFalse,
      );
    });

    test('true at or past duration', () {
      expect(
        isRestTimerComplete(durationSec: 30, elapsedMs: 30000),
        isTrue,
      );
      expect(
        isRestTimerComplete(durationSec: 30, elapsedMs: 45000),
        isTrue,
      );
    });
  });

  group('formatRestTimerMmSs', () {
    test('pads seconds and formats minutes', () {
      expect(formatRestTimerMmSs(0), '0:00');
      expect(formatRestTimerMmSs(5), '0:05');
      expect(formatRestTimerMmSs(60), '1:00');
      expect(formatRestTimerMmSs(90), '1:30');
      expect(formatRestTimerMmSs(600), '10:00');
      expect(formatRestTimerMmSs(3661), '61:01');
    });

    test('treats negatives as zero', () {
      expect(formatRestTimerMmSs(-12), '0:00');
    });
  });

  group('set notes helpers', () {
    test('normalize trims and clamps', () {
      expect(normalizeRestTimerSetNote('  keep elbows in  '), 'keep elbows in');
      expect(normalizeRestTimerSetNote('   '), isNull);
      expect(normalizeRestTimerSetNote(null), isNull);

      final long = 'x' * (kMaxRestTimerSetNoteLength + 40);
      final normalized = normalizeRestTimerSetNote(long)!;
      expect(normalized.length, kMaxRestTimerSetNoteLength);
    });

    test('validate notes codes', () {
      expect(
        validateRestTimerSetNote(currentCount: 0, raw: '  '),
        'note_empty',
      );
      expect(
        validateRestTimerSetNote(currentCount: 0, raw: 'ok'),
        isNull,
      );
      expect(
        validateRestTimerSetNote(
          currentCount: kMaxRestTimerSetNotes,
          raw: 'ok',
        ),
        'notes_limit_reached',
      );
      expect(
        validateRestTimerSetNote(
          currentCount: 0,
          raw: 'y' * (kMaxRestTimerSetNoteLength + 1),
        ),
        'note_too_long',
      );
    });
  });
}
