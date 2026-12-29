import 'package:flutter/material.dart';

import '../../../app/theme/wonderlog_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../journeys/domain/journey.dart';
import '../../journeys/presentation/journey_detail_page.dart';
import '../../memories/domain/memory_models.dart';
import '../../memories/domain/wonderlog_repository.dart';
import '../../memories/presentation/memory_detail_page.dart';
import '../../memories/presentation/stored_media_image.dart';
import '../application/rediscover_data_adapter.dart';
import '../domain/rediscover_engine.dart';
import '../domain/rediscover_models.dart';
import '../domain/rediscover_selection_engine.dart';
import 'rediscover_page.dart';

final class RediscoverHomeSection extends StatelessWidget {
  const RediscoverHomeSection({
    super.key,
    required this.repository,
    required this.journeys,
  });

  final WonderlogRepository repository;
  final List<Journey> journeys;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<MemoryWithPhotos>>(
      stream: repository.watchAllMemoriesWithPhotos(),
      builder: (context, memorySnapshot) {
        return StreamBuilder<List<AlbumPhotoEntry>>(
          stream: repository.watchAllPhotos(),
          builder: (context, photoSnapshot) {
            if (!memorySnapshot.hasData || !photoSnapshot.hasData) {
              return const SizedBox.shrink();
            }

            final memoryBundles = memorySnapshot.data!;
            final memories = memoryBundles
                .map((item) => item.memory)
                .toList(growable: false);
            final photos = photoSnapshot.data!;
            final feed = const RediscoverEngine().buildFeed(
              today: DateTime.now(),
              journeys: RediscoverDataAdapter.journeys(
                journeys,
                photos,
                memories,
              ),
              memories: RediscoverDataAdapter.memories(memoryBundles),
              photos: RediscoverDataAdapter.photos(photos),
            );
            final cards =
                RediscoverSelectionEngine.selectForHome(feed, maxCards: 5);
            if (cards.isEmpty) return const SizedBox.shrink();

            final strings = AppLocalizations.of(context);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: WonderlogSpacing.large),
                if (MediaQuery.textScalerOf(context).scale(16) >= 24) ...[
                  Text(
                    strings.rediscoverTitle,
                    style: WonderlogJournalStyle.heading(
                      context,
                      Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  _SeeAllButton(repository: repository),
                ] else
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          strings.rediscoverTitle,
                          style: WonderlogJournalStyle.heading(
                            context,
                            Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ),
                      _SeeAllButton(repository: repository),
                    ],
                  ),
                const SizedBox(height: WonderlogSpacing.xSmall),
                Text(strings.rediscoverSubtitle),
                const SizedBox(height: WonderlogSpacing.small),
                RediscoverHomeCards(
                  cards: cards,
                  onTap: (card) => _open(context, card),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _open(BuildContext context, RediscoverCard card) {
    final memoryId = card.memoryId;
    if (memoryId != null) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => MemoryDetailPage(
            repository: repository,
            memoryId: memoryId,
          ),
        ),
      );
      return;
    }

    final journeyId = card.journeyId;
    if (journeyId == null) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => JourneyDetailPage(
          repository: repository,
          journeyId: journeyId,
        ),
      ),
    );
  }
}

final class _SeeAllButton extends StatelessWidget {
  const _SeeAllButton({required this.repository});

  final WonderlogRepository repository;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => RediscoverPage(repository: repository),
          ),
        ),
        child: Text(AppLocalizations.of(context).rediscoverSeeAll),
      );
}

/// Large text uses natural-height cards instead of estimating a carousel
/// height. The selected cards, image references and callbacks are unchanged.
final class RediscoverHomeCards extends StatelessWidget {
  const RediscoverHomeCards({
    super.key,
    required this.cards,
    required this.onTap,
  });

  final List<RediscoverCard> cards;
  final ValueChanged<RediscoverCard> onTap;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(16) >= 24;
    if (largeText) {
      return Column(
        children: [
          for (final card in cards)
            Padding(
              padding: const EdgeInsets.only(bottom: WonderlogSpacing.small),
              child: _RediscoverCard(
                card: card,
                stacked: true,
                onTap: () => onTap(card),
              ),
            ),
        ],
      );
    }
    return SizedBox(
      height: 216 + (MediaQuery.textScalerOf(context)
          .scale(16) - 16).clamp(0, 48).toDouble() * 5,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cards.length,
        separatorBuilder: (_, _) => const SizedBox(width: WonderlogSpacing.small),
        itemBuilder: (context, index) => _RediscoverCard(
          card: cards[index],
          onTap: () => onTap(cards[index]),
        ),
      ),
    );
  }
}

final class _RediscoverCard extends StatelessWidget {
  const _RediscoverCard({
    required this.card,
    required this.onTap,
    this.stacked = false,
  });

  final RediscoverCard card;
  final VoidCallback onTap;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: stacked ? double.infinity : 240,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(WonderlogSpacing.medium),
            child: Column(
              mainAxisSize: stacked ? MainAxisSize.min : MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (card.imageUri == null)
                  Icon(
                    switch (card.type) {
                      RediscoverType.journeyAnniversary =>
                        Icons.celebration_outlined,
                      RediscoverType.memory =>
                        Icons.auto_stories_outlined,
                      RediscoverType.photo => Icons.photo_outlined,
                      RediscoverType.onThisDay => Icons.history,
                    },
                    color: colors.primary,
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(5, 5, 5, 10),
                    decoration: BoxDecoration(
                      color: WonderlogJournalStyle.paper(context),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: StoredMediaImage(
                      references: [card.imageUri!],
                      width: double.infinity,
                      height: 84,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                if (stacked)
                  const SizedBox(height: WonderlogSpacing.small)
                else
                  const Spacer(),
                Text(
                  card.title,
                  maxLines: stacked ? null : 2,
                  overflow: stacked ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: WonderlogJournalStyle.heading(
                    context,
                    Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if ((card.subtitle ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    card.subtitle!,
                    maxLines: stacked ? null : 2,
                    overflow: stacked ? TextOverflow.visible : TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
