import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:wonderlog/features/onboarding/presentation/onboarding_gate.dart';
import 'package:wonderlog/l10n/app_localizations.dart';

class _Prefs extends InMemorySharedPreferencesStore {
  _Prefs({bool completed = false, this.failFirstRead = false}) : super.withData({
    if (completed) 'flutter.onboarding.completed': true,
    'flutter.unrelated': 'keep',
  });
  final bool failFirstRead;
  int reads = 0;
  final replies = <Completer<bool>>[];
  @override
  Future<Map<String, Object>> getAll() async {
    if (++reads == 1 && failFirstRead) throw StateError('synthetic read failure');
    return super.getAll();
  }
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key != 'flutter.onboarding.completed') return super.setValue(valueType, key, value);
    final reply = Completer<bool>();
    replies.add(reply);
    try {
      if (!await reply.future) return false;
    } catch (_) {
      // An uncertain platform error may leave the attempted value on disk.
      await super.setValue(valueType, key, value);
      rethrow;
    }
    return super.setValue(valueType, key, value);
  }
  Future<Map<String, Object>> durable() => super.getAll();
}

Widget _app({bool large = false}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => large
      ? MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)), child: child!)
      : child!,
  home: const OnboardingGate(child: Scaffold(body: Text('Home fixture'))),
);

void main() {
  for (final writeThrows in [false, true]) {
    testWidgets('write failure keeps onboarding and retries, throws=$writeThrows', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = _Prefs();
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(() => SharedPreferences.setMockInitialValues({}));
      addTearDown(() { for (final reply in store.replies) { if (!reply.isCompleted) reply.complete(false); } });
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      final start = find.widgetWithText(FilledButton, 'Start journaling');
      final stale = tester.widget<FilledButton>(start).onPressed!;
      stale(); stale();
      await tester.pump();
      expect(store.replies.length, 1);
      expect(tester.widget<FilledButton>(start).onPressed, isNull);
      if (writeThrows) { store.replies.single.completeError(StateError('synthetic write failure')); }
      else { store.replies.single.complete(false); }
      await tester.pumpAndSettle();
      expect(find.text('Home fixture'), findsNothing);
      expect(find.text('Could not save your choice. Try again.'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect((await SharedPreferences.getInstance()).getBool('onboarding.completed'), true);
      expect((await store.durable())['flutter.onboarding.completed'], writeThrows ? true : null);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      expect(find.text('Home fixture'), findsNothing);
      expect(find.text('Start journaling'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Start journaling'));
      await tester.pump();
      expect(store.replies.length, 2);
      store.replies.last.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Home fixture'), findsOneWidget);
      expect((await store.durable())['flutter.onboarding.completed'], true);
      expect((await store.durable())['flutter.unrelated'], 'keep');
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('failed read retries without showing false onboarding', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = _Prefs(completed: true, failFirstRead: true);
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Could not read the startup settings.'), findsOneWidget);
    expect(find.text('Start journaling'), findsNothing);
    expect(find.text('Home fixture'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Home fixture'), findsOneWidget);
    expect(store.reads, 2);
    expect(store.replies, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('small screen at 200 percent text can reach onboarding button', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    tester.view.physicalSize = const Size(360, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(large: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final start = find.widgetWithText(FilledButton, 'Start journaling');
    await tester.ensureVisible(start);
    await tester.pumpAndSettle();
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(find.text('Home fixture'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
