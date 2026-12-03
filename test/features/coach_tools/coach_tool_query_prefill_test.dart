import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/coach_tool_query_prefill.dart';

void main() {
  group('CoachToolQueryPrefill.fromQuery', () {
    test('parses w, reps, rpe for shareable one-rm links', () {
      final prefill = CoachToolQueryPrefill.fromQuery({
        'w': '100',
        'reps': '5',
        'rpe': '8',
      });
      expect(prefill.weightKg, 100);
      expect(prefill.reps, 5);
      expect(prefill.rpe, 8.0);
      expect(prefill.isEmpty, isFalse);
    });

    test('accepts comma decimals and snaps rpe to half-steps', () {
      final prefill = CoachToolQueryPrefill.fromQuery({
        'weight': '100,5',
        'rpe': '8.4',
      });
      expect(prefill.weightKg, closeTo(100.5, 1e-9));
      expect(prefill.rpe, 8.5);
    });

    test('parses percent and duration aliases', () {
      final prefill = CoachToolQueryPrefill.fromQuery({
        'pct': '80',
        'sec': '120',
      });
      expect(prefill.percentOfOneRm, 80);
      expect(prefill.durationSec, 120);
    });

    test('ignores out-of-range and malformed values', () {
      final prefill = CoachToolQueryPrefill.fromQuery({
        'w': '-1',
        'reps': '99',
        'rpe': '4',
        'pct': '10',
        'sec': 'abc',
      });
      expect(prefill.isEmpty, isTrue);
    });
  });

  group('CoachToolQueryPrefill.toQuery', () {
    test('emits compact keys for non-null fields', () {
      const prefill = CoachToolQueryPrefill(
        weightKg: 100,
        reps: 5,
        rpe: 8.5,
        percentOfOneRm: 80,
        durationSec: 120,
      );
      expect(prefill.toQuery(), {
        'w': '100',
        'reps': '5',
        'rpe': '8.5',
        'pct': '80',
        'sec': '120',
      });
    });

    test('omits null fields', () {
      const prefill = CoachToolQueryPrefill(weightKg: 140.25, reps: 3);
      expect(prefill.toQuery(), {'w': '140.25', 'reps': '3'});
    });

    test('round-trips with fromQuery for core fields', () {
      final original = CoachToolQueryPrefill.fromQuery({
        'w': '100',
        'reps': '5',
        'rpe': '8',
      });
      final again = CoachToolQueryPrefill.fromQuery(original.toQuery());
      expect(again.weightKg, original.weightKg);
      expect(again.reps, original.reps);
      expect(again.rpe, original.rpe);
    });
  });
}
