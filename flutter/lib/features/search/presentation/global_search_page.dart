import 'package:flutter/material.dart';

import '../../../app/theme/wonderlog_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../journeys/domain/journey.dart';
import '../../journeys/presentation/journey_detail_page.dart';
import '../../memories/domain/memory_models.dart';
import '../../memories/domain/wonderlog_repository.dart';
import '../../memories/presentation/memory_detail_page.dart';
import '../domain/search_engine.dart';

final class GlobalSearchPage extends StatefulWidget {
  const GlobalSearchPage({
    super.key,
    required this.repository,
  });

  final WonderlogRepository repository;

  @override
  State<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

final class _GlobalSearchPageState extends State<GlobalSearchPage> {
  final _controller = TextEditingController();
  String _query = '';
  bool _includeRelatedTerms = false;
  bool _includeTypos = false;
  late Stream<List<Journey>> _journeys;
  late Stream<List<MemoryEntry>> _memories;

  @override
  void initState() {
    super.initState();
    _bindSearchStreams();
  }

  @override
  void didUpdateWidget(covariant GlobalSearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.repository, widget.repository)) {
      _includeTypos = false;
      _bindSearchStreams();
    }
  }

  void _bindSearchStreams() {
    _journeys = widget.repository.watchJourneys();
    _memories = widget.repository.watchAllMemories();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(strings.searchTitle)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(WonderlogSpacing.medium),
            child: TextField(
              controller: _controller,
              autofocus: true,
              onChanged: (value) => setState(() {
                _query = value;
                _includeTypos = false;
              }),
              decoration: InputDecoration(
                hintText: strings.searchHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _controller.clear();
                          setState(() {
                            _query = '';
                            _includeTypos = false;
                          });
                        },
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: WonderlogSpacing.medium,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                selected: _includeRelatedTerms,
                label: Text(strings.searchIncludeRelatedTerms),
                onSelected: (value) =>
                    setState(() {
                      _includeRelatedTerms = value;
                      _includeTypos = false;
                    }),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Journey>>(
              key: ObjectKey(widget.repository),
              stream: _journeys,
              builder: (context, journeySnapshot) {
                return StreamBuilder<List<MemoryEntry>>(
                  stream: _memories,
                  builder: (context, memorySnapshot) {
                    if (!journeySnapshot.hasData || !memorySnapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final ordinaryResults = WonderlogSearchEngine.search(
                      query: _query,
                      journeys: journeySnapshot.data!,
                      memories: memorySnapshot.data!,
                      includeRelatedTerms: _includeRelatedTerms,
                    );

                    if (_query.trim().isEmpty) {
                      return Center(child: Text(strings.searchStartTyping));
                    }
                    final hasLiteral = ordinaryResults.isNotEmpty;
                    final results = !hasLiteral && _includeTypos &&
                            !_includeRelatedTerms
                        ? WonderlogSearchEngine.searchTypos(
                            query: _query,
                            journeys: journeySnapshot.data!,
                            memories: memorySnapshot.data!,
                          )
                        : ordinaryResults;
                    if (results.isEmpty) {
                      final canTry = !_includeRelatedTerms && !_includeTypos &&
                          WonderlogSearchEngine.canSearchTypos(
                            _query,
                            journeySnapshot.data!.length +
                                memorySnapshot.data!.length,
                          );
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(strings.searchNoResults),
                            if (canTry)
                              TextButton(
                                onPressed: () =>
                                    setState(() => _includeTypos = true),
                                child: Text(strings.searchTryTypos),
                              ),
                          ],
                        ),
                      );
                    }

                    return Column(
                      children: [
                        if (!hasLiteral)
                          Padding(
                            padding: const EdgeInsets.all(WonderlogSpacing.small),
                            child: Text(strings.searchPossibleTypos),
                          ),
                        Expanded(
                          child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(
                                WonderlogSpacing.medium,
                                0,
                                WonderlogSpacing.medium,
                                WonderlogSpacing.large,
                              ),
                              itemCount: results.length,
                              separatorBuilder: (_, _) => const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final result = results[index];
                                return switch (result) {
                                  JourneySearchResult(:final journey) => ListTile(
                                      leading: const Icon(Icons.luggage_outlined),
                                      title: Text(journey.title),
                                      subtitle: Text(journey.destination),
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) => JourneyDetailPage(
                                            repository: widget.repository,
                                            journeyId: journey.id,
                                          ),
                                        ),
                                      ),
                                    ),
                                  MemorySearchResult(:final memory) => ListTile(
                                      leading:
                                          const Icon(Icons.auto_stories_outlined),
                                      title: Text(memory.title),
                                      subtitle: Text(
                                        memory.locationName.trim().isEmpty
                                            ? memory.journalText
                                            : memory.locationName,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) => MemoryDetailPage(
                                            repository: widget.repository,
                                            memoryId: memory.id,
                                          ),
                                        ),
                                      ),
                                    ),
                                };
                              },
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
