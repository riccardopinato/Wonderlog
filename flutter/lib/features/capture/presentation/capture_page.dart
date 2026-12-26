import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme/wonderlog_tokens.dart';
import '../../../core/picker/device_content_picker.dart';
import '../../../core/runtime/wonderlog_services_scope.dart';
import '../../../l10n/app_localizations.dart';
import '../../journeys/presentation/journey_detail_page.dart';
import '../../memories/presentation/memories_page.dart';
import '../../premium/domain/premium_gate.dart';
import '../../premium/presentation/premium_page.dart';
import '../application/capture_controller.dart';
import '../domain/capture_models.dart';
import '../domain/capture_repository.dart';
import '../domain/capture_validator.dart';

final class CapturePage extends StatefulWidget {
  const CapturePage({
    super.key,
    required this.controller,
    this.initialText,
    this.picker = const DeviceContentPicker(),
  });

  final CaptureController controller;
  final String? initialText;
  final DeviceContentPicker picker;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

final class _CapturePageState extends State<CapturePage> {
  @override
  void initState() {
    super.initState();
    final text = widget.initialText?.trim();
    widget.controller.setIncomingItems([
      if (text != null && text.isNotEmpty)
        CaptureIncomingItem(
          id: const Uuid().v4(),
          type: CaptureContentType.text,
          text: text,
        )
      else
        CaptureIncomingItem(
          id: const Uuid().v4(),
          type: CaptureContentType.text,
          text: '',
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final state = widget.controller.state;
        if (state is CaptureIdle) {
          return Scaffold(
            appBar: AppBar(title: Text(strings.captureTitle)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (state is CaptureSuccess) {
          return Scaffold(
            appBar: AppBar(title: Text(strings.captureTitle)),
            body: CaptureResultPanel(
              result: state.result,
              onDone: () => Navigator.pop(context),
            ),
          );
        }
        if (state is CaptureError) {
          return Scaffold(
            appBar: AppBar(title: Text(strings.captureTitle)),
            body: CaptureRecoveryPanel(
              draft: state.draft,
              onOpenJourney: (journeyId) {
                final repository = WonderlogServicesScope.of(context).repository;
                Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => JourneyDetailPage(
                      repository: repository,
                      journeyId: journeyId,
                    ),
                  ),
                );
              },
              onOpenMemories: () {
                final repository = WonderlogServicesScope.of(context).repository;
                Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => MemoriesPage(repository: repository),
                  ),
                );
              },
            ),
          );
        }

        final draft = switch (state) {
          CaptureReady(:final draft) => draft,
          CaptureSaving(:final draft) => draft,
          _ => throw StateError('Unexpected capture state'),
        };
        final saving = state is CaptureSaving;
        final validation = CaptureValidator.validate(draft);

        return Scaffold(
          appBar: AppBar(title: Text(strings.captureTitle)),
          body: ListView(
            padding: const EdgeInsets.all(WonderlogSpacing.medium),
            children: [
              DropdownButtonFormField<String>(
                initialValue: draft.journeyId,
                decoration:
                    InputDecoration(labelText: strings.captureJourney),
                items: widget.controller.journeys
                    .map(
                      (journey) => DropdownMenuItem(
                        value: journey.id,
                        child: Text(journey.title),
                      ),
                    )
                    .toList(growable: false),
                onChanged: saving
                    ? null
                    : (value) => widget.controller.selectJourney(value),
              ),
              const SizedBox(height: WonderlogSpacing.medium),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment<bool>(
                    value: false,
                    icon: const Icon(Icons.auto_stories_outlined),
                    label: Text(strings.captureExistingMemory),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    icon: const Icon(Icons.note_add_outlined),
                    label: Text(strings.captureCreateMemory),
                  ),
                ],
                selected: {draft.createNewMemory},
                onSelectionChanged: saving
                    ? null
                    : (values) => widget.controller
                        .setCreateNewMemory(values.single),
              ),
              const SizedBox(height: WonderlogSpacing.small),
              if (!draft.createNewMemory)
                DropdownButtonFormField<String>(
                  initialValue: draft.memoryId,
                  decoration:
                      InputDecoration(labelText: strings.captureMemory),
                  items: widget.controller.memories
                      .map(
                        (memory) => DropdownMenuItem(
                          value: memory.id,
                          child: Text(memory.title),
                        ),
                      )
                      .toList(growable: false),
                  onChanged:
                      saving ? null : widget.controller.selectMemory,
                ),
              if (draft.createNewMemory) ...[
                TextFormField(
                  initialValue: draft.memoryTitle,
                  decoration:
                      InputDecoration(labelText: strings.memoryTitle),
                  onChanged: widget.controller.setMemoryTitle,
                ),
                const SizedBox(height: WonderlogSpacing.small),
              ],
              Wrap(
                spacing: WonderlogSpacing.small,
                runSpacing: WonderlogSpacing.small,
                children: [
                  OutlinedButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            final items = await widget.picker.pickImages();
                            widget.controller.appendIncomingItems(items);
                          },
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(strings.captureAddPhotos),
                  ),
                  OutlinedButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            final items = await widget.picker.pickKeepsakes();
                            widget.controller.appendIncomingItems(items);
                          },
                    icon: const Icon(Icons.attach_file),
                    label: Text(strings.captureAddFiles),
                  ),
                ],
              ),
              if (draft.items.length > 1 || draft.hasImages || draft.hasFiles) ...[
                const SizedBox(height: WonderlogSpacing.small),
                ...draft.items.map(
                  (item) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      item.type == CaptureContentType.image
                          ? Icons.photo_outlined
                          : item.type == CaptureContentType.file
                              ? Icons.description_outlined
                              : Icons.notes_outlined,
                    ),
                    title: Text(
                      (item.title ?? item.text ?? item.uri ?? '').trim().isEmpty
                          ? strings.captureItem
                          : (item.title ?? item.text ?? item.uri)!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      onPressed: saving
                          ? null
                          : () => widget.controller
                              .removeIncomingItem(item.id),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: WonderlogSpacing.small),
              TextFormField(
                initialValue: draft.memoryText,
                minLines: 5,
                maxLines: 12,
                decoration:
                    InputDecoration(labelText: strings.captureText),
                onChanged: widget.controller.setMemoryText,
              ),
              const SizedBox(height: WonderlogSpacing.medium),
              if (state is CaptureReady && state.preflightReason != null)
                Text(capturePreflightMessage(strings, state.preflightReason!),style:TextStyle(color:Theme.of(context).colorScheme.error)),
              if (!validation.valid && validation.reason != null)
                Text(
                  captureValidationMessage(strings, validation.reason!),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              const SizedBox(height: WonderlogSpacing.small),
              FilledButton.icon(
                onPressed: validation.valid && !saving
                    ? () => _save(draft)
                    : null,
                icon: saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(strings.save),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _save(CaptureDraft draft) async {
    final journeyId = draft.journeyId;
    if (journeyId == null) {
      await widget.controller.save();
      return;
    }

    final services = WonderlogServicesScope.of(context);
    final policy = services.premiumAccessPolicy;
    var upgradeRequired = false;

    if (draft.createNewMemory) {
      final memoryAccess = await policy.canCreateMemory(
        journeyId: journeyId,
      );
      upgradeRequired = memoryAccess is PremiumLimitReached;
    }

    final selectedPhotos = draft.items
        .where((item) => item.type == CaptureContentType.image)
        .length;
    if (selectedPhotos > 0) {
      final currentPhotos =
          await services.repository.watchAlbum(journeyId).first;
      final allowance = policy.photoImportAllowance(
        currentCount: currentPhotos.length,
        selectedCount: selectedPhotos,
      );
      if (allowance.allowedCount <= 0) {
        upgradeRequired = true;

      }
    }

    if (!mounted) return;
    if (upgradeRequired) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => PremiumPage(
            service: services.controller.premiumService,
          ),
        ),
      );
      return;
    }

    await widget.controller.save();
  }
}

/// Keeps the unsafely retryable draft available without another mutation.
final class CaptureRecoveryPanel extends StatelessWidget {
  const CaptureRecoveryPanel({
    super.key,
    required this.draft,
    required this.onOpenJourney,
    required this.onOpenMemories,
  });

