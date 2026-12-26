import 'package:flutter_test/flutter_test.dart';
import 'package:wonderlog/features/memories/domain/memory_models.dart';
import 'package:wonderlog/features/rediscover/application/rediscover_data_adapter.dart';
import 'package:wonderlog/features/rediscover/domain/journey_replay_builder.dart';
import 'package:wonderlog/features/rediscover/domain/rediscover_engine.dart';
import 'package:wonderlog/features/rediscover/domain/rediscover_models.dart';
import 'package:wonderlog/features/rediscover/domain/rediscover_selection_engine.dart';

void main() {
  test('journey anniversary is generated only for prior years', () {
    const engine = RediscoverEngine();
    final feed = engine.buildFeed(
      today: DateTime(2026, 8, 10),
      journeys: [
        RediscoverJourney(
          id: 'j',
          title: 'Valle Aurina',
          destination: 'Campo Tures',
          startTimestamp: DateTime(2024, 8, 10),
          endTimestamp: DateTime(2024, 8, 14),
          coverPhotoUri: null,
          photoCount: 1,
          memoryCount: 1,
        ),
      ],
      memories: const [],
      photos: const [],
    );
    expect(feed.cards.single.type, RediscoverType.journeyAnniversary);
    expect(feed.cards.single.yearsAgo, 2);
  });

  test('selection caps cards from the same journey at two', () {
    final feed = RediscoverFeed(
      generatedForDayKey: '2026-08-10',
      cards: List.generate(
        4,
        (index) => RediscoverCard(
          id: 'm' + index.toString(),
          type: RediscoverType.memory,
          title: 'Memory',
          subtitle: null,
          journeyId: 'j',
          memoryId: 'm' + index.toString(),
          photoId: null,
          imageUri: 'photo',
          timestamp: DateTime(2025, 8, 10),
        ),
      ),
    );

    expect(RediscoverSelectionEngine.selectForHome(feed), hasLength(2));
  });

  test('filtered selection applies its per-journey limit after filtering', () {
    RediscoverCard card(String id, RediscoverType type) => RediscoverCard(
          id: id,
          type: type,
          title: id,
          subtitle: null,
          journeyId: 'trip',
          memoryId: type == RediscoverType.memory ? id : null,
          photoId: type == RediscoverType.photo ? id : null,
          imageUri: 'photo',
          timestamp: DateTime(2025, 8, 10),
        );

    final feed = RediscoverFeed(
      generatedForDayKey: '2026-08-10',
      cards: [
        card('journey', RediscoverType.journeyAnniversary),
        card('memory', RediscoverType.memory),
        card('photo1', RediscoverType.photo),
        card('photo2', RediscoverType.photo),
        card('photo3', RediscoverType.photo),
      ],
    );
    final unfiltered = RediscoverSelectionEngine.selectForHome(feed);
    expect(unfiltered.map((item) => item.id), ['journey', 'memory']);
    final filtered = RediscoverSelectionEngine.selectForHome(
      feed,
      maxCards: 100,
      onlyType: RediscoverType.photo,
    );
    expect(filtered, hasLength(2));
    expect(filtered.every((item) => item.type == RediscoverType.photo), isTrue);
    expect(
      RediscoverSelectionEngine.selectForHome(
        feed,
        onlyType: RediscoverType.photo,
        maxCards: 1,
      ),
      hasLength(1),
    );
    expect(
      RediscoverSelectionEngine.selectForHome(
        feed,
        onlyType: RediscoverType.onThisDay,
      ),
      isEmpty,
    );
  });

  test('nonpositive maximum produces no Rediscover cards', () {
    final feed = RediscoverFeed(
      generatedForDayKey: '2026-08-10',
      cards: [
        RediscoverCard(
          id: 'memory',
          type: RediscoverType.memory,
          title: 'Memory',
          subtitle: null,
          journeyId: null,
          memoryId: 'memory',
          photoId: null,
          imageUri: null,
          timestamp: DateTime(2025, 8, 10),
        ),
      ],
    );
    expect(RediscoverSelectionEngine.selectForHome(feed, maxCards: 0), isEmpty);
  });

  test('replay keeps cover first and end last', () {
    const builder = JourneyReplayBuilder();
    final replay = builder.build(
      journey: RediscoverJourney(
        id: 'j',
        title: 'Trip',
        destination: 'Place',
        startTimestamp: DateTime(2026, 8, 10),
        endTimestamp: DateTime(2026, 8, 14),
        coverPhotoUri: null,
        photoCount: 0,
        memoryCount: 0,
      ),
      photos: const [],
      memories: const [],
    );

    expect(replay.slides.first.type, JourneyReplaySlideType.cover);
    expect(replay.slides.last.type, JourneyReplaySlideType.end);
  });

  test('Rediscover Memory uses only explicitly linked photos', () {
    final now = DateTime.utc(2026, 8, 10);
    final memory = MemoryEntry(
      id: 'memory',
      journeyId: 'journey',
      title: 'Linked Memory',
      journalText: '',
      locationName: '',
      date: now,
      mood: Mood.calm,
      tags: const [],
      createdAt: now,
      updatedAt: now,
    );
    final linked = AlbumPhotoEntry(
      id: 'linked',
      journeyId: 'journey',
      localUri: 'media://linked',
      thumbnailUri: 'media://linked',
      originalUri: '',
      fileName: 'linked.jpg',
      mimeType: 'image/jpeg',
      width: 0,
      height: 0,
      fileSize: 4,
      createdAt: now,
      updatedAt: now,
    );
    final result = RediscoverDataAdapter.memories([
      MemoryWithPhotos(
        memory: memory,
        photos: [linked],
      ),
    ]);

    expect(result.single.photoUris, ['media://linked']);
  });

}
