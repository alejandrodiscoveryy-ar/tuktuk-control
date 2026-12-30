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
    respond:(offer,accept)async{expect(offer,id);expect(accept,isTrue);state='accepted_pending_native';return state;}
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
}
