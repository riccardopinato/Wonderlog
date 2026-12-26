import 'hybrid_search.dart' as golden;
import '../../journeys/domain/journey.dart';
import '../../memories/domain/memory_models.dart';

sealed class WonderlogSearchResult {
  const WonderlogSearchResult();
}

final class JourneySearchResult extends WonderlogSearchResult {
  const JourneySearchResult(this.journey);
  final Journey journey;
}

final class MemorySearchResult extends WonderlogSearchResult {
  const MemorySearchResult(this.memory);
  final MemoryEntry memory;
}

abstract final class WonderlogSearchEngine {
  /// Local search, with optional deterministic feature-hash expansion.
  /// Literal substring matching remains the default to preserve legacy
  /// progressive typing and accent-insensitive partial search.
  static List<WonderlogSearchResult> search({
    required String query,
    required List<Journey> journeys,
    required List<MemoryEntry> memories,
    int limit = 80,
    bool includeRelatedTerms = false,
  }) {
    final normalized = _normalize(query);
    if (normalized.isEmpty || normalized.length > 1000 || limit <= 0) {
      return const [];
    }
    final entries = <(String, String, WonderlogSearchResult)>[];
    for (final journey in journeys) {
      final text = _normalize([
        journey.title, journey.destination, journey.country,
        journey.description,
      ].join(' '));
      if (includeRelatedTerms || text.contains(normalized)) {
        entries.add(('journey:${journey.id}', text,
            JourneySearchResult(journey)));
      }
    }
    for (final memory in memories) {
      final text = _normalize([
        memory.title, memory.journalText, memory.locationName, ...memory.tags,
      ].join(' '));
      if (includeRelatedTerms || text.contains(normalized)) {
        entries.add(('memory:${memory.id}', text,
            MemorySearchResult(memory)));
      }
    }
    if (entries.isEmpty) return const [];
    final candidates = [
      for (final item in entries)
        golden.SearchReferenceDocument(id: item.$1,
          text: item.$2.length > 60000 ? item.$2.substring(0, 60000) : item.$2)
    ];
    final ranked = golden.HybridReferenceSearch.search(
      query: normalized, documents: candidates,
      semanticAvailable: includeRelatedTerms,
      limit: 300,
    );
    final byId = {for (final item in entries) item.$1: item.$3};
    if (includeRelatedTerms) {
      return List.unmodifiable(ranked.hits
          .map((hit) => byId[hit.document.id])
          .whereType<WonderlogSearchResult>()
          .take(limit));
    }
    // Keep partial/stopword-only matches that feature-tokenization drops.
    // The Golden lexical score only orders existing literal matches.
    final weights = {
      for (final hit in ranked.hits) hit.document.id: hit.score,
    };
    final originalOrder = {
      for (var i = 0; i < entries.length; i++) entries[i].$1: i,
    };
    final ordered = [...entries]..sort((a, b) {
      final score = (weights[b.$1] ?? 0).compareTo(weights[a.$1] ?? 0);
      return score != 0 ? score : originalOrder[a.$1]!.compareTo(originalOrder[b.$1]!);
    });
    return List.unmodifiable(ordered.take(limit).map((e) => e.$3));
  }

  // Conservative first slice: one Latin-letter word, one edit, title/place
  // only. Other scripts, aliases, numbers and short tokens remain literal.
  // Existing full-text search never silently broadens on a miss.
  static bool canSearchTypos(String query, int recordCount) =>
      query.length <= 64 &&
      RegExp(r'^[a-z]{4,24}$').hasMatch(_foldTypoWord(query)) &&
      recordCount > 0 &&
      recordCount <= 5000;

  static String _foldTypoWord(String value) => _normalize(value)
      .replaceAllMapped(RegExp(r'([a-z])[\u0300-\u036f]+'),
          (match) => match[1]!);

  /// Explicit fallback after the caller has found no literal matches.
  /// Only the repository's already-visible snapshot may be passed here.
  static List<WonderlogSearchResult> searchTypos({
    required String query,
    required List<Journey> journeys,
    required List<MemoryEntry> memories,
    int limit = 80,
  }) {
    if (limit <= 0 ||
        !canSearchTypos(query, journeys.length + memories.length)) {
      return const [];
    }
    final word = _foldTypoWord(query);
    final maxHits = limit < 80 ? limit : 80;
    final results = <WonderlogSearchResult>[];
    bool matches(String value) {
      // Neither import journal bodies nor truncate a token into a false hit.
      if (value.length > 512) return false;
      final normalized = _foldTypoWord(value);
      for (final token in normalized.split(RegExp(r'[\s.,;:!?()/–—\-]+'))) {
        if (RegExp(r'^[a-z]{4,25}$').hasMatch(token) &&
            _oneEdit(word, token)) {
          return true;
        }
      }
      return false;
    }

    // Stable repository order, bounded result count and bounded source scan.
    // Avoid reading additional records or retaining an index.
    final visibleJourneyIds = {
      for (final journey in journeys)
        if (!journey.archived) journey.id,
    };
    for (final journey in journeys) {
      if (journey.archived) continue;
      if (matches(journey.title) || matches(journey.destination)) {
        results.add(JourneySearchResult(journey));
        if (results.length == maxHits) return List.unmodifiable(results);
      }
    }
    for (final memory in memories) {
      // The legacy all-memories stream may include archived/absent trip
      // parents. Do not broaden visibility in the new fallback.
      if (memory.journeyId != null &&
          !visibleJourneyIds.contains(memory.journeyId)) {
        continue;
      }
      if (matches(memory.title) || matches(memory.locationName)) {
        results.add(MemorySearchResult(memory));
        if (results.length == maxHits) return List.unmodifiable(results);
      }
    }
    return List.unmodifiable(results);
  }

  /// Exactly one insertion, deletion, substitution or adjacent transposition.
  /// Inputs have already been restricted to bounded folded Latin words.
  static bool _oneEdit(String query, String candidate) {
    final lengthDifference = (query.length - candidate.length).abs();
    if (lengthDifference > 1 || query == candidate) return false;
    if (lengthDifference == 0) {
      var first = -1;
      var second = -1;
      for (var i = 0; i < query.length; i++) {
        if (query[i] == candidate[i]) continue;
        if (first < 0) {
          first = i;
        } else if (second < 0) {
          second = i;
        } else {
          return false;
        }
      }
      return second < 0 ||
          (second == first + 1 &&
              query[first] == candidate[second] &&
              query[second] == candidate[first]);
    }
    final shorter = query.length < candidate.length ? query : candidate;
    final longer = query.length < candidate.length ? candidate : query;
    var offset = 0;
    for (var i = 0; i < shorter.length; i++) {
      if (shorter[i] != longer[i + offset]) {
        if (offset != 0) return false;
        offset = 1;
        if (shorter[i] != longer[i + offset]) return false;
      }
    }
    return true;
  }

  static String _normalize(String value) {
    var text = value.toLowerCase().trim();
    const replacements = <String, String>{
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
      'ç': 'c',
      'ñ': 'n',
    };
    replacements.forEach((from, to) => text = text.replaceAll(from, to));
    return text.replaceAll(RegExp(r'\s+'), ' ');
  }
}
