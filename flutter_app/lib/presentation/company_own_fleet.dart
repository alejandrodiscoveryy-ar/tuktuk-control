part of '../main.dart';

Color _ownFleetStatusColor(String status)=>switch(status){
 'delivered'=>Colors.green.shade600,'incident'=>Colors.orange.shade700,
 'not_performed'=>Colors.grey.shade600,_=>Colors.blue.shade600,
};
String _ownFleetStatusLabel(String status)=>switch(status){
 'delivered'=>'Realizada','incident'=>'Incidencia','not_performed'=>'No realizada',_=>'Pendiente',
};
String _ownFleetKm(int meters)=>'${(meters/1000).toStringAsFixed(1).replaceAll('.',',')} km';
String _ownFleetMin(int seconds)=>'${(seconds/60).round()} min';
Color _ownFleetBlockColor(Iterable<String> states){
 final v=states.toList(growable:false);
 if(v.every((s)=>s=='delivered'))return _ownFleetStatusColor('delivered');
 if(v.any((s)=>s=='incident'))return _ownFleetStatusColor('incident');
 if(v.any((s)=>s=='pending'))return _ownFleetStatusColor('pending');
 return _ownFleetStatusColor('not_performed');
}
class OwnFleetMapProjection{
 const OwnFleetMapProjection(this.route,this.completed,this.incidents,this.notPerformed,this.active,this.markerColors);
 final CompanyDayMapRoute route;
 final Set<int> completed,incidents,notPerformed;
 final int? active;
 final Map<int,Color> markerColors;
}
/// A single warehouse departure; a later block starts at the preceding stop.
/// Missing directed geometry stays empty instead of inventing a road.
@visibleForTesting
OwnFleetMapProjection ownFleetMapProjection(OwnFleetItinerary day,int block,List<List<List<int>>?> geometry,int? next){
 if(block< -1||block>=day.blockLengths.length||geometry.length!=day.stops.length)throw const FormatException('OWN_FLEET_MAP');
 final start=block<0?0:day.blockLengths.take(block).fold<int>(0,(a,b)=>a+b),n=block<0?day.stops.length:day.blockLengths[block];
 final stops=day.stops.skip(start).take(n).toList(growable:false);
 final points=[start==0?day.pickup.microDegrees:day.stops[start-1].point.microDegrees,...stops.map((s)=>s.point.microDegrees)];
 final labels=List<String?>.filled(points.length,null),colors=<int,Color>{},done=<int>{},incidents=<int>{},missing=<int>{},legs=<CompanyDayMapLeg>[];
 labels[0]=start==0?'A':'P';int? active;var meters=0,seconds=0;
 for(var i=0;i<n;i++){
  final s=stops[i];
  if(s.status=='delivered')done.add(i);
  if(s.status=='incident')incidents.add(i);
  if(s.status=='not_performed')missing.add(i);
  if(s.ordinal==next)active=i;
  colors[i+1]=_ownFleetStatusColor(s.status);
  if(block>=0)labels[i+1]=s.ordinal.toString();
  legs.add(CompanyDayMapLeg('Entrega ${s.ordinal}',s.meters,s.seconds,geometry[start+i]??const []));
  meters+=s.meters;seconds+=s.seconds;
 }
 if(block==-1){
  var offset=0;
  for(var b=0;b<day.blockLengths.length;b++){
   labels[offset+1]='B${b+1}';
   colors[offset+1]=_ownFleetBlockColor(day.stops.skip(offset).take(day.blockLengths[b]).map((s)=>s.status));
   offset+=day.blockLengths[b];
  }
  labels[labels.length-1]='F';
 }
 return OwnFleetMapProjection(CompanyDayMapRoute(start==0?day.pickupLabel:'Parada anterior',meters,seconds,points,legs,const [],markerLabels:labels),
   done,incidents,missing,active,colors);
}

