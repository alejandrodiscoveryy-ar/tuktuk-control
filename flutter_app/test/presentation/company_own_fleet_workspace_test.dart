import 'package:control_tuk_tuk/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../data/company_own_fleet_test.dart' as fixture;

void main(){
 test('general map A → B1–B4 → F; later block starts from prior delivery',(){
  final raw=fixture.itinerary();
  for(var i=0;i<15;i++){raw['stops'][i]['point']={'lat':23.10+i*.001,'lon':-82.40-i*.001};}
  final r=OwnFleetItinerary.parse(raw,fixture.execution);
  final empty=List<List<List<int>>?>.filled(15,null);
  final p=ownFleetMapProjection(r,-1,empty,13);
  expect(List.generate(16,p.route.markerLabel).whereType<String>().toList(),['A','B1','B2','B3','B4','F']);
  expect(p.route.stops.first,r.pickup.microDegrees);
  expect(p.completed.length,11);expect(p.notPerformed,{11});expect(p.active,12);
  expect(p.route.legs.every((x)=>x.geometry.isEmpty),true);
  final b=ownFleetMapProjection(r,3,empty,13);
  expect(b.route.stops.first,r.stops[11].point.microDegrees);expect(b.route.stops.first,isNot(r.pickup.microDegrees));expect(b.route.markerLabel(0),'P');expect(b.route.legs.length,3);
 });
 OwnFleetApi fake({required bool Function() current,required bool Function() closed,required void Function() close}){
  var started=false;
  return OwnFleetApi.forTesting(enabled:true,actor:()=>current()?fixture.actor:null,rpc:(name,params)async{
   switch(name){
    case 'tuktuk_fleet_driver_ready_v1':return true;
    case 'tuktuk_fleet_driver_list_days_v1':return [fixture.row(started:started)];
    case 'tuktuk_fleet_start_day_v1':started=true;return fixture.execution;
    case 'tuktuk_fleet_driver_day_read_v1':return fixture.day(closed:closed());
    case 'tuktuk_fleet_driver_itinerary_v1':return fixture.itinerary();
    case 'tuktuk_fleet_driver_stop_card_v1':
     expect(params['p_stop'],13);return fixture.card();
    case 'tuktuk_fleet_close_day_v1':expect(params['p_reason'],'Fin de jornada');close();return fixture.receipt;
    default:throw StateError('Unexpected RPC');
   }
  },media:(unusedHeaders,unusedBody)async=>throw StateError('No media in fixture'));
 }
 Future<void> open(WidgetTester tester,OwnFleetApi api,ValueNotifier<bool> session,{Future<bool> Function(String,bool)? trackingShare,bool Function(String)? trackingCurrent,Listenable? trackingChanges})async{
  tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
  addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home:OwnFleetWorkScreen(api:api,current:()=>session.value,sessionChanges:session,trackingShare:trackingShare,trackingCurrent:trackingCurrent,trackingChanges:trackingChanges,
   mapLoader:()=>Future.error(StateError('MAP_FIXTURE')),graphLoader:()=>Future.error(StateError('GRAPH_FIXTURE')))));
  await tester.pumpAndSettle();
  expect(find.text('Mipyme ficticia'),findsOneWidget);
  await tester.tap(find.widgetWithText(FilledButton,'Iniciar'));await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton,'Iniciar').last);await tester.pumpAndSettle();
  expect(find.text('Mi jornada'),findsOneWidget);
  expect(find.text('Realizadas'),findsOneWidget);
 }
 testWidgets('assigned day → fourth route → exact products/contact; session loss hides private card',(tester)async{
  final session=ValueNotifier(true);addTearDown(session.dispose);
  final api=fake(current:()=>session.value,closed:()=>false,close:(){});
  await open(tester,api,session);
  await tester.scrollUntilVisible(find.text('Ruta 4 · 0/3'),180);
  await tester.tap(find.text('Ruta 4 · 0/3'));await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.byKey(const ValueKey('own-fleet-stop-13')),180);
  await tester.tap(find.byKey(const ValueKey('own-fleet-stop-13')));await tester.pumpAndSettle();
  expect(find.text('Ficticio'),findsOneWidget);expect(find.text('50000000'),findsOneWidget);expect(find.text('50000001'),findsOneWidget);
  expect(find.text('Producto A'),findsOneWidget);expect(find.text('Producto B'),findsOneWidget);expect(find.text('Bultos: sin informar'),findsOneWidget);
  session.value=false;await tester.pumpAndSettle();
  expect(find.text('Acceso no disponible'),findsWidgets);expect(find.text('50000000'),findsNothing);
 });
 testWidgets('company location sharing is explicit and revoked on session loss',(tester)async{
  final session=ValueNotifier(true);addTearDown(session.dispose);final shared=ValueNotifier(false);addTearDown(shared.dispose);
  final intents=<bool>[];
  final api=fake(current:()=>session.value,closed:()=>false,close:(){});
  await open(tester,api,session,trackingShare:(id,enable)async{expect(id,fixture.execution);intents.add(enable);shared.value=enable;return true;},trackingCurrent:(_)=>shared.value,trackingChanges:shared);
  expect(intents,isEmpty);
  final toggle=find.byKey(const ValueKey('own-fleet-share-location'));
  await tester.scrollUntilVisible(toggle,180);await tester.tap(toggle);await tester.pumpAndSettle();
  expect(intents,[true]);expect(shared.value,true);
  session.value=false;await tester.pumpAndSettle();
  expect(intents,[true,false]);expect(shared.value,false);expect(toggle,findsNothing);
 });
 testWidgets('close incomplete requires reason, reads 11/4 and removes active route',(tester)async{
  final session=ValueNotifier(true);addTearDown(session.dispose);var closed=false;
  final api=fake(current:()=>session.value,closed:()=>closed,close:()=>closed=true);
  await open(tester,api,session);
  expect(find.byKey(const ValueKey('own-fleet-close-day')).hitTestable(),findsOneWidget);
  expect(find.byKey(const ValueKey('own-fleet-next-stop')).hitTestable(),findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('own-fleet-close-day')));await tester.pumpAndSettle();
  expect(find.text('11 realizadas · 4 no realizadas · 0 incidencias'),findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('own-fleet-close-confirm')));await tester.pumpAndSettle();
  expect(find.text('Indica el motivo'),findsOneWidget);
  await tester.enterText(find.byType(TextFormField),'Fin de jornada');
  await tester.tap(find.byKey(const ValueKey('own-fleet-close-confirm')));await tester.pumpAndSettle();
  expect(find.text('Jornada cerrada'),findsOneWidget);expect(find.byKey(const ValueKey('own-fleet-close-day')),findsNothing);
  expect(find.text('11'),findsWidgets);expect(find.text('4'),findsWidgets);
 });
}
