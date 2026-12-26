import 'package:flutter_test/flutter_test.dart';
import 'package:wonderlog/features/journeys/domain/journey.dart';
import 'package:wonderlog/features/search/domain/search_engine.dart';
import 'package:wonderlog/features/memories/domain/memory_models.dart';

Journey _journey(String title, {String? id, String destination = 'Padova', bool archived = false}) => Journey(
  id: id ?? title,
  title: title,
  destination: destination,
  country: 'Italia',
  startDate: DateTime(2026, 1, 1),
  endDate: DateTime(2026, 1, 2),
  description: '',
  latitude: 0,
  longitude: 0,
  favorite: false,
  archived: archived,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  test('search filters progressively and ignores accents', () {
    final journey = _journey('Casa di Anna');

    expect(
      WonderlogSearchEngine.search(
        query: 'casa',
        journeys: [journey],
        memories: const [],
      ),
      hasLength(1),
    );
    expect(
      WonderlogSearchEngine.search(
        query: 'Casa di Anna',
        journeys: [journey],
        memories: const [],
      ),
      hasLength(1),
    );
    expect(
      WonderlogSearchEngine.search(
        query: 'casa di marco',
        journeys: [journey],
        memories: const [],
      ),
      isEmpty,
    );
  });
  test('spelling fallback is explicit and one edit including transposition', () {
    final trips = [_journey('Padova'), _journey('Parigi', destination: 'Parigi')];
    expect(WonderlogSearchEngine.search(
      query: 'Padoav', journeys: trips, memories: const []), isEmpty);
    for (final query in ['Padoav', 'Padov', 'Paddova', 'Padoba']) {
      final result = WonderlogSearchEngine.searchTypos(
        query: query, journeys: trips, memories: const []);
      expect(result, hasLength(1));
      expect((result.single as JourneySearchResult).journey.title, 'Padova');
    }
    for (final query in ['Pad', 'Pa01', 'Pad ova', 'PaZZva', '東京']) {
      expect(WonderlogSearchEngine.searchTypos(
        query: query, journeys: trips, memories: const []), isEmpty);
    }
  });

  test('precomposed and decomposed Latin accents have the same fallback', () {
    final trips = [_journey('Café')];
    for (final query in ['Cafèe', 'Cafe\u0300e']) {
      expect(WonderlogSearchEngine.searchTypos(
        query: query, journeys: trips, memories: const []), hasLength(1));
    }
  });

  test('typo fallback has bounded record and Top-K scope', () {
    for (final size in [500, 5000]) {
      final trips = List.generate(size, (i) => _journey('Padova', id: '$i'));
      final results = WonderlogSearchEngine.searchTypos(
        query: 'Padoba', journeys: trips, memories: const [], limit: 3);
      expect(results.map((x) => (x as JourneySearchResult).journey.id),
          ['0', '1', '2']);
      expect(WonderlogSearchEngine.searchTypos(
        query: 'Padoba', journeys: trips, memories: const [], limit: 999),
        hasLength(80));
    }
    final over = List.generate(5001, (i) => _journey('Padova', id: '$i'));
    expect(WonderlogSearchEngine.searchTypos(
      query: 'Padoba', journeys: over, memories: const []), isEmpty);
    expect(WonderlogSearchEngine.searchTypos(
      query: 'Padoba', journeys: const [], memories: const []), isEmpty);
  });

  test('fallback never scans memory bodies or expands the visible snapshot', () {
    final memory = MemoryEntry(
      id: 'm', journeyId: null, title: 'Journal', journalText: 'Padova',
      locationName: 'Rome', date: DateTime.utc(2026), mood: Mood.happy,
      tags: const ['Padova'], createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    expect(WonderlogSearchEngine.searchTypos(
      query: 'Padoba', journeys: const [], memories: [memory]), isEmpty);
    expect(WonderlogSearchEngine.search(
      query: 'Padova', journeys: const [], memories: [memory]), hasLength(1));
  });

  test('fallback excludes archived trips and memories of non-visible parents', () {
    final memory = MemoryEntry(
      id: 'm', journeyId: 'trip', title: 'Padova', journalText: '',
      locationName: '', date: DateTime.utc(2026), mood: Mood.happy,
      tags: const [], createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final hidden = _journey('Padova', id: 'trip', archived: true);
    expect(WonderlogSearchEngine.searchTypos(
      query: 'Padoba', journeys: [hidden], memories: [memory]), isEmpty);
    expect(WonderlogSearchEngine.searchTypos(
      query: 'Padoba', journeys: const [], memories: [memory]), isEmpty);
    final visible = _journey('Padova', id: 'trip');
    expect(WonderlogSearchEngine.searchTypos(
      query: 'Padoba', journeys: [visible], memories: [memory]), hasLength(2));
  });

}
