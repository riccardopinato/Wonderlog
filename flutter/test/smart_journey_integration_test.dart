import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wonderlog/core/database/wonderlog_database.dart';
import 'package:wonderlog/features/journeys/domain/journey.dart';
import 'package:wonderlog/features/memories/data/drift_wonderlog_repository.dart';
import 'package:wonderlog/features/memories/domain/wonderlog_repository.dart';
import 'package:wonderlog/features/premium/application/premium_access_policy.dart';
import 'package:wonderlog/features/smart_journey/application/smart_journey_integration_repository.dart';
import 'package:wonderlog/features/smart_journey/domain/smart_journey_models.dart';
import 'package:wonderlog/features/smart_journey/domain/smart_journey_photo_importer.dart';
import 'package:wonderlog/features/smart_journey/domain/smart_journey_creation_policy.dart';

void main() {
  test('Smart Journey creation policy keeps free photo allowance', () {
    const policy = SmartJourneyCreationPolicy();
    final allowance = policy.evaluate(
      currentJourneyCount: 1,
      selectedPhotoCount: 8,
      isPremium: false,
    );
    expect(allowance.journeyCreationAllowed, isTrue);
    expect(allowance.allowedPhotoCount, 5);
    expect(allowance.blockedPhotoCount, 3);
  });
  test('failed photo import preserves existing journey and blocks duplicate',
      () async {
    final database = WonderlogDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = DriftWonderlogRepository(database);
    final integration = _integration(repository);
    final draft = await _draft(integration);

    await expectLater(
      integration.createJourneyFromDraft(draft),
      throwsA(isA<SmartJourneyCreationUncertain>()),
    );
    final journey = (await repository.watchJourneys().first).single;
    expect(integration.currentDraft, same(draft));
    final uncertain = integration.uncertainCreationFor(draft.id);
    expect(uncertain!.journeyId, journey.id);
    expect(await repository.watchAlbum(journey.id).first, isEmpty);
    await expectLater(
      integration.createJourneyFromDraft(draft),
      throwsA(same(uncertain)),
    );
    expect((await repository.watchJourneys().first).single.id, journey.id);
  });

  test('preflight read failure is retryable; uncertain creation is not',
      () async {
    final repository = _UncertainCreateRepository();
    final integration = _integration(repository);
    final draft = await _draft(integration);
    repository.failRead = true;
    await expectLater(
      integration.createJourneyFromDraft(draft),
      throwsStateError,
    );
    expect(integration.uncertainCreationFor(draft.id), isNull);
    expect(repository.creates, 0);
    repository.failRead = false;
    await expectLater(
      integration.createJourneyFromDraft(draft),
      throwsA(isA<SmartJourneyCreationUncertain>()
          .having((error) => error.journeyId, 'journeyId', isNull)),
    );
    final outcome = integration.uncertainCreationFor(draft.id);
    expect(outcome, isNotNull);
    expect(integration.currentDraft, same(draft));
    await expectLater(
      integration.createJourneyFromDraft(draft),
      throwsA(same(outcome)),
    );
    expect(repository.creates, 1);
    // A different draft cannot bypass the active uncertain creation lock.
    final replacement = await integration.analysePhotos(
      photos: draft.includedPhotos.map((photo) => photo.source).toList(),
      resolvePlace: (_, _) async => null,
      persistDraft: false,
    );
    expect(replacement.id, isNot(draft.id));
    await expectLater(integration.createJourneyFromDraft(replacement), throwsStateError);
    expect(repository.creates, 1);
    integration.acknowledgeUncertainCreation(draft.id);
    expect(integration.unresolvedDraft, isNull);
    expect(integration.currentDraft, isNull);
    await expectLater(integration.createJourneyFromDraft(draft), throwsA(same(outcome)));
    expect(repository.creates, 1);
  });
}

SmartJourneyIntegrationRepository _integration(WonderlogRepository repository) =>
    SmartJourneyIntegrationRepository(
      repository: repository,
      photoImporter: const SmartJourneyPhotoImportUnavailable(),
      premiumAccessPolicy: PremiumAccessPolicy(
        repository: repository,
        isPremium: () => false,
      ),
    );

Future<SmartJourneyDraft> _draft(SmartJourneyIntegrationRepository integration) =>
    integration.analysePhotos(
      photos: [
        SmartJourneySourcePhoto(
          sourceUri: 'fixture://photo-0',
          originalIndex: 0,
          capturedAt: DateTime(2026, 12, 1),
        ),
      ],
      resolvePlace: (_, _) async => null,
    );

class _UncertainCreateRepository implements WonderlogRepository {
  bool failRead = false;
  int creates = 0;

  @override
  Stream<List<Journey>> watchJourneys() => failRead
      ? Stream.error(StateError('fixture read failure'))
      : Stream.value(const <Journey>[]);

  @override
  Stream<List<Journey>> watchArchivedJourneys() =>
      Stream.value(const <Journey>[]);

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
    throw StateError('fixture storage or enqueue failure');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