// Only for the local-only own-fleet entry, where MarketplaceJobsScreen does not
// exist. When the marketplace screen exists the injected delegate reuses its
// existing sampler instead; no two periodic GPS readers are started.
class OwnFleetStandaloneTracking extends ChangeNotifier {
 OwnFleetStandaloneTracking({required this.api,required this.current,MarketplaceOperationalGpsIo? io}):
    io=io??MarketplaceOperationalGpsIo(sender:(_)async{throw StateError('OWN_FLEET_NO_PUBLIC_GPS');});
 final OwnFleetApi api;final bool Function() current;final MarketplaceOperationalGpsIo io;
 String? _execution;Position? _last,_latest;DateTime? _sent;Timer? _timer;
 bool _foreground=true,_inFlight=false,_disposed=false;
 bool sharing(String id)=>_execution==id;
 Position? latest(String id)=>sharing(id)?_latest:null;
 bool _active(String id)=>!_disposed&&current()&&_foreground&&sharing(id);
 void _changed(){if(!_disposed)notifyListeners();}
 void foreground(bool value){
  _foreground=value;_timer?.cancel();_timer=null;
  final id=_execution;if(value&&id!=null){unawaited(_sample(id));}
 }
 Future<bool> share(String id,bool enabled)async{
  if(!enabled){if(sharing(id)){await stop();}return false;}
  if(_disposed||!current()||_execution!=null)throw StateError('OWN_TRACKING_SESSION');
  if(await io.checkAccess(requestPermission:true)!=null||_disposed||!current())throw StateError('OWN_TRACKING_PERMISSION');
  await api.trackingShare(id,true);
  if(_disposed||!current()){try{await api.trackingShare(id,false);}catch(_){}throw StateError('OWN_TRACKING_SESSION');}
  _execution=id;_last=null;_latest=null;_sent=null;_changed();unawaited(_sample(id));return true;
 }
 Future<void> stop()async{
  final id=_execution;_execution=null;_last=null;_latest=null;_sent=null;_timer?.cancel();_timer=null;_changed();
  if(id!=null){await api.trackingShare(id,false);}
 }
 Future<void> _sample(String id)async{
  if(!_active(id)||_inFlight)return;
  _inFlight=true;Duration? retry;
  try{
   if(await io.checkAccess(requestPermission:false)!=null||!_active(id)){retry=const Duration(seconds:30);return;}
   final fix=await io.readPosition(activeService:true,isWeb:true,allowCache:false);
   if(!_active(id)||!io.validCoordinates(fix))return;
   final now=DateTime.now().toUtc();if(!MarketplaceOperationalLocationPolicy.isFreshStreamFix(capturedAt:fix.timestamp,nowUtc:now,activeService:true))return;
   _latest=fix;
   if(io.shouldPublish(position:fix,lastPosition:_last,lastSentAt:_sent,nowUtc:now,activeService:true,motion:motionConfig.snapshot())){
    final sent=await api.trackingPublish(id,fix);if(_active(id)&&sent){_last=fix;_sent=now;}
   }
  }catch(error){
   if(_active(id)&&error is PostgrestException&&error.code=='42501'){try{await stop();}catch(_){}}
   else{retry=const Duration(seconds:30);}
  }finally{
   _inFlight=false;final currentId=_execution;
   if(currentId!=null&&_active(currentId)){
    _timer?.cancel();_timer=Timer(retry??MarketplaceOperationalLocationPolicy.sampleInterval(activeService:true,motion:motionConfig.snapshot()),()=>unawaited(_sample(currentId)));
   }
  }
 }
 @override void dispose(){
  final id=_execution;_disposed=true;_execution=null;_timer?.cancel();_timer=null;
  if(id!=null){unawaited(api.trackingShare(id,false).catchError((_)=>false));}
  super.dispose();
 }
}

