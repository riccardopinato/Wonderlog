import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:wonderlog/core/database/wonderlog_database.dart' hide MemoryAttachment;
import 'package:wonderlog/features/capture/application/capture_controller.dart';
import 'package:wonderlog/features/capture/data/wonderlog_capture_repository.dart';
import 'package:wonderlog/features/capture/domain/capture_media_port.dart';
import 'package:wonderlog/features/capture/domain/capture_models.dart';
import 'package:wonderlog/features/capture/domain/capture_repository.dart';
import 'package:wonderlog/features/capture/domain/capture_validator.dart';
import 'package:wonderlog/features/capture/presentation/capture_page.dart';
import 'package:wonderlog/l10n/app_localizations.dart';
import 'package:wonderlog/features/memories/data/drift_wonderlog_repository.dart';
import 'package:wonderlog/features/memories/domain/memory_models.dart';
import 'package:wonderlog/features/journeys/domain/journey.dart';
import 'package:wonderlog/features/memories/domain/wonderlog_repository.dart';
import 'package:wonderlog/features/premium/application/premium_access_policy.dart';
import 'package:wonderlog/features/premium/domain/subscription_config.dart';

void main() {
  late WonderlogDatabase database;
  late DriftWonderlogRepository repository;
  late WonderlogCaptureRepository capture;
  late String journeyId;
  const text = CaptureIncomingItem(id:'text',type:CaptureContentType.text,text:'Synthetic note');
  const image = CaptureIncomingItem(id:'image', type:CaptureContentType.image,uri:'fixture://photo');
  setUp(() async {
    database=WonderlogDatabase(NativeDatabase.memory());
    repository=DriftWonderlogRepository(database);
    capture=WonderlogCaptureRepository(repository:repository,mediaPort:const UnsupportedCaptureMediaPort(), premiumAccessPolicy:PremiumAccessPolicy(repository:repository,isPremium:()=>false));
    final journey=await repository.createJourney(title:'Synthetic trip',destination:'Place',startDate:DateTime.utc(2026,1,1),endDate:DateTime.utc(2026,1,2));
    journeyId=journey.id;
    final now=DateTime.utc(2026,1,1);
    for(var i=0;i<SubscriptionConfig.freeAlbumPhotosPerJourney;i++){
      await repository.savePhoto(AlbumPhotoEntry(id:'photo-$i',journeyId:journeyId,localUri:'media://photo-$i',thumbnailUri:'media://photo-$i',originalUri:'/tmp/synthetic-$i.jpg',fileName:'$i.jpg',mimeType:'image/jpeg',width:0,height:0,fileSize:4,createdAt:now,updatedAt:now));
    }
  });
  tearDown(() async { await database.close(); });

  test('exhausted photo quota cannot leave a newly created memory', () async {
    final draft=CaptureDraft(items:const [text,image],journeyId:journeyId,createNewMemory:true,memoryTitle:'Draft');
    await expectLater(capture.save(draft),throwsA(isA<CapturePreflightFailure>()));
    expect(await repository.watchMemories(journeyId).first,isEmpty);
    expect(await repository.watchAlbum(journeyId).first,hasLength(SubscriptionConfig.freeAlbumPhotosPerJourney));
  });
  test('exhausted quota cannot append text to an existing memory', () async {
    final now=DateTime.utc(2026,1,1);
    await repository.saveMemory(MemoryEntry(id:'memory',journeyId:journeyId,title:'Original',journalText:'Original text',locationName:'',date:now,mood:Mood.calm,tags:const [],createdAt:now,updatedAt:now));
    final draft=CaptureDraft(items:const [text,image],journeyId:journeyId,memoryId:'memory');
    await expectLater(capture.save(draft),throwsA(isA<CapturePreflightFailure>()));
    expect((await repository.watchMemories(journeyId).first).single.journalText,'Original text');
  });
  test('missing file URI cannot create a memory', () async {
    final draft = CaptureDraft(items:const [CaptureIncomingItem(id:'missing',type:CaptureContentType.file)],journeyId:journeyId,createNewMemory:true,memoryTitle:'Draft');
    await expectLater(capture.save(draft),throwsA(isA<CapturePreflightFailure>()));
    expect(await repository.watchMemories(journeyId).first,isEmpty);
  });
  test('stale memory destination cannot falsely report success', () async {
    final draft=CaptureDraft(items:const [text],journeyId:journeyId,memoryId:'missing');
    await expectLater(capture.save(draft),throwsA(isA<CapturePreflightFailure>()));
    expect(await repository.watchMemories(journeyId).first,isEmpty);
  });
  test('preflight failure retains draft, valid correction commits exactly once', () async {
    final controller=CaptureController(capture);
    addTearDown(controller.dispose);
    await controller.setIncomingItems(const [text,image]);
    await controller.selectJourney(journeyId);
    controller.setCreateNewMemory(true);
    controller.setMemoryTitle('Draft');
    controller.setMemoryText('Personal note');
    await controller.save();
    final failed=controller.state as CaptureReady;
    expect(failed.preflightFailed,isTrue);
    expect(failed.draft.memoryTitle,'Draft');
    expect(failed.draft.memoryText,'Personal note');
    expect(failed.draft.items,hasLength(2));
    expect(await repository.watchMemories(journeyId).first,isEmpty);
    controller.removeIncomingItem('image');
    await controller.save();
    expect(controller.state,isA<CaptureSuccess>());
    await controller.save();
    final saved=(await repository.watchMemories(journeyId).first).single;
    expect(saved.title,'Draft');
    expect(saved.journalText,'Personal note\n\nSynthetic note');
  });
  test('partial allowance and unavailable media report actual omissions', () async {
    await repository.deletePhoto('photo-0');
    final result=await capture.save(CaptureDraft(
      items:const [text,image,CaptureIncomingItem(id:'image2',type:CaptureContentType.image,uri:'fixture://photo2')],
      journeyId:journeyId,createNewMemory:true,memoryTitle:'Partial result',
    ));
    expect(result.selectedPhotoCount,2);
    expect(result.importedPhotoCount,0);
    expect(result.missingPhotoCount,2);
    expect(result.missingAttachmentCount,0);
    expect(await repository.watchMemories(journeyId).first,hasLength(1));
  });
  testWidgets('capture result visibly reports actual photo and document omissions', (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(body: CaptureResultPanel(
        result:const CaptureSaveResult(journeyId:'trip',memoryId:'memory',
          importedPhotoCount:1,attachmentCount:1,selectedPhotoCount:3,selectedAttachmentCount:2),
        onDone: () {},
      )),
    ));
    expect(find.text('Capture finished with items not imported.'),findsOneWidget);
    expect(find.text('Photos: 1 imported, 2 not imported.'),findsOneWidget);
    expect(find.text('Documents: 1 imported, 1 not imported.'),findsOneWidget);
    expect(find.text('Saved to Wonderlog.'),findsNothing);
  });
  Future<void> expectDraftFailure(CaptureController c, CapturePreflightReason reason) async {
    final before = (c.state as CaptureReady).draft;
    await c.save();
    final failed = c.state as CaptureReady;
    expect(failed.preflightFailed, isTrue);
    expect(failed.preflightReason, reason);
    expect(failed.draft, same(before));
  }
  test('typed preflight distinguishes actual causes and preserves draft', () async {
    final c = CaptureController(capture);
    addTearDown(c.dispose);
    await c.setIncomingItems(const [text]);
    await expectDraftFailure(c, CapturePreflightReason.invalidDraft);
    await c.selectJourney('missing-journey');
    c.setCreateNewMemory(true);
    await expectDraftFailure(c, CapturePreflightReason.journeyUnavailable);
    await c.selectJourney(journeyId);
    await repository.setJourneyArchived(journeyId, true);
    await expectDraftFailure(c, CapturePreflightReason.journeyArchived);
    await repository.setJourneyArchived(journeyId, false);
    await c.setIncomingItems(const [CaptureIncomingItem(id:'missing',type:CaptureContentType.file)]);
    await c.selectJourney(journeyId);
    c.setCreateNewMemory(true);
    await expectDraftFailure(c, CapturePreflightReason.missingMediaUri);
    await c.setIncomingItems(const [text]);
    await c.selectJourney(journeyId);
    c.selectMemory('missing-memory');
    await expectDraftFailure(c, CapturePreflightReason.memoryUnavailable);
    await c.setIncomingItems(const [text,image]);
    await c.selectJourney(journeyId);
    c.setCreateNewMemory(true);
    await expectDraftFailure(c, CapturePreflightReason.photoLimit);
    expect(await repository.watchMemories(journeyId).first, isEmpty);
    expect(await repository.watchAlbum(journeyId).first, hasLength(SubscriptionConfig.freeAlbumPhotosPerJourney));
  });
  test('memory-limit reason preserves draft and existing rows', () async {
    final now = DateTime.utc(2026,1,1);
    for (var i=0; i<SubscriptionConfig.freeMemoriesPerJourney; i++) {
      await repository.saveMemory(MemoryEntry(id:'limit-$i',journeyId:journeyId,title:'Fixture $i',journalText:'before',locationName:'',date:now,mood:Mood.calm,tags:const [],createdAt:now,updatedAt:now));
    }
    final c = CaptureController(capture);
    addTearDown(c.dispose);
    await c.setIncomingItems(const [text]);
    await c.selectJourney(journeyId);
    c.setCreateNewMemory(true);
    await expectDraftFailure(c, CapturePreflightReason.memoryLimit);
    expect(await repository.watchMemories(journeyId).first, hasLength(SubscriptionConfig.freeMemoriesPerJourney));
  });
  test('failed destination read remains safe and preserves draft', () async {
    final r = _ReadFailureRepository();
    final readCapture = WonderlogCaptureRepository(repository:r,mediaPort:const UnsupportedCaptureMediaPort(),premiumAccessPolicy:PremiumAccessPolicy(repository:r,isPremium:()=>false));
    final c = CaptureController(readCapture);
    addTearDown(c.dispose);
    await c.setIncomingItems(const [text]);
    await c.selectJourney('trip');
    c.setCreateNewMemory(true);
    await expectDraftFailure(c, CapturePreflightReason.readUnavailable);
  });
  testWidgets('all typed reasons have distinct localized guidance', (tester) async {
    late List<String> messages;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Builder(builder:(context) {
        final strings = AppLocalizations.of(context);
        messages = CapturePreflightReason.values.map((reason) => capturePreflightMessage(strings, reason)).toList();
        return const SizedBox.shrink();
      }),
    ));
    expect(messages.toSet(), hasLength(CapturePreflightReason.values.length));
    expect(messages, contains('The journey is no longer available. Choose another journey.'));
  });
  test('removing the final media cannot leave a falsely successful empty capture', () {
    expect(CaptureValidator.validate(const CaptureDraft(items:[],journeyId:'trip',memoryId:'memory')).valid, isFalse);
    expect(CaptureValidator.validate(const CaptureDraft(items:[],journeyId:'trip')).valid, isFalse);
    expect(CaptureValidator.validate(const CaptureDraft(items:[],journeyId:'trip',memoryId:'memory',memoryText:'Kept note')).valid, isTrue);
    expect(CaptureValidator.validate(const CaptureDraft(items:[],journeyId:'trip',createNewMemory:true,memoryTitle:'New title')).valid, isTrue);
    expect(CaptureValidator.validate(const CaptureDraft(journeyId:'trip',items:[image])).valid, isTrue);
  });
  test('unknown write outcome never offers blind retry', () async {
    final repo=_UncertainRepo();
    final controller=CaptureController(repo);
    addTearDown(controller.dispose);
    await controller.setIncomingItems(const [text]);
    await controller.selectJourney('trip');
    controller.setCreateNewMemory(true);
    controller.setMemoryTitle('Recoverable title');
    controller.setMemoryText('Recoverable note');
    final draft = (controller.state as CaptureReady).draft;
    await controller.save();
    final failed = controller.state as CaptureError;
    expect(failed.draft, same(draft));
    expect(failed.draft.journeyId, 'trip');
    expect(failed.draft.memoryText, 'Recoverable note');
    await controller.save();
    await controller.save();
    expect(repo.writes,1);
  });
  testWidgets('Italian validation messages are shown in the capture form', (tester) async {
    // Validation is presentation-only. Do not await real Drift I/O inside
    // Flutter's fake-async widget zone; the integration tests above exercise it.
    final repo = _ValidationCaptureRepository();
    final controller = CaptureController(repo);
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('it'),
      home: CapturePage(controller: controller, initialText: 'Nota'),
    ));
    await tester.pump();
    expect(find.text('Scegli un viaggio.'), findsOneWidget);
    expect(find.text('Choose a Journey.'), findsNothing);
    await controller.selectJourney('validation-trip');
    await tester.pump();
    expect(find.text('Scegli un ricordo o creane uno nuovo.'), findsOneWidget);
    controller.removeIncomingItem((controller.state as CaptureReady).draft.items.single.id);
    await tester.pump();
    expect(find.text('Aggiungi qualcosa a questo ricordo.'), findsOneWidget);
    expect(find.text('Add something to this Memory.'), findsNothing);
    final save = tester.widget<FilledButton>(find.byWidgetPredicate(
      (widget) => widget is FilledButton,
    ));
    expect(save.onPressed, isNull);
    expect(repo.writes, 0);
  });
  testWidgets('uncertain recovery without journey opens memories and retains draft', (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('it'),
      home: Builder(builder: (context) => Scaffold(
        body: CaptureRecoveryPanel(
          draft: const CaptureDraft(memoryText: 'Bozza da conservare', items: []),
          onOpenJourney: (_) => fail('No journey should be opened'),
          onOpenMemories: () => Navigator.push<void>(context,
            MaterialPageRoute<void>(builder: (_) => Scaffold(
              appBar: AppBar(), body: const Text('Elenco ricordi verificabile'),
            )),
          ),
        ),
      )),
    ));
    expect(find.text('Apri il viaggio'), findsNothing);
    expect(find.text('Apri i ricordi'), findsOneWidget);
    expect(find.text('Salva'), findsNothing);
    await tester.tap(find.text('Apri i ricordi'));
    await tester.pumpAndSettle();
    final destination = find.text('Elenco ricordi verificabile');
    expect(destination, findsOneWidget);
    // pageBack() searches the English Back tooltip before its Cupertino
    // fallback, while this MaterialApp uses the Italian locale. Tap the
    // actual, localized Material back control instead.
    final back = find.byType(BackButton);
    expect(back, findsOneWidget);
    final backTooltip = MaterialLocalizations.of(tester.element(destination))
        .backButtonTooltip;
    expect(find.byTooltip(backTooltip), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(tester.widget<SelectableText>(find.byType(SelectableText)).data,
      contains('Bozza da conservare'));
  });
  testWidgets('uncertain recovery preserves text after visiting destination', (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Builder(builder: (context) => Scaffold(
        body: CaptureRecoveryPanel(
          draft: const CaptureDraft(journeyId: 'trip', memoryTitle: 'My title',
            memoryText: 'My draft', items: [
              CaptureIncomingItem(id: 'link', type: CaptureContentType.link, uri: 'https://example.test'),
            ]),
          onOpenMemories: () => fail('Unexpected memory library navigation'),
          onOpenJourney: (id) => Navigator.push<void>(context,
            MaterialPageRoute<void>(builder: (_) => Scaffold(
              appBar: AppBar(), body: Text('destination $id'),
            )),
          ),
        ),
      )),
    ));
    final selection = find.byType(SelectableText);
    expect(tester.widget<SelectableText>(selection).data, contains('My draft'));
    expect(tester.widget<SelectableText>(selection).data, contains('https://example.test'));
    expect(find.text('Save'), findsNothing);
    await tester.tap(find.text('Open journey'));
    await tester.pumpAndSettle();
    expect(find.text('destination trip'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<SelectableText>(selection).data, contains('My title'));
  });
}
class _ValidationCaptureRepository implements CaptureRepository {
  int writes = 0;

  @override
  Future<List<CaptureJourneyOption>> getJourneys() async => const [
    CaptureJourneyOption(id: 'validation-trip', title: 'Viaggio di prova'),
  ];

  @override
  Future<List<CaptureMemoryOption>> getMemories(String journeyId) async => const [];

  @override
  Future<CaptureSaveResult> save(CaptureDraft draft) async {
    writes++;
    throw StateError('Validation test must not save');
  }
}

class _UncertainRepo implements CaptureRepository {
  int writes=0;
  @override Future<List<CaptureJourneyOption>> getJourneys() async => const [];
  @override Future<List<CaptureMemoryOption>> getMemories(String journeyId) async => const [];
  @override Future<CaptureSaveResult> save(CaptureDraft draft) async { writes++; throw StateError('synthetic unknown outcome'); }
}

class _ReadFailureRepository implements WonderlogRepository {
  @override Stream<List<Journey>> watchJourneys() => Stream.value(const []);
  @override Stream<List<MemoryEntry>> watchMemories(String journeyId) => Stream.value(const []);
  @override Stream<Journey?> watchJourney(String id) => Stream.error(StateError('synthetic read failure'));
  @override dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
