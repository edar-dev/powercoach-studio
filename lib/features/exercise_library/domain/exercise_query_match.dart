/// Shared exercise search: normalize → whitespace token AND → light fuzzy →
/// ranking.
///
/// Used by autocomplete (`filterExercisesByQuery`) and the library tree
/// (`filterExerciseTreeByQuery`) so both surfaces stay in sync.
///
/// Typo tolerance: tokens of length ≥ [_minFuzzyTokenLength] may match a
/// haystack word (or same-length prefix) within a small Damerau–Levenshtein
/// budget (1 edit for short tokens, 2 for length ≥ 6 — e.g. `sterta`↔`stretta`).
library;

/// Latin letters with common diacritics → ASCII fold (IT/EN gym names).
const Map<String, String> _diacriticFold = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'ñ': 'n',
  'ç': 'c',
  'ß': 'ss',
};

/// Cheap bidirectional gym synonyms (token → alternatives also accepted).
///
/// Phrase gaps like `panca stretta` vs `Panca piana presa stretta` are handled
/// by token AND (both tokens appear). Synonyms cover IT/EN and short forms.
const Map<String, List<String>> _tokenSynonyms = {
  'panca': ['bench'],
  'bench': ['panca'],
  'stacco': ['deadlift'],
  'deadlift': ['stacco'],
  'presa': ['grip'],
  'grip': ['presa'],
  'cg': ['stretta', 'grip', 'presa'],
  'bp': ['bench', 'panca'],
  'dl': ['deadlift', 'stacco'],
};

final RegExp _nonAlnum = RegExp(r'[^a-z0-9]+');
final RegExp _whitespace = RegExp(r'\s+');

/// Skip fuzzy on very short tokens (`bp`, `cg`, `row`) to limit false hits.
const int _minFuzzyTokenLength = 4;

/// Longer gym tokens (`stretta`, `deadlift`) get a slightly larger typo budget.
const int _longFuzzyTokenLength = 6;

/// Rank penalty per fuzzy (non-exact) token so exact matches stay on top.
const int _fuzzyScorePenalty = 80;

int _maxEditDistanceForToken(String token) {
  return token.length >= _longFuzzyTokenLength ? 2 : 1;
}

/// Lowercases, folds diacritics, and turns punctuation into spaces.
String normalizeExerciseSearchText(String input) {
  final lower = input.trim().toLowerCase();
  if (lower.isEmpty) return '';

  final folded = StringBuffer();
  for (final unit in lower.runes) {
    final ch = String.fromCharCode(unit);
    folded.write(_diacriticFold[ch] ?? ch);
  }

  return folded
      .toString()
      .replaceAll(_nonAlnum, ' ')
      .replaceAll(_whitespace, ' ')
      .trim();
}

/// Whitespace tokens after [normalizeExerciseSearchText].
List<String> tokenizeExerciseSearchQuery(String query) {
  final normalized = normalizeExerciseSearchText(query);
  if (normalized.isEmpty) return const [];
  return normalized.split(' ').where((t) => t.isNotEmpty).toList();
}

List<String> _alternativesForToken(String token) {
  final syns = _tokenSynonyms[token];
  if (syns == null || syns.isEmpty) return [token];
  return [token, ...syns];
}

bool _haystackHasExactToken(String normalizedHaystack, String token) {
  for (final alt in _alternativesForToken(token)) {
    if (normalizedHaystack.contains(alt)) return true;
  }
  return false;
}

/// Damerau–Levenshtein with early exit when distance exceeds [maxDistance].
int _damerauLevenshtein(String a, String b, {required int maxDistance}) {
  if (a == b) return 0;
  final aLen = a.length;
  final bLen = b.length;
  if ((aLen - bLen).abs() > maxDistance) return maxDistance + 1;
  if (aLen == 0) return bLen;
  if (bLen == 0) return aLen;

  // Two-row DP is enough for Levenshtein; keep previous-previous for
  // adjacent transposition (Damerau).
  var prevPrev = List<int>.filled(bLen + 1, 0);
  var prev = List<int>.generate(bLen + 1, (i) => i);
  var curr = List<int>.filled(bLen + 1, 0);

  for (var i = 1; i <= aLen; i++) {
    curr[0] = i;
    var rowMin = curr[0];
    for (var j = 1; j <= bLen; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var dist = prev[j - 1] + cost; // substitution / equal
      final del = prev[j] + 1;
      final ins = curr[j - 1] + 1;
      if (del < dist) dist = del;
      if (ins < dist) dist = ins;

      // Adjacent transposition.
      if (i > 1 &&
          j > 1 &&
          a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
          a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
        final transp = prevPrev[j - 2] + 1;
        if (transp < dist) dist = transp;
      }
      curr[j] = dist;
      if (dist < rowMin) rowMin = dist;
    }
    if (rowMin > maxDistance) return maxDistance + 1;
    final tmp = prevPrev;
    prevPrev = prev;
    prev = curr;
    curr = tmp;
  }
  return prev[bLen];
}

bool _withinEditDistance(String a, String b, int maxDistance) {
  return _damerauLevenshtein(a, b, maxDistance: maxDistance) <= maxDistance;
}

/// True when [token] is within edit distance of [word] or a same-length prefix.
bool _tokenFuzzyMatchesWord(String token, String word) {
  if (word.length < _minFuzzyTokenLength) return false;
  final maxDistance = _maxEditDistanceForToken(token);
  if (_withinEditDistance(token, word, maxDistance)) return true;
  // Prefix typo: `sqaut` against `squatting` → compare to `squat`.
  if (word.length > token.length) {
    final prefix = word.substring(0, token.length);
    if (_withinEditDistance(token, prefix, maxDistance)) {
      return true;
    }
  }
  return false;
}