class OwnFleetWorkScreen extends StatefulWidget{
 const OwnFleetWorkScreen({super.key,required this.api,required this.current,this.sessionChanges,this.mapLoader,this.graphLoader,this.trackingShare,this.trackingCurrent,this.trackingChanges,this.trackingPosition,this.allowStandaloneTracking=false});
 final OwnFleetApi api;
 final bool Function() current;
 final Listenable? sessionChanges;
 final Future<bool> Function(String,bool)? trackingShare;
 final bool Function(String)? trackingCurrent;
 final Listenable? trackingChanges;
 final Position? Function(String)? trackingPosition;
 final bool allowStandaloneTracking;
 final Future<CompanyPreviewMapData> Function()? mapLoader;
 final Future<CompanyPreviewRoadGraph> Function()? graphLoader;
 @override State<OwnFleetWorkScreen> createState()=>_OwnFleetWorkScreenState();
}
class _OwnFleetWorkScreenState extends State<OwnFleetWorkScreen> with WidgetsBindingObserver{
 List<OwnFleetDayRow> _rows=const [];
 OwnFleetDayStatus? _day;
 OwnFleetItinerary? _itinerary;
 List<List<List<int>>?> _geometry=const [];
 bool _busy=false,_mapBusy=false,_childOpen=false;
 OwnFleetStandaloneTracking? _standaloneTracking;
 String? _sharedExecution;
 bool _trackingBusy=false;
 String? _error;
 var _revision=0,_block=-1;
 bool get _current=>mounted&&widget.current();
 @override void initState(){
  super.initState();widget.sessionChanges?.addListener(_sessionChanged);widget.trackingChanges?.addListener(_trackingChanged);WidgetsBinding.instance.addObserver(this);
  if(widget.trackingShare==null&&widget.allowStandaloneTracking){_standaloneTracking=OwnFleetStandaloneTracking(api:widget.api,current:()=>_current);_standaloneTracking!.addListener(_trackingChanged);}
  unawaited(_refresh());
 }
 @override void dispose(){
  _revision++;widget.sessionChanges?.removeListener(_sessionChanged);widget.trackingChanges?.removeListener(_trackingChanged);WidgetsBinding.instance.removeObserver(this);
  _standaloneTracking?.removeListener(_trackingChanged);_standaloneTracking?.dispose();
  final id=_sharedExecution;if(id!=null&&widget.trackingShare!=null){unawaited(widget.trackingShare!(id,false).catchError((_)=>false));}
  super.dispose();
 }
 void _trackingChanged(){if(mounted)setState((){});}
 bool _sharing(String id)=>widget.trackingCurrent?.call(id)??_standaloneTracking?.sharing(id)??false;
 Position? _trackingFix(String id)=>widget.trackingPosition?.call(id)??_standaloneTracking?.latest(id);
 Future<void> _stopTracking()async{
  final id=_sharedExecution;_sharedExecution=null;
  if(id==null)return;
  try{if(widget.trackingShare!=null){await widget.trackingShare!(id,false);}else{await _standaloneTracking?.stop();}}catch(_){/* server expires the last point; local sharing stopped */}
 }
 Future<void> _toggleTracking(String id,bool enabled)async{
  if(_trackingBusy||!_current)return;
  setState(()=>_trackingBusy=true);
  try{
   if(enabled){
    final result=widget.trackingShare!=null?await widget.trackingShare!(id,true):await _standaloneTracking!.share(id,true);
    if(result!=true)throw StateError('OWN_TRACKING_CONSENT');
    _sharedExecution=id;
    if(!_current){await _stopTracking();return;}
   }else{await _stopTracking();}
  }catch(_){if(_current)setState(()=>_error='No se confirmó compartir ubicación. Revisa el GPS y los permisos.');}
  finally{if(mounted)setState(()=>_trackingBusy=false);}
 }
 @override void didChangeAppLifecycleState(AppLifecycleState state){
  _standaloneTracking?.foreground(state==AppLifecycleState.resumed);
  if(state==AppLifecycleState.resumed&&_current&&!_childOpen){unawaited(_refreshCurrent());}
 }
 void _sessionChanged(){if(!_current&&mounted){unawaited(_stopTracking());setState((){_rows=const [];_clearWorking();_busy=false;_error=null;});}}
 void _clearWorking(){_revision++;_day=null;_itinerary=null;_geometry=const [];_mapBusy=false;_block=-1;}
 Future<void> _refresh()async{
  if(!_current||_busy)return;
  setState((){_busy=true;_rows=const [];_clearWorking();_error=null;});
  await _stopTracking();
  try{if(!await widget.api.ready())throw StateError('OWN_FLEET_ACCESS');final x=await widget.api.listDays();if(_current)setState(()=>_rows=x);}
  catch(_){if(_current)setState(()=>_error='No se pudo comprobar el acceso. Actualiza.');}
  finally{if(mounted)setState(()=>_busy=false);}
 }
 Future<void> _refreshCurrent()async{
  final id=_day?.executionId;if(id==null){await _refresh();}else{await _open(id);}
 }
 Future<void> _select(OwnFleetDayRow row)async{
  if(!_current||_busy)return;
  if(row.executionId!=null){await _open(row.executionId!);return;}
  if(!row.canRequestStart)return;
  final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Iniciar jornada'),
   content:Text('${row.orgName} · ${row.stopCount} entregas'),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
   FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Iniciar'))]));
  if(yes!=true||!_current)return;
  setState(()=>_busy=true);String? id;
  try{id=await widget.api.start(row,confirmed:true);}
  catch(_){if(_current)setState(()=>_error='No se confirmó el inicio. Actualiza.');}
  finally{if(mounted)setState(()=>_busy=false);}
  if(id!=null&&_current)await _open(id);
 }
 Future<void> _open(String id)async{
  if(!_current||_busy)return;
  if(_sharedExecution!=null&&_sharedExecution!=id){await _stopTracking();}
  if(!_current)return;
  setState((){_busy=true;_error=null;_clearWorking();});final revision=_revision;
  try{
   final day=await widget.api.readDay(id);
   if(!_current||revision!=_revision)return;
   if(day.closed){await _stopTracking();if(_current){setState(()=>_day=day);}return;}
   final route=await widget.api.itinerary(id);
   if(!_current||revision!=_revision)return;
   if(route.stops.length!=day.stops.length||route.stops.asMap().entries.any((v)=>v.value.parcelKey!=day.stops[v.key].parcelKey||v.value.status!=day.stops[v.key].status)){
    throw StateError('OWN_FLEET_STALE');
   }
   setState((){_day=day;_itinerary=route;_geometry=List.filled(route.stops.length,null);_mapBusy=true;});
   unawaited(_drawRoads(route,revision));
  }catch(_){await _stopTracking();if(_current)setState(()=>_error='No se pudo actualizar la jornada.');}
  finally{if(mounted)setState(()=>_busy=false);}
 }
 Future<void> _drawRoads(OwnFleetItinerary route,int revision)async{
  try{
   final graph=await (widget.graphLoader??_loadCompanyPreviewRoadGraph)();
   for(var i=0;i<route.stops.length;i++){
    if(!_current||revision!=_revision)return;
    final point=route.stops[i].point.microDegrees,from=i==0?route.pickup.microDegrees:route.stops[i-1].point.microDegrees;
    try{
     final path=graph.solve(from,point);
     if((path.meters-route.stops[i].meters).abs()<=max(100,route.stops[i].meters*.03))_geometry[i]=path.geometry;
    }catch(_){/* Retain marker; never invent a road. */}
    await Future<void>.delayed(Duration.zero);
   }
  }catch(_){/* Verified plan remains usable. */}
  finally{if(_current&&revision==_revision)setState(()=>_mapBusy=false);}
 }
 Future<void> _stop(int ordinal)async{
  final day=_day,route=_itinerary;
  if(day==null||route==null||!_current||_busy)return;
  final i=ordinal-1;_childOpen=true;
  try{await Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>OwnFleetStopScreen(
    api:widget.api,current:()=>_current&&_day?.executionId==day.executionId,sessionChanges:widget.sessionChanges,
    execution:day.executionId,stop:route.stops[i],outcome:day.stops[i],nextOrdinal:day.nextOrdinal,stopCount:route.stops.length,
    origin:i==0?route.pickup.microDegrees:route.stops[i-1].point.microDegrees,geometry:_geometry[i],mapLoader:widget.mapLoader,graphLoader:widget.graphLoader,trackingActive:()=>_sharing(day.executionId),trackingFix:()=>_trackingFix(day.executionId))));}
  finally{_childOpen=false;}
  if(_current)await _open(day.executionId);
 }
 Future<void> _close()async{
  final d=_day;if(d==null||d.closed||!_current||_busy)return;
  final form=GlobalKey<FormState>();var note='';String? answer;
  answer=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Cerrar jornada'),
   content:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
    Text('${d.delivered} realizadas · ${d.pending+d.notPerformed} no realizadas · ${d.incidents} incidencias'),
    if(d.pending+d.notPerformed+d.incidents>0)TextFormField(onChanged:(v)=>note=v,maxLength:250,decoration:const InputDecoration(labelText:'Motivo de cierre'),validator:(v)=>v==null||v.trim().isEmpty?'Indica el motivo':null),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
   FilledButton(key:const ValueKey('own-fleet-close-confirm'),onPressed:(){if(form.currentState!.validate())Navigator.pop(ctx,note.trim());},child:const Text('Confirmar')) ]));
  if(answer==null||!_current)return;
  setState(()=>_busy=true);
  try{await _stopTracking();if(!_current)return;final result=await widget.api.close(d.executionId,answer.isEmpty?null:answer,confirmed:true);
   if(_current)setState((){_clearWorking();_day=result;_error=null;});}
  catch(_){if(_current)setState(()=>_error='No se confirmó el cierre. Actualiza.');}
  finally{if(mounted)setState(()=>_busy=false);}
 }
 Future<void> _proof(int stop)async{
  final day=_day;if(day==null||!_current)return;
  _childOpen=true;
  try{await Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>OwnFleetProofScreen(
   api:widget.api,current:()=>_current&&_day?.executionId==day.executionId,sessionChanges:widget.sessionChanges,execution:day.executionId,ordinal:stop)));}
  finally{_childOpen=false;}
 }
 Widget _counter(int n,String label,Color color)=>Expanded(child:Column(children:[
  Text(n.toString(),style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:20)),
  Text(label,style:Theme.of(context).textTheme.labelSmall),
 ]));
 Widget _summary(OwnFleetDayStatus d)=>Card(child:Padding(padding:const EdgeInsets.symmetric(vertical:12,horizontal:6),child:Row(children:[
  _counter(d.delivered,'Realizadas',_ownFleetStatusColor('delivered')),_counter(d.pending,'Pendientes',_ownFleetStatusColor('pending')),
  _counter(d.notPerformed,'No realizadas',_ownFleetStatusColor('not_performed')),_counter(d.incidents,'Incidencias',_ownFleetStatusColor('incident')),
 ])));
 Widget _listDays()=>Column(children:[
  if(!_busy&&_rows.isEmpty&&_error==null)const Padding(padding:EdgeInsets.all(24),child:Text('Sin jornadas asignadas')),
  ..._rows.map((r)=>Card(child:ListTile(key:ValueKey('own-fleet-day-${r.executionId??r.preselectionId!}'),
   leading:Icon(r.isClosed?Icons.fact_check_outlined:Icons.local_shipping_outlined,color:r.isClosed?Colors.green:Colors.blue),
   title:Text(r.orgName,style:const TextStyle(fontWeight:FontWeight.w800)),
   subtitle:Text([if(r.vehicleCode!=null)r.vehicleCode!,'${r.stopCount} entregas','${_ownFleetKm(r.plannedMeters)} · ${_ownFleetMin(r.plannedSeconds)}',if(r.departLocal!=null)r.departLocal!].join('\n')),
   trailing:r.state=='assigned'?FilledButton(onPressed:r.canRequestStart&&!_busy?()=>_select(r):null,child:const Text('Iniciar')):const Icon(Icons.chevron_right),
   onTap:_busy?null:()=>_select(r)))),
 ]);
 Widget _work(OwnFleetDayStatus d){
  final route=_itinerary;
  if(d.closed){return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   Text(d.state=='closed_complete'?'Jornada completada':'Jornada cerrada',style:Theme.of(context).textTheme.titleLarge),_summary(d),
   ...d.stops.map((s)=>ListTile(dense:true,leading:Icon(Icons.circle,color:_ownFleetStatusColor(s.status),size:13),
    title:Text('Entrega ${s.ordinal}'),subtitle:Text(_ownFleetStatusLabel(s.status)),
    trailing:s.status=='delivered'?IconButton(tooltip:'Ver comprobante',onPressed:()=>_proof(s.ordinal),icon:const Icon(Icons.receipt_long_outlined)):null)),
  ]);}
  if(route==null)return const SizedBox.shrink();
  final p=ownFleetMapProjection(route,_block,_geometry,d.nextOrdinal),
   start=_block<0?0:route.blockLengths.take(_block).fold<int>(0,(a,b)=>a+b),length=_block<0?route.stops.length:route.blockLengths[_block];
  final doneMeters=p.completed.fold<int>(0,(v,i)=>v+p.route.legs[i].meters),doneSeconds=p.completed.fold<int>(0,(v,i)=>v+p.route.legs[i].seconds);
  return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   _summary(d),
   if(widget.trackingShare!=null||_standaloneTracking!=null)SwitchListTile(key:const ValueKey('own-fleet-share-location'),contentPadding:EdgeInsets.zero,title:const Text('Compartir ubicación con mi empresa'),subtitle:const Text('Solo esta jornada; puedes detenerla.'),value:_sharing(d.executionId),onChanged:_trackingBusy||_busy?null:(value)=>unawaited(_toggleTracking(d.executionId,value))),
   Text('Recorrido planificado · ${_ownFleetKm(p.route.meters)} · ${_ownFleetMin(p.route.seconds)}',style:Theme.of(context).textTheme.labelLarge),
   Text('Realizadas (estim.): ${_ownFleetKm(doneMeters)} · ${_ownFleetMin(doneSeconds)}\nResto (estim.): ${_ownFleetKm(p.route.meters-doneMeters)} · ${_ownFleetMin(p.route.seconds-doneSeconds)}',style:Theme.of(context).textTheme.bodySmall),
   const SizedBox(height:6),
   CompanyPreviewStreetMap(route:p.route,completed:p.completed.length,completedLegs:p.completed,incidentLegs:p.incidents,
    notPerformedLegs:p.notPerformed,activeLeg:p.active,markerColors:p.markerColors,height:250,loader:widget.mapLoader),
   if(_mapBusy)const LinearProgressIndicator(),
   if(!_mapBusy&&_geometry.sublist(start,start+length).any((x)=>x==null))const Text('Puntos confirmados · trazado vial parcial',style:TextStyle(fontSize:11)),
   Wrap(spacing:6,runSpacing:3,children:[
    ChoiceChip(label:const Text('Todas'),selected:_block==-1,onSelected:(_)=>setState(()=>_block=-1)),
    for(var b=0;b<route.blockLengths.length;b++)Builder(builder:(_){
     final off=route.blockLengths.take(b).fold<int>(0,(a,v)=>a+v),n=route.blockLengths[b],
      s=route.stops.skip(off).take(n).toList();
     return ChoiceChip(avatar:Icon(Icons.circle,color:_ownFleetBlockColor(s.map((x)=>x.status)),size:13),
      label:Text('Ruta ${b+1} · ${s.where((x)=>x.status=='delivered').length}/$n'),
      selected:_block==b,onSelected:(_)=>setState(()=>_block=b));
    }),
   ]),
   ...route.stops.skip(start).take(length).map((s)=>ListTile(
    key:ValueKey('own-fleet-stop-${s.ordinal}'),dense:true,leading:Icon(s.ordinal==d.nextOrdinal?Icons.navigation_outlined:Icons.circle,size:17,color:_ownFleetStatusColor(s.status)),
    title:Text('Entrega ${s.ordinal}'),subtitle:Text('${_ownFleetStatusLabel(s.status)} · ${_ownFleetKm(s.meters)} · ${_ownFleetMin(s.seconds)}'),
    trailing:const Icon(Icons.chevron_right),onTap:_busy?null:()=>_stop(s.ordinal))),
  ]);
 }
 @override Widget build(BuildContext context)=>Scaffold(
  appBar:AppBar(title:Text(_day==null?'Paquetería · Mi empresa':'Mi jornada'),
   leading:_day==null?null:IconButton(tooltip:'Mis jornadas',icon:const Icon(Icons.arrow_back),onPressed:_busy?null:()=>unawaited(_refresh())),
   actions:[IconButton(tooltip:'Actualizar',icon:const Icon(Icons.refresh),onPressed:_busy?null:()=>unawaited(_refreshCurrent()))]),
  bottomNavigationBar:widget.current()&&_day!=null&&!_day!.closed&&_itinerary!=null?SafeArea(top:false,child:Padding(padding:const EdgeInsets.fromLTRB(12,4,12,8),child:Row(children:[
    if(_day!.nextOrdinal!=null)...[
      Expanded(child:FilledButton.icon(key:const ValueKey('own-fleet-next-stop'),onPressed:_busy?null:()=>_stop(_day!.nextOrdinal!),icon:const Icon(Icons.navigation_outlined),label:const Text('Siguiente'))),
      const SizedBox(width:8),
    ],
    Expanded(child:OutlinedButton.icon(key:const ValueKey('own-fleet-close-day'),onPressed:_busy?null:_close,icon:const Icon(Icons.done_all),label:const Text('Cerrar jornada'))),
  ]))):null,
  body:SafeArea(child:!widget.current()?const Center(child:Text('Acceso no disponible')):ListView(key:ValueKey(_day?.state??'days'),padding:const EdgeInsets.all(12),children:[
   if(_busy)const LinearProgressIndicator(),if(_error!=null)Text(_error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
   if(_day==null)_listDays()else _work(_day!),
  ])),
 );
}

