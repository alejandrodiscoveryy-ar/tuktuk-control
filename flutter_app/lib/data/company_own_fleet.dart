part of '../main.dart';

/// Separate company-owned fleet. Web only and default disabled.
const ownFleetDriverBuildEnabled = kIsWeb &&
    bool.fromEnvironment('TUKTUK_OWN_FLEET_DRIVER_ENABLED');
String _fleetText(Object? v,int max) {
  if(v is! String||v.trim().isEmpty||v.length>max)throw const FormatException('OWN_FLEET_DATA');
  return v.trim();
}
String? _fleetOptionalText(Object? v,int max)=>v==null?null:_fleetText(v,max);
String _fleetUuid(Object? v) {
  if(v is! String||!_openScheduledUuid(v))throw const FormatException('OWN_FLEET_ID');
  return v.toLowerCase();
}
int _fleetInt(Object? v,int min,int max) {
  if(v is! num||!v.isFinite||v!=v.toInt()||v<min||v>max)throw const FormatException('OWN_FLEET_NUMBER');
  return v.toInt();
}
Map<dynamic,dynamic> _fleetMap(Object? v) {
  if(v is! Map)throw const FormatException('OWN_FLEET_DATA');
  return v;
}
List<dynamic> _fleetList(Object? v,int max,{int min=0}) {
  if(v is! List||v.length<min||v.length>max)throw const FormatException('OWN_FLEET_DATA');
  return v;
}
String _fleetStatus(Object? v) {
  if(!const {'pending','delivered','incident','not_performed'}.contains(v))throw const FormatException('OWN_FLEET_STATUS');
  return v as String;
}
String _fleetDayState(Object? v) {
  if(!const {'assigned','started','closed_complete','closed_incomplete'}.contains(v))throw const FormatException('OWN_FLEET_STATE');
  return v as String;
}

