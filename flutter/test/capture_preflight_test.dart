import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:wonderlog/core/database/wonderlog_database.dart' hide MemoryAttachment;
import 'package:wonderlog/features/capture/application/capture_controller.dart';
import 'package:wonderlog/features/capture/data/wonderlog_capture_repository.dart';
import 'package:wonderlog/features/capture/domain/capture_media_port.dart';
import 'package:wonderlog/features/capture/domain/capture_models.dart';
import 'package:wonderlog/features/capture/domain/capture_repository.dart';
import 'package:wonderlog/features/capture/presentation/capture_page.dart';
import 'package:wonderlog/l10n/app_localizations.dart';
import 'package:wonderlog/features/memories/data/drift_wonderlog_repository.dart';
import 'package:wonderlog/features/memories/domain/memory_models.dart';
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
class _UncertainRepo implements CaptureRepository {
  int writes=0;
  @override Future<List<CaptureJourneyOption>> getJourneys() async => const [];
  @override Future<List<CaptureMemoryOption>> getMemories(String journeyId) async => const [];
  @override Future<CaptureSaveResult> save(CaptureDraft draft) async { writes++; throw StateError('synthetic unknown outcome'); }
}
