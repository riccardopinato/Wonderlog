import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:wonderlog/app/theme/wonderlog_theme.dart';
import 'package:wonderlog/app/theme/wonderlog_tokens.dart';
import 'package:wonderlog/features/home/presentation/home_page.dart';
import 'package:wonderlog/features/journeys/domain/journey.dart';
import 'package:wonderlog/features/journeys/presentation/journey_widgets.dart';
import 'package:wonderlog/l10n/app_localizations.dart';
import 'package:wonderlog/features/rediscover/domain/rediscover_models.dart';
import 'package:wonderlog/features/rediscover/presentation/rediscover_home_section.dart';

void main() {
  testWidgets('journal header preserves count and existing add callback',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var added = 0;

    for (final theme in [WonderlogTheme.light, WonderlogTheme.dark]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        locale: const Locale('it'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            key: ValueKey(theme.brightness),
            children: [
            TravelJournalHero(journeyCount: 3, onAdd: () => added++),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
      final hero = find.byType(TravelJournalHero);
      final context = tester.element(hero);
      final strings = AppLocalizations.of(context);
      expect(find.text(strings.journeyCount(3)), findsOneWidget);
      expect(find.text(strings.homeHeadline), findsOneWidget);
      final button = find.byKey(const ValueKey<String>('home-journal-add'));
      final list = find.byKey(ValueKey(theme.brightness));
      final previousAdded = added;
      await _scrollToHitTarget(tester, list, button);
      await tester.tap(button.hitTestable());
      await tester.pumpAndSettle();
      expect(added, previousAdded + 1);
      expect(tester.takeException(), isNull);
      expect(_contrast(WonderlogJournalStyle.paper(context),
          WonderlogJournalStyle.ink(context)), greaterThanOrEqualTo(4.5));
      expect(_contrast(WonderlogJournalStyle.accent(context),
          WonderlogJournalStyle.onAccent(context)), greaterThanOrEqualTo(4.5));
    }
    expect(added, 2);
  });

  testWidgets('editorial journey card preserves real data and open callback',
      (tester) async {
    final date = DateTime(2026, 12, 1);
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
      theme: WonderlogTheme.light,
      locale: const Locale('it'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: JourneyCard(
          editorial: true,
          journey: Journey(
            id: 'real-journey', title: 'Viaggio di prova',
            destination: 'Padova', country: 'Italia',
            startDate: date, endDate: date, description: '',
            latitude: 45.4, longitude: 11.9, favorite: false,
            archived: false, createdAt: date, updatedAt: date,
          ),
          onOpen: () => opened++,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Padova'), findsOneWidget);
    final cardContext = tester.element(find.byType(JourneyCard));
    expect(find.byTooltip(AppLocalizations.of(cardContext).lifeBridgeShareToAnna),
        findsOneWidget);
    await tester.tap(find.text('Viaggio di prova'));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('large-text Rediscover and recent cards flow without truncation',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const longTitle = 'Una giornata speciale tra le montagne e i piccoli borghi';
    const longSubtitle = 'Ricordo del viaggio con tante tappe e una lunga descrizione';
    final memory = RediscoverCard(
      id: 'memory-real-fixture',
      type: RediscoverType.memory,
      title: longTitle,
      subtitle: longSubtitle,
      journeyId: 'trip-fixture',
      memoryId: 'memory-fixture',
      photoId: null,
      imageUri: null,
      timestamp: DateTime(2025, 12, 1),
    );
    final date = DateTime(2026, 12, 1);
    const tripTitle = 'Un lungo viaggio con molti posti da ricordare';
    const destination = 'Una destinazione lunga con diversi nomi di località';
    var memoryOpens = 0;
    var tripOpens = 0;

    for (final theme in [WonderlogTheme.light, WonderlogTheme.dark]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        locale: const Locale('it'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            key: ValueKey(theme.brightness),
            padding: const EdgeInsets.all(16),
            children: [
              RediscoverHomeCards(
                cards: [memory],
                onTap: (card) {
                  expect(card.id, memory.id);
                  memoryOpens++;
                },
              ),
              JourneyCard(
                editorial: true,
                journey: Journey(
                  id: 'trip-fixture',
                  title: tripTitle,
                  destination: destination,
                  country: 'Italia',
                  startDate: date,
                  endDate: date,
                  description: '',
                  latitude: 45.4,
                  longitude: 11.9,
                  favorite: false,
                  archived: false,
                  createdAt: date,
                  updatedAt: date,
                ),
                onOpen: () => tripOpens++,
              ),
            ],
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final list = find.byKey(ValueKey(theme.brightness));
      final title = find.text(longTitle);
      await _scrollToHitTarget(tester, list, title);
      expect(tester.widget<Text>(title).maxLines, isNull);
      final subtitle = find.text(longSubtitle);
      expect(tester.widget<Text>(subtitle).maxLines, isNull);
      final previousMemoryOpens = memoryOpens;
      await tester.tap(title.hitTestable());
      await tester.pumpAndSettle();
      expect(memoryOpens, previousMemoryOpens + 1);
      final trip = find.text(tripTitle);
      await _scrollToHitTarget(tester, list, trip);
      expect(find.text(destination), findsOneWidget);
      final previousTripOpens = tripOpens;
      await tester.tap(trip.hitTestable());
      await tester.pumpAndSettle();
      expect(tripOpens, previousTripOpens + 1);
      expect(tester.takeException(), isNull);
    }
    expect(memoryOpens, 2);
    expect(tripOpens, 2);
  });
}

/// Exercise the actual vertical scroll and pointer target. A lazily built
/// descendant can be found before it is on screen; ensureVisible alone did
/// not reveal these nested targets on the 360x640 large-text test surface.
Future<void> _scrollToHitTarget(
    WidgetTester tester, Finder list, Finder target) async {
  final scrollable = find.descendant(
    of: list,
    matching: find.byType(Scrollable),
  );
  final viewport = find.descendant(
    of: list,
    matching: find.byType(Viewport),
  );
  expect(scrollable, findsOneWidget);
  expect(viewport, findsOneWidget);
  final position = tester.state<ScrollableState>(scrollable).position;
  for (var attempt = 0;
      attempt < 20 && target.hitTestable().evaluate().isEmpty;
      attempt++) {
    final visible = tester.getRect(viewport);
    final targetIsAbove = target.evaluate().isNotEmpty &&
        tester.getCenter(target).dy < visible.center.dy;
    final previousOffset = position.pixels;
    final delta = visible.height * (targetIsAbove ? 0.55 : -0.55);
    await tester.timedDragFrom(
      visible.center,
      Offset(0, delta),
      const Duration(milliseconds: 450),
    );
    await tester.pumpAndSettle();
    if ((position.pixels - previousOffset).abs() < 0.5) break;
  }
  expect(target.hitTestable(), findsOneWidget,
      reason: 'Target must be reachable by scrolling the real ListView.');
  expect(tester.getRect(viewport).contains(tester.getCenter(target)), isTrue);
}

double _contrast(Color first, Color second) {
  final a = first.computeLuminance() + 0.05;
  final b = second.computeLuminance() + 0.05;
  return a > b ? a / b : b / a;
}