class OwnFleetDayRow {
  OwnFleetDayRow._(this.executionId,this.preselectionId,this.state,this.orgName,this.ordinal,
    this.stopCount,this.blockCount,this.plannedMeters,this.plannedSeconds,this.vehicleCode,this.departLocal,
    this.closedAt,this.canRequestStart,this.delivered,this.incidents,this.notPerformed);
  final String? executionId,preselectionId,vehicleCode,departLocal;
  final String state,orgName;
  final int ordinal,stopCount,plannedMeters,plannedSeconds;
  final int? blockCount,delivered,incidents,notPerformed;
  final DateTime? closedAt;
  final bool canRequestStart;
  bool get isClosed=>state.startsWith('closed_');
  static OwnFleetDayRow parse(Object? raw) {
    final x=_fleetMap(raw),state=_fleetDayState(x['state']);
    final assigned=state=='assigned',closed=state.startsWith('closed_');
    final exec=x['execution_id']==null?null:_fleetUuid(x['execution_id']);
    final pre=x['preselection_id']==null?null:_fleetUuid(x['preselection_id']);
    if((assigned&&(exec!=null||pre==null||x['can_request_start'] is! bool))||
       (!assigned&&exec==null)||(state=='started'&&pre==null)){throw const FormatException('OWN_FLEET_DAY');}
    final count=_fleetInt(x['stop_count'],1,50),delivered=closed?_fleetInt(x['delivered'],0,count):null,
      incidents=closed?_fleetInt(x['incidents'],0,count):null,missing=closed?_fleetInt(x['not_performed'],0,count):null;
    if(closed&&(delivered!+incidents!+missing! !=count||(state=='closed_complete')!=(delivered==count)||
       x['actual_distance_m']!=null||x['actual_duration_s']!=null)){throw const FormatException('OWN_FLEET_DAY');}
    final departure=_openScheduledLocalLabel(x['depart_local']),end=_openScheduledInstant(x['closed_at']);
    if((assigned&&departure==null)||(closed&&end==null))throw const FormatException('OWN_FLEET_DATE');
    return OwnFleetDayRow._(exec,pre,state,_fleetText(x['org_name'],160),_fleetInt(x['route_ordinal'],1,50),count,
      assigned?_fleetInt(x['block_count'],1,count):null,_fleetInt(x['planned_distance_m'],0,500000),
      _fleetInt(x['planned_duration_s'],0,360000),_fleetOptionalText(x['vehicle_code'],100),departure,end,
      assigned&&x['can_request_start']==true,delivered,incidents,missing);
  }
}
class OwnFleetPoint {
  OwnFleetPoint._(this.longitude,this.latitude);
  final double longitude,latitude;
  List<int> get microDegrees=>[(longitude*1000000).round(),(latitude*1000000).round()];
  static OwnFleetPoint parse(Object? raw) {
    final x=_fleetMap(raw),lat=x['lat'],lon=x['lon'];
    if(lat is! num||lon is! num||!lat.isFinite||!lon.isFinite||lat< -90||lat>90||lon< -180||lon>180)throw const FormatException('OWN_FLEET_POINT');
    return OwnFleetPoint._(lon.toDouble(),lat.toDouble());
  }
}
class OwnFleetMapStop {
  OwnFleetMapStop._(this.ordinal,this.parcelKey,this.status,this.point,this.meters,this.seconds);
  final int ordinal,meters,seconds;
  final String parcelKey,status;
  final OwnFleetPoint point;
}
class OwnFleetItinerary {
  OwnFleetItinerary._(this.executionId,this.pickupLabel,this.pickup,this.stops,this.blockLengths,this.plannedMeters,this.plannedSeconds);
  final String executionId,pickupLabel;
  final OwnFleetPoint pickup;
  final List<OwnFleetMapStop> stops;
  final List<int> blockLengths;
  final int plannedMeters,plannedSeconds;
  static OwnFleetItinerary parse(Object? raw,String expected) {
    final x=_fleetMap(raw),pickup=_fleetMap(x['pickup']);
    if(_fleetUuid(x['execution_id'])!=expected||x['route_source']!='reviewed_road_estimate'||
       x['actual_distance_m']!=null||x['actual_duration_s']!=null){throw const FormatException('OWN_FLEET_ROUTE');}
    final stops=<OwnFleetMapStop>[],seen=<String>{};
    for(final v in _fleetList(x['stops'],50,min:1)){
      final z=_fleetMap(v),i=_fleetInt(z['ordinal'],1,50),key=_fleetText(z['parcel_key'],80);
      if(i!=stops.length+1||!seen.add(key))throw const FormatException('OWN_FLEET_ORDER');
      stops.add(OwnFleetMapStop._(i,key,_fleetStatus(z['status']),OwnFleetPoint.parse(z['point']),
        _fleetInt(z['distance_m'],0,500000),_fleetInt(z['duration_seconds'],0,360000)));
    }
    final blocks=<int>[];var offset=0;
    for(final v in _fleetList(x['blocks'],50,min:1)){
      final z=_fleetMap(v),items=_fleetList(z['parcel_keys'],50,min:1);
      if(_fleetInt(z['ordinal'],1,50)!=blocks.length+1||_fleetInt(z['offset'],0,49)!=offset||
         offset+items.length>stops.length){throw const FormatException('OWN_FLEET_BLOCK');}
      for(final key in items){if(key!=stops[offset++].parcelKey)throw const FormatException('OWN_FLEET_BLOCK');}
      blocks.add(items.length);
    }
    final m=_fleetInt(x['planned_distance_m'],0,500000),s=_fleetInt(x['planned_duration_s'],0,360000);
    if(offset!=stops.length||stops.fold<int>(0,(n,x)=>n+x.meters)!=m||
       stops.fold<int>(0,(n,x)=>n+x.seconds)!=s){throw const FormatException('OWN_FLEET_ROUTE');}
    return OwnFleetItinerary._(expected,_fleetText(pickup['label'],300),OwnFleetPoint.parse(pickup['point']),
      List.unmodifiable(stops),List.unmodifiable(blocks),m,s);
  }
}
class OwnFleetProduct {
  OwnFleetProduct._(this.name,this.quantity,this.unit);
  final String name;
  final String? quantity,unit;
  static OwnFleetProduct parse(Object? raw) {
    final x=_fleetMap(raw),q=_fleetOptionalText(x['quantity'],12);
    if(q!=null&&(!RegExp(r'^[0-9]{1,7}(\.[0-9]{1,3})?$').hasMatch(q)||(double.tryParse(q)??0)<=0))throw const FormatException('OWN_FLEET_PRODUCT');
    return OwnFleetProduct._(_fleetText(x['name'],240),q,_fleetOptionalText(x['unit'],40));
  }
}
class OwnFleetStopCard {
  OwnFleetStopCard._(this.executionId,this.ordinal,this.parcelKey,this.status,this.recipient,this.phone,
    this.alternate,this.address,this.reference,this.orderRef,this.packageCount,this.products,this.contentsRecorded,this.windowFrom,this.windowUntil);
  final String executionId,parcelKey,status,recipient,phone,address,reference;
  final String? alternate,orderRef,windowFrom,windowUntil;
  final int ordinal;
  final int? packageCount;
  final List<OwnFleetProduct>? products;
  final bool contentsRecorded;
  static OwnFleetStopCard parse(Object? raw,String expected,int stop) {
    final x=_fleetMap(raw),phone=_fleetText(x['phone'],16),alt=_fleetOptionalText(x['alternate_phone'],16);
    if(_fleetUuid(x['execution_id'])!=expected||_fleetInt(x['ordinal'],1,50)!=stop||
       !RegExp(r'^\+?[0-9]{8,15}$').hasMatch(phone)||(alt!=null&&!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(alt))||
       x['contents_recorded'] is! bool){throw const FormatException('OWN_FLEET_CARD');}
    final recorded=x['contents_recorded']==true;
    if(recorded!=(x['products'] is List)||(!recorded&&(x['products']!=null||x['package_count']!=null||x['order_ref']!=null)))throw const FormatException('OWN_FLEET_CONTENTS');
    final products=recorded?List<OwnFleetProduct>.unmodifiable(_fleetList(x['products'],100).map(OwnFleetProduct.parse)):null;
    return OwnFleetStopCard._(expected,stop,_fleetText(x['parcel_key'],80),_fleetStatus(x['status']),
      _fleetText(x['recipient_name'],120),phone,alt,_fleetText(x['address'],300),_fleetText(x['reference'],300),
      _fleetOptionalText(x['order_ref'],100),x['package_count']==null?null:_fleetInt(x['package_count'],1,500),
      products,recorded,_fleetOptionalText(x['window_from'],20),_fleetOptionalText(x['window_until'],20));
  }
}
class OwnFleetOutcome {
  OwnFleetOutcome._(this.ordinal,this.parcelKey,this.status,this.eventId,this.reason,this.note);
  final int ordinal;
  final String parcelKey,status;
  final String? eventId,reason,note;
}
class OwnFleetDayStatus {
  OwnFleetDayStatus._(this.executionId,this.state,this.closureId,this.delivered,this.incidents,this.notPerformed,this.pending,this.stops);
  final String executionId,state;
  final String? closureId;
  final int delivered,incidents,notPerformed,pending;
  final List<OwnFleetOutcome> stops;
  bool get closed=>state.startsWith('closed_');
  int? get nextOrdinal{for(final s in stops){if(s.status=='pending')return s.ordinal;}return null;}
  static OwnFleetDayStatus parse(Object? raw,String expected) {
    final x=_fleetMap(raw),state=_fleetDayState(x['state']);
    if(_fleetUuid(x['execution_id'])!=expected||state=='assigned'||x['actual_distance_m']!=null||x['actual_duration_s']!=null)throw const FormatException('OWN_FLEET_DAY');
    final stops=<OwnFleetOutcome>[],seen=<String>{};
    for(final v in _fleetList(x['stops'],50,min:1)){
      final z=_fleetMap(v),status=_fleetStatus(z['status']),key=_fleetText(z['parcel_key'],80),
       ordinal=_fleetInt(z['ordinal'],1,50),event=z['event_id']==null?null:_fleetUuid(z['event_id']);
      if(ordinal!=stops.length+1||!seen.add(key)||(status=='pending')!=(event==null))throw const FormatException('OWN_FLEET_DAY');
      stops.add(OwnFleetOutcome._(ordinal,key,status,event,_fleetOptionalText(z['reason'],80),_fleetOptionalText(z['note'],250)));
    }
    final count=_fleetInt(x['stop_count'],1,50),delivered=_fleetInt(x['delivered'],0,count),incidents=_fleetInt(x['incidents'],0,count),
      missing=_fleetInt(x['not_performed'],0,count),pending=_fleetInt(x['pending'],0,count),closure=x['closure_id']==null?null:_fleetUuid(x['closure_id']);
    if(count!=stops.length||[delivered,incidents,missing,pending].asMap().entries.any((v)=>
      v.value!=stops.where((s)=>s.status==['delivered','incident','not_performed','pending'][v.key]).length)||
      (state.startsWith('closed_'))!=(closure!=null)||(closure!=null&&pending!=0)||
      (state=='closed_complete')!=(closure!=null&&delivered==count)){throw const FormatException('OWN_FLEET_DAY');}
    return OwnFleetDayStatus._(expected,state,closure,delivered,incidents,missing,pending,List.unmodifiable(stops));
  }
}

