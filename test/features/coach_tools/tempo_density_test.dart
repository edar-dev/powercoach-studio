import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/coach_tools/domain/tempo_density.dart';

void main() {
  group('parseTempoString', () {
    test('parses classic four-phase tempo', () {
      final phases = parseTempoString('3-1-2-0');
      expect(phases, isNotNull);
      expect(phases!.eccentric, 3);
      expect(phases.pauseAfterEccentric, 1);
      expect(phases.concentric, 2);
      expect(phases.pauseAfterConcentric, 0);
      expect(phases.secondsPerRep, 6);
    });

    test('tolerates spaces and decimal comma', () {
      final phases = parseTempoString(' 2,5 - 0 - 1 - 0 ');
      expect(phases, isNotNull);
      expect(phases!.secondsPerRep, 3.5);
    });

    test('rejects malformed or zero-sum tempos', () {
      expect(parseTempoString(''), isNull);
      expect(parseTempoString('3-1-2'), isNull);
      expect(parseTempoString('3-1-2-0-1'), isNull);
      expect(parseTempoString('a-1-2-0'), isNull);
      expect(parseTempoString('0-0-0-0'), isNull);
      expect(parseTempoString('40-0-0-0'), isNull);
    });
  });

  group('validateTempoDensityInputs', () {
    test('returns null for valid tempo mode', () {
      expect(
        validateTempoDensityInputs(
          sets: 3,
          reps: 8,
          loadKg: 100,
          restBetweenSetsSec: 90,
          mode: TempoDensityInputMode.tempo,
          tempoString: '3-1-1-0',
        ),
        isNull,
      );
    });

    test('returns null for valid TUT mode', () {
      expect(
        validateTempoDensityInputs(
          sets: 4,
          reps: 5,
          loadKg: 80,
          restBetweenSetsSec: 120,
          mode: TempoDensityInputMode.tutPerSet,
          tutPerSetSec: 40,
        ),
        isNull,
      );
    });

    test('flags out-of-range and invalid inputs', () {
      expect(
        validateTempoDensityInputs(
          sets: 0,
          reps: 8,
          loadKg: 100,
          restBetweenSetsSec: 90,
          mode: TempoDensityInputMode.tempo,
          tempoString: '3-0-1-0',
        ),
        'sets_out_of_range',
      );
      expect(
        validateTempoDensityInputs(
          sets: 3,
          reps: 51,
          loadKg: 100,
          restBetweenSetsSec: 90,
          mode: TempoDensityInputMode.tempo,
          tempoString: '3-0-1-0',
        ),
        'reps_out_of_range',
      );
      expect(
        validateTempoDensityInputs(
          sets: 3,
          reps: 8,
          loadKg: 0,
          restBetweenSetsSec: 90,
          mode: TempoDensityInputMode.tempo,
          tempoString: '3-0-1-0',
        ),
        'load_out_of_range',
      );
      expect(
        validateTempoDensityInputs(
          sets: 3,
          reps: 8,
          loadKg: 100,
          restBetweenSetsSec: 700,
          mode: TempoDensityInputMode.tempo,
          tempoString: '3-0-1-0',
        ),
        'rest_out_of_range',
      );
      expect(
        validateTempoDensityInputs(
          sets: 3,
          reps: 8,
          loadKg: 100,
          restBetweenSetsSec: 90,
          mode: TempoDensityInputMode.tempo,
          tempoString: 'bad',
        ),
        'tempo_invalid',
      );
      expect(
        validateTempoDensityInputs(
          sets: 3,
          reps: 8,
          loadKg: 100,
          restBetweenSetsSec: 90,
          mode: TempoDensityInputMode.tutPerSet,
          tutPerSetSec: 0,
        ),
        'tut_out_of_range',
      );
    });
  });

  group('calculateTempoDensity', () {
    test('computes work:rest and density from tempo', () {
      // 3×8×100 kg, tempo 3-1-1-0 → 5 s/rep → TUT/set = 40 s
      // work = 120 s, rest = 2×90 = 180 s
      // tonnage = 2400
      // density work = 2400 / 2 = 1200 kg/min
      // session = 2400 / 5 = 480 kg/min
      // ratio 1 : 1.5
      final result = calculateTempoDensity(
        sets: 3,
        reps: 8,
        loadKg: 100,
        restBetweenSetsSec: 90,
        mode: TempoDensityInputMode.tempo,
        tempoString: '3-1-1-0',
      );

      expect(result.tonnageKg, 2400);
      expect(result.tutPerSetSec, 40);
      expect(result.workTimeSec, 120);
      expect(result.restTimeSec, 180);
      expect(result.totalTimeSec, 300);
      expect(result.workDensityKgPerMin, closeTo(1200, 1e-9));
      expect(result.sessionDensityKgPerMin, closeTo(480, 1e-9));
      expect(result.workRestRatioNormalized, closeTo(1.5, 1e-9));
    });

    test('uses explicit TUT and handles single-set zero rest', () {
      final result = calculateTempoDensity(
        sets: 1,
        reps: 10,
        loadKg: 60,
        restBetweenSetsSec: 120,
        mode: TempoDensityInputMode.tutPerSet,
        tutPerSetSec: 30,
      );

      expect(result.tonnageKg, 600);
      expect(result.tutPerSetSec, 30);
      expect(result.workTimeSec, 30);
      expect(result.restTimeSec, 0);
      expect(result.totalTimeSec, 30);
      expect(result.workDensityKgPerMin, closeTo(1200, 1e-9));
      expect(result.sessionDensityKgPerMin, closeTo(1200, 1e-9));
      expect(result.workRestRatioNormalized, 0);
    });

    test('throws ArgumentError on invalid inputs', () {
      expect(
        () => calculateTempoDensity(
          sets: 3,
          reps: 8,
          loadKg: 100,
          restBetweenSetsSec: 90,
          mode: TempoDensityInputMode.tempo,
          tempoString: 'x',
        ),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            'tempo_invalid',
          ),
        ),
      );
    });
  });

  group('formatTempoDensityNumber', () {
    test('trims trailing zeros', () {
      expect(formatTempoDensityNumber(1200), '1200');
      expect(formatTempoDensityNumber(1.5), '1.5');
      expect(formatTempoDensityNumber(1.0), '1');
    });
  });
}
