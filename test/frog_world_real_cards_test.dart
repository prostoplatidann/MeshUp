import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/frog_presence.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/features/frog_guide/companion/body.dart';
import 'package:meshup_app/features/frog_guide/companion/world.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';
import 'package:meshup_app/ui/screens/schedule_screen.dart';

class _Local extends SettingsService {
 @override Future<void> saveSession(AuthSession? s) async {}
 @override Future<void> saveSettings(AppSettings s) async {}
}
void main() {
 testWidgets('Real HomeShell: three lesson cards, relative feet, scroll loss, accessible taps and full stop', (t) async {
  SharedPreferences.setMockInitialValues({});
  final ctrl=AppController(storage:_Local());await ctrl.enterDemoMode();addTearDown(ctrl.dispose);
  await ctrl.updateSettings(ctrl.settings.copyWith(compactCards:true));
  t.view.devicePixelRatio=1;t.view.physicalSize=const Size(390,900);addTearDown(t.view.resetPhysicalSize);addTearDown(t.view.resetDevicePixelRatio);
  await t.runAsync(()async{
   final icons=FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')); await icons.load();
   for(final name in ['Manrope','Inter','IBM Plex Mono']){final f=FontLoader(name);for(final weight in (name=='IBM Plex Mono'?[400,600]:[400,600,700])){f.addFont(rootBundle.load('assets/fonts/'+(name=='IBM Plex Mono'?'IBMPlexMono':name)+'-'+weight.toString()+'.ttf'));}await f.load();}
  });
  final routes=FrogRoutes(), boundary=GlobalKey(); final capture=Platform.environment['FROG_WORLD_CAPTURE']; int frame=0; final lines=<String>[];
  late StateSetter update;var enabled=true;
  final start=t.binding.clock.now();Duration clock()=>t.binding.clock.now().difference(start);
  await t.pumpWidget(RepaintBoundary(key:boundary,child:StatefulBuilder(builder:(_,set){update=set;return MaterialApp(navigatorObservers:[routes],theme:MeshTheme.buildTheme(ctrl.settings.copyWith(themePreset:ThemePresetId.coal)),builder:(_,child)=>FrogHost(routes:routes,enabled:enabled,companionEnabled:enabled,demo:true,version:'verified-beta7',lifeOptions:const FrogLifeOptions(),mediaProbe:()async=>false,now:clock,child:child!),home:HomeShell(ctrl:ctrl));})));
  Future<void> save()async{
   if(capture==null)return;
   await t.runAsync(()async{final r=boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final im=await r.toImage(pixelRatio:1);final data=(await im.toByteData(format:ui.ImageByteFormat.png))!;
    final f=File(capture+'/'+frame.toString().padLeft(5,'0')+'.png');await f.parent.create(recursive:true);await f.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes));im.dispose();});frame++;}
  Future<void> tick([int ms=50])async{await t.pump(Duration(milliseconds:ms));await t.pump();await save();}
  for(var i=0;i<36;i++){await tick();}
  final roots=find.byType(FrogBodyViewport);
  FrogBodyViewportState body()=>t.state<FrogBodyViewportState>(roots.first);
  final world=body();
  final diary=find.byType(ScheduleScreen);expect(diary,findsOneWidget);
  expect(find.byKey(const ValueKey('frog.rail.schedule')),findsNothing);
  final lesson=find.byWidgetPredicate((w)=>w is FrogPlatform&&w.kind==FrogPlatformKind.lesson);
  expect(lesson,findsWidgets);
  for(final g in world.visiblePlatforms){lines.add('real top='+g.raw.top.toStringAsFixed(2)+'; seat='+g.feet.first.toString());}
  debugPrint('World real visible geometry: '+lines.join(' | '));
  final ids=<FrogPlatformId>{};final positions=<Offset>[];
  void record(){final id=world.platform,feet=world.feet;if(id!=null&&feet!=null&&world.phase==FrogBodyState.waiting){final site=world.visiblePlatforms.firstWhere((a)=>a.id==id);expect((feet.dy-site.raw.top).abs(),lessThan(.2)); ids.add(id);if(positions.isEmpty||(positions.last-feet).distance>2)positions.add(feet);}}
  final list=find.descendant(of:diary,matching:find.byWidgetPredicate((w)=>w is Scrollable&&w.axisDirection==AxisDirection.down)).first;
  final scroll=t.state<ScrollableState>(list).position;
  bool exposedThird=false;
  for(var i=0;i<300 && ids.length<3;i++){
    record();
    if(ids.length==2 && !exposedThird && world.visiblePlatforms.length<3){
      // These actual 300dp diary cards only fit two at once on a phone.
      // Keep sitting on card 2 and expose card 3 by a normal user scroll.
      final before=world.platform,feet=world.feet;
      final floor=scroll.pixels;
      final dest=(floor+210).clamp(0,scroll.maxScrollExtent);
      for(var j=1;j<=14;j++){scroll.jumpTo(floor+(dest-floor)*j/14);await tick(35);}
      expect(world.platform,before,reason:'second lesson stays occupied while revealing the third');expect(world.feet!.dy,closeTo(feet!.dy-(dest-floor),1.2));
      exposedThird=true;
    }
    await tick();
  }
  expect(ids.length,greaterThanOrEqualTo(3),reason:'land on three different lesson render boxes');expect(ids.every((v)=>v.kind==FrogPlatformKind.lesson),isTrue);
  final old=world.feet!,id=world.platform; final initialOffset=scroll.pixels;
  scroll.jumpTo((initialOffset+9).clamp(0,scroll.maxScrollExtent)); await tick(16);await tick(16);
  expect(world.platform,id);expect(world.feet!.dy,closeTo(old.dy-(scroll.pixels-initialOffset),1.2));
  final initialTop=world.visiblePlatforms.firstWhere((a)=>a.id==id).raw.top;
  final clip=world.visiblePlatforms.firstWhere((a)=>a.id==id).clip;
  final toEnd=initialTop-(scroll.maxScrollExtent-scroll.pixels)<clip.top+30;
  debugPrint('before loss: feet=$old current scroll=' +scroll.pixels.toString()+' max='+scroll.maxScrollExtent.toString()+' clip=$clip; going to end=$toEnd');
  scroll.jumpTo(toEnd?scroll.maxScrollExtent:0);bool sawLoss=false;
  for(var i=0;i<20;i++){await tick();sawLoss|=world.phase==FrogBodyState.balancing||world.phase==FrogBodyState.falling;}
  expect(sawLoss,isTrue,reason:'disappearance must visibly slip/fall, not teleport');
  debugPrint('three distinct actual card foot points: $positions; slow delta '+(scroll.maxScrollExtent>0?'verified':'none')+'; former top=$initialTop; loss=$sawLoss');
  scroll.jumpTo(0);for(var i=0;i<34;i++){await tick();}
  final scope=t.element(diary).getInheritedWidgetOfExactType<FrogScope>()!;
  final rect=scope.targets.locate('schedule.lesson',const Rect.fromLTWH(0,0,390,900));
  expect(rect,isNotNull);
  await t.tapAt(rect!.center);await t.pump();await t.pump(const Duration(milliseconds:500));expect(routes.top?.settings.name,FrogRoutes.lesson);
  update(()=>enabled=false);await t.pump();await t.pump(const Duration(seconds:3));expect(find.byKey(const ValueKey('frog.world.art')),findsNothing);
  await t.pumpWidget(const SizedBox.shrink());await t.pump();expect(t.takeException(),isNull);
 });
}
