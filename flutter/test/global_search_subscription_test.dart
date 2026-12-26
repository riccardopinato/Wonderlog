import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wonderlog/features/journeys/domain/journey.dart';
import 'package:wonderlog/features/memories/domain/memory_models.dart';
import 'package:wonderlog/features/memories/domain/wonderlog_repository.dart';
import 'package:wonderlog/features/search/presentation/global_search_page.dart';
import 'package:wonderlog/l10n/app_localizations.dart';

final class _SearchRepository implements WonderlogRepository {
  final journeys = StreamController<List<Journey>>.broadcast();
  final memories = StreamController<List<MemoryEntry>>.broadcast();
  int journeyRequests = 0;
  int memoryRequests = 0;

  @override
  Stream<List<Journey>> watchJourneys() {
    journeyRequests++;
    return journeys.stream.map((items) => items);
  }

  @override
  Stream<List<MemoryEntry>> watchAllMemories() {
    memoryRequests++;
    return memories.stream.map((items) => items);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Journey _journey(String title) => Journey(
  id: title,
  title: title,
  destination: 'Padova',
  country: 'Italia',
  startDate: DateTime.utc(2026),
  endDate: DateTime.utc(2026),
  description: '',
  latitude: 45,
  longitude: 12,
  favorite: false,
  archived: false,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

Widget _page(_SearchRepository repository) => MaterialApp(
  locale: const Locale('en'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: GlobalSearchPage(repository: repository),
);

void main() {
  testWidgets(
    'keystrokes and filter reuse streams; new repository drops old snapshots',
    (tester) async {
      final old = _SearchRepository();
      final replacement = _SearchRepository();
      addTearDown(() async {
        await old.journeys.close();
        await old.memories.close();
        await replacement.journeys.close();
        await replacement.memories.close();
      });
      await tester.pumpWidget(_page(old));
      await tester.pump();
      old.journeys.add(List.generate(500, (i) => _journey('Trip old $i')));
      old.memories.add(const []);
      await tester.pump();
      await tester.pump();
      final query = find.byType(TextField);
      for (final prefix in ['T', 'Tr', 'Tri', 'Trip']) {
        await tester.enterText(query, prefix);
        await tester.pump();
      }
      await tester.tap(find.byType(FilterChip));
      await tester.pump();
      await tester.tap(find.byType(FilterChip));
      await tester.pump();
      expect((old.journeyRequests, old.memoryRequests), (1, 1));
      expect(find.text('Trip old 0'), findsOneWidget);
      old.journeys.add([_journey('Trip live')]);
      await tester.pump();
      await tester.pump();
      expect(find.text('Trip live'), findsOneWidget);

      await tester.pumpWidget(_page(replacement));
      expect(find.text('Trip live'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump();
      expect(replacement.journeyRequests, 1);
      expect(replacement.memoryRequests, 1);
      replacement.journeys.add([_journey('Trip new')]);
      replacement.memories.add(const []);
      await tester.pump();
      await tester.pump();
      expect(find.text('Trip new'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('typo fallback requires a tap and resets on query/repository change',
      (tester) async {
    final old = _SearchRepository();
    final replacement = _SearchRepository();
    addTearDown(() async {
      await old.journeys.close();
      await old.memories.close();
      await replacement.journeys.close();
      await replacement.memories.close();
    });
    await tester.pumpWidget(_page(old));
    await tester.pump();
    old.journeys.add([_journey('Padova')]);
    old.memories.add(const []);
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Padoba');
    await tester.pump();
    expect(find.text('Padova'), findsNothing);
    await tester.tap(find.text('Try spelling variants'));
    await tester.pump();
    expect(find.text('Possible spelling matches'), findsOneWidget);
    expect(find.text('Padova'), findsWidgets);
    await tester.enterText(find.byType(TextField), 'Padoav');
    await tester.pump();
    expect(find.text('Padova'), findsNothing);
    await tester.tap(find.text('Try spelling variants'));
    await tester.pump();
    await tester.pumpWidget(_page(replacement));
    await tester.pump();
    expect(find.text('Padova'), findsNothing);
    replacement.journeys.add([_journey('Padova')]);
    replacement.memories.add(const []);
    await tester.pump();
    await tester.pump();
    expect(find.text('Padova'), findsNothing);
    expect(find.text('Try spelling variants'), findsOneWidget);
    expect(replacement.journeyRequests, 1);
    expect(replacement.memoryRequests, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

}
