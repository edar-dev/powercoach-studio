import 'package:flutter_test/flutter_test.dart';
import 'package:powercoach_studio/features/exercise_library/domain/exercise_query_match.dart';

void main() {
  group('normalizeExerciseSearchText', () {
    test('folds diacritics and punctuation', () {
      expect(
        normalizeExerciseSearchText('Panca‐piana › presa stretta!'),
        'panca piana presa stretta',
      );
      expect(normalizeExerciseSearchText('Déadlìft'), 'deadlift');
    });
  });

  group('exerciseTextMatchesQuery', () {
    test('token AND matches non-adjacent words (panca stretta)', () {
      const name = 'Panca piana presa stretta';
      expect(exerciseTextMatchesQuery(name, 'panca stretta'), isTrue);
      expect(exerciseTextMatchesQuery(name, 'Panca  Stretta'), isTrue);
    });

    test('requires every token', () {
      const name = 'Panca piana presa stretta';
      expect(exerciseTextMatchesQuery(name, 'panca stretta inclinata'), isFalse);
      expect(exerciseTextMatchesQuery(name, 'squat'), isFalse);
    });

    test('empty query matches everything', () {
      expect(exerciseTextMatchesQuery('Anything', '   '), isTrue);
    });

    test('synonyms help IT/EN and short forms', () {
      expect(exerciseTextMatchesQuery('Bench press', 'panca'), isTrue);
      expect(exerciseTextMatchesQuery('Panca piana', 'bench'), isTrue);
      expect(exerciseTextMatchesQuery('Stacco da terra', 'deadlift'), isTrue);
      expect(
        exerciseTextMatchesQuery('Panca piana presa stretta', 'panca grip'),
        isTrue,
      );
      expect(exerciseTextMatchesQuery('Bench press', 'bp'), isTrue);
    });

    test('accent-insensitive', () {
      expect(exerciseTextMatchesQuery('Déadlìft rumeno', 'deadlift'), isTrue);
      expect(exerciseTextMatchesQuery('Panca piana', 'pànca'), isTrue);
    });

    test('fuzzy: adjacent transposition (sqaut → squat)', () {
      expect(exerciseTextMatchesQuery('Back squat', 'sqaut'), isTrue);
      expect(exerciseTextMatchesQuery('Squat bilanciere', 'sqaut'), isTrue);
    });

    test('fuzzy: single insert/delete (sterta → stretta)', () {
      expect(
        exerciseTextMatchesQuery('Panca piana presa stretta', 'sterta'),
        isTrue,
      );
      expect(
        exerciseTextMatchesQuery('Panca piana presa stretta', 'panca sterta'),
        isTrue,
      );
    });

    test('fuzzy: single substitution', () {
      expect(exerciseTextMatchesQuery('Bench press', 'benvh'), isTrue);
      expect(exerciseTextMatchesQuery('Deadlift', 'deadluft'), isTrue);
    });

    test('fuzzy: prefix typo on longer word', () {
      expect(exerciseTextMatchesQuery('Squatting box', 'sqaut'), isTrue);
    });

    test('fuzzy: ignores short tokens (no false positives)', () {
      expect(exerciseTextMatchesQuery('Squat', 'xyz'), isFalse);
      // Length 3 — exact/synonym only; "row" must not fuzzy-match "raw".
      expect(exerciseTextMatchesQuery('Raw press', 'row'), isFalse);
      // Length-4 budget is 1 edit; two substitutions must fail.
      expect(exerciseTextMatchesQuery('Curl', 'card'), isFalse);
    });

    test('fuzzy: length-5 stays at one edit; length-6 allows two', () {
      // "bench" (5) vs "beach" is 1 edit → match; vs "beaah" is 2 → no.
      expect(exerciseTextMatchesQuery('Bench press', 'beach'), isTrue);
      expect(exerciseTextMatchesQuery('Bench press', 'beaah'), isFalse);
      // "sterta" (6) ↔ "stretta" is 2 edits → allowed.
      expect(
        exerciseTextMatchesQuery('Presa stretta', 'sterta'),
        isTrue,
      );
    });

    test('fuzzy + accents still fold before edit distance', () {
      expect(exerciseTextMatchesQuery('Pànca piana', 'pancaa'), isTrue);
    });
  });

  group('scoreExerciseQueryMatch / filterAndRankByExerciseQuery', () {
    test('prefers prefix and token-order matches', () {
      final ranked = filterAndRankByExerciseQuery<String>(
        query: 'panca stretta',
        options: const [
          'Curl presa stretta panca invertita',
          'Panca piana presa stretta',
          'Curl manubri',
        ],
        searchableText: (v) => v,
      ).toList();

      // Both match token AND; prefix on leading "panca" ranks first.
      expect(ranked, [
        'Panca piana presa stretta',
        'Curl presa stretta panca invertita',
      ]);
    });

    test('prefers exact over fuzzy typo matches', () {
      final ranked = filterAndRankByExerciseQuery<String>(
        query: 'squat',
        options: const [
          'Squat box',
          'Something else',
        ],
        searchableText: (v) => v,
      ).toList();
      expect(ranked.first, 'Squat box');

      final fuzzyOnly = filterAndRankByExerciseQuery<String>(
        query: 'sqaut',
        options: const [
          'Curl manubri',
          'Back squat',
        ],
        searchableText: (v) => v,
      ).toList();
      expect(fuzzyOnly, ['Back squat']);
    });

    test('returns empty when nothing matches', () {
      expect(
        filterAndRankByExerciseQuery<String>(
          query: 'xyz',
          options: const ['Squat'],
          searchableText: (v) => v,
        ),
        isEmpty,
      );
    });
  });
}
