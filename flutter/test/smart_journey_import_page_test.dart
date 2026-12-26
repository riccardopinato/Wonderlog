import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wonderlog/features/journeys/domain/journey.dart';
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
