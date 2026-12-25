import 'package:uuid/uuid.dart';

import '../../memories/domain/memory_models.dart';
import '../../memories/domain/wonderlog_repository.dart';
import '../../premium/application/premium_access_policy.dart';
import '../../premium/domain/premium_gate.dart';
import '../domain/capture_media_port.dart';
import '../domain/capture_models.dart';
import '../domain/capture_repository.dart';
import '../domain/capture_validator.dart';

final class WonderlogCaptureRepository implements CaptureRepository {
  WonderlogCaptureRepository({
    required this.repository,
    required this.mediaPort,
    required this.premiumAccessPolicy,
  });

  final WonderlogRepository repository;
  final CaptureMediaPort mediaPort;
  final PremiumAccessPolicy premiumAccessPolicy;
  final Uuid _uuid = const Uuid();

  @override
  Future<List<CaptureJourneyOption>> getJourneys() async {
    final journeys = await repository.watchJourneys().first;
    return journeys
        .map(
          (journey) => CaptureJourneyOption(
            id: journey.id,
            title: journey.title.trim().isEmpty
                ? journey.destination
                : journey.title,
            subtitle:
                _dateOnly(journey.startDate) + ' • ' + journey.destination,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<CaptureMemoryOption>> getMemories(String journeyId) async {
    final memories = await repository.watchMemories(journeyId).first;
    return memories
        .map(
          (memory) => CaptureMemoryOption(
            id: memory.id,
            title: memory.title,
            dateLabel: _dateOnly(memory.date),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<CaptureSaveResult> save(CaptureDraft draft) async {
    final imageItems = draft.items
        .where((item) => item.type == CaptureContentType.image)
        .toList(growable: false);
    final fileItems = draft.items
        .where((item) => item.type == CaptureContentType.file)
        .toList(growable: false);
    late final String journeyId;
    List<AlbumPhotoEntry> currentPhotos = const [];
    var allowedPhotoCount = 0;
    MemoryEntry? existingTarget;
    // Only failures before any repository or media mutation can be retried
    // safely with the same draft. Later outcomes may already have committed.
    try {
      final validation = CaptureValidator.validate(draft);
      final id = draft.journeyId;
      if (!validation.valid || id == null) throw const CapturePreflightFailure(CapturePreflightReason.invalidDraft);
      journeyId = id;
      final journey = await repository.watchJourney(journeyId).first;
      if (journey == null) throw const CapturePreflightFailure(CapturePreflightReason.journeyUnavailable);
      if (journey.archived) throw const CapturePreflightFailure(CapturePreflightReason.journeyArchived);
      if ([...imageItems,...fileItems].any((item) => item.uri?.trim().isNotEmpty != true)) {
        throw const CapturePreflightFailure(CapturePreflightReason.missingMediaUri);
      }
      if (draft.createNewMemory) {
        final memoryCheck = await premiumAccessPolicy.canCreateMemory(journeyId: journeyId);
        if (memoryCheck is PremiumLimitReached) throw const CapturePreflightFailure(CapturePreflightReason.memoryLimit);
      }
      if (imageItems.isNotEmpty) {
        currentPhotos = await repository.watchAlbum(journeyId).first;
        final allowance = premiumAccessPolicy.photoImportAllowance(
          currentCount: currentPhotos.length, selectedCount: imageItems.length,
        );
        allowedPhotoCount = allowance.allowedCount;
        if (allowedPhotoCount == 0) throw const CapturePreflightFailure(CapturePreflightReason.photoLimit);
      }
      if (!draft.createNewMemory && draft.memoryId != null) {
        final memories = await repository.watchMemories(journeyId).first;
        for (final memory in memories) {
          if (memory.id == draft.memoryId) { existingTarget = memory; break; }
        }
        if (existingTarget == null) throw const CapturePreflightFailure(CapturePreflightReason.memoryUnavailable);
      }
      if (fileItems.isNotEmpty && !draft.createNewMemory && existingTarget == null) {
        throw const CapturePreflightFailure(CapturePreflightReason.invalidDraft);
      }
    } on CapturePreflightFailure {
      rethrow;
    } on Object {
      throw const CapturePreflightFailure(CapturePreflightReason.readUnavailable);
    }
    var targetMemoryId = draft.memoryId;

    if (draft.createNewMemory) {
      final newMemoryId = 'mem_' + _uuid.v4().replaceAll('-', '');
      final location = draft.location ?? _firstLocation(draft.items);
      final combinedText = _combinedText(draft);
      final now = DateTime.now().toUtc();

      await repository.saveMemory(
        MemoryEntry(
          id: newMemoryId,
          journeyId: journeyId,
          title: _resolvedTitle(draft),
          journalText: combinedText,
          locationName: location?.label ?? '',
          latitude: location?.latitude,
          longitude: location?.longitude,
          date: DateTime.now(),
          mood: Mood.happy,
          tags: const ['capture'],
          favorite: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
      targetMemoryId = newMemoryId;
    } else if (targetMemoryId != null) {
      final incomingText = _combinedText(draft);
      if (incomingText.trim().isNotEmpty) {
        final target = existingTarget;
        if (target != null) {
          final appended = [
            target.journalText.trim(),
            incomingText.trim(),
          ].where((value) => value.isNotEmpty).join('\n\n');
          await repository.saveMemory(
            MemoryEntry(
              id: target.id,
              journeyId: target.journeyId,
              title: target.title,
              journalText: appended,
              locationName: target.locationName,
              date: target.date,
              mood: target.mood,
              tags: target.tags,
              latitude: target.latitude,
              longitude: target.longitude,
              favorite: target.favorite,
              createdAt: target.createdAt,
              updatedAt: DateTime.now().toUtc(),
              displayOrder: target.displayOrder,
              syncStatus: target.syncStatus,
              futureCloudId: target.futureCloudId,
            ),
          );
        }
      }
    }

    var importedPhotoCount = 0;

    if (imageItems.isNotEmpty) {
      for (final item in imageItems.take(allowedPhotoCount)) {
        final imported = await mediaPort.importPhoto(
          journeyId: journeyId,
          item: item,
          displayOrder: currentPhotos.length + importedPhotoCount,
          existingPhotos: currentPhotos,
        );
        if (imported == null) continue;
        await repository.savePhoto(imported);
        importedPhotoCount++;

        if (targetMemoryId != null) {
          await repository.linkPhotoToMemory(
            memoryId: targetMemoryId,
            photoId: imported.id,
            displayOrder: importedPhotoCount - 1,
            isHero: importedPhotoCount == 1,
          );
        }
      }
    }

    var attachmentCount = 0;

    if (fileItems.isNotEmpty) {
      if (targetMemoryId == null) {
        throw StateError('Travel documents require a Memory destination.');
      }
      for (final item in fileItems) {
        final attachment = await mediaPort.importKeepsake(
          memoryId: targetMemoryId,
          item: item,
        );
        if (attachment == null) continue;
        await repository.saveAttachment(attachment);
        attachmentCount++;
      }
    }

    return CaptureSaveResult(
      journeyId: journeyId,
      memoryId: targetMemoryId,
      importedPhotoCount: importedPhotoCount,
      attachmentCount: attachmentCount,
      selectedPhotoCount: imageItems.length,
      selectedAttachmentCount: fileItems.length,
    );
  }

  String _combinedText(CaptureDraft draft) {
    final values = <String>[];
    if (draft.memoryText.trim().isNotEmpty) {
      values.add(draft.memoryText.trim());
    }
    for (final item in draft.items) {
      if (item.type != CaptureContentType.text &&
          item.type != CaptureContentType.link) {
        continue;
      }
      final value = (item.text ?? item.uri ?? '').trim();
      if (value.isNotEmpty) values.add(value);
    }
    return values.join('\n\n');
  }

  String _resolvedTitle(CaptureDraft draft) {
    if (draft.memoryTitle.trim().isNotEmpty) {
      return draft.memoryTitle.trim();
    }
    for (final item in draft.items) {
      final title = item.title?.trim();
      if (title != null && title.isNotEmpty) return title;
    }
    if (draft.items.any((item) => item.type == CaptureContentType.link)) {
      return 'Saved Link';
    }
    if (draft.items.any((item) => item.type == CaptureContentType.text)) {
      return 'Quick Thought';
    }
    if (draft.items.any((item) => item.type == CaptureContentType.file)) {
      return 'Travel Document';
    }
    return 'New Memory';
  }

  CaptureLocation? _firstLocation(List<CaptureIncomingItem> items) {
    for (final item in items) {
      if (item.location != null) return item.location;
    }
    return null;
  }

  String _dateOnly(DateTime value) {
    final date = value.toLocal();
    return date.year.toString().padLeft(4, '0') +
        '-' +
        date.month.toString().padLeft(2, '0') +
        '-' +
        date.day.toString().padLeft(2, '0');
  }
}