  final CaptureDraft draft;
  final ValueChanged<String> onOpenJourney;
  final VoidCallback onOpenMemories;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final text = <String>[
      draft.memoryTitle,
      draft.memoryText,
      ...draft.items
          .where((item) => item.type == CaptureContentType.text ||
              item.type == CaptureContentType.link)
          .map((item) => item.text ?? item.uri ?? ''),
    ].where((value) => value.trim().isNotEmpty).join('\n\n');
    final journeyId = draft.journeyId;
    return ListView(
      padding: const EdgeInsets.all(WonderlogSpacing.large),
      children: [
        Text(strings.captureUncertainError),
        const SizedBox(height: WonderlogSpacing.medium),
        if (journeyId != null)
          OutlinedButton.icon(
            onPressed: () => onOpenJourney(journeyId),
            icon: const Icon(Icons.route_outlined),
            label: Text(strings.captureOpenJourney),
          )
        else
          OutlinedButton.icon(
            onPressed: onOpenMemories,
            icon: const Icon(Icons.auto_stories_outlined),
            label: Text(strings.captureOpenMemories),
          ),
        if (text.isNotEmpty) ...[
          const SizedBox(height: WonderlogSpacing.medium),
          Text(strings.captureRecoverDraft, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: WonderlogSpacing.small),
          SelectableText(text),
        ],
        ...draft.items
            .where((item) => item.type == CaptureContentType.image ||
                item.type == CaptureContentType.file)
            .map((item) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(item.type == CaptureContentType.image
                      ? Icons.photo_outlined : Icons.description_outlined),
                  title: Text(item.title ?? strings.captureItem),
                )),
      ],
    );
  }
}

