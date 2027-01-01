import 'dart:typed_data';
import 'dart:convert';
import 'package:control_tuk_tuk/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const id='10000000-0000-4000-8000-000000000001';
const other='10000000-0000-4000-8000-000000000002';
final now=DateTime.utc(2030,1,2,12);
Map<String,dynamic> row([String state='pending'])=>{
 'offer_id':id,'departure_at':now.add(const Duration(hours:2)).toIso8601String(),
 'expires_at':now.add(const Duration(hours:1)).toIso8601String(),
 'delivery_count':4,'net_cup_cents':125000,'support_included':true,
 'currency':'CUP','native_assignment':false,'state':state,
 'phone':'private','gross':300000,'support_cup_cents':300000,
};
void main(){
 test('overview starts at the only warehouse and keeps all four contiguous blocks',(){
  final all=companyDayOverview;
  expect(all.stops.length,16);expect(all.legs.length,15);expect(all.meters,34516);expect(all.seconds,5366);
  expect(List.generate(all.stops.length,all.markerLabel).whereType<String>().toList(),['A','B1','B2','B3','B4','F']);
  for(var i=0,offset=0;i<4;i++){final route=companyDayMapRoutes[i];expect(all.stops[offset],route.stops.first);offset+=route.legs.length;expect(all.stops[offset],route.stops.last);}
  final session=CompanyOwnFleetDaySession(resumeExample:true);
  expect(session.accepted,isTrue);expect(session.activeRoute,3);expect(session.started,isFalse);expect(session.completedDeliveries,11);expect(session.notPerformedDeliveries,1);expect(session.state(2,3),CompanyDayStopState.notPerformed);
  expect(List.generate(4,session.deliveredOn),[4,4,3,0]);session.startRoute(3);expect(session.nextStop,CompanyOwnFleetDaySession.routes[3].first);
 });
 testWidgets('owner rehearsal starts with Los Pinos not performed and shows estimated accumulated/remaining totals',(tester)async{
  tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
  addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home:CompanyOwnFleetDayPreviewScreen(current:()=>true,mapLoader:()=>Future.error(StateError('FIXTURE_MAP_OFFLINE')))));
  await tester.pumpAndSettle();
  expect(find.text('11/15'),findsOneWidget);
  expect(find.text('Completado (estim.): 24,9 km · 63 min'),findsOneWidget);
  expect(find.text('No completado (estim.): 9,7 km · 26 min'),findsOneWidget);
  expect(find.text('Jornada aceptada · Ruta 4 de 4'),findsOneWidget);
  expect(find.byKey(const ValueKey('own-fleet-preview-start')),findsOneWidget);
  expect(find.byKey(const ValueKey('own-fleet-preview-accept')),findsNothing);
  final all=find.byKey(const ValueKey('own-fleet-map-all'));
  await tester.scrollUntilVisible(all,200);expect(all,findsOneWidget);
  expect(tester.widget<ChoiceChip>(all).selected,isTrue);
  expect(tester.takeException(),isNull);
 });

 test('all fifteen delivery markers fit clear of the map toolbar at phone widths',(){
  for(final width in [280.0,320.0,390.0,480.0]){
   final size=Size(width,225);
   for(final route in companyDayMapRoutes){
    final markers=companyPreviewInitialMapMarkers(route,size);
    expect(markers.length,route.stops.length);
    for(final point in markers){
     expect(point.dx,greaterThanOrEqualTo(18));
     expect(point.dx,lessThanOrEqualTo(width-70));
     expect(point.dy,greaterThanOrEqualTo(18));
     expect(point.dy,lessThanOrEqualTo(size.height-18));
    }
   }
  }
 });

 testWidgets('interactive street map renders a named local graph and preserves route controls',(tester)async{
  final semantics=tester.ensureSemantics();try{
  final bytes=<int>[72,82,71,49];
  void u(int v){while(v>=128){bytes.add((v&127)|128);v>>=7;}bytes.add(v);}
  void z(int v)=>u(v<0?-2*v-1:2*v);
  u(3);u(4);u(0);
  z(23100000);z(-82400000);z(1000);z(0);z(0);z(1000);
  u(0);z(1);u(100);u(20);z(0);
  u(1);z(-1);u(100);u(20);z(0);
  u(0);z(1);u(100);u(20);z(1);
  u(1);z(-1);u(100);u(20);z(0);
  final graph=CompanyPreviewRoadGraph(Uint8List.fromList(bytes));
  final metadata=CompanyPreviewMapMetadata(Uint8List.fromList(utf8.encode('{"version":1,"wayCount":2,"names":["Calle A","Calle B"],"ways":[3,1,1,2],"places":[["Vedado",-82400000,23101000,1]],"coast":[],"areas":[]}')),2);
  final data=CompanyPreviewMapData(graph,metadata);
  expect(data.index.edges(-82401000,23099000,-82398000,23102000).length,2);
  const route=CompanyDayMapRoute('Origen',200,40,[[-82400000,23100000],[-82399000,23101000]],[CompanyDayMapLeg('Destino',200,40,[[-82400000,23100000],[-82400000,23101000],[-82399000,23101000]])],[]);
  await tester.pumpWidget(MaterialApp(home:Scaffold(body:CompanyPreviewStreetMap(route:route,completed:0,activeLeg:0,loader:()=>Future.value(data)))));
  await tester.pumpAndSettle();
  expect(find.bySemanticsLabel('Mapa de calles de La Habana con recorrido'),findsOneWidget);
  await tester.tap(find.byTooltip('Acercar mapa'));await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Centrar recorrido'));await tester.pumpAndSettle();
  expect(tester.takeException(),isNull);
   }finally{semantics.dispose();}
 });

 test('public-map estimates cover exactly the day and connect routes continuously',(){
  expect(companyDayMapRoutes.map((r)=>r.legs.length).toList(),[4,4,4,3]);
  expect(companyDayMapRoutes.fold(0,(int n,r)=>n+r.meters),34516);
  expect(companyDayMapRoutes.fold(0,(int n,r)=>n+r.seconds),5366);
  for(var i=0;i<companyDayMapRoutes.length;i++){
   final r=companyDayMapRoutes[i];
   expect(r.stops.length,r.legs.length+1);
   expect(r.meters,r.legs.fold(0,(int n,l)=>n+l.meters));
   expect(r.seconds,r.legs.fold(0,(int n,l)=>n+l.seconds));
   expect(r.contextRoads.length,lessThanOrEqualTo(220));
   for(var j=0;j<r.legs.length;j++){
    final l=r.legs[j];
    expect(l.geometry.first,r.stops[j]);
    expect(l.geometry.last,r.stops[j+1]);
    expect(l.meters,greaterThan(0));
    expect(l.seconds,greaterThan(0));
   }
   if(i>0)expect(r.stops.first,companyDayMapRoutes[i-1].stops.last);
  }
 });
 testWidgets('owner preview plots public routes and their leg estimates without GPS',(tester)async{
  await tester.pumpWidget(MaterialApp(home:CompanyOwnFleetDayPreviewScreen(current:()=>true,mapLoader:()=>Future.error(StateError('FIXTURE_MAP_OFFLINE')))));
  await tester.pumpAndSettle();
  final route4=find.byKey(const ValueKey('own-fleet-map-route-4'));
  await tester.scrollUntilVisible(route4,220);
  await Scrollable.ensureVisible(tester.element(route4),alignment:.5,duration:Duration.zero);await tester.pumpAndSettle();
  expect(route4.hitTestable(),findsOneWidget);
  await tester.tap(route4);await tester.pumpAndSettle();
  expect(find.text('6,8 km · 19 min de conducción estimada'),findsOneWidget);
  expect(find.text('Desde parada anterior: Tuinicú y Guáimaro'),findsOneWidget);
  expect(find.text('Mapa de referencia'),findsOneWidget);
  expect(find.textContaining('OpenStreetMap contributors'),findsOneWidget);
  expect(find.textContaining('Sin tráfico ni GPS en vivo'),findsOneWidget);
  expect(find.textContaining('Mapa de calles no disponible'),findsOneWidget);
  expect(tester.takeException(),isNull);
 });
 test('own fleet day has four sequential routes and exactly fifteen deliveries', () {
  final day = CompanyOwnFleetDaySession();
  expect(CompanyOwnFleetDaySession.routes.map((r)=>r.length).toList(), [4,4,4,3]);
  expect(CompanyOwnFleetDaySession.total, 15);
  expect(()=>day.startRoute(0),throwsStateError);
  day.accept();
  expect(()=>day.startRoute(1),throwsStateError);
  for(var r=0;r<4;r++){
   day.startRoute(r);
   expect(()=>day.closeRoute(r),throwsStateError);
   for(var p=0;p<CompanyOwnFleetDaySession.routes[r].length;p++){
    expect(day.nextStop,CompanyOwnFleetDaySession.routes[r][p]);
    day.simulateDelivery(r,p);
    expect(()=>day.simulateDelivery(r,p),throwsStateError);
   }
   expect(day.nextStop,isNull);
   day.closeRoute(r);
  }
  expect(day.complete,isTrue);
  expect(day.completedDeliveries,15);
  expect(()=>day.startRoute(3),throwsStateError);
 });
 testWidgets('own fleet preview uses no transport offer and works across a whole day',(tester) async {
  tester.view.physicalSize=const Size(412,900);
  tester.view.devicePixelRatio=1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  var allowed = true;
  await tester.pumpWidget(MaterialApp(home:CompanyOwnFleetDayPreviewScreen(current:()=>allowed,resumeExample:false,mapLoader:()=>Future.error(StateError('FIXTURE_MAP_OFFLINE')))));
  await tester.pumpAndSettle();
  expect(find.text('Paquetería'),findsOneWidget);
  expect(find.text('Mipyme'),findsOneWidget);
  expect(find.textContaining('PRUEBA PRIVADA'),findsOneWidget);
  expect(find.text('Flota propia · Tu triciclo Topmaq 2026'),findsOneWidget);
  expect(find.textContaining('Neto:'),findsNothing);
  Future<void> tap(String key) async {
   final b=find.byKey(ValueKey(key));
   if(key!='own-fleet-preview-reset'){
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
    await tester.pumpAndSettle();
   }
   if(b.evaluate().isEmpty){
    await tester.scrollUntilVisible(b,200);
   }
   await Scrollable.ensureVisible(tester.element(b),alignment:0.5,duration:Duration.zero);
   await tester.pumpAndSettle();
   expect(b.hitTestable(), findsOneWidget);
   await tester.tap(b);
   await tester.pumpAndSettle();
  }
  await tap('own-fleet-preview-accept');
  for(var r=0;r<4;r++){
   await tap('own-fleet-preview-start');
   for(var p=0;p<CompanyOwnFleetDaySession.routes[r].length;p++) {
    await tap('own-fleet-preview-deliver');
    expect(find.textContaining('Entrega '),findsWidgets);
    expect(find.byKey(const ValueKey('own-fleet-locate')),findsOneWidget);
    final proof=find.byKey(const ValueKey('own-fleet-preview-proof'));
    if(proof.evaluate().isEmpty)await tester.scrollUntilVisible(proof,220);
    await Scrollable.ensureVisible(tester.element(proof),alignment:.5,duration:Duration.zero);
    await tester.pumpAndSettle();expect(proof.hitTestable(),findsOneWidget);
    await tester.tap(proof);await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last,'Receptor de prueba');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final pad=find.byKey(const ValueKey('company-signature-pad'));
    await tester.ensureVisible(pad);
    await tester.drag(pad,const Offset(70,35));
    await tester.pumpAndSettle();
    final demo=find.text('Usar foto de prueba');
    await tester.ensureVisible(demo);await tester.tap(demo);await tester.pumpAndSettle();
    await tester.runAsync(()async{
      await tester.tap(find.text('Confirmar entrega'));
      await Future<void>.delayed(const Duration(milliseconds:150));
    });
    await tester.pumpAndSettle();
    expect(find.text('Paquetería'),findsOneWidget);
   }
   await tap('own-fleet-preview-close');
  }
  final complete = find.textContaining('15 de 15 entregas simuladas');
  await tester.scrollUntilVisible(complete,250);
  expect(complete,findsOneWidget);
  await tap('own-fleet-preview-reset');
  final accept = find.byKey(const ValueKey('own-fleet-preview-accept'));
  await tester.scrollUntilVisible(accept,-300);
  expect(accept,findsOneWidget);
  allowed=false;
  await tap('own-fleet-preview-accept');
  expect(find.byKey(const ValueKey('own-fleet-preview-start')),findsNothing);
  await tester.pumpWidget(MaterialApp(home:CompanyOwnFleetDayPreviewScreen(current:()=>allowed,resumeExample:false,mapLoader:()=>Future.error(StateError('FIXTURE_MAP_OFFLINE')))));
  await tester.pumpAndSettle();
  expect(find.text('El acceso ya no está disponible.'),findsOneWidget);
 });

 test('closing historical day preserves 11 performed and 4 not performed without proof',(){
  final day=CompanyOwnFleetDaySession(resumeExample:true);
  expect(day.completedDeliveries,11);
  expect(day.pendingDeliveries,3);
  expect(day.notPerformedDeliveries,1);
  expect(()=>day.closeDay(''),throwsStateError);
  day.closeDay('Fin de jornada');
  expect(day.dayClosed,isTrue);expect(day.closedAt,isNotNull);
  expect(day.completedDeliveries,11);expect(day.notPerformedDeliveries,4);expect(day.incidentDeliveries,0);expect(day.pendingDeliveries,0);
  expect(day.closedRoutes,4);
  expect(day.issue(2,3)?.reason,CompanyDayIssueReason.notPerformed);
  expect(day.issue(3,0)?.note,'Fin de jornada');
  expect(day.legs(CompanyDayStopState.delivered),{for(var i=0;i<11;i++)i});
  expect(day.legs(CompanyDayStopState.notPerformed),{11,12,13,14});
  expect(()=>day.startRoute(3),throwsStateError);
  expect(()=>day.reportIssue(0,0,const CompanyDayIssue(CompanyDayIssueReason.absent,'')),throwsStateError);
 });
 test('incident does not count as delivered; next stop advances and route stays incomplete',(){
  final day=CompanyOwnFleetDaySession();day.accept();day.startRoute(0);
  day.reportIssue(0,0,const CompanyDayIssue(CompanyDayIssueReason.absent,''));
  expect(day.completedDeliveries,0);expect(day.nextIndex,1);expect(day.incidentDeliveries,1);
  for(var i=1;i<4;i++){day.simulateDelivery(0,i);}
  day.closeRoute(0);expect(day.routeClosed(0),isTrue);expect(day.routeDelivered(0),isFalse);expect(day.activeRoute,1);
  day.reportIssue(0,1,const CompanyDayIssue(CompanyDayIssueReason.notPerformed,'Corrección del conductor'));
  expect(day.completedDeliveries,2);expect(day.notPerformedDeliveries,1);
  expect(day.legs(CompanyDayStopState.delivered),{2,3});
  day.closeRouteIncomplete(1,const CompanyDayIssue(CompanyDayIssueReason.notPerformed,'Fin de jornada'));
  expect(day.notPerformedDeliveries,5);expect(day.activeRoute,2);
 });
 testWidgets('owner closes day with remaining stops preserved instead of claiming delivery',(tester)async{
  tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
  addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home:CompanyOwnFleetDayPreviewScreen(current:()=>true,mapLoader:()=>Future.error(StateError('FIXTURE_MAP_OFFLINE')))));
  await tester.pumpAndSettle();
  final close=find.byKey(const ValueKey('own-fleet-close-day'));
  await tester.ensureVisible(close);await tester.tap(close);await tester.pumpAndSettle();
  expect(find.text('3 entrega(s) sin realizar. No se marcarán como entregadas.'),findsOneWidget);
  expect(tester.widget<FilledButton>(find.byKey(const ValueKey('own-fleet-issue-confirm'))).onPressed,isNull);
  await tester.tap(find.text('Fin de jornada'));await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('own-fleet-issue-confirm')));await tester.pumpAndSettle();
  expect(find.text('Jornada cerrada · incompleta'),findsOneWidget);
  expect(find.text('11/15'),findsOneWidget);expect(find.text('4 no realizadas'),findsOneWidget);
  expect(find.byKey(const ValueKey('own-fleet-preview-start')),findsNothing);expect(find.byKey(const ValueKey('own-fleet-close-day')),findsNothing);
  final route=find.byKey(const ValueKey('own-fleet-preview-route-4'));
  await tester.scrollUntilVisible(route,200);await tester.ensureVisible(route);await tester.tap(route);await tester.pumpAndSettle();
  final stop=find.byKey(const ValueKey('own-fleet-stop-3-0'));await tester.scrollUntilVisible(stop,150);await tester.ensureVisible(stop);await tester.tap(stop);await tester.pumpAndSettle();
  expect(find.text('Ruta 4 · No realizada'),findsOneWidget);expect(find.byKey(const ValueKey('own-fleet-report-incident')),findsNothing);
  expect(tester.takeException(),isNull);
 });

 testWidgets('report absent customer and continue to next pending stop without incrementing delivered',(tester)async{
  tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
  addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home:CompanyOwnFleetDayPreviewScreen(current:()=>true,mapLoader:()=>Future.error(StateError('FIXTURE_MAP_OFFLINE')))));
  await tester.pumpAndSettle();
  Future<void> tapKey(String key)async{
   final f=find.byKey(ValueKey(key));if(f.evaluate().isEmpty)await tester.scrollUntilVisible(f,200);
   await Scrollable.ensureVisible(tester.element(f),alignment:.5);await tester.pumpAndSettle();await tester.tap(f);await tester.pumpAndSettle();
  }
  await tapKey('own-fleet-preview-start');await tapKey('own-fleet-preview-deliver');
  expect(find.text('Entrega 13 de 15'),findsOneWidget);
  await tapKey('own-fleet-report-incident');
  expect(find.text('Cliente ausente'),findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('own-fleet-issue-confirm')));await tester.pumpAndSettle();
  expect(find.text('Jornada aceptada · Ruta 4 de 4'),findsOneWidget);
  expect(find.text('11/15'),findsOneWidget);
  final next=find.text('Entrega 14 de 15');if(next.evaluate().isEmpty)await tester.scrollUntilVisible(next,150);
  expect(next,findsOneWidget);
  final map=find.byType(CompanyPreviewStreetMap);if(map.evaluate().isEmpty)await tester.scrollUntilVisible(map,150);
  expect(tester.widget<CompanyPreviewStreetMap>(map).incidentLegs,{0});
  expect(tester.takeException(),isNull);
 });
 test('owner preview rehearses an entire local route without any service client', () async {
  final session=CompanyOwnerPreviewSession(now: now);
  final offer=(await session.load()).single;
  expect(offer.state,'pending');
  await expectLater(session.respond(offer.id,true,false),throwsStateError);
  expect(await session.respond(offer.id,true,true),'assigned_company');
  final assigned=(await session.load()).single;
  final route=await session.itinerary(assigned.executionId!);
  expect(route.stops.length,2);
  await expectLater(session.transition(route.executionId,'start',false),throwsStateError);
  await session.transition(route.executionId,'start',true);
  await expectLater(session.transition(route.executionId,'finish',true),throwsStateError);
  for(final stop in route.stops) {
   await session.confirmDelivery(route.executionId,stop.id,'local','Ejemplo',Uint8List.fromList([1]),Uint8List.fromList([2]));
  }
  expect((await session.itinerary(route.executionId)).stops.every((s)=>s.delivered),isTrue);
  await session.transition(route.executionId,'finish',true);
  expect((await session.load()).single.state,'completed_company');
 });
 testWidgets('private preview is visibly labeled and uses the same Paquetería screen',(tester)async{
  final session=CompanyOwnerPreviewSession(now:now);
  await tester.pumpWidget(MaterialApp(home:CompanyPrivateOffersScreen(
   now:()=>now,current:()=>true,isPreview:true,load:session.load,respond:session.respond,
   itinerary:session.itinerary,transition:session.transition,confirmDelivery:session.confirmDelivery,
  )));
  await tester.pumpAndSettle();
  expect(find.text('Paquetería'),findsOneWidget);
  expect(find.textContaining('PRUEBA PRIVADA'),findsOneWidget);
  expect(find.text('2 entregas'),findsOneWidget);
  expect(find.text('Neto: 6672.50 CUP'),findsOneWidget);
 });
 test('historical detail projection rejects wrong ordinal, malformed numbers and unrecognized fields',(){
  final row=<String,dynamic>{'ordinal':13,'recipient':'Receptor sintético','phone':'+5350000000','alternate':'+5370000000','address':'Dirección sintética','note':null,'products':['1 × Producto sintético']};
  expect(CompanyPreviewStopContact.fromMap(row,13)?.products.single,'1 × Producto sintético');
  expect(CompanyPreviewStopContact.fromMap(row,14),isNull);
  expect(CompanyPreviewStopContact.fromMap({...row,'phone':'javascript:alert(1)'},13),isNull);
  expect(CompanyPreviewStopContact.fromMap({...row,'price':1},13),isNull);
  expect(CompanyPreviewStopContact.fromMap({...row,'products':[]},13)?.products,isEmpty);
 });
 testWidgets('private historical stop loads only matching ordinal and clears on revoked access',(tester)async{
  tester.view.physicalSize=const Size(390,850);tester.view.devicePixelRatio=1;
  addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  var active=true;final requests=<int>[];
  await tester.pumpWidget(MaterialApp(home:CompanyOwnFleetDayPreviewScreen(current:()=>active,mapLoader:()=>Future.error(StateError('FIXTURE_MAP_OFFLINE')),contactLoader:(n)async{requests.add(n);return CompanyPreviewStopContact.fromMap({'ordinal':n,'recipient':'Receptor sintético','phone':'+5350000000','alternate':'+5370000000','address':'Dirección sintética','note':null,'products':['1 × Producto sintético']},n);})));
  await tester.pumpAndSettle();
  final route=find.byKey(const ValueKey('own-fleet-preview-route-4'));
  await tester.scrollUntilVisible(route,200);await tester.ensureVisible(route);await tester.tap(route);await tester.pumpAndSettle();
  final stop=find.byKey(const ValueKey('own-fleet-stop-3-0'));
  await tester.scrollUntilVisible(stop,150);await tester.ensureVisible(stop);await tester.tap(stop);await tester.pumpAndSettle();
  expect(requests,[13]);expect(find.text('Receptor sintético'),findsOneWidget);
  expect(find.byKey(const ValueKey('own-fleet-call-primary')),findsOneWidget);
  expect(find.byKey(const ValueKey('own-fleet-call-alternate')),findsOneWidget);
  final item=find.text('1 × Producto sintético');if(item.evaluate().isEmpty)await tester.scrollUntilVisible(item,150);
  expect(item,findsOneWidget);
  active=false;await tester.pump(const Duration(seconds:1));await tester.pumpAndSettle();
  expect(find.text('Receptor sintético'),findsNothing);expect(find.text('El acceso ya no está disponible.'),findsOneWidget);
  await tester.pumpWidget(const SizedBox.shrink());
 });
 test('strict offer projection and deterministic response keys',(){
  final o=CompanyPrivateOffer.fromMap(row())!;
  expect(o.actionableAt(now),isTrue);expect(o.netCents,125000);
  expect(o.actionableAt(now.add(const Duration(hours:1))),isFalse);
  expect(CompanyPrivateOffer.fromMap({...row(),'native_assignment':true}),isNull);
  expect(CompanyPrivateOffer.fromMap({...row(),'offer_id':'bad'}),isNull);
  expect(companyPrivateOfferResponseKey(id,other,true),companyPrivateOfferResponseKey(id,other,true));
  expect(companyPrivateOfferResponseKey(id,other,true),isNot(companyPrivateOfferResponseKey(id,other,false)));
 });

 Map<String,dynamic> stop(int ordinal,String stopId)=> {
   'parcel_id':stopId,'ordinal':ordinal,'recipient_name':'Receptor fixture $ordinal',
   'address':'Dirección fixture','phone':'55550000','reference':'Esquina fixture',
   'delivered':false,
 };
 test('contents RPC is opt-in and legacy does not probe v4',(){
   expect(companyPrivateItineraryRpc(contentsV4:false),'driver_get_tuktuk_company_itinerary_v3');
   expect(companyPrivateItineraryRpc(contentsV4:true),'driver_get_tuktuk_company_itinerary_v4');
   expect(companyPrivateItineraryRpc(),companyItineraryContentsV4BuildEnabled?
     'driver_get_tuktuk_company_itinerary_v4':'driver_get_tuktuk_company_itinerary_v3');
 });
 test('private stop contents preserve optional legacy fields and validate exact typed manifest',(){
   final legacy=CompanyDeliveryStop.fromMap(stop(1,id))!;
   expect(legacy.orderRef,isNull);expect(legacy.packageCount,isNull);expect(legacy.products,isNull);expect(legacy.observations,isNull);expect(legacy.supplier,isNull);
   final rowWithContents={...stop(1,id),'order_ref':'PED-FIXTURE','supplier':'Proveedor ABC fixture','package_count':2,'observations':'Avisar al llegar (fixture)','products':[
     {'name':'Huevos fixture','quantity':'2','unit':'cartones'},
     {'name':'Queso fixture','quantity':'1.25','unit':'kg','private_cost':999},
     {'name':'Bolsa fixture','quantity':null,'unit':null},
   ]};
   final parsed=CompanyDeliveryStop.fromMap(rowWithContents)!;
   expect(parsed.orderRef,'PED-FIXTURE');expect(parsed.supplier,'Proveedor ABC fixture');expect(parsed.packageCount,2);expect(parsed.observations,'Avisar al llegar (fixture)');
   expect(parsed.products!.map((p)=>p.name),['Huevos fixture','Queso fixture','Bolsa fixture']);
   expect(parsed.products![1].quantity,'1.25');expect(parsed.products![1].unit,'kg');
   expect(parsed.products![2].quantity,isNull);
   expect(()=>parsed.products!.clear(),throwsUnsupportedError);
   expect(CompanyDeliveryStop.fromMap({...stop(1,id),'products':[]})!.products,isEmpty);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'package_count':0}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'package_count':'2'}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'products':[{'name':'Fixture','quantity':'-1'}]}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'products':[{'name':'Fixture','quantity':2}]}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'products':{}}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'order_ref':123}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'observations':123}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'supplier':123}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'supplier':'=formula'}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'supplier':List.filled(121,'X').join()}),isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'supplier':null})!.supplier,isNull);
   expect(CompanyDeliveryStop.fromMap({...rowWithContents,'supplier':'  aBc  '})!.supplier,'aBc');
   expect(CompanyExecutionItinerary.fromMap({'execution_id':other,'pickup':{'address':'Almacén fixture'},'stops':[rowWithContents]},id),isNull);
 });
 testWidgets('private stop displays every recorded product only on authorized itinerary',(tester)async{
   tester.view.physicalSize=const Size(412,1100);tester.view.devicePixelRatio=1;
   addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
   var authorized=true; final offer=CompanyPrivateOffer(id:id,departure:now,expires:now,
     deliveries:2,netCents:200,supportIncluded:false,state:'assigned_company',executionId:other);
   final itinerary=CompanyExecutionItinerary.fromMap({
     'execution_id':other,'pickup':{'address':'Almacén fixture'},'stops':[
       {...stop(1,id),'order_ref':'PED-FIXTURE','supplier':'Proveedor ABC fixture','package_count':2,'observations':'Avisar al llegar (fixture)','products':[
          {'name':'Huevos fixture','quantity':'2','unit':'cartones'},
          {'name':'Queso fixture','quantity':'1.25','unit':'kg'},
       ]},stop(2,other),
     ],
   },other)!;
   Widget screen()=>MaterialApp(home:CompanyPrivateOffersScreen(
      current:()=>authorized,load:()async=>[offer],respond:(_,__,___)async=>'declined',
      itinerary:(execution)async{expect(execution,other);return itinerary;},
      transition:(_,__,___)async{}));
   await tester.pumpWidget(screen());await tester.pumpAndSettle();
   expect(find.text('PED-FIXTURE'),findsNothing);
   expect(find.textContaining('Huevos fixture'),findsNothing);
   await tester.tap(find.text('Ver recorrido'));await tester.pumpAndSettle();
   expect(find.text('Pedido: PED-FIXTURE'),findsOneWidget);
   expect(find.text('Proveedor: Proveedor ABC fixture'),findsOneWidget);
   expect(find.textContaining('Proveedor:'),findsOneWidget);
   expect(find.text('Bultos: 2'),findsOneWidget);
   expect(find.text('Observaciones: Avisar al llegar (fixture)'),findsOneWidget);
   expect(find.text('Huevos fixture · 2 · cartones'),findsOneWidget);
   expect(find.text('Queso fixture · 1.25 · kg'),findsOneWidget);
   expect(find.text('Productos: sin informar'),findsOneWidget);
   authorized=false;await tester.pumpWidget(screen());await tester.pumpAndSettle();
   expect(find.textContaining('Huevos fixture'),findsNothing);
   expect(find.text('Pedido: PED-FIXTURE'),findsNothing);
   expect(find.textContaining('Proveedor:'),findsNothing);
   expect(tester.takeException(),isNull);
 });
 testWidgets('manual jornada shares only with explicit consent and unavailable public shift',(tester)async{
  var allowed=false,shared=false;final writes=<bool>[];
  Widget page()=>MaterialApp(home:CompanyManualTrackingScreen(
    journals:const [CompanyManualTrackingJournal(id,'Empresa fixture','2030-01-02')],current:()=>true,
    canStart:()=>allowed,sharing:(_)=>shared,share:(journal,enabled)async{expect(journal,id);writes.add(enabled);shared=enabled;return enabled;}));
  await tester.pumpWidget(page());await tester.pumpAndSettle();
  expect(find.textContaining('desactiva Trabajando'),findsOneWidget);
  final toggle=find.byType(SwitchListTile);
  expect(tester.widget<SwitchListTile>(toggle).onChanged,isNull);expect(writes,isEmpty);
  allowed=true;await tester.pumpWidget(page());await tester.pumpAndSettle();
  await tester.tap(toggle);await tester.pumpAndSettle();expect(writes,[true]);
  await tester.tap(toggle);await tester.pumpAndSettle();expect(writes,[true,false]);
 });
 testWidgets('GPS sharing is explicit only after private start and can be revoked',(tester)async{
   tester.view.physicalSize=const Size(412,900);tester.view.devicePixelRatio=1;
   addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
   final writes=<bool>[];
   final offer=CompanyPrivateOffer(id:id,departure:now,expires:now,deliveries:1,netCents:200,
      supportIncluded:false,state:'in_progress_company',executionId:other);
   const itinerary=CompanyExecutionItinerary(other,'Almacén fixture',[
      CompanyDeliveryStop(id:id,ordinal:1,recipient:'Receptor fixture',address:'Dirección fixture',phone:'fixture',alternate:null,reference:'fixture',delivered:false)]);
   await tester.pumpWidget(MaterialApp(home:CompanyPrivateOffersScreen(
      current:()=>true,load:()async=>[offer],respond:(a,b,c)async=>'declined',itinerary:(_)async=>itinerary,
      transition:(a,b,c)async{},shareLocation:(execution,share)async{expect(execution,other);writes.add(share);return share;})));
   await tester.pumpAndSettle();
   expect(writes,isEmpty);expect(find.byType(SwitchListTile),findsNothing);
   await tester.tap(find.text('Ver recorrido'));await tester.pumpAndSettle();
   final sharing=find.byType(SwitchListTile);await tester.ensureVisible(sharing);expect(tester.widget<SwitchListTile>(sharing).value,isFalse);
   await tester.tap(sharing);await tester.pumpAndSettle();expect(writes,[true]);
   await tester.ensureVisible(sharing);await tester.tap(sharing);await tester.pumpAndSettle();expect(writes,[true,false]);
   expect(tester.widget<SwitchListTile>(sharing).value,isFalse);
 });
 testWidgets('private ticket shows net only and pending response, not confirmed service',(tester)async{
  var state='pending'; bool current=true;
  await tester.pumpWidget(MaterialApp(home:CompanyPrivateOffersScreen(
    now:()=>now,current:()=>current,load:()async=>[CompanyPrivateOffer.fromMap(row(state))!],
    itinerary:(_)async=>throw StateError('not assigned'),
    transition:(_,__,___)async=>throw StateError('not assigned'),
    respond:(offer,accept,helper)async{expect(offer,id);expect(accept,isTrue);state='accepted_pending_native';return state;}
  )));
  await tester.pumpAndSettle();
  expect(find.text('4 entregas'),findsOneWidget);
  expect(find.text('Neto: 1250.00 CUP'),findsOneWidget);
  expect(find.textContaining('300000'),findsNothing);
  expect(find.textContaining('private'),findsNothing);
  await tester.tap(find.text('Me interesa'));await tester.pumpAndSettle();
  expect(find.textContaining('todavía no es una asignación'),findsOneWidget);
  expect(find.text('Me interesa'),findsNothing);
  current=false;await tester.tap(find.byTooltip('Actualizar'));await tester.pumpAndSettle();
  expect(find.text('4 entregas'),findsNothing);
 });
 test('direct ticket requires exact assignment marker and helper flag',(){
   expect(CompanyPrivateOffer.fromMap(row('assigned_company')),isNull);
   final x=CompanyPrivateOffer.fromMap({...row('assigned_company'),'company_assignment':true,'execution_id':other,'helper_required':true})!;
   expect(x.hasExecution,isTrue);expect(x.helperRequired,isTrue);
   expect(CompanyPrivateOffer.fromMap({...row(),'company_assignment':true,'execution_id':other,'helper_required':true}),isNull);
 });
 testWidgets('helper confirmation gates acceptance, and private itinerary only follows assignment',(tester)async{
  var state='pending';var started=false;
  Map<String,dynamic> data()=>{...row(state),'helper_required':true,
     'execution_id':state=='pending'?null:other,'company_assignment':state!='pending'};
  final itinerary=CompanyExecutionItinerary(other,'Almacén',List.generate(4,(i)=>CompanyDeliveryStop(
     id:'10000000-0000-4000-8000-00000000000${i+3}',ordinal:i+1,recipient:'Persona ${i+1}',
     address:'Dirección',phone:'55550000',alternate:null,reference:'Esquina',delivered:false)));
  await tester.pumpWidget(MaterialApp(home:CompanyPrivateOffersScreen(
    now:()=>now,current:()=>true,load:()async=>[CompanyPrivateOffer.fromMap(data())!],
    respond:(offer,accept,helper)async{expect(helper,isTrue);state='assigned_company';return state;},
    itinerary:(execution)async{expect(execution,other);return itinerary;},
    transition:(execution,event,helper)async{expect(execution,other);expect(event,'start');expect(helper,isTrue);started=true;state='in_progress_company';}
  )));
  await tester.pumpAndSettle();
  expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Me interesa')).onPressed,isNull);
  expect(find.text('Ver recorrido'),findsNothing);
  await tester.tap(find.text('Confirmo que cuento con un ayudante'));await tester.pumpAndSettle();
  await tester.tap(find.text('Me interesa'));await tester.pumpAndSettle();
  expect(find.text('Asignación confirmada'),findsOneWidget);
  await tester.tap(find.text('Ver recorrido'));await tester.pumpAndSettle();
  expect(find.text('Recogida: Almacén'),findsOneWidget);
  await tester.ensureVisible(find.text('Iniciar recorrido'));await tester.pumpAndSettle();
  expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Iniciar recorrido')).onPressed,isNull);
  await tester.ensureVisible(find.text('Mi ayudante está presente'));await tester.pumpAndSettle();
  await tester.tap(find.text('Mi ayudante está presente'));await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Iniciar recorrido'));
  await tester.tap(find.text('Iniciar recorrido'));await tester.pumpAndSettle();
  expect(started,isTrue);expect(find.text('En servicio'),findsOneWidget);
 });
 testWidgets('receipt does not submit without the name, signature and photo',(tester)async{
   var calls=0;
   await tester.pumpWidget(MaterialApp(home:Scaffold(body:CompanyDeliveryReceiptDialog(
      current:()=>true,submit:(_,__,___,____)async{calls++;}))));
   await tester.tap(find.text('Confirmar entrega'));await tester.pumpAndSettle();
   expect(calls,0);
   expect(find.text('Completa el nombre, la firma y la foto de entrega.'),findsOneWidget);
 });
}
