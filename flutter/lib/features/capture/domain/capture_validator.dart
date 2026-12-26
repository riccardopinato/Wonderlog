import 'capture_models.dart';

enum CaptureValidationReason { chooseJourney, addContent, chooseMemory }

final class CaptureValidationResult {
  const CaptureValidationResult(this.valid, [this.reason]);
  final bool valid;
  final CaptureValidationReason? reason;
}

abstract final class CaptureValidator {
  static CaptureValidationResult validate(CaptureDraft draft) {
    if (draft.journeyId == null) {
      return const CaptureValidationResult(false, CaptureValidationReason.chooseJourney);
    }

    if (draft.items.isEmpty && !draft.createNewMemory &&
        (draft.memoryId == null || draft.memoryText.trim().isEmpty)) {
      return const CaptureValidationResult(false, CaptureValidationReason.addContent);
    }

    final needsMemory = draft.items.any(
      (item) =>
          item.type == CaptureContentType.text ||
          item.type == CaptureContentType.link ||
          item.type == CaptureContentType.file,
    );

    final hasMemoryDestination =
        draft.memoryId != null || draft.createNewMemory;

    if (needsMemory && !hasMemoryDestination) {
      return const CaptureValidationResult(
        false,
        CaptureValidationReason.chooseMemory,
      );
    }

    if (draft.createNewMemory &&
        draft.memoryTitle.trim().isEmpty &&
        draft.memoryText.trim().isEmpty &&
        draft.items.isEmpty) {
      return const CaptureValidationResult(
        false,
        CaptureValidationReason.addContent,
      );
    }

    return const CaptureValidationResult(true);
  }
}