bool _fuzzyTokenInHaystack(String normalizedHaystack, String token) {
  if (token.length < _minFuzzyTokenLength) return false;

  final words = normalizedHaystack.split(' ');
  for (final alt in _alternativesForToken(token)) {
    if (alt.length < _minFuzzyTokenLength) continue;
    for (final word in words) {
      if (_tokenFuzzyMatchesWord(alt, word)) return true;
    }
  }
  return false;
}

bool _haystackHasToken(String normalizedHaystack, String token) {
  return _haystackHasExactToken(normalizedHaystack, token) ||
      _fuzzyTokenInHaystack(normalizedHaystack, token);
}

/// Start index of the earliest haystack word that fuzzy-matches [token].
int? _bestFuzzyWordStart(String normalizedHaystack, String token) {
  if (token.length < _minFuzzyTokenLength) return null;

  var searchFrom = 0;
  for (final word in normalizedHaystack.split(' ')) {
    final idx = normalizedHaystack.indexOf(word, searchFrom);
    if (idx < 0) continue;
    for (final alt in _alternativesForToken(token)) {
      if (alt.length < _minFuzzyTokenLength) continue;
      if (_tokenFuzzyMatchesWord(alt, word)) return idx;
    }
    searchFrom = idx + word.length;
  }
  return null;
}

/// Whether every query token appears somewhere in [haystack] (token AND).
///
/// Matching is case/diacritic/punctuation-insensitive. A token matches if it
/// or a cheap synonym is a substring of the normalized haystack, or (for
/// tokens ≥ 4 chars) a haystack word is within a small Damerau–Levenshtein
/// edit budget (1, or 2 when the token is ≥ 6 chars).
bool exerciseTextMatchesQuery(String haystack, String query) {
  final tokens = tokenizeExerciseSearchQuery(query);
  if (tokens.isEmpty) return true;

  final normalizedHaystack = normalizeExerciseSearchText(haystack);
  if (normalizedHaystack.isEmpty) return false;

  return tokens.every((token) => _haystackHasToken(normalizedHaystack, token));
}

int? _bestIndexOfAlts(
  String haystack,
  List<String> alts, {
  int start = 0,
}) {
  int? best;
  for (final alt in alts) {
    final idx = haystack.indexOf(alt, start);
    if (idx >= 0 && (best == null || idx < best)) {
      best = idx;
    }
  }
  return best;
}

/// Relevance score for a match (higher is better). Returns `-1` when no match.
///
/// Scoring priorities:
/// 1. Prefix hits (token starts a haystack word)
/// 2. Tokens appearing in query order
/// 3. Earlier first-hit position
int scoreExerciseQueryMatch(String haystack, String query) {
  final tokens = tokenizeExerciseSearchQuery(query);
  if (tokens.isEmpty) return 0;

  final normalizedHaystack = normalizeExerciseSearchText(haystack);
  if (normalizedHaystack.isEmpty) return -1;

  final words = normalizedHaystack.split(' ');
  var prefixHits = 0;
  var orderedHits = 0;
  var fuzzyTokens = 0;
  var searchFrom = 0;
  var firstHit = normalizedHaystack.length;

  for (final token in tokens) {
    final alts = _alternativesForToken(token);
    final exact = _haystackHasExactToken(normalizedHaystack, token);
    if (!exact && !_fuzzyTokenInHaystack(normalizedHaystack, token)) {
      return -1;
    }

    if (exact) {
      final isPrefix = words.any(
        (w) => alts.any(w.startsWith),
      );
      if (isPrefix) prefixHits++;

      final orderedIndex = _bestIndexOfAlts(
        normalizedHaystack,
        alts,
        start: searchFrom,
      );
      if (orderedIndex != null) {
        orderedHits++;
        // Advance past the matched alternative that starts earliest.
        var matchedLen = 0;
        for (final alt in alts) {
          if (normalizedHaystack.startsWith(alt, orderedIndex) &&
              alt.length > matchedLen) {
            matchedLen = alt.length;
          }
        }
        searchFrom = orderedIndex + matchedLen;
        if (orderedIndex < firstHit) firstHit = orderedIndex;
      } else {
        final anyIndex = _bestIndexOfAlts(normalizedHaystack, alts) ?? 0;
        if (anyIndex < firstHit) firstHit = anyIndex;
      }
    } else {
      fuzzyTokens++;
      final fuzzyIndex = _bestFuzzyWordStart(normalizedHaystack, token);
      if (fuzzyIndex != null) {
        if (fuzzyIndex < firstHit) firstHit = fuzzyIndex;
        searchFrom = fuzzyIndex + 1;
      }
    }
  }

  final positionBonus = 1000 - firstHit.clamp(0, 999);
  return prefixHits * 100 +
      orderedHits * 10 +
      positionBonus -
      fuzzyTokens * _fuzzyScorePenalty;
}

/// Filters [options] with token AND and sorts matches by [scoreExerciseQueryMatch]
/// (stable among equal scores — original relative order preserved via index).
Iterable<T> filterAndRankByExerciseQuery<T>({
  required String query,
  required Iterable<T> options,
  required String Function(T item) searchableText,
}) {
  final tokens = tokenizeExerciseSearchQuery(query);
  if (tokens.isEmpty) return options;

  final scored = <({T item, int score, int index})>[];
  var index = 0;
  for (final item in options) {
    final text = searchableText(item);
    final score = scoreExerciseQueryMatch(text, query);
    if (score >= 0) {
      scored.add((item: item, score: score, index: index));
    }
    index++;
  }

  scored.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return a.index.compareTo(b.index);
  });
  return scored.map((e) => e.item);
}