class OwnFleetStopScreen extends StatefulWidget{
 const OwnFleetStopScreen({super.key,required this.api,required this.current,this.sessionChanges,required this.execution,
  required this.stop,required this.outcome,required this.nextOrdinal,required this.stopCount,required this.origin,
  this.geometry,this.mapLoader,this.graphLoader,this.trackingActive,this.trackingFix});
 final OwnFleetApi api;final bool Function() current;final Listenable? sessionChanges;
 final String execution;final OwnFleetMapStop stop;final OwnFleetOutcome outcome;
 final int? nextOrdinal;final int stopCount;final List<int> origin;final List<List<int>>? geometry;
 final bool Function()? trackingActive;final Position? Function()? trackingFix;
 final Future<CompanyPreviewMapData> Function()? mapLoader;
 final Future<CompanyPreviewRoadGraph> Function()? graphLoader;
 @override State<OwnFleetStopScreen> createState()=>_OwnFleetStopScreenState();
}
class _OwnFleetStopScreenState extends State<OwnFleetStopScreen> with WidgetsBindingObserver{
 OwnFleetStopCard? _card;String? _error,_gpsMessage;List<int>? _position;CompanyPreviewRoadPath? _live;
 bool _busy=false,_locating=false,_dialogOpen=false;
 bool get _current=>mounted&&widget.current();
 bool get _canDeliver=>_current&&!_busy&&_card!=null&&widget.outcome.status=='pending'&&widget.nextOrdinal==widget.stop.ordinal;
 bool get _canCorrect=>_current&&!_busy&&_card!=null&&widget.outcome.status=='delivered';
 @override void initState(){super.initState();widget.sessionChanges?.addListener(_changed);WidgetsBinding.instance.addObserver(this);unawaited(_load());}
 @override void dispose(){widget.sessionChanges?.removeListener(_changed);WidgetsBinding.instance.removeObserver(this);super.dispose();}
 @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.resumed&&_current&&!_dialogOpen)unawaited(_load());}
 void _changed(){if(!_current&&mounted)setState((){_card=null;_position=null;_live=null;_error=null;_gpsMessage=null;});}
 Future<void> _load()async{
  if(!_current||_busy)return;
  setState((){_busy=true;_card=null;_error=null;});
  try{
   final c=await widget.api.stopCard(widget.execution,widget.stop.ordinal);
   if(c.parcelKey!=widget.stop.parcelKey||c.status!=widget.outcome.status)throw StateError('OWN_FLEET_STALE');
   if(_current)setState(()=>_card=c);
  }catch(_){if(_current)setState(()=>_error='Ficha no disponible. Actualiza la jornada.');}
  finally{if(mounted)setState(()=>_busy=false);}
 }
 Future<void> _call(String number)async{
  if(!_current||_card==null)return;
  try{if(await launchUrl(Uri(scheme:'tel',path:number),mode:LaunchMode.externalApplication))return;}catch(_){/* no dialer */}
  if(!_current)return;await Clipboard.setData(ClipboardData(text:number));
  if(mounted&&_current)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Teléfono copiado.')));
 }
 Future<void> _navigate()async{
  if(!_current||_card==null)return;
  final p=widget.stop.point,lat=p.latitude,lon=p.longitude;
  try{if(await launchUrl(Uri.parse('geo:$lat,$lon?q=$lat,$lon'),mode:LaunchMode.externalApplication))return;}catch(_){/* no geo handler */}
  if(!_current)return;await Clipboard.setData(ClipboardData(text:'$lat, $lon'));
  if(mounted&&_current)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Coordenadas copiadas.')));
 }
 Future<void> _locate()async{
  if(!_current||_locating)return;
  setState((){_locating=true;_position=null;_live=null;_gpsMessage=null;});
  try{
   final Position p;
   if(widget.trackingActive?.call()==true){
    final fix=widget.trackingFix?.call();
    if(fix==null||!MarketplaceOperationalLocationPolicy.isFreshStreamFix(capturedAt:fix.timestamp,nowUtc:DateTime.now().toUtc(),activeService:true))throw StateError('GPS_PENDING');
    p=fix;
   }else{
    if(!await Geolocator.isLocationServiceEnabled())throw StateError('GPS');
    var permission=await Geolocator.checkPermission();
    if(permission==LocationPermission.denied)permission=await Geolocator.requestPermission();
    if(permission==LocationPermission.denied||permission==LocationPermission.deniedForever)throw StateError('GPS');
    p=await Geolocator.getCurrentPosition(locationSettings:const LocationSettings(accuracy:LocationAccuracy.high,timeLimit:Duration(seconds:12)));
   }
   if(!_current)return;
   if(!p.latitude.isFinite||!p.longitude.isFinite||!p.accuracy.isFinite||p.accuracy>120)throw StateError('GPS_ACCURACY');
   final position=[(p.longitude*1000000).round(),(p.latitude*1000000).round()];
   setState(()=>_position=position);
   try{
    final graph=await (widget.graphLoader??_loadCompanyPreviewRoadGraph)();
    if(!_current)return;
    final path=graph.solve(position,widget.stop.point.microDegrees);
    if(_current)setState(()=>_live=path);
   }catch(_){if(_current)setState(()=>_gpsMessage='Sin ruta vial desde aquí. Usa Navegar.');}
  }catch(_){if(_current)setState(()=>_gpsMessage='Ubicación no disponible. Revisa el GPS.');}
  finally{if(mounted)setState(()=>_locating=false);}
 }
 Future<void> _deliver()async{
  if(!_canDeliver)return;
  _dialogOpen=true;
  bool? result;
  try{result=await showDialog<bool>(context:context,barrierDismissible:false,builder:(_)=>CompanyDeliveryReceiptDialog(
   current:()=>_current&&_card!=null,submit:(key,name,signature,photo)async{
    await widget.api.confirmDelivery(widget.execution,widget.stop.ordinal,key,name,signature,photo,confirmed:true);
   }));}
  finally{_dialogOpen=false;}
  if(mounted&&result==true&&_current)Navigator.of(context).pop();
 }
 Future<void> _report(bool missing)async{
  if(!_canDeliver&&!_canCorrect)return;
  final correcting=_canCorrect,form=GlobalKey<FormState>();var note='';
  var reason=missing?'not_performed':'client_absent';String? answer;
  _dialogOpen=true;
  try{answer=await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(
   title:Text(missing?'No realizada':'Reportar incidencia'),
   content:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
    if(!missing)DropdownButton<String>(value:reason,isExpanded:true,onChanged:(v){if(v!=null)update(()=>reason=v);},items:const [
     DropdownMenuItem(value:'client_absent',child:Text('Cliente ausente')),
     DropdownMenuItem(value:'client_refused',child:Text('Rechazó la entrega')),
     DropdownMenuItem(value:'address_wrong',child:Text('Dirección incorrecta')),
     DropdownMenuItem(value:'vehicle_issue',child:Text('Incidencia del vehículo')),
     DropdownMenuItem(value:'other',child:Text('Otro motivo')),
    ]),
    if(correcting)const Text('La entrega dejará de contar como realizada.'),
    TextFormField(onChanged:(v)=>note=v,maxLength:250,decoration:const InputDecoration(labelText:'Nota'),
     validator:(v)=>(missing||correcting||reason=='other')&&(v==null||v.trim().isEmpty)?'Indica el motivo':null),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
   FilledButton(onPressed:(){if(form.currentState!.validate())Navigator.pop(ctx,note.trim());},child:const Text('Confirmar'))])));}
  finally{_dialogOpen=false;}
  if(answer==null||!_current)return;setState(()=>_busy=true);
  try{await widget.api.report(widget.execution,widget.stop.ordinal,disposition:missing?'not_performed':'incident',reason:reason,note:answer,
   corrects:correcting?widget.outcome.eventId:null,confirmed:true);if(mounted&&_current)Navigator.of(context).pop();}
  catch(_){if(_current)setState(()=>_error='No se confirmó el cambio. Actualiza la jornada.');}
  finally{if(mounted)setState(()=>_busy=false);}
 }
 Future<void> _proof()async{
  if(!_canCorrect)return;
  _dialogOpen=true;
  try{await Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>OwnFleetProofScreen(api:widget.api,current:()=>_current,
    sessionChanges:widget.sessionChanges,execution:widget.execution,ordinal:widget.stop.ordinal)));}
  finally{_dialogOpen=false;}
 }
 @override Widget build(BuildContext context){
  final c=_current?_card:null,s=widget.stop,live=_live,position=_position;
  final route=CompanyDayMapRoute(live!=null?'Mi ubicación':'Parada anterior',live?.meters??s.meters,live?.seconds??s.seconds,
    [live!=null&&position!=null?position:widget.origin,s.point.microDegrees],
    [CompanyDayMapLeg('Entrega ${s.ordinal}',live?.meters??s.meters,live?.seconds??s.seconds,live?.geometry??widget.geometry??const [])],const [],
    markerLabels:[live!=null?'U':s.ordinal==1?'A':'P',s.ordinal.toString()]);
  return Scaffold(appBar:AppBar(title:Text('Entrega ${s.ordinal}/${widget.stopCount}')),body:SafeArea(child:!_current?
   const Center(child:Text('Acceso no disponible')):ListView(padding:const EdgeInsets.all(12),children:[
    if(_busy)const LinearProgressIndicator(),
    if(_error!=null)Text(_error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
    Row(children:[Icon(Icons.circle,color:_ownFleetStatusColor(s.status),size:13),const SizedBox(width:7),Text(_ownFleetStatusLabel(s.status))]),
    if(c!=null)...[
     Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(c.recipient,style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w800)),
      Text(c.address),Text(c.reference,style:Theme.of(context).textTheme.bodySmall),
      if(c.windowFrom!=null&&c.windowUntil!=null)Text('${c.windowFrom} – ${c.windowUntil}'),
      Wrap(spacing:8,children:[
       OutlinedButton.icon(onPressed:()=>_call(c.phone),icon:const Icon(Icons.call),label:Text(c.phone)),
       if(c.alternate!=null)OutlinedButton.icon(onPressed:()=>_call(c.alternate!),icon:const Icon(Icons.call_outlined),label:Text(c.alternate!)),
      ]),
     ]))),
     Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[const Expanded(child:Text('Productos',style:TextStyle(fontWeight:FontWeight.w800))),
       Text(c.packageCount==null?'Bultos: sin informar':'Bultos: ${c.packageCount}')]),
      if(c.orderRef!=null)Text(c.orderRef!),
      if(c.products==null||c.products!.isEmpty)const Text('Sin detalle de productos'),
      if(c.products!=null)...c.products!.map((p)=>ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(p.name),
        trailing:Text([p.quantity??'Sin cantidad',if(p.unit!=null)p.unit!].join(' ')))),
     ]))),
     CompanyPreviewStreetMap(route:route,completed:s.status=='delivered'?1:0,position:position,activeLeg:_canDeliver?0:null,
      incidentLegs:s.status=='incident'?const {0}:const {},notPerformedLegs:s.status=='not_performed'?const {0}:const {},height:240,loader:widget.mapLoader),
     Text('${live!=null?'Desde mi ubicación (estim.)':'Tramo planificado'} · ${_ownFleetKm(route.meters)} · ${_ownFleetMin(route.seconds)}'),
     if(_gpsMessage!=null)Text(_gpsMessage!,style:Theme.of(context).textTheme.bodySmall),
     Row(children:[
      Expanded(child:OutlinedButton.icon(onPressed:_locating?null:_locate,icon:const Icon(Icons.my_location),label:const Text('Ubicarme'))),
      const SizedBox(width:8),Expanded(child:FilledButton.icon(onPressed:_navigate,icon:const Icon(Icons.navigation),label:const Text('Navegar'))),
     ]),
     if(_canDeliver)FilledButton.icon(key:const ValueKey('own-fleet-confirm-receipt'),onPressed:_deliver,icon:const Icon(Icons.draw),label:const Text('Firmar entrega')),
     if(_canCorrect)OutlinedButton.icon(onPressed:_proof,icon:const Icon(Icons.receipt_long_outlined),label:const Text('Ver comprobante')),
     if(_canDeliver||_canCorrect)Row(children:[
      Expanded(child:OutlinedButton(onPressed:()=>_report(false),child:const Text('Incidencia'))),
      const SizedBox(width:8),Expanded(child:OutlinedButton(onPressed:()=>_report(true),child:const Text('No realizada'))),
     ]),
    ],
   ])));
 }
}

