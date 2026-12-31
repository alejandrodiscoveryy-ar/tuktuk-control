import 'dart:async';
import 'dart:typed_data';
import 'package:control_tuk_tuk/main.dart';
import 'package:flutter_test/flutter_test.dart';

const actor='10000000-0000-4000-8000-000000000001';
const execution='10000000-0000-4000-8000-000000000002';
const pre='10000000-0000-4000-8000-000000000003';
const intent='10000000-0000-4000-8000-000000000004';
const receipt='10000000-0000-4000-8000-000000000005';
const event='10000000-0000-4000-8000-000000000006';
const request='10000000-0000-4000-8000-000000000007';
Map<String,dynamic> row({bool started=false})=> {
  'execution_id':started?execution:null,'preselection_id':pre,'state':started?'started':'assigned',
  'org_name':'Mipyme ficticia','route_ordinal':1,'depart_local':'2030-01-02T08:00:00','vehicle_code':'Triciclo 1',
  'stop_count':15,'block_count':4,'planned_distance_m':15000,'planned_duration_s':1800,'can_request_start':true,
};
String status(int i)=>i<=11?'delivered':i==12?'not_performed':'pending';
Map<String,dynamic> itinerary()=> {
  'execution_id':execution,'route_source':'reviewed_road_estimate','actual_distance_m':null,'actual_duration_s':null,
  'pickup':{'label':'Almacén ficticio','point':{'lat':23.1,'lon':-82.4}},
  'planned_distance_m':15000,'planned_duration_s':1800,
  'blocks':[for(var i=0;i<4;i++){'ordinal':i+1,'offset':i*4,'parcel_keys':[for(var j=1;j<=(i==3?3:4);j++)'J${i*4+j}']}],
  'stops':[for(var i=1;i<=15;i++){'ordinal':i,'parcel_key':'J$i','point':{'lat':23.1,'lon':-82.4},'status':status(i),'distance_m':1000,'duration_seconds':120}],
};
Map<String,dynamic> card()=> {
  'execution_id':execution,'ordinal':13,'parcel_key':'J13','status':'pending','recipient_name':'Ficticio','phone':'50000000',
  'alternate_phone':'50000001','address':'Esquina ficticia','reference':'Referencia ficticia','order_ref':'REF-13',
  'package_count':null,'contents_recorded':true,
  'products':[{'name':'Producto A','quantity':'2','unit':'unidad'},{'name':'Producto B','quantity':'1','unit':'unidad'}],
};
Map<String,dynamic> day({bool delivered=false,bool closed=false})=>{
  'execution_id':execution,'state':closed?'closed_incomplete':'started','closure_id':closed?receipt:null,
  'actual_distance_m':null,'actual_duration_s':null,'stop_count':15,
  'delivered':delivered?12:11,'incidents':0,'not_performed':closed?4:1,'pending':closed?0:delivered?2:3,
  'stops':[for(var i=1;i<=15;i++){'ordinal':i,'parcel_key':'J$i',
    'status':closed&&i>12?'not_performed':delivered&&i==13?'delivered':status(i),
    'event_id':i<=12||closed||(delivered&&i==13)?event:null,'reason':null,'note':null}],
};
void main(){
 test('four consecutive blocks, independent products and no invented bultos',(){
  final route=OwnFleetItinerary.parse(itinerary(),execution);
  expect(route.blockLengths,[4,4,4,3]);expect(route.stops.length,15);
  expect(route.stops[11].status,'not_performed');expect(route.pickup.microDegrees,[-82400000,23100000]);
  expect(route.plannedMeters,15000);
  final c=OwnFleetStopCard.parse(card(),execution,13);
  expect(c.products!.map((p)=>p.quantity).toList(),['2','1']);
  expect(c.packageCount,isNull);expect(c.alternate,'50000001');
  final missing=card()..['products']=null..['contents_recorded']=false..['order_ref']=null;
  expect(OwnFleetStopCard.parse(missing,execution,13).products,isNull);
  expect(()=>OwnFleetStopCard.parse(card(),execution,12),throwsFormatException);
  final wrong=itinerary()..['actual_distance_m']=1000;
  expect(()=>OwnFleetItinerary.parse(wrong,execution),throwsFormatException);
  final b=itinerary();(b['blocks'][1]['parcel_keys'] as List)[0]='J1';
  expect(()=>OwnFleetItinerary.parse(b,execution),throwsFormatException);
  expect(OwnFleetDayStatus.parse(day(closed:true),execution).notPerformed,4);
 });
 test('default-disabled and switched session do not return or dispatch private data',()async{
  var calls=0;
  final blocked=OwnFleetApi.forTesting(enabled:false,actor:()=>actor,rpc:(unusedName,unusedParams)async{calls++;return true;},media:(unusedName,unusedParams)async{calls++;throw StateError('network');});
  expect(await blocked.ready(),false);expect(calls,0);
  await expectLater(()=>blocked.listDays(),throwsStateError);expect(calls,0);
  var current=actor;
  final wait=Completer<Object?>();
  final api=OwnFleetApi.forTesting(enabled:true,actor:()=>current,rpc:(unusedName,unusedParams)=>wait.future,media:(unusedName,unusedParams)async=>throw StateError('network'));
  final result=api.stopCard(execution,13);
  current=pre;wait.complete(card());
  await expectLater(result,throwsStateError);
 });
 test('explicit assigned start, exact readback, no native/radar/wallet methods',()async{
  final calls=<String>[];var started=false;
  final api=OwnFleetApi.forTesting(enabled:true,actor:()=>actor,rpc:(name,params)async{
    calls.add(name);
    switch(name){
      case 'tuktuk_fleet_driver_ready_v1':return true;
      case 'tuktuk_fleet_driver_list_days_v1':return [row(started:started)];
      case 'tuktuk_fleet_start_day_v1':
       expect(params['p_confirmed'],true);expect(params['p_preselection'],pre);
       expect(params['p_key'],ownFleetRequestKey(actor,'start',[pre,1]));started=true;return execution;
      default:throw StateError('unexpected RPC');
    }
  },media:(unusedName,unusedParams)async=>throw StateError('unexpected media'));
  expect(await api.ready(),true);
  final selected=(await api.listDays()).single;
  await expectLater(api.start(selected,confirmed:false),throwsStateError);
  expect(await api.start(selected,confirmed:true),execution);
  expect(calls.where((x)=>x=='tuktuk_fleet_start_day_v1').length,1);
  expect(calls.any((x)=>x.contains('wallet')||x.contains('radar')||x.contains('marketplace')),false);
 });
 test('lost finalize reply retries same already verified intent, not second upload',()async{
  final ops=<String>[];var first=true;
  final api=OwnFleetApi.forTesting(enabled:true,actor:()=>actor,rpc:(name,params)async{
    expect(name,'tuktuk_fleet_driver_day_read_v1');expect(params['p_execution'],execution);return day(delivered:true);
  },media:(headers,body)async{
    final op=headers['X-Entrega-Operacion']!;ops.add(op);
    if(op=='prepare')return const OwnFleetMediaResponse(200,{'intent_id':intent});
    if(op=='upload'){
      expect(headers['X-Entrega-Parada'],'13');expect(headers['X-Entrega-Intento'],intent);
      return OwnFleetMediaResponse(200,{'intent_id':intent,'evidence':headers['X-Entrega-Evidencia'],'verified':true});
    }
    expect(op,'finalize');expect((body as Map)['request'],request);expect(body['intent'],intent);
    if(first){first=false;throw StateError('lost response');}
    return const OwnFleetMediaResponse(200,{'receipt_id':receipt,'event_id':event});
  });
  final bytes=Uint8List.fromList([1,2,3,4]);
  await expectLater(api.confirmDelivery(execution,13,request,'Ficticio',bytes,bytes,confirmed:true),throwsStateError);
  await expectLater(api.confirmDelivery(execution,13,request,'Ficticio',Uint8List.fromList([5]),bytes,confirmed:true),throwsStateError);
  final saved=await api.confirmDelivery(execution,13,request,'Ficticio',bytes,bytes,confirmed:true);
  expect(saved.delivered,12);expect(ops,['prepare','upload','upload','finalize','finalize']);
 });
 test('closure is confirmed only with exact persisted server closure id',()async{
  final api=OwnFleetApi.forTesting(enabled:true,actor:()=>actor,rpc:(name,params)async{
    if(name=='tuktuk_fleet_close_day_v1'){expect(params['p_reason'],'Fin de jornada');return receipt;}
    expect(name,'tuktuk_fleet_driver_day_read_v1');return day(closed:true);
  },media:(unusedName,unusedParams)async=>throw StateError('no media'));
  final state=await api.close(execution,'Fin de jornada',confirmed:true);
  expect(state.closed,true);expect(state.delivered,11);expect(state.notPerformed,4);
 });
}
