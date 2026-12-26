import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wonderlog/core/database/wonderlog_database.dart' show WonderlogDatabase;
import 'package:wonderlog/features/cloud/domain/cloud_local_data_source.dart';
import 'package:wonderlog/features/cloud/domain/cloud_provider.dart';
import 'package:wonderlog/features/cloud/domain/cloud_sync_repository.dart';
import 'package:wonderlog/features/cloud/domain/sync_queue_store.dart';
import 'package:wonderlog/features/memories/data/cloud_aware_wonderlog_repository.dart';
import 'package:wonderlog/features/memories/data/drift_wonderlog_repository.dart';
import 'package:wonderlog/features/memories/domain/memory_models.dart';
import 'package:wonderlog/features/memories/domain/wonderlog_repository.dart';
import 'package:wonderlog/features/memories/presentation/memory_editor_page.dart';
import 'package:wonderlog/features/premium/application/premium_access_policy.dart';
import 'package:wonderlog/l10n/app_localizations.dart';

void main() {
  test('actual local memory survives a cloud enqueue preparation failure', () async {
    final database = WonderlogDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final local = DriftWonderlogRepository(database);
    final now = DateTime.utc(2026, 12, 26);
    final journey = await local.createJourney(
      title: 'Journey',
      destination: 'Test',
      startDate: now,
      endDate: now,
    );
    final source = _FailingCloudSource();
    final repository = CloudAwareWonderlogRepository(
      delegate: local,
      cloudSyncRepository: CloudSyncRepository(
        cloudProvider: _UnusedCloudProvider(),
        queueStore: _UnusedQueue(),
        localDataSource: source,
        assetReader: (_) async => null,
      ),
    );
    final memory = MemoryEntry(
      id: 'memory-test',
      journeyId: journey.id,
      title: 'Saved before enqueue',
      journalText: 'Private draft',
      locationName: '',
      date: now,
      mood: Mood.happy,
      tags: const [],
      createdAt: now,
      updatedAt: now,
    );
    await expectLater(repository.saveMemory(memory), throwsStateError);
    expect(source.attempts, 1);
    final saved = await local.watchMemories(journey.id).first;
    expect(saved, hasLength(1));
    expect(saved.single.id, memory.id);
    expect(saved.single.journalText, memory.journalText);
  });

  testWidgets('one memory write across both Save controls while allowance waits',
      (tester) async {
    final repository = _MemoryRepository();
    await _open(tester, repository);
    await tester.enterText(find.byType(TextField).first, 'My memory');
    final first = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed!;
    final second = tester.widget<FilledButton>(find.ancestor(
      of: find.text('Save'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    )).onPressed!;
    first();
    second();
    await tester.pump();
    expect(repository.allowanceReads, 1);
    expect(repository.writes, isEmpty);
    expect(tester.widgetList<TextField>(find.byType(TextField)), hasLength(4));
    expect(tester.widgetList<TextField>(find.byType(TextField)).every((w) => w.readOnly), isTrue);
    repository.allowance.complete([]);
    await tester.pumpAndSettle();
    expect(repository.writes, hasLength(1));
    expect(repository.writes.single.title, 'My memory');
    expect(find.text('Memory list'), findsOneWidget);
  });

  testWidgets('uncertain save leaves draft visible and prevents another write',
      (tester) async {
    final repository = _MemoryRepository()..failWrite = true;
    await _open(tester, repository);
    await tester.enterText(find.byType(TextField).first, 'My memory');
    final save = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed!;
    save();
    repository.allowance.complete([]);
    await tester.pumpAndSettle();
    expect(repository.writes, hasLength(1));
    expect(repository.localRows, hasLength(1));
    expect(find.text('Some items may have been saved. Check your destination before trying again.'), findsOneWidget);
    expect(find.text('My memory'), findsOneWidget);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed, isNull);
    expect(tester.widget<FilledButton>(find.ancestor(
      of: find.text('Save'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    )).onPressed, isNull);
    expect(tester.widgetList<TextField>(find.byType(TextField)), hasLength(4));
    expect(tester.widgetList<TextField>(find.byType(TextField)).every((w) => w.readOnly), isTrue);
    expect(tester.widget<DropdownButton<Mood>>(
      find.byType(DropdownButton<Mood>),
    ).onChanged, isNull);
    expect(tester.widget<ListTile>(find.byType(ListTile)).onTap, isNull);
    save();
    await tester.pump();
    expect(repository.writes, hasLength(1));
    expect(tester.takeException(), isNull);

    // AppBar Back must not discard an uncertain draft silently.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Leave this draft?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('My memory'), findsOneWidget);
    expect(repository.writes, hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Leave this draft?'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Memory list'), findsOneWidget);
    expect(repository.writes, hasLength(1));
  });

  testWidgets('failed allowance read leaves draft retryable and writes nothing',
      (tester) async {
    final repository = _MemoryRepository();
    await _open(tester, repository);
    await tester.enterText(find.byType(TextField).first, 'My memory');
    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    repository.allowance.completeError(StateError('fixture allowance failed'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.writes, isEmpty);
    expect(find.text('Your local travel data could not be loaded.'), findsOneWidget);
    expect(find.text('My memory'), findsOneWidget);
    repository.allowance = Completer<List<MemoryEntry>>();
    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    repository.allowance.complete([]);
    await tester.pumpAndSettle();
    expect(repository.allowanceReads, 2);
    expect(repository.writes, hasLength(1));
  });

  testWidgets('leaving during allowance never writes from a disposed editor',
      (tester) async {
    final repository = _MemoryRepository();
    await _open(tester, repository);
    await tester.enterText(find.byType(TextField).first, 'My memory');
    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    repository.allowance.complete([]);
    await tester.pump();
    expect(repository.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _open(WidgetTester tester, _MemoryRepository repository) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(builder: (context) => Scaffold(
      body: TextButton(
        child: const Text('Memory list'),
        onPressed: () => Navigator.push<void>(context, MaterialPageRoute(
          builder: (_) => MemoryEditorPage(
            repository: repository,
            journeyId: 'journey',
            premiumAccessPolicy: PremiumAccessPolicy(
              repository: repository,
              isPremium: () => false,
            ),
          ),
        )),
      ),
    )),
  ));
  await tester.tap(find.text('Memory list'));
  await tester.pumpAndSettle();
}

class _MemoryRepository implements WonderlogRepository {
  Completer<List<MemoryEntry>> allowance = Completer<List<MemoryEntry>>();
  int allowanceReads = 0;
  bool failWrite = false;
  final writes = <MemoryEntry>[];
  final localRows = <String, MemoryEntry>{};

  @override
  Stream<List<MemoryEntry>> watchMemories(String journeyId) {
    allowanceReads++;
    return Stream.fromFuture(allowance.future);
  }

  @override
  Future<void> saveMemory(MemoryEntry memory) async {
    writes.add(memory);
    localRows[memory.id] = memory;
    if (failWrite) throw StateError('fixture failure after local write');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailingCloudSource implements CloudLocalDataSource {
  int attempts = 0;

  @override
  Future<void> markMemoryPendingUpload(String localId) async {
    attempts++;
    throw StateError('fixture enqueue preparation failure');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedQueue implements SyncQueueStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedCloudProvider implements CloudProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
