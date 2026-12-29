import 'package:flutter/material.dart';

import '../../../app/theme/wonderlog_tokens.dart';
import '../../../core/runtime/wonderlog_services_scope.dart';
import '../../../l10n/app_localizations.dart';
import '../../capture/application/capture_controller.dart';
import '../../capture/data/wonderlog_capture_repository.dart';
import '../../capture/data/photo_capture_media_port.dart';
import '../../capture/presentation/capture_page.dart';
import '../../journeys/domain/journey.dart';
import '../../location/domain/location_repository.dart';
import '../../journeys/presentation/journey_detail_page.dart';
import '../../journeys/presentation/journey_widgets.dart';
import '../../memories/data/photo_import_service.dart';
import '../../memories/domain/wonderlog_repository.dart';
import '../../rediscover/presentation/rediscover_home_section.dart';
import '../../search/presentation/global_search_page.dart';
import '../../smart_journey/application/smart_journey_integration_repository.dart';
import '../../smart_journey/data/photo_import_service_smart_journey_adapter.dart';
import '../../smart_journey/presentation/smart_journey_import_page.dart';
import 'ecosystem_inbox_home_card.dart';

final class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.repository,
    required this.locationRepository,
    required this.photoImportService,
  });

  final WonderlogRepository repository;
  final LocationRepository locationRepository;
  final PhotoImportService photoImportService;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final ecosystemStore =
        WonderlogServicesScope.maybeOf(context)?.ecosystemTransferStore;

    return Scaffold(
      backgroundColor: WonderlogJournalStyle.paper(context),
      appBar: AppBar(
        backgroundColor: WonderlogJournalStyle.paper(context),
        foregroundColor: WonderlogJournalStyle.ink(context),
        title: Text(
          strings.appTitle,
          style: WonderlogJournalStyle.heading(
            context,
            Theme.of(context).textTheme.titleLarge,
          ),
        ),
        actions: [
          IconButton(
            tooltip: strings.smartJourneyTitle,
            onPressed: () {
              final services = WonderlogServicesScope.of(context);
              final integration = SmartJourneyIntegrationRepository(
                repository: repository,
                photoImporter: PhotoImportServiceSmartJourneyAdapter(
                  photoImportService,
                ),
                premiumAccessPolicy: services.premiumAccessPolicy,
              );
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => SmartJourneyImportPage(
                    integration: integration,
                    locationRepository: locationRepository,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.auto_awesome_motion_outlined),
          ),
          IconButton(
            tooltip: strings.captureTitle,
            onPressed: () {
              final services = WonderlogServicesScope.of(context);
              final captureRepository = WonderlogCaptureRepository(
                repository: repository,
                mediaPort: PhotoCaptureMediaPort(
                  photoImportService: photoImportService,
                ),
                premiumAccessPolicy: services.premiumAccessPolicy,
              );
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => CapturePage(
                    controller: CaptureController(captureRepository),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.add_box_outlined),
          ),
          IconButton(
            tooltip: strings.searchTitle,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => GlobalSearchPage(repository: repository),
              ),
            ),
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: StreamBuilder<List<Journey>>(
        stream: repository.watchJourneys(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(strings.localDataError));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final journeys = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(WonderlogSpacing.medium),
            children: [
              TravelJournalHero(
                journeyCount: journeys.length,
                onAdd: () => showCreateJourneyDialog(
                  context,
                  repository,
                ),
              ),
              if (ecosystemStore != null)
                EcosystemInboxHomeCard(store: ecosystemStore),
              RediscoverHomeSection(
                repository: repository,
                journeys: journeys,
              ),
              const SizedBox(height: WonderlogSpacing.large),
              _RecentJourneysHeading(
                onAdd: () => showCreateJourneyDialog(context, repository),
              ),
              const SizedBox(height: WonderlogSpacing.small),
              if (journeys.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(WonderlogSpacing.large),
                    child: Column(
                      children: [
                        const Icon(Icons.travel_explore, size: 44),
                        const SizedBox(height: WonderlogSpacing.small),
                        Text(
                          strings.noJourneys,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: WonderlogSpacing.xSmall),
                        Text(
                          strings.noJourneysDescription,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...journeys.take(3).map(
                      (journey) => Padding(
                        padding: const EdgeInsets.only(
                          bottom: WonderlogSpacing.small,
                        ),
                        child: JourneyCard(
                          journey: journey,
                          editorial: true,
                          onOpen: () => _openJourney(context, journey.id),
                        ),
                      ),
                    ),
            ],
          );
        },
      ),
    );
  }

  void _openJourney(BuildContext context, String id) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => JourneyDetailPage(
          repository: repository,
          journeyId: id,
        ),
      ),
    );
  }
}

final class _RecentJourneysHeading extends StatelessWidget {
  const _RecentJourneysHeading({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final title = Text(
      strings.recentJourneys,
      style: WonderlogJournalStyle.heading(
        context,
        Theme.of(context).textTheme.titleLarge,
      ),
    );
    final add = TextButton.icon(
      onPressed: onAdd,
      icon: const Icon(Icons.add),
      label: Text(strings.addJourney),
    );
    if (MediaQuery.textScalerOf(context).scale(16) >= 24) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, add],
      );
    }
    return Row(children: [Expanded(child: title), add]);
  }
}

/// A paper postcard header with real counts and the existing create action.
final class TravelJournalHero extends StatelessWidget {
  const TravelJournalHero({
    super.key,
    required this.journeyCount,
    required this.onAdd,
  });

  final int journeyCount;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final ink = WonderlogJournalStyle.ink(context);
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(WonderlogSpacing.large),
      decoration: BoxDecoration(
        color: WonderlogJournalStyle.paper(context),
        borderRadius: BorderRadius.circular(WonderlogRadii.card),
        border: Border.all(color: ink, width: 1.25),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A decorative travel stamp, not a fictional trip photograph.
          ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: ink),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.all(WonderlogSpacing.small),
                child: Icon(Icons.public, size: 32, color: ink),
              ),
            ),
          ),
          const SizedBox(height: WonderlogSpacing.medium),
          Text(
            strings.homeHeadline,
            style: WonderlogJournalStyle.heading(
              context,
              Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: WonderlogSpacing.xSmall),
          Text(
            strings.homeDescription,
            style: TextStyle(color: ink),
          ),
          const SizedBox(height: WonderlogSpacing.large),
          Wrap(
            spacing: WonderlogSpacing.small,
            runSpacing: WonderlogSpacing.small,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                key: const ValueKey<String>('home-journal-add'),
                style: FilledButton.styleFrom(
                  backgroundColor: WonderlogJournalStyle.accent(context),
                  foregroundColor: WonderlogJournalStyle.onAccent(context),
                ),
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: Text(strings.addJourney),
              ),
              Chip(
                backgroundColor: colors.surfaceContainerLow,
                avatar: Icon(
                  Icons.luggage_outlined,
                  size: 18,
                  color: colors.onSurface,
                ),
                label: Text(strings.journeyCount(journeyCount)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
