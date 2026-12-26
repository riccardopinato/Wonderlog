import 'package:flutter/material.dart';

import '../../../app/theme/wonderlog_tokens.dart';
import '../../../core/picker/device_content_picker.dart';
import '../../../core/runtime/wonderlog_services_scope.dart';
import '../../../l10n/app_localizations.dart';
import '../../premium/presentation/premium_page.dart';
import '../../journeys/presentation/journey_detail_page.dart';
import '../../journeys/presentation/journeys_page.dart';
import '../../location/domain/location_repository.dart';
import '../application/smart_journey_integration_repository.dart';
import '../domain/smart_journey_models.dart';

final class SmartJourneyImportPage extends StatefulWidget {
  const SmartJourneyImportPage({
    super.key,
    required this.integration,
    required this.locationRepository,
    this.picker = const DeviceContentPicker(),
    this.pickPhotos,
  });

  final SmartJourneyIntegrationRepository integration;
  final LocationRepository locationRepository;
  final DeviceContentPicker picker;
  final Future<List<SmartJourneySourcePhoto>> Function()? pickPhotos;

  @override
  State<SmartJourneyImportPage> createState() => _SmartJourneyImportPageState();
}

final class _SmartJourneyImportPageState extends State<SmartJourneyImportPage> {
  SmartJourneyDraft? _draft;
  SmartJourneyAnalysisProgress? _progress;
  SmartJourneyCreationAllowance? _allowance;
  bool _busy = false;
  String? _error;
  bool _checkedRecovery = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.integration.unresolvedDraft ?? widget.integration.currentDraft;
    if (widget.integration.isCreating ||
        (_draft != null && widget.integration.unresolvedDraft == null)) {
      _busy = true;
      _restoreDraft();
    }
  }

  Future<void> _restoreDraft() async {
    await widget.integration.waitForCreation();
    if (!mounted) return;
    final restored = widget.integration.unresolvedDraft ??
        widget.integration.currentDraft;
    try {
      final allowance = restored == null || widget.integration.unresolvedDraft != null
          ? null
          : await widget.integration.evaluateCreationAllowance(restored);
      if (!mounted) return;
      setState(() {
        _draft = restored;
        _allowance = allowance;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _draft = restored;
        _allowance = null;
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final draft = _draft;
    final uncertain = draft == null
        ? null
        : widget.integration.uncertainCreationFor(draft.id);

    return Scaffold(
      appBar: AppBar(title: Text(strings.smartJourneyTitle)),
      body: ListView(
        padding: const EdgeInsets.all(WonderlogSpacing.medium),
        children: [
          Text(
            strings.smartJourneyDescription,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: WonderlogSpacing.medium),
          FilledButton.icon(
            onPressed: _busy || widget.integration.isCreating ||
                    widget.integration.unresolvedDraft != null
                ? null
                : _pickAndAnalyse,
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(strings.smartJourneyPickPhotos),
          ),
          if (_busy) ...[
            const SizedBox(height: WonderlogSpacing.medium),
            LinearProgressIndicator(value: _progress?.fraction),
          ],
          if (_error != null) ...[
            const SizedBox(height: WonderlogSpacing.medium),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (draft != null) ...[
            const SizedBox(height: WonderlogSpacing.large),
            Text(
              draft.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: WonderlogSpacing.xSmall),
            Text(
              draft.destination.trim().isEmpty
                  ? strings.smartJourneyDestinationUnknown
                  : draft.destination,
            ),
            const SizedBox(height: WonderlogSpacing.medium),
            Wrap(
              spacing: WonderlogSpacing.small,
              runSpacing: WonderlogSpacing.small,
              children: [
                Chip(
                  label: Text(
                    strings.smartJourneyPhotoCount(
                      draft.includedPhotos.length,
                    ),
                  ),
                ),
                Chip(
                  label: Text(strings.smartJourneyDayCount(draft.days.length)),
                ),
                Chip(
                  label: Text(strings.smartJourneyStopCount(draft.stopCount)),
                ),
              ],
            ),
            if (_allowance?.hasBlockedPhotos == true) ...[
              const SizedBox(height: WonderlogSpacing.medium),
              Text(
                strings.smartJourneyFreeLimit(
                  _allowance!.allowedPhotoCount,
                  _allowance!.blockedPhotoCount,
                ),
              ),
            ],
            if (_allowance?.hasBlockedMemories == true) ...[
              const SizedBox(height: WonderlogSpacing.medium),
              Text(strings.ecosystemPremiumLimit),
            ],
            if (_allowance?.requiresUpgrade == true) ...[
              const SizedBox(height: WonderlogSpacing.small),
              OutlinedButton.icon(
                onPressed: _busy ? null : _openPremium,
                icon: const Icon(Icons.star_outline),
                label: Text(strings.premiumTitle),
              ),
            ],
            const SizedBox(height: WonderlogSpacing.medium),
            ...draft.days.map(
              (day) => Card(
                child: ExpansionTile(
                  title: Text(day.title),
                  subtitle: Text(day.date.toIso8601String().split('T').first),
                  children: day.stops
                      .map(
                        (stop) => ListTile(
                          leading: const Icon(Icons.place_outlined),
                          title: Text(stop.title),
                          subtitle: Text(
                            strings.smartJourneyStopPhotos(
                              stop.photoIds.length,
                            ),
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
              ),
            ),
            const SizedBox(height: WonderlogSpacing.large),
            if (uncertain != null) ...[
              Text(
                strings.captureUncertainError,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _openSavedJourney(uncertain),
                child: Text(
                  uncertain.journeyId == null
                      ? strings.journeysTitle
                      : strings.captureOpenJourney,
                ),
              ),
              if (_checkedRecovery)
                TextButton(
                  onPressed: _busy ? null : _acknowledgeRecovery,
                  child: Text(strings.smartJourneyRecoveryNewImport),
                ),
            ],
            FilledButton.icon(
              onPressed: _busy ||
                      uncertain != null ||
                      _allowance == null ||
                      !_allowance!.journeyCreationAllowed ||
                      _allowance!.allowedPhotoCount <= 0 ||
                      _allowance!.hasBlockedMemories
                  ? null
                  : _createJourney,
              icon: const Icon(Icons.auto_awesome_motion_outlined),
              label: Text(strings.smartJourneyCreate),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickAndAnalyse() async {
    if (_busy || widget.integration.isCreating ||
        widget.integration.unresolvedDraft != null) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      // Retain the reviewed draft until its replacement is fully ready.
      _progress = null;
    });

    try {
      final photos = await (widget.pickPhotos ??
          widget.picker.pickSmartJourneyPhotos)();
      if (!mounted) return;
      if (photos.isEmpty) {
        setState(() => _busy = false);
        return;
      }

      final draft = await widget.integration.analysePhotos(
        photos: photos,
        persistDraft: false,
        resolvePlace: (latitude, longitude) async {
          final place = await widget.locationRepository.reverseGeocode(
            latitude,
            longitude,
          );
          return place?.displayName;
        },
        onProgress: (progress) async {
          if (mounted) setState(() => _progress = progress);
        },
      );
      final allowance =
          await widget.integration.evaluateCreationAllowance(draft);

      if (!mounted) return;
      widget.integration.updateDraft(draft);
      setState(() {
        _draft = draft;
        _allowance = allowance;
        _busy = false;
        _progress = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = null;
        _error = error.toString();
      });
    }
  }

  Future<void> _openPremium() async {
    if (_busy) return;
    final services = WonderlogServicesScope.of(context);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PremiumPage(
          service: services.controller.premiumService,
        ),
      ),
    );
    if (!mounted || _busy) return;
    final draft = _draft;
    if (draft == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final allowance =
          await widget.integration.evaluateCreationAllowance(draft);
      if (!mounted) return;
      setState(() {
        if (identical(_draft, draft)) _allowance = allowance;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _openSavedJourney(SmartJourneyCreationUncertain failure) async {
    final id = failure.journeyId;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => id == null
            ? JourneysPage(repository: widget.integration.repository)
            : JourneyDetailPage(
                repository: widget.integration.repository,
                journeyId: id,
              ),
      ),
    );
    if (mounted) setState(() => _checkedRecovery = true);
  }

  Future<void> _acknowledgeRecovery() async {
    final draft = _draft;
    if (draft == null || !_checkedRecovery || _busy) return;
    final strings = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(strings.smartJourneyRecoveryConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
            child: Text(strings.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true),
            child: Text(strings.confirm)),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    widget.integration.acknowledgeUncertainCreation(draft.id);
    if (widget.integration.unresolvedDraft != null) return;
    setState(() {
      _draft = null;
      _allowance = null;
      _checkedRecovery = false;
      _error = null;
    });
  }

  Future<void> _createJourney() async {
    if (_busy || widget.integration.isCreating ||
        widget.integration.unresolvedDraft != null) {
      return;
    }
    final draft = _draft;
    if (draft == null ||
        widget.integration.uncertainCreationFor(draft.id) != null) {
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await widget.integration.createJourneyFromDraft(draft);
      if (!mounted) return;
      Navigator.pop(context);
    } on SmartJourneyCreationUncertain {
      if (!mounted) return;
      setState(() => _busy = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }
}