/// Reports observed import counts rather than a preflight quota prediction.
final class CaptureResultPanel extends StatelessWidget {
  const CaptureResultPanel({super.key, required this.result, required this.onDone});
  final CaptureSaveResult result;
  final VoidCallback onDone;
  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final omissions = result.missingPhotoCount > 0 || result.missingAttachmentCount > 0;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(WonderlogSpacing.large),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(omissions ? Icons.info_outline : Icons.check_circle_outline, size: 56),
            const SizedBox(height: WonderlogSpacing.medium),
            Text(omissions ? strings.captureCompletedWithOmissions : strings.captureSaved),
            if ((result.selectedPhotoCount ?? result.importedPhotoCount) > 0)
              Text(strings.capturePhotoImportResult(result.importedPhotoCount, result.missingPhotoCount)),
            if ((result.selectedAttachmentCount ?? result.attachmentCount) > 0)
              Text(strings.captureDocumentImportResult(result.attachmentCount, result.missingAttachmentCount)),
            const SizedBox(height: WonderlogSpacing.medium),
            FilledButton(onPressed: onDone, child: Text(strings.done)),
          ],
        ),
      ),
    );
  }
}

String captureValidationMessage(AppLocalizations strings, CaptureValidationReason reason) =>
    switch (reason) {
      CaptureValidationReason.chooseJourney => strings.captureValidationChooseJourney,
      CaptureValidationReason.addContent => strings.captureValidationAddContent,
      CaptureValidationReason.chooseMemory => strings.captureValidationChooseMemory,
    };

String capturePreflightMessage(AppLocalizations strings, CapturePreflightReason reason) => switch (reason) {
  CapturePreflightReason.invalidDraft => strings.capturePreflightInvalidDraft,
  CapturePreflightReason.journeyUnavailable => strings.capturePreflightJourneyUnavailable,
  CapturePreflightReason.journeyArchived => strings.capturePreflightJourneyArchived,
  CapturePreflightReason.missingMediaUri => strings.capturePreflightMissingMedia,
  CapturePreflightReason.memoryLimit => strings.capturePreflightMemoryLimit,
  CapturePreflightReason.photoLimit => strings.capturePreflightPhotoLimit,
  CapturePreflightReason.memoryUnavailable => strings.capturePreflightMemoryUnavailable,
  CapturePreflightReason.readUnavailable => strings.capturePreflightReadUnavailable,
};