class OwnFleetProofScreen extends StatefulWidget{
 const OwnFleetProofScreen({super.key,required this.api,required this.current,this.sessionChanges,required this.execution,required this.ordinal});
 final OwnFleetApi api;final bool Function() current;final Listenable? sessionChanges;final String execution;final int ordinal;
 @override State<OwnFleetProofScreen> createState()=>_OwnFleetProofScreenState();
}
class _OwnFleetProofScreenState extends State<OwnFleetProofScreen>{
 ({String receiver,DateTime verifiedAt})? _summary;Uint8List? _signature,_photo;bool _busy=true;
 bool get _current=>mounted&&widget.current();
 @override void initState(){super.initState();widget.sessionChanges?.addListener(_changed);unawaited(_load());}
 void _clearProof(){for(final bytes in [_signature,_photo]){if(bytes!=null)PaintingBinding.instance.imageCache.evict(MemoryImage(bytes));}_summary=null;_signature=null;_photo=null;}
 @override void dispose(){widget.sessionChanges?.removeListener(_changed);_clearProof();super.dispose();}
 void _changed(){if(!_current&&mounted)setState((){_clearProof();_busy=false;});}
 Future<void> _load()async{
  try{
   if(!_current)return;
   final summary=await widget.api.receiptSummary(widget.execution,widget.ordinal);
   if(!_current)return;
   final sig=await widget.api.receiptImage(widget.execution,widget.ordinal,'signature');
   if(!_current)return;
   final photo=await widget.api.receiptImage(widget.execution,widget.ordinal,'photo');
   if(_current)setState((){_summary=summary;_signature=sig;_photo=photo;});
  }catch(_){if(_current)setState((){_summary=null;_signature=null;_photo=null;});}
  finally{if(mounted)setState(()=>_busy=false);}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Comprobante')),body:SafeArea(
  child:!_current?const Center(child:Text('Acceso no disponible')):_busy?const Center(child:CircularProgressIndicator()):
   _summary==null?const Center(child:Text('Comprobante no disponible')):ListView(padding:const EdgeInsets.all(12),children:[
    Text(_summary!.receiver,style:Theme.of(context).textTheme.titleLarge),Text(DateFormat('dd/MM/yyyy HH:mm').format(_summary!.verifiedAt.toLocal())),
    const Text('Firma'),if(_signature!=null)Image.memory(_signature!,height:160,fit:BoxFit.contain),
    const Text('Foto'),if(_photo!=null)Image.memory(_photo!,fit:BoxFit.contain),
   ])));
}

