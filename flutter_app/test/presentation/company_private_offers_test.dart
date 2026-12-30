import 'dart:typed_data';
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
 test('strict offer projection and deterministic response keys',(){
  final o=CompanyPrivateOffer.fromMap(row())!;
  expect(o.actionableAt(now),isTrue);expect(o.netCents,125000);
  expect(o.actionableAt(now.add(const Duration(hours:1))),isFalse);
  expect(CompanyPrivateOffer.fromMap({...row(),'native_assignment':true}),isNull);
  expect(CompanyPrivateOffer.fromMap({...row(),'offer_id':'bad'}),isNull);
  expect(companyPrivateOfferResponseKey(id,other,true),companyPrivateOfferResponseKey(id,other,true));
  expect(companyPrivateOfferResponseKey(id,other,true),isNot(companyPrivateOfferResponseKey(id,other,false)));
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
