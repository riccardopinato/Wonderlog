import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme/wonderlog_tokens.dart';
import '../../../core/runtime/wonderlog_services_scope.dart';
import '../../../l10n/app_localizations.dart';
import '../../premium/application/premium_access_policy.dart';
import '../../premium/domain/premium_gate.dart';
import '../../premium/presentation/premium_page.dart';
import '../domain/memory_models.dart';
import '../domain/wonderlog_repository.dart';

final class MemoryEditorPage extends StatefulWidget {
  const MemoryEditorPage({
    super.key,
    required this.repository,
    required this.journeyId,
    this.existing,
    this.premiumAccessPolicy,
  });

  final WonderlogRepository repository;
  final String? journeyId;
  final MemoryEntry? existing;
  final PremiumAccessPolicy? premiumAccessPolicy;

  @override
  State<MemoryEditorPage> createState() => _MemoryEditorPageState();
}

final class _MemoryEditorPageState extends State<MemoryEditorPage> {
  late final TextEditingController _title;
  late final TextEditingController _journal;
  late final TextEditingController _location;
  late final TextEditingController _tags;
  late DateTime _date;
  late Mood _mood;
  late final String _draftId;
  bool _saving = false;
  bool _uncertain = false;
  bool _exitConfirming = false;

  @override
  void initState() {
    super.initState();
    final memory = widget.existing;
    _draftId = memory?.id ?? const Uuid().v4();
    _title = TextEditingController(text: memory?.title ?? '');
    _journal = TextEditingController(text: memory?.journalText ?? '');
    _location = TextEditingController(text: memory?.locationName ?? '');
    _tags = TextEditingController(text: memory?.tags.join(', ') ?? '');
    _date = memory?.date ?? DateTime.now();
    _mood = memory?.mood ?? Mood.happy;
  }

  @override
  void dispose() {
    _title.dispose();
    _journal.dispose();
    _location.dispose();
    _tags.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();

    return PopScope<void>(
      canPop: !_saving && !_uncertain,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _uncertain && !_saving) {
          unawaited(_requestUncertainExit());
        }
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null ? strings.memoryNew : strings.memoryEdit,
        ),
        actions: [
          TextButton(
            onPressed: _saving || _uncertain ? null : _save,
            child: Text(strings.save),
          ),
        ],
      ),
      bottomNavigationBar: !_uncertain ? null : SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(WonderlogSpacing.medium),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(strings.captureUncertainError),
              ),
              TextButton(
                onPressed: _requestUncertainExit,
                child: Text(MaterialLocalizations.of(context).backButtonTooltip),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(WonderlogSpacing.medium),
        children: [
          TextField(
            readOnly: _saving || _uncertain,
            controller: _title,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: strings.memoryTitle),
          ),
          const SizedBox(height: WonderlogSpacing.small),
          TextField(
            readOnly: _saving || _uncertain,
            controller: _journal,
            minLines: 5,
            maxLines: 12,
            decoration: InputDecoration(labelText: strings.memoryJournal),
          ),
          const SizedBox(height: WonderlogSpacing.small),
          TextField(
            readOnly: _saving || _uncertain,
            controller: _location,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: strings.memoryLocation),
          ),
          const SizedBox(height: WonderlogSpacing.small),
          TextField(
            readOnly: _saving || _uncertain,
            controller: _tags,
            decoration: InputDecoration(labelText: strings.memoryTags),
          ),
          const SizedBox(height: WonderlogSpacing.medium),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(strings.memoryDate),
            subtitle: Text(DateFormat.yMMMd(locale).format(_date)),
            onTap: _saving || _uncertain ? null : _pickDate,
          ),
          const SizedBox(height: WonderlogSpacing.small),
          DropdownButtonFormField<Mood>(
            initialValue: _mood,
            decoration: InputDecoration(labelText: strings.memoryMood),
            items: Mood.values
                .map(
                  (mood) => DropdownMenuItem(
                    value: mood,
                    child: Text(mood.emoji + ' ' + mood.label),
                  ),
                )
                .toList(growable: false),
            onChanged: _saving || _uncertain ? null : (value) {
              if (value != null) setState(() => _mood = value);
            },
          ),
          const SizedBox(height: WonderlogSpacing.large),
          FilledButton.icon(
            onPressed: _saving || _uncertain ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(strings.save),
          ),
        ],
      ),
      ),
    );
  }

  Future<void> _requestUncertainExit() async {
    if (_exitConfirming || !_uncertain || _saving) return;
    _exitConfirming = true;
    try {
      final strings = AppLocalizations.of(context);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.memoryUncertainExitTitle),
          content: Text(strings.memoryUncertainExitDescription),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(strings.confirm),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      Navigator.of(context).pop();
    } finally {
      _exitConfirming = false;
    }
  }

  Future<void> _pickDate() async {
    final value = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (mounted && !_saving && !_uncertain && value != null) {
      setState(() => _date = value);
    }
  }

  Future<void> _save() async {
    if (_saving || _uncertain) return;
    final strings = AppLocalizations.of(context);
    final title = _title.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.memoryTitleRequired)),
      );
      return;
    }

    final now = DateTime.now().toUtc();
    final existing = widget.existing;
    final tags = _tags.text
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);

    final draft = MemoryEntry(
      id: _draftId,
      journeyId: widget.journeyId,
      title: title,
      journalText: _journal.text.trim(),
      locationName: _location.text.trim(),
      date: _date,
      mood: _mood,
      tags: tags,
      latitude: existing?.latitude,
      longitude: existing?.longitude,
      favorite: existing?.favorite ?? false,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      displayOrder: existing?.displayOrder ?? 0,
      syncStatus: existing?.syncStatus ?? 'LOCAL_ONLY',
      futureCloudId: existing?.futureCloudId,
    );

    setState(() => _saving = true);
    var writeStarted = false;
    try {
      if (widget.existing == null) {
        final policy = widget.premiumAccessPolicy ??
            WonderlogServicesScope.of(context).premiumAccessPolicy;
        final creationGate = await policy.canCreateMemory(
          journeyId: widget.journeyId,
        );
        if (!mounted) return;
        if (creationGate is PremiumLimitReached) {
          final services = WonderlogServicesScope.of(context);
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
      }

      writeStarted = true;
      await widget.repository.saveMemory(draft);

      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      if (writeStarted) {
        // A cloud-aware repository may throw after the local row was written.
        // Keep this draft visible, but do not attempt a second creation.
        setState(() => _uncertain = true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.localDataError)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