/// This entry checks only the private own-fleet capability. It does not change
/// conductorAgencyAccessAllowed, native registration, balance or passenger access.
/// The app-wide suspension gate still wins.
class OwnFleetWorkEntry extends StatefulWidget{
 const OwnFleetWorkEntry({super.key,required this.store,required this.visible,this.fallback,this.trackingShare,this.trackingCurrent,this.trackingChanges,this.trackingPosition});
 final RecordStore store;final bool visible;final Widget? fallback;
 final Future<bool> Function(OwnFleetApi,String,bool)? trackingShare;
 final bool Function(String)? trackingCurrent;final Listenable? trackingChanges;final Position? Function(String)? trackingPosition;
 @override State<OwnFleetWorkEntry> createState()=>_OwnFleetWorkEntryState();
}
class _OwnFleetWorkEntryState extends State<OwnFleetWorkEntry>{
 String? _ownFleetActorId;bool _ready=false,_open=false,_lastVisible=false,_showOther=false;int _revision=0;OwnFleetApi? _api;
 bool get _eligible=>ownFleetDriverBuildEnabled&&widget.visible&&!widget.store.conductorAppAccessGateVisible&&widget.store.user!=null;
 @override void initState(){super.initState();widget.store.addListener(_check);_check();}
 @override void didUpdateWidget(covariant OwnFleetWorkEntry old){super.didUpdateWidget(old);if(old.store!=widget.store){old.store.removeListener(_check);widget.store.addListener(_check);}_check();}
 @override void dispose(){widget.store.removeListener(_check);_revision++;super.dispose();}
 void _check(){
  final actor=_eligible?widget.store.user?.id:null;
  if(actor==_ownFleetActorId&&widget.visible==_lastVisible)return;
  final rev=++_revision;
  // All UI refreshes are post-frame, so a store change during an ancestor
  // AnimatedBuilder does not cause setState while building.
  _ownFleetActorId=actor;_lastVisible=widget.visible;_ready=false;_api=null;_showOther=false;
  WidgetsBinding.instance.addPostFrameCallback((_)async{
   if(!mounted||rev!=_revision)return;
   setState((){});
   if(actor==null||!_eligible)return;
   try{
    final client=Supabase.instance.client;
    if(client.auth.currentUser?.id!=actor)return;
    final api=OwnFleetApi(client),ready=await api.ready();
    if(mounted&&rev==_revision&&_eligible&&widget.store.user?.id==actor&&client.auth.currentUser?.id==actor){
     setState((){_api=api;_ready=ready;});
    }
   }catch(_){/* Native/local work and owner rehearsal unchanged. */}
  });
 }
 Future<void> _show()async{
  final a=_ownFleetActorId,api=_api,store=widget.store;
  if(!_eligible||!_ready||_open||a==null||api==null)return;
  final client=Supabase.instance.client;
  bool current()=>ownFleetDriverBuildEnabled&&!store.conductorAppAccessGateVisible&&store.user?.id==a&&client.auth.currentUser?.id==a;
  _open=true;
  try{
   if(!await api.ready()||!current()||!mounted)return;
   await Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>OwnFleetWorkScreen(api:api,current:current,sessionChanges:store,trackingShare:widget.trackingShare==null?null:(id,enabled)=>widget.trackingShare!(api,id,enabled),trackingCurrent:widget.trackingCurrent,trackingPosition:widget.trackingPosition,trackingChanges:widget.trackingChanges,allowStandaloneTracking:widget.trackingShare==null)));
  }finally{_open=false;}
 }
 @override Widget build(BuildContext context){
  if(!_eligible||!_ready)return widget.fallback??const SizedBox.shrink();
  final tile=ListTile(key:const ValueKey('own-fleet-company-entry'),leading:const Icon(Icons.local_shipping_outlined,color:kPrimary),
   title:const Text('Paquetería',style:TextStyle(fontWeight:FontWeight.w800)),subtitle:const Text('Flota de mi empresa'),
   trailing:const Icon(Icons.chevron_right_rounded),onTap:()=>unawaited(_show()));
  if(widget.fallback==null)return tile;
  return Column(children:[Card(child:tile),TextButton(onPressed:()=>setState(()=>_showOther=!_showOther),child:Text(_showOther?'Ocultar servicios de pasajeros':'Servicios de pasajeros (opcional)')),if(_showOther)Expanded(child:widget.fallback!)else const Spacer()]);
 }
}
