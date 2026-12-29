import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/wonderlog_tokens.dart';
import '../../../core/ecosystem/ecosystem_models.dart';
import '../../../core/ecosystem/ecosystem_transfer_service.dart';
import '../../../core/ecosystem/wonderlog_ecosystem_adapter.dart';
import '../../../core/runtime/wonderlog_services_scope.dart';
import '../../../l10n/app_localizations.dart';
import '../../memories/domain/wonderlog_repository.dart';
import '../../premium/domain/premium_gate.dart';
import '../../premium/presentation/premium_page.dart';
import '../domain/journey.dart';
import '../domain/trip_planner_template.dart';

final class JourneyCard extends StatelessWidget {
  const JourneyCard({
    super.key,
    required this.journey,
    this.onOpen,
    this.editorial = false,
  });

  final Journey journey;
  final VoidCallback? onOpen;
  final bool editorial;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final dateFormat = DateFormat.yMMMd(locale);

    final colors = Theme.of(context).colorScheme;
    final ink = WonderlogJournalStyle.ink(context);
    return Card(
      color: editorial ? WonderlogJournalStyle.paper(context) : null,
      shape: editorial
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(WonderlogRadii.small),
              side: BorderSide(color: ink),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
        padding: const EdgeInsets.all(WonderlogSpacing.medium),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: editorial ? colors.surfaceContainerLow : null,
                border: editorial ? Border.all(color: ink) : null,
                gradient: editorial ? null : LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primaryContainer,
                    Theme.of(context).colorScheme.secondaryContainer,
                  ],
                ),
                borderRadius: BorderRadius.circular(WonderlogRadii.small),
              ),
              child: Icon(
                editorial ? Icons.confirmation_number_outlined : Icons.flight_takeoff,
                color: editorial ? ink : colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: WonderlogSpacing.medium),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    journey.title,
                    style: editorial
                        ? WonderlogJournalStyle.heading(
                            context, Theme.of(context).textTheme.titleMedium,
                          )
                        : Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    journey.destination,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${dateFormat.format(journey.startDate)} – ${dateFormat.format(journey.endDate)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: WonderlogSpacing.xSmall),
            PopupMenuButton<EcosystemTransferMode>(
              tooltip: strings.lifeBridgeShareToAnna,
              icon: const Icon(Icons.hub_outlined),
              onSelected: (mode) async {
                final services = WonderlogServicesScope.of(context);
                final result = await services.ecosystemTransferService.send(
                  targetApp: EcosystemAppId.annasDiary,
                  envelope: WonderlogEcosystemAdapter.journey(
                    journey,
                    mode: mode,
                  ),
                );
                if (!context.mounted) return;
                final message = switch (result.status) {
                  EcosystemDeliveryStatus.openedTarget =>
                    strings.ecosystemOpenedAnna,
                  EcosystemDeliveryStatus.fallbackCopied =>
                    strings.lifeBridgeCopiedForAnna,
                  EcosystemDeliveryStatus.unsupported =>
                    strings.ecosystemUnsupportedAnna,
                };
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(message)),
                );
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: EcosystemTransferMode.copy,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.copy_all_outlined),
                    title: Text(strings.lifeBridgeCopyToAnna),
                  ),
                ),
                PopupMenuItem(
                  value: EcosystemTransferMode.link,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.link_outlined),
                    title: Text(strings.lifeBridgeLinkToAnna),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }
}