String ownFleetRequestKey(String actor,String lane,List<Object?> fields) {
  final d=sha256.convert(utf8.encode(jsonEncode(['own-fleet-driver-v1',actor,lane,...fields]))).toString();
  return [d.substring(0,8),d.substring(8,12),'8${d.substring(13,16)}','8${d.substring(17,20)}',d.substring(20,32)].join('-');
}
class OwnFleetMediaResponse {
  const OwnFleetMediaResponse(this.status,this.data);
  final int status;
  final Object? data;
}
typedef OwnFleetRpc=Future<Object?> Function(String name,Map<String,dynamic> params);
typedef OwnFleetMedia=Future<OwnFleetMediaResponse> Function(Map<String,String> headers,Object body);
class OwnFleetApi {
  OwnFleetApi(SupabaseClient client):
    _enabled=ownFleetDriverBuildEnabled,_actor=(()=>client.auth.currentUser?.id),
    _rpc=((name,params) async=>await client.rpc(name,params:params)),
    _media=((headers,body) async {
      final r=await client.functions.invoke('own-fleet-delivery-media',headers:headers,body:body);
      return OwnFleetMediaResponse(r.status,r.data);
    });
  @visibleForTesting
  OwnFleetApi.forTesting({required bool enabled,required String? Function() actor,required OwnFleetRpc rpc,required OwnFleetMedia media}):
    _enabled=enabled,_actor=actor,_rpc=rpc,_media=media;
  final bool _enabled;
  final String? Function() _actor;
  final OwnFleetRpc _rpc;
  final OwnFleetMedia _media;
  // Only an ephemeral request handle and input digests, not name, contact or proof bytes.
  ({String actor,String execution,int stop,String request,String intent,String signatureDigest,String photoDigest})? _uploaded;
  String _session() {
    final a=_actor();
    if(!_enabled||a==null||!_openScheduledUuid(a)){_uploaded=null;throw StateError('OWN_FLEET_SESSION');}
    if(_uploaded!=null&&_uploaded!.actor!=a)_uploaded=null;
    return a;
  }
  void _current(String a) {if(_session()!=a)throw StateError('OWN_FLEET_SESSION');}
  Future<Object?> _call(String a,String name,Map<String,dynamic> params) async {
    _current(a);
    final x=await _rpc(name,params).timeout(const Duration(seconds:20));
    _current(a);return x;
  }
  Future<OwnFleetMediaResponse> _send(String a,Map<String,String> headers,Object body,{int seconds=20}) async {
    _current(a);
    final r=await _media(headers,body).timeout(Duration(seconds:seconds));
    _current(a);
    if(r.status!=200)throw StateError('OWN_FLEET_MEDIA');
    return r;
  }
  Future<bool> trackingShare(String execution,bool enabled) async {
    final a=_session(),id=_fleetUuid(execution);
    final value=await _call(a,'tuktuk_fleet_tracking_share_v2',{'p_execution':id,'p_share':enabled});
    if(value!=enabled)throw StateError('OWN_FLEET_TRACKING_CONSENT');
    return enabled;
  }
  Future<bool> trackingPublish(String execution,Position fix) async {
    final a=_session(),id=_fleetUuid(execution);
    if(!fix.latitude.isFinite||!fix.longitude.isFinite||!fix.accuracy.isFinite||fix.accuracy<0||fix.accuracy>300)throw StateError('OWN_FLEET_GPS');
    final value=await _call(a,'tuktuk_fleet_tracking_publish_v2',{'p_execution':id,'p_lat':fix.latitude,'p_lon':fix.longitude,'p_accuracy':fix.accuracy,'p_captured':fix.timestamp.toUtc().toIso8601String()});
    if(value is! bool)throw StateError('OWN_FLEET_TRACKING_GPS');
    return value;
  }
  Future<bool> ready() async {
    try{final a=_session();return await _call(a,'tuktuk_fleet_driver_ready_v1',{})==true;}catch(_){return false;}
  }
  Future<List<OwnFleetDayRow>> _list(String a)async{
    final raw=await _call(a,'tuktuk_fleet_driver_list_days_v1',{'p_limit':20});
    final rows=_fleetList(raw,20).map(OwnFleetDayRow.parse).toList(growable:false),keys=<String>{};
    for(final r in rows){
      if(!keys.add(r.executionId??[r.preselectionId,r.ordinal].join(':')))throw const FormatException('OWN_FLEET_DUPLICATE_DAY');
    }
    return List.unmodifiable(rows);
  }
  Future<List<OwnFleetDayRow>> listDays()=>_list(_session());
  Future<OwnFleetDayStatus> _read(String a,String id)async=>OwnFleetDayStatus.parse(
    await _call(a,'tuktuk_fleet_driver_day_read_v1',{'p_execution':id}),id);
  Future<OwnFleetDayStatus> readDay(String execution)=>_read(_session(),_fleetUuid(execution));
  Future<OwnFleetItinerary> itinerary(String execution)async{
    final a=_session(),id=_fleetUuid(execution);
    return OwnFleetItinerary.parse(await _call(a,'tuktuk_fleet_driver_itinerary_v1',{'p_execution':id}),id);
  }
  Future<OwnFleetStopCard> stopCard(String execution,int ordinal)async{
    final a=_session(),id=_fleetUuid(execution),stop=_fleetInt(ordinal,1,50);
    return OwnFleetStopCard.parse(await _call(a,'tuktuk_fleet_driver_stop_card_v1',{'p_execution':id,'p_stop':stop}),id,stop);
  }
  Future<String> start(OwnFleetDayRow row,{required bool confirmed})async{
    final a=_session();
    if(!confirmed||row.state!='assigned'||!row.canRequestStart||row.preselectionId==null)throw StateError('OWN_FLEET_START');
    final pre=row.preselectionId!,key=ownFleetRequestKey(a,'start',[pre,row.ordinal]);
    final id=_fleetUuid(await _call(a,'tuktuk_fleet_start_day_v1',{'p_preselection':pre,'p_route':row.ordinal,'p_key':key,'p_confirmed':true}));
    if(!(await _list(a)).any((x)=>x.executionId==id&&x.preselectionId==pre&&x.ordinal==row.ordinal&&x.state=='started'))throw StateError('OWN_FLEET_START_VERIFY');
    return id;
  }
  Future<OwnFleetDayStatus> report(String execution,int ordinal,{required String disposition,required String reason,
    String? note,String? corrects,required bool confirmed})async{
    final a=_session(),id=_fleetUuid(execution),stop=_fleetInt(ordinal,1,50),n=note?.trim();
    if(!confirmed||!const {'incident','not_performed'}.contains(disposition)||
      (disposition=='incident'&&!const {'client_absent','client_refused','address_wrong','vehicle_issue','other'}.contains(reason))||
      (disposition=='not_performed'&&reason!='not_performed')||
      ((reason=='other'||disposition=='not_performed'||corrects!=null)&&(n==null||n.isEmpty))||
      (n!=null&&n.length>250)||(corrects!=null&&!_openScheduledUuid(corrects))){throw StateError('OWN_FLEET_OUTCOME');}
    final key=ownFleetRequestKey(a,'outcome',[id,stop,disposition,reason,n,corrects]);
    final event=_fleetUuid(await _call(a,'tuktuk_fleet_record_outcome_v1',{'p_execution':id,'p_stop':stop,'p_key':key,'p_disposition':disposition,'p_reason':reason,'p_note':n==null||n.isEmpty?null:n,'p_receipt':null,'p_corrects':corrects,'p_confirmed':true}));
    final status=await _read(a,id);
    if(!status.stops.any((s)=>s.ordinal==stop&&s.eventId==event&&s.status==disposition))throw StateError('OWN_FLEET_OUTCOME_VERIFY');
    return status;
  }
  Future<OwnFleetDayStatus> close(String execution,String? reason,{required bool confirmed})async{
    final a=_session(),id=_fleetUuid(execution),n=reason?.trim();
    if(!confirmed||(n!=null&&n.length>250))throw StateError('OWN_FLEET_CLOSE');
    final key=ownFleetRequestKey(a,'close',[id]);
    final closure=_fleetUuid(await _call(a,'tuktuk_fleet_close_day_v1',{'p_execution':id,'p_key':key,'p_reason':n==null||n.isEmpty?null:n,'p_confirmed':true}));
    final status=await _read(a,id);
    if(!status.closed||status.closureId!=closure)throw StateError('OWN_FLEET_CLOSE_VERIFY');
    return status;
  }
  Future<OwnFleetDayStatus> confirmDelivery(String execution,int ordinal,String request,String name,
      Uint8List signature,Uint8List photo,{required bool confirmed})async{
    final a=_session(),id=_fleetUuid(execution),stop=_fleetInt(ordinal,1,50),key=_fleetUuid(request),n=name.trim();
    if(!confirmed||n.isEmpty||n.length>120||signature.isEmpty||signature.length>1048576||photo.isEmpty||photo.length>5242880)throw StateError('OWN_FLEET_RECEIPT');
    final signatureDigest=sha256.convert(signature).toString(),photoDigest=sha256.convert(photo).toString();
    var attempt=_uploaded;
    if(attempt==null||attempt.actor!=a||attempt.execution!=id||attempt.stop!=stop||attempt.request!=key){
      final prepared=_fleetMap((await _send(a,{'X-Entrega-Operacion':'prepare','Content-Type':'application/json'},{'execution':id,'stop':stop,'request':key})).data),intent=_fleetUuid(prepared['intent_id']);
      Future<void> upload(String kind,String mime,Uint8List bytes)async{
        final x=_fleetMap((await _send(a,{'X-Entrega-Operacion':'upload','Content-Type':mime,'X-Entrega-Ejecucion':id,'X-Entrega-Parada':'$stop','X-Entrega-Solicitud':key,'X-Entrega-Intento':intent,'X-Entrega-Evidencia':kind},bytes,seconds:45)).data);
        if(x['intent_id']!=intent||x['evidence']!=kind||x['verified']!=true)throw StateError('OWN_FLEET_RECEIPT');
      }
      await upload('signature','image/png',signature);await upload('photo','image/jpeg',photo);
      attempt=(actor:a,execution:id,stop:stop,request:key,intent:intent,signatureDigest:signatureDigest,photoDigest:photoDigest);_uploaded=attempt;
    }else if(attempt.signatureDigest!=signatureDigest||attempt.photoDigest!=photoDigest){
      throw StateError('OWN_FLEET_RECEIPT_CHANGED');
    }
    // A lost finalization response retries that exact already-uploaded intent.
    final result=_fleetMap((await _send(a,{'X-Entrega-Operacion':'finalize','Content-Type':'application/json'},{'execution':id,'stop':stop,'request':key,'intent':attempt.intent,'name':n,'confirmed':true})).data);
    _fleetUuid(result['receipt_id']);final event=_fleetUuid(result['event_id']);
    final status=await _read(a,id);
    if(!status.stops.any((s)=>s.ordinal==stop&&s.status=='delivered'&&s.eventId==event))throw StateError('OWN_FLEET_RECEIPT_VERIFY');
    _uploaded=null;return status;
  }
  Future<({String receiver,DateTime verifiedAt})> receiptSummary(String execution,int ordinal)async{
    final a=_session(),id=_fleetUuid(execution),stop=_fleetInt(ordinal,1,50);
    final x=_fleetMap((await _send(a,{'X-Entrega-Operacion':'read','Content-Type':'application/json'},{'execution':id,'stop':stop,'kind':'summary'})).data);
    _fleetUuid(x['receipt_id']);final time=_openScheduledInstant(x['verified_at']);
    if(time==null||x['signature']!=true||x['photo']!=true)throw StateError('OWN_FLEET_RECEIPT');
    return (receiver:_fleetText(x['receiver_name'],120),verifiedAt:time);
  }
  Future<Uint8List> receiptImage(String execution,int ordinal,String kind)async{
    final a=_session(),id=_fleetUuid(execution),stop=_fleetInt(ordinal,1,50);
    if(!const {'signature','photo'}.contains(kind))throw StateError('OWN_FLEET_RECEIPT');
    final r=await _send(a,{'X-Entrega-Operacion':'read','Content-Type':'application/json'},{'execution':id,'stop':stop,'kind':kind});
    final bytes=r.data;
    if(bytes is! Uint8List||bytes.isEmpty||bytes.length>(kind=='signature'?1048576:5242880))throw StateError('OWN_FLEET_RECEIPT');
    return Uint8List.fromList(bytes);
  }
}
