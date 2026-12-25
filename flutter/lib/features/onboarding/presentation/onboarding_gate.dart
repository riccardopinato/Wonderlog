import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme/wonderlog_tokens.dart';
import '../../../l10n/app_localizations.dart';

final class OnboardingGate extends StatefulWidget {
  const OnboardingGate({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

final class _CompletionWrite {
  bool unconfirmed = false;
  Future<bool>? pending;
}

final class _OnboardingGateState extends State<OnboardingGate> {
  static const _key = 'onboarding.completed';
  static final _writes = Expando<_CompletionWrite>();
  bool? _completed;
  bool _loading = false;
  bool _loadFailed = false;
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted || _loading || _completed != null) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    bool? completed;
    try {
      final prefs = await SharedPreferences.getInstance();
      final write = _writes[prefs];
      final pending = write?.pending;
      if (pending != null) {
        completed = await pending;
      } else {
        // Legacy prefs cache is optimistic before platform acknowledgement.
        // Never trust this key after an uncertain same-process write.
        completed = write?.unconfirmed == true ? false : prefs.getBool(_key) ?? false;
      }
    } on Object {
      // A read failure is not proof of an absent setting.
    } finally {
      if (mounted) {
        setState(() {
          _completed = completed;
          _loadFailed = completed == null;
          _loading = false;
        });
      }
    }
  }

  Future<bool> _writeCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    final write = _writes[prefs] ??= _CompletionWrite();
    final existing = write.pending;
    if (existing != null) return existing;
    write.unconfirmed = true;
    final attempt = Future<bool>.sync(() => prefs.setBool(_key, true));
    write.pending = attempt;
    try {
      final saved = await attempt;
      if (saved) write.unconfirmed = false;
      return saved;
    } finally {
      write.pending = null;
    }
  }

  Future<void> _finish() async {
    if (!mounted || _completed != false || _saving) return;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    var saved = false;
    try {
      saved = await _writeCompleted();
    } on Object {
      // The write may have reached disk; do not pretend rollback or bypass.
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = !saved;
          if (saved) _completed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final completed = _completed;
    if (completed == null) {
      if (_loadFailed) {
        final strings = AppLocalizations.of(context);
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(WonderlogSpacing.large),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(strings.onboardingLoadError, textAlign: TextAlign.center),
                    const SizedBox(height: WonderlogSpacing.medium),
                    FilledButton(
                      key: const ValueKey('onboarding_retry_load'),
                      onPressed: _load,
                      child: Text(strings.onboardingRetry),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (completed) return widget.child;
    return _OnboardingPage(
      onStart: _finish,
      saving: _saving,
      saveFailed: _saveFailed,
    );
  }
}

final class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({required this.onStart,required this.saving,required this.saveFailed});

  final Future<void> Function() onStart;
  final bool saving;
  final bool saveFailed;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      body: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(WonderlogSpacing.large),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.primaryContainer,
              colors.tertiaryContainer,
              colors.secondaryContainer,
            ],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(
                Icons.travel_explore,
                size: 76,
                color: colors.onPrimaryContainer,
              ),
              const SizedBox(height: WonderlogSpacing.large),
              Text(
                strings.appTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: WonderlogSpacing.small),
              Text(
                strings.onboardingHeadline,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: WonderlogSpacing.medium),
              Text(
                strings.onboardingDescription,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: WonderlogSpacing.large),
              if(saveFailed) ...[
                Text(strings.onboardingSaveError,textAlign:TextAlign.center,style:TextStyle(color:colors.error)),
                const SizedBox(height: WonderlogSpacing.medium),
              ],
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('onboarding_start'),
                  onPressed: saving ? null : onStart,
                  icon: saving ? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.arrow_forward),
                  label: Text(saveFailed ? strings.onboardingRetry : strings.onboardingStart),
                ),
              ),
              ]),
            ),
          )),
        ),
      ),
    );
  }
}