Future<void> showCreateJourneyDialog(
  BuildContext context,
  WonderlogRepository repository,
) async {
  final services = WonderlogServicesScope.of(context);
  final initialGate = await services.premiumAccessPolicy.canCreateJourney();
  if (!context.mounted) return;
  if (initialGate is PremiumLimitReached) {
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

  final strings = AppLocalizations.of(context);
  final titleController = TextEditingController();
  final destinationController = TextEditingController();
  var startDate = DateTime.now();
  var endDate = DateTime.now();
  var useTemplate = false;
  var includeIdeas = true;
  var includePacking = true;
  var saving = false;

  try {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final locale = Localizations.localeOf(context).toLanguageTag();
          final formatter = DateFormat.yMMMd(locale);

          Future<void> pickStart() async {
            final value = await showDatePicker(
              context: context,
              initialDate: startDate,
              firstDate: DateTime(1900),
              lastDate: DateTime(2200),
            );
            if (value == null) return;
            setDialogState(() {
              startDate = value;
              if (endDate.isBefore(startDate)) endDate = startDate;
            });
          }

          Future<void> pickEnd() async {
            final value = await showDatePicker(
              context: context,
              initialDate: endDate,
              firstDate: startDate,
              lastDate: DateTime(2200),
            );
            if (value == null) return;
            setDialogState(() => endDate = value);
          }

          return AlertDialog(
            title: Text(strings.newJourney),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleController,
                    decoration: InputDecoration(labelText: strings.journeyTitle),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: WonderlogSpacing.small),
                  TextField(
                    controller: destinationController,
                    decoration:
                        InputDecoration(labelText: strings.destination),
                    textInputAction: TextInputAction.done,
                  ),
                  const SizedBox(height: WonderlogSpacing.medium),
                  SwitchListTile(
                    key: const ValueKey<String>('journey-trip-planner-toggle'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.tripPlannerUseTemplate),
                    subtitle: Text(strings.tripPlannerIntro),
                    value: useTemplate,
                    onChanged: saving
                        ? null
                        : (value) => setDialogState(() => useTemplate = value),
                  ),
                  if (useTemplate) ...[
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(strings.tripPlannerIdeas),
                      value: includeIdeas,
                      onChanged: saving
                          ? null
                          : (value) => setDialogState(
                                () => includeIdeas = value ?? false,
                              ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(strings.tripPlannerPacking),
                      value: includePacking,
                      onChanged: saving
                          ? null
                          : (value) => setDialogState(
                                () => includePacking = value ?? false,
                              ),
                    ),
                  ],
                  const SizedBox(height: WonderlogSpacing.medium),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.startDate),
                    subtitle: Text(formatter.format(startDate)),
                    trailing: const Icon(Icons.calendar_today_outlined),
                    onTap: saving ? null : pickStart,
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.endDate),
                    subtitle: Text(formatter.format(endDate)),
                    trailing: const Icon(Icons.calendar_today_outlined),
                    onTap: saving ? null : pickEnd,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext),
                child: Text(strings.cancel),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final title = titleController.text.trim();
                        final destination = destinationController.text.trim();
                        if (title.isEmpty ||
                            destination.isEmpty ||
                            endDate.isBefore(startDate)) {
                          return;
                        }
                        setDialogState(() => saving = true);
                        try {
                          final description = useTemplate
                              ? buildTripPlannerDescription(
                                  ideasHeading: strings.tripPlannerIdeas,
                                  packingHeading: strings.tripPlannerPacking,
                                  includeIdeas: includeIdeas,
                                  includePacking: includePacking,
                                )
                              : '';
                          if (useTemplate) {
                            final confirmed = await showDialog<bool>(
                              context: dialogContext,
                              builder: (summaryContext) => AlertDialog(
                                title: Text(strings.tripPlannerSummary),
                                content: SingleChildScrollView(
                                  child: Text(
                                    '$title\n$destination\n'
                                    '${DateFormat.yMMMd(Localizations.localeOf(summaryContext).toLanguageTag()).format(startDate)}'
                                    ' – ${DateFormat.yMMMd(Localizations.localeOf(summaryContext).toLanguageTag()).format(endDate)}'
                                    '\n\n$description',
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(summaryContext, false),
                                    child: Text(strings.cancel),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(summaryContext, true),
                                    child: Text(strings.tripPlannerConfirm),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed != true || !dialogContext.mounted) return;
                          }

                          // Recheck immediately before write; never bypass Premium.
                          final creationGate =
                              await services.premiumAccessPolicy.canCreateJourney();
                          if (creationGate is PremiumLimitReached) {
                            if (dialogContext.mounted) Navigator.pop(dialogContext);
                            if (context.mounted) {
                              await Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => PremiumPage(
                                    service: services.controller.premiumService,
                                  ),
                                ),
                              );
                            }
                            return;
                          }

                          await repository.createJourney(
                            title: title,
                            destination: destination,
                            startDate: startDate,
                            endDate: endDate,
                            description: description,
                          );
                          if (dialogContext.mounted) Navigator.pop(dialogContext);
                        } catch (_) {
                          if (dialogContext.mounted) {
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                              SnackBar(content: Text(strings.tripPlannerSaveFailed)),
                            );
                          }
                        } finally {
                          if (dialogContext.mounted) {
                            setDialogState(() => saving = false);
                          }
                        }
                      },
                child: saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(strings.save),
              ),
            ],
          );
        },
      ),
    );
  } finally {
    titleController.dispose();
    destinationController.dispose();
  }
}


