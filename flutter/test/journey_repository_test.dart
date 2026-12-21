import 'dart:async';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wonderlog/core/database/wonderlog_database.dart'
    hide MemoryAttachment;
import 'package:wonderlog/features/memories/data/drift_wonderlog_repository.dart';
import 'package:wonderlog/features/memories/domain/memory_models.dart';

void main() {
  late WonderlogDatabase database;
  late DriftWonderlogRepository repository;
  late _SelectCounter counter;

  setUp(() {
    counter = _SelectCounter();
    database = WonderlogDatabase(
      NativeDatabase.memory().interceptWith(counter),
    );
    repository = DriftWonderlogRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('created journey is emitted by the local repository', () async {
    await repository.createJourney(
      title: 'Valle Aurina 2026',
      destination: 'Campo Tures',
      startDate: DateTime(2026, 8, 10),
      endDate: DateTime(2026, 8, 14),
    );

    final journeys = await repository.watchJourneys().first;

    expect(journeys, hasLength(1));
    expect(journeys.single.title, 'Valle Aurina 2026');
    expect(journeys.single.destination, 'Campo Tures');
  });

  test('invalid date range is rejected before persistence', () async {
    expect(
      () => repository.createJourney(
        title: 'Invalid',
        destination: 'Nowhere',
        startDate: DateTime(2026, 8, 14),
        endDate: DateTime(2026, 8, 10),
      ),
      throwsArgumentError,
    );
  });

  test(
    'archive restore and deletion impact preserve lifecycle semantics',
    () async {
      final journey = await repository.createJourney(
        title: 'Dolomiti',
        destination: 'Cortina',
        startDate: DateTime(2026, 7, 1),
        endDate: DateTime(2026, 7, 2),
      );
      final now = DateTime.utc(2026, 7, 1);
      await repository.saveMemory(
        MemoryEntry(
          id: 'memory-1',
          journeyId: journey.id,
          title: 'Passo',
          journalText: '',
          locationName: '',
          date: now,
          mood: Mood.calm,
          tags: const [],
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repository.savePhoto(
        AlbumPhotoEntry(
          id: 'photo-1',
          journeyId: journey.id,
          localUri: 'media://photo-1',
          thumbnailUri: 'media://photo-1',
          originalUri: '/tmp/photo.jpg',
          fileName: 'photo.jpg',
          mimeType: 'image/jpeg',
          width: 0,
          height: 0,
          fileSize: 4,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repository.saveAttachment(
        MemoryAttachment(
          id: 'attachment-1',
          memoryId: 'memory-1',
          localUri: 'media://document-1',
          mimeType: 'application/pdf',
          attachmentType: 'DOCUMENT',
          createdAt: now,
          syncStatus: 'LOCAL_ONLY',
        ),
      );

      final impact = await repository.getJourneyDeletionImpact(journey.id);
      expect(impact.memoryCount, 1);
      expect(impact.photoCount, 1);
      expect(impact.attachmentCount, 1);

      await repository.setJourneyArchived(journey.id, true);
      expect(await repository.watchJourneys().first, isEmpty);
      expect(await repository.watchArchivedJourneys().first, hasLength(1));

      await repository.setJourneyArchived(journey.id, false);
      expect(await repository.watchJourneys().first, hasLength(1));
      expect(await repository.watchArchivedJourneys().first, isEmpty);
    },
  );

  test('Memory can move between Journey and unassigned surface', () async {
    final journey = await repository.createJourney(
      title: 'Torino',
      destination: 'Torino',
      startDate: DateTime(2026, 10, 16),
      endDate: DateTime(2026, 10, 18),
    );
    final now = DateTime.utc(2026, 10, 16);
    await repository.saveMemory(
      MemoryEntry(
        id: 'memory-move',
        journeyId: null,
        title: 'Mole',
        journalText: '',
        locationName: 'Torino',
        date: now,
        mood: Mood.happy,
        tags: const [],
        createdAt: now,
        updatedAt: now,
      ),
    );

    expect(await repository.watchUnassignedMemories().first, hasLength(1));

    await repository.moveMemoryToJourney('memory-move', journey.id);
    expect(await repository.watchUnassignedMemories().first, isEmpty);
    expect(await repository.watchMemories(journey.id).first, hasLength(1));

    await repository.moveMemoryToJourney('memory-move', null);
    expect(await repository.watchUnassignedMemories().first, hasLength(1));
  });

  test('cover and unlink operations update photo relationships', () async {
    final journey = await repository.createJourney(
      title: 'Trip',
      destination: 'Place',
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 1, 1),
    );
    final now = DateTime.utc(2026, 1, 1);
    final memory = MemoryEntry(
      id: 'memory-link',
      journeyId: journey.id,
      title: 'Memory',
      journalText: '',
      locationName: '',
      date: now,
      mood: Mood.calm,
      tags: const [],
      createdAt: now,
      updatedAt: now,
    );
    await repository.saveMemory(memory);

    for (final id in ['p1', 'p2']) {
      await repository.savePhoto(
        AlbumPhotoEntry(
          id: id,
          journeyId: journey.id,
          localUri: 'media://$id',
          thumbnailUri: 'media://$id',
          originalUri: '/tmp/$id.jpg',
          fileName: '$id.jpg',
          mimeType: 'image/jpeg',
          width: 0,
          height: 0,
          fileSize: 4,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await repository.linkPhotoToMemory(
      memoryId: memory.id,
      photoId: 'p1',
      displayOrder: 0,
      isHero: true,
    );
    expect(
      (await repository.watchMemory(memory.id).first)!.photos,
      hasLength(1),
    );

    await repository.setJourneyCoverPhoto(journeyId: journey.id, photoId: 'p2');
    final album = await repository.watchAlbum(journey.id).first;
    expect(album.singleWhere((p) => p.id == 'p2').isCoverPhoto, isTrue);
    expect(album.singleWhere((p) => p.id == 'p1').isCoverPhoto, isFalse);

    await repository.unlinkPhotoFromMemory(memoryId: memory.id, photoId: 'p1');
    expect((await repository.watchMemory(memory.id).first)!.photos, isEmpty);
  });
  for (final (size, maximum, allJourneys) in [
    (100, 3, false),
    (1000, 7, true),
  ]) {
    test(
      'bundles $size memories with bounded SELECT count and identical order',
      () async {
        final now = DateTime.utc(2026, 12, 21);
        final journey = await repository.createJourney(
          title: 'Query fixture',
          destination: 'Test',
          startDate: now,
          endDate: now,
        );
        await database.transaction(() async {
          for (var index = 0; index < size; index++) {
            final date = now.add(Duration(days: index));
            await repository.saveMemory(
              _fixtureMemory(index, journey.id, date),
            );
            final photo = _fixturePhoto(index, journey.id, date);
            await repository.savePhoto(photo);
            await repository.linkPhotoToMemory(
              memoryId: 'm-$index',
              photoId: photo.id,
              displayOrder: 0,
              isHero: false,
            );
            await repository.saveAttachment(
              _fixtureAttachment(index, index, date),
            );
          }
        });

        counter.statements.clear();
        final actual =
            await (allJourneys
                    ? repository.watchAllMemoriesWithPhotos()
                    : repository.watchMemoriesWithPhotos(journey.id))
                .first;
        final indexes = List.generate(
          size,
          (index) => allJourneys ? size - 1 - index : index,
        );
        expect(
          actual.map((item) => item.memory.id),
          indexes.map((i) => 'm-$i'),
        );
        expect(
          actual.map((item) => item.photos.single.id),
          indexes.map((i) => 'p-$i'),
        );
        expect(
          actual.map((item) => item.attachments.single.id),
          indexes.map((i) => 'a-$i'),
        );
        final selects = counter.statements.length;
        debugPrint('WONDERLOG_BUNDLE_SELECTS memories=$size selects=$selects');
        expect(selects, lessThanOrEqualTo(maximum));
      },
    );
  }

  test(
    'active list and single-memory streams observe child writes in order',
    () async {
      final now = DateTime.utc(2026, 12, 21);
      final journey = await repository.createJourney(
        title: 'Live fixture',
        destination: 'Test',
        startDate: now,
        endDate: now,
      );
      await repository.saveMemory(_fixtureMemory(1, journey.id, now));
      await repository.saveMemory(
        _fixtureMemory(2, journey.id, now.add(const Duration(days: 1))),
      );
      final list = StreamIterator(repository.watchAllMemoriesWithPhotos());
      final single = StreamIterator(repository.watchMemory('m-1'));
      addTearDown(list.cancel);
      addTearDown(single.cancel);

      Future<void> check(List<String> photos, List<String> attachments) async {
        expect(
          await list.moveNext().timeout(const Duration(seconds: 2)),
          isTrue,
        );
        expect(
          await single.moveNext().timeout(const Duration(seconds: 2)),
          isTrue,
        );
        expect(list.current.map((item) => item.memory.id), ['m-2', 'm-1']);
        expect(list.current.first.photos, isEmpty);
        expect(list.current.first.attachments, isEmpty);
        final detail = single.current!;
        expect(detail.memory.id, 'm-1');
        for (final item in [list.current.last, detail]) {
          expect(item.photos.map((row) => row.id), photos);
          expect(item.attachments.map((row) => row.id), attachments);
        }
      }

      await check([], []);
      await database.transaction(() async {
        await repository.savePhoto(_fixturePhoto(1, journey.id, now));
        await repository.savePhoto(_fixturePhoto(2, journey.id, now));
        await repository.linkPhotoToMemory(
          memoryId: 'm-1',
          photoId: 'p-1',
          displayOrder: 2,
          isHero: false,
        );
        await repository.linkPhotoToMemory(
          memoryId: 'm-1',
          photoId: 'p-2',
          displayOrder: 1,
          isHero: false,
        );
      });
      await check(['p-2', 'p-1'], []);

      await database.transaction(() async {
        await repository.saveAttachment(_fixtureAttachment(1, 1, now));
        await repository.saveAttachment(
          _fixtureAttachment(1, 2, now.subtract(const Duration(minutes: 1))),
        );
      });
      await check(['p-2', 'p-1'], ['a-2', 'a-1']);

      await (database.update(database.albumPhotos)
            ..where((photo) => photo.id.equals('p-2')))
          .write(const AlbumPhotosCompanion(fileName: Value('updated.jpg')));
      await check(['p-2', 'p-1'], ['a-2', 'a-1']);
      expect(single.current!.photos.first.fileName, 'updated.jpg');
      expect(list.current.last.photos.first.fileName, 'updated.jpg');

      await repository.unlinkPhotoFromMemory(memoryId: 'm-1', photoId: 'p-1');
      await check(['p-2'], ['a-2', 'a-1']);

      await (database.delete(
        database.memoryAttachments,
      )..where((row) => row.id.equals('a-2'))).go();
      await check(['p-2'], ['a-1']);
    },
  );

  test(
    'empty memory bundles avoid child queries and emit missing detail as null',
    () async {
      expect(await repository.watchAllMemoriesWithPhotos().first, isEmpty);
      counter.statements.clear();
      expect(await repository.watchMemory('missing').first, isNull);
      expect(counter.statements, hasLength(1));
    },
  );
}

final class _SelectCounter extends QueryInterceptor {
  final statements = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runSelect(executor, statement, args);
  }
}

MemoryEntry _fixtureMemory(int index, String journey, DateTime date) =>
    MemoryEntry(
      id: 'm-$index',
      journeyId: journey,
      title: 'Synthetic memory $index',
      journalText: '',
      locationName: '',
      date: date,
      mood: Mood.calm,
      tags: const [],
      displayOrder: index,
      createdAt: date,
      updatedAt: date,
    );

AlbumPhotoEntry _fixturePhoto(int index, String journey, DateTime date) =>
    AlbumPhotoEntry(
      id: 'p-$index',
      journeyId: journey,
      localUri: 'media://photo-$index',
      thumbnailUri: 'media://photo-$index',
      originalUri: '',
      fileName: 'photo-$index.jpg',
      mimeType: 'image/jpeg',
      width: 0,
      height: 0,
      fileSize: 4,
      createdAt: date,
      updatedAt: date,
    );

MemoryAttachment _fixtureAttachment(int memory, int index, DateTime date) =>
    MemoryAttachment(
      id: 'a-$index',
      memoryId: 'm-$memory',
      localUri: 'media://attachment-$index',
      mimeType: 'application/pdf',
      attachmentType: 'DOCUMENT',
      createdAt: date,
      syncStatus: 'LOCAL_ONLY',
    );
