import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wonderlog/core/database/wonderlog_database.dart'
    show WonderlogDatabase;
import 'package:wonderlog/features/memories/data/drift_wonderlog_repository.dart';
import 'package:wonderlog/features/memories/domain/memory_models.dart';
import 'package:wonderlog/features/memories/domain/wonderlog_repository.dart';
import 'package:wonderlog/features/memories/presentation/memory_detail_page.dart';
import 'package:wonderlog/l10n/app_localizations.dart';

MemoryEntry _entry(String id, String title) {
  final now = DateTime.utc(2026, 12, 27);
  return MemoryEntry(
    id: id,
    journeyId: null,
    title: title,
    journalText: 'Local journal entry',
    locationName: '',
    date: now,
    mood: Mood.happy,
    tags: const [],
    createdAt: now,
    updatedAt: now,
  );
}

MemoryWithPhotos _bundle(String id, String title) =>
    MemoryWithPhotos(memory: _entry(id, title), photos: const []);

class _ReadRepository implements WonderlogRepository {
  final requests = <String>[];
  final reads = <StreamController<MemoryWithPhotos?>>[];
  bool failSynchronously = false;

  @override
  Stream<MemoryWithPhotos?> watchMemory(String memoryId) {
    requests.add(memoryId);
    if (failSynchronously) throw StateError('fixture open failure');
    final controller = StreamController<MemoryWithPhotos?>.broadcast();
    reads.add(controller);
    return controller.stream;
  }

  Future<void> dispose() async {
    for (final read in reads) {
      await read.close();
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

// An empty stream completes deterministically without an externally
// closed controller or a teardown Future tied to FakeAsync.
class _EmptyReadRepository implements WonderlogRepository {
  bool completed = false;

  @override
  Stream<MemoryWithPhotos?> watchMemory(String memoryId) {
    return const Stream<MemoryWithPhotos?>.empty().transform(
      StreamTransformer<MemoryWithPhotos?, MemoryWithPhotos?>.fromHandlers(
        handleDone: (sink) {
          completed = true;
          sink.close();
        },
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

Widget _app(WonderlogRepository repository, String id) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MemoryDetailPage(repository: repository, memoryId: id),
    );

void main() {
  test('production Drift watch emits null for missing or deleted rows',
      () async {
    final db = WonderlogDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = DriftWonderlogRepository(db);
    expect(await repository.watchMemory('offline-memory').first, isNull);
    await repository.saveMemory(_entry('offline-memory', 'Saved locally'));
    expect(
      (await repository.watchMemory('offline-memory').first)?.memory.title,
      'Saved locally',
    );
    await repository.deleteMemory('offline-memory');
    expect(await repository.watchMemory('offline-memory').first, isNull);
  });

  testWidgets('pending, missing, valid and deleted are distinct read states',
      (tester) async {
    final repository = _ReadRepository();
    addTearDown(repository.dispose);
    await tester.pumpWidget(_app(repository, 'memory'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('Memory unavailable'), findsNothing);

    repository.reads.single.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Memory unavailable'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    repository.reads.single.add(_bundle('memory', 'Actual memory'));
    await tester.pumpAndSettle();
    expect(find.text('Actual memory'), findsOneWidget);
    expect(find.text('Memory unavailable'), findsNothing);

    // Rebuilding the same page must not start another mapped repository
    // stream or revert to a loading screen while the user is reading.
    await tester.pumpWidget(_app(repository, 'memory'));
    await tester.pump();
    expect(repository.requests, ['memory']);
    expect(find.text('Actual memory'), findsOneWidget);

    repository.reads.single.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Memory unavailable'), findsOneWidget);
    expect(find.text('Actual memory'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('read error exposes retry and never reuses stale content',
      (tester) async {
    final repository = _ReadRepository();
    addTearDown(repository.dispose);
    await tester.pumpWidget(_app(repository, 'memory'));
    await tester.pump();
    repository.reads.single.add(_bundle('memory', 'Old read'));
    await tester.pumpAndSettle();

    repository.reads.single.addError(StateError('private fixture error'));
    await tester.pumpAndSettle();
    expect(
      find.text('Your local travel data could not be loaded.'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Old read'), findsNothing);
    expect(find.text('private fixture error'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(repository.requests, ['memory', 'memory']);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Old read'), findsNothing);
    repository.reads[0].add(_bundle('memory', 'Late old event'));
    repository.reads[1].add(_bundle('memory', 'Fresh read'));
    await tester.pumpAndSettle();
    expect(find.text('Fresh read'), findsOneWidget);
    expect(find.text('Late old event'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('synchronous read setup error has the same retry path',
      (tester) async {
    final repository = _ReadRepository()..failSynchronously = true;
    addTearDown(repository.dispose);
    await tester.pumpWidget(_app(repository, 'memory'));
    await tester.pumpAndSettle();
    expect(
      find.text('Your local travel data could not be loaded.'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    repository.failSynchronously = false;
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(repository.requests, ['memory', 'memory']);
    repository.reads.single.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Memory unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('closed read with no emission is an error, not a missing row',
      (tester) async {
    final repository = _EmptyReadRepository();
    await tester.pumpWidget(_app(repository, 'memory'));
    await tester.pump();
    expect(repository.completed, isTrue);
    await tester.pumpAndSettle();
    expect(
      find.text('Your local travel data could not be loaded.'),
      findsOneWidget,
    );
    expect(find.text('Memory unavailable'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('new memory ID or repository cannot display the old record',
      (tester) async {
    final first = _ReadRepository();
    final second = _ReadRepository();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await tester.pumpWidget(_app(first, 'A'));
    await tester.pump();
    first.reads.single.add(_bundle('A', 'Record A'));
    await tester.pumpAndSettle();
    expect(find.text('Record A'), findsOneWidget);

    await tester.pumpWidget(_app(first, 'B'));
    await tester.pump();
    expect(first.requests, ['A', 'B']);
    expect(find.text('Record A'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    first.reads[0].add(_bundle('A', 'Late A'));
    first.reads[1].add(_bundle('B', 'Record B'));
    await tester.pumpAndSettle();
    expect(find.text('Record B'), findsOneWidget);
    expect(find.text('Late A'), findsNothing);

    await tester.pumpWidget(_app(second, 'B'));
    await tester.pump();
    expect(second.requests, ['B']);
    expect(find.text('Record B'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    first.reads[1].add(_bundle('B', 'Late B'));
    second.reads.single.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Memory unavailable'), findsOneWidget);
    expect(find.text('Late B'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