Future<void> showEditJourneyDialog(
  BuildContext context,
  WonderlogRepository repository,
  Journey journey,
) async {
  final strings = AppLocalizations.of(context);
  final titleController = TextEditingController(text: journey.title);
  final destinationController =
      TextEditingController(text: journey.destination);
  final descriptionController =
      TextEditingController(text: journey.description);
  var startDate = journey.startDate;
  var endDate = journey.endDate;
  var saving = false;

  try {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final locale = Localizations.localeOf(context).toLanguageTag();
          final formatter = DateFormat.yMMMd(locale);

          Future<void> pickStart() async {
            final value = await showDatePicker(
              context: context,
              initialDate: startDate,
              firstDate: DateTime(1900),
              lastDate: DateTime(2200),
            );
            if (value == null) return;
            setDialogState(() {
              startDate = value;
              if (endDate.isBefore(startDate)) endDate = startDate;
            });
          }

          Future<void> pickEnd() async {
            final value = await showDatePicker(
              context: context,
              initialDate: endDate,
              firstDate: startDate,
              lastDate: DateTime(2200),
            );
            if (value == null) return;
            setDialogState(() => endDate = value);
          }

          return AlertDialog(
            title: Text(strings.journeyEdit),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleController,
                    decoration:
                        InputDecoration(labelText: strings.journeyTitle),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: WonderlogSpacing.small),
                  TextField(
                    controller: destinationController,
                    decoration:
                        InputDecoration(labelText: strings.destination),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: WonderlogSpacing.small),
                  TextField(
                    controller: descriptionController,
                    minLines: 2,
                    maxLines: 5,
                    decoration:
                        InputDecoration(labelText: strings.journeyDescription),
                  ),
                  const SizedBox(height: WonderlogSpacing.medium),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.startDate),
                    subtitle: Text(formatter.format(startDate)),
                    trailing: const Icon(Icons.calendar_today_outlined),
                    onTap: saving ? null : pickStart,
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.endDate),
                    subtitle: Text(formatter.format(endDate)),
                    trailing: const Icon(Icons.calendar_today_outlined),
                    onTap: saving ? null : pickEnd,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed:
                    saving ? null : () => Navigator.pop(dialogContext),
                child: Text(strings.cancel),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final title = titleController.text.trim();
                        final destination =
                            destinationController.text.trim();
                        if (title.isEmpty || destination.isEmpty) return;
                        setDialogState(() => saving = true);
                        try {
                          await repository.saveJourney(
                            Journey(
                              id: journey.id,
                              title: title,
                              destination: destination,
                              country: journey.country,
                              startDate: startDate,
                              endDate: endDate,
                              description:
                                  descriptionController.text.trim(),
                              latitude: journey.latitude,
                              longitude: journey.longitude,
                              favorite: journey.favorite,
                              archived: journey.archived,
                              createdAt: journey.createdAt,
                              updatedAt: DateTime.now().toUtc(),
                            ),
                          );
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                        } finally {
                          if (dialogContext.mounted) {
                            setDialogState(() => saving = false);
                          }
                        }
                      },
                child: saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(strings.save),
              ),
            ],
          );
        },
      ),
    );
  } finally {
    titleController.dispose();
    destinationController.dispose();
    descriptionController.dispose();
  }
}
