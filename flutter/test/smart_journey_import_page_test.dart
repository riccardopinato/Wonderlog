import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wonderlog/features/journeys/domain/journey.dart';
import 'package:wonderlog/features/journeys/presentation/journeys_page.dart';
import 'package:wonderlog/features/location/domain/location_models.dart';
import 'package:wonderlog/features/location/domain/location_repository.dart';
import 'package:wonderlog/features/memories/domain/wonderlog_repository.dart';
import 'package:wonderlog/features/premium/application/premium_access_policy.dart';
import 'package:wonderlog/features/smart_journey/application/smart_journey_integration_repository.dart';
import 'package:wonderlog/features/smart_journey/domain/smart_journey_models.dart';
import 'package:wonderlog/features/smart_journey/domain/smart_journey_photo_importer.dart';
import 'package:wonderlog/features/smart_journey/presentation/smart_journey_import_page.dart';
import 'package:wonderlog/l10n/app_localizations.dart';

void main() {
  testWidgets('cancel and failed replacement retain the reviewed draft',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _ReadRepository();
    final integration = _integration(repository);
    var picks = 0;
    await tester.pumpWidget(_app(
      integration,
      () async {
        picks++;
        if (picks == 2) return [];
        return _photos(picks == 1 ? 1 : 2);
      },
    ));
    await _pick(tester);
    final original = integration.currentDraft;
    expect(original, isNotNull);
    expect(original!.includedPhotos, hasLength(1));
    expect(find.widgetWithText(Chip, '1 photo'), findsOneWidget);
    final createButton = find.ancestor(
      of: find.text('Create Journey'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    expect(createButton, findsOneWidget);

    await _pick(tester);
    expect(integration.currentDraft, same(original));
    expect(find.widgetWithText(Chip, '1 photo'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(
        createButton,
      ).onPressed,
      isNotNull,
    );

    repository.failRead = true;
    await _pick(tester);
    expect(integration.currentDraft, same(original));
    expect(find.widgetWithText(Chip, '1 photo'), findsOneWidget);
    expect(find.textContaining('fixture allowance read failed'), findsOneWidget);

    repository.failRead = false;
    await _pick(tester);
    expect(integration.currentDraft, isNot(same(original)));
    expect(integration.currentDraft!.includedPhotos, hasLength(2));
    expect(find.widgetWithText(Chip, '2 photos'), findsOneWidget);
  });

  testWidgets('uncertain creation opens the actual journey list, not retry',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _ReadRepository();
    final integration = _integration(repository);
    await tester.pumpWidget(_app(integration, () async => _photos(1)));
    await _pick(tester);
    final original = integration.currentDraft;
    final createButton = find.ancestor(
      of: find.text('Create Journey'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    await tester.tap(createButton);
    await tester.pumpAndSettle();
    expect(repository.creates, 1);
    expect(tester.widget<FilledButton>(createButton).onPressed, isNull);
    expect(find.text('Some items may have been saved. Check your destination before trying again.'), findsOneWidget);
    expect(integration.currentDraft, same(original));
    final pickButton = find.ancestor(
      of: find.text('Select photos'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    expect(tester.widget<FilledButton>(pickButton).onPressed, isNull);

    // Re-entering the route must recover the same warning and keep both
    // pick and create disabled; a new random draft ID is not a bypass.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_app(integration, () async => _photos(2)));
    await tester.pumpAndSettle();
    expect(integration.currentDraft, same(original));
    expect(tester.widget<FilledButton>(pickButton).onPressed, isNull);
    expect(tester.widget<FilledButton>(createButton).onPressed, isNull);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Your journeys'));
    await tester.pumpAndSettle();
    expect(find.byType(JourneysPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(createButton).onPressed, isNull);
    expect(integration.currentDraft, same(original));
    expect(repository.creates, 1);

    // Explicit recovery acknowledgement only discards the local draft.
    await tester.tap(find.text('Start a new import'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(integration.currentDraft, same(original));
    expect(tester.widget<FilledButton>(pickButton).onPressed, isNull);
    await tester.tap(find.text('Start a new import'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(integration.currentDraft, isNull);
    expect(tester.widget<FilledButton>(pickButton).onPressed, isNotNull);
    await _pick(tester);
    expect(integration.currentDraft!.includedPhotos, hasLength(2));
    expect(repository.creates, 1);
  });

  testWidgets('re-enter while creation is pending observes its eventual failure',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _ReadRepository();
    final pending = Completer<Journey>();
    repository.pendingCreation = pending;
    final integration = _integration(repository);
    await tester.pumpWidget(_app(integration, () async => _photos(1)));
    await _pick(tester);
    final original = integration.currentDraft;
    await tester.tap(find.text('Create Journey'));
    await tester.pump();
    expect(integration.isCreating, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_app(integration, () async => _photos(2)));
    await tester.pump();
    final pickButton = find.ancestor(
      of: find.text('Select photos'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    expect(tester.widget<FilledButton>(pickButton).onPressed, isNull);
    pending.completeError(StateError('fixture create outcome unknown'));
    await tester.pumpAndSettle();
    expect(integration.currentDraft, same(original));
    expect(integration.unresolvedDraft, same(original));
    expect(find.text('Some items may have been saved. Check your destination before trying again.'), findsOneWidget);
    expect(tester.widget<FilledButton>(pickButton).onPressed, isNull);
    expect(repository.creates, 1);
  });

  testWidgets('cancel after leaving the picker page never updates disposed state',
      (tester) async {
    final integration = _integration(_ReadRepository());
    final pending = Completer<List<SmartJourneySourcePhoto>>();
    var pickerCalls = 0;
    await tester.pumpWidget(_app(integration, () {
      pickerCalls++;
      return pending.future;
    }));
    final select = tester.widget<FilledButton>(find.ancestor(
      of: find.text('Select photos'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    ));
    select.onPressed!();
    select.onPressed!();
    expect(pickerCalls, 1);
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete([]);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(integration.currentDraft, isNull);
  });
}

Future<void> _pick(WidgetTester tester) async {
  await tester.tap(find.text('Select photos'));
  // Fake repository streams and picker complete without platform IO.
  await tester.pump();
  await tester.pump();
  await tester.pumpAndSettle();
}

Widget _app(
  SmartJourneyIntegrationRepository integration,
  Future<List<SmartJourneySourcePhoto>> Function() pick,
) =>
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: SmartJourneyImportPage(
        integration: integration,
        locationRepository: _Location(),
        pickPhotos: pick,
      ),
    );

SmartJourneyIntegrationRepository _integration(_ReadRepository repository) =>
    SmartJourneyIntegrationRepository(
      repository: repository,
      photoImporter: const SmartJourneyPhotoImportUnavailable(),
      premiumAccessPolicy: PremiumAccessPolicy(
        repository: repository,
        isPremium: () => false,
      ),
    );

List<SmartJourneySourcePhoto> _photos(int count) => List.generate(
      count,
      (index) => SmartJourneySourcePhoto(
        sourceUri: 'fixture://photo-$index',
        originalIndex: index,
        capturedAt: DateTime(2026, 12, 1, 10, index),
      ),
    );

class _ReadRepository implements WonderlogRepository {
  bool failRead = false;
  int creates = 0;
  Completer<Journey>? pendingCreation;

  @override
  Future<Journey> createJourney({
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    String country = '',
    String description = '',
  }) async {
    creates++;
    final pending = pendingCreation;
    if (pending != null) return pending.future;
    throw StateError('fixture create outcome unknown');
  }

  @override
  Stream<List<Journey>> watchJourneys() => failRead
      ? Stream.error(StateError('fixture allowance read failed'))
      : Stream.value(const <Journey>[]);

  @override
  Stream<List<Journey>> watchArchivedJourneys() =>
      Stream.value(const <Journey>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Location implements LocationRepository {
  @override
  Future<LocationPlace?> reverseGeocode(double latitude, double longitude) async =>
      null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
