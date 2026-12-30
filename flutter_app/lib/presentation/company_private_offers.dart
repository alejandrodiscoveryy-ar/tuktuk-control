part of '../main.dart';

class CompanyPrivateOffersScreen extends StatefulWidget {
  const CompanyPrivateOffersScreen({super.key, required this.load, required this.respond,
    required this.current, required this.itinerary, required this.transition, this.now});
  final Future<List<CompanyPrivateOffer>> Function() load;
  final Future<String> Function(String,bool,bool) respond;
  final Future<CompanyExecutionItinerary> Function(String) itinerary;
  final Future<void> Function(String,String,bool) transition;
  final bool Function() current;
  final DateTime Function()? now;
  @override State<CompanyPrivateOffersScreen> createState()=>_CompanyPrivateOffersScreenState();
}
class _CompanyPrivateOffersScreenState extends State<CompanyPrivateOffersScreen> {
  List<CompanyPrivateOffer> _offers=const [];
  bool _busy=false, _loaded=false;
  String? _message;
  final Set<String> _helpers={};
  final Set<String> _startHelpers={};
  CompanyExecutionItinerary? _itinerary;
  String? _openExecution;
  DateTime get _now => widget.now?.call() ?? DateTime.now();
  @override void initState(){super.initState();unawaited(_refresh());}
  Future<void> _refresh() async {
    if(_busy||!mounted)return;
    setState(()=>_busy=true);
    try {
      if(!widget.current())throw StateError('SESSION');
      final list=await widget.load();
      if(!mounted)return;
      if(!widget.current())throw StateError('SESSION');
      setState((){_offers=list;_loaded=true;_itinerary=null;_openExecution=null;});
    }catch(_){if(mounted)setState((){_offers=const [];_loaded=false;_message='No se pudo comprobar el acceso. Actualiza.';});}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _respond(CompanyPrivateOffer offer,bool accept) async {
    if(_busy||!widget.current()||!offer.actionableAt(_now)||
      (accept&&offer.helperRequired&&!_helpers.contains(offer.id))) { return; }
    setState(()=>_busy=true);
    try {
      final r=await widget.respond(offer.id,accept,_helpers.contains(offer.id));
      if(!mounted)return;
      if(!widget.current())throw StateError('SESSION');
      final rows=await widget.load();
      if(!mounted)return;
      if(!widget.current()||!rows.any((x)=>x.id==offer.id&&x.state==r))throw StateError('VERIFY');
      setState((){_offers=rows;_loaded=true;_message=r=='accepted_pending_native'?
        'Interés registrado. Espera la confirmación de TukTuk; todavía no es una asignación.':
        r=='assigned_company'?'Asignación confirmada por TukTuk.':r=='declined'?'Respuesta registrada.':'La oferta ya venció.';});
    }catch(_){if(mounted)setState((){_offers=const [];_loaded=false;_message='No se pudo confirmar tu respuesta. Actualiza antes de reintentar.';});}
    finally{if(mounted)setState(()=>_busy=false);}
  }

  Future<void> _view(CompanyPrivateOffer offer) async {
    final id=offer.executionId;
    if(id==null||!offer.hasExecution||_busy||!widget.current())return;
    setState((){_busy=true;_itinerary=null;_openExecution=null;});
    try {
      final x=await widget.itinerary(id);
      if(!mounted||!widget.current())return;
      if(x.executionId!=id||x.stops.length!=offer.deliveries)throw StateError('ROUTE');
      setState((){_itinerary=x;_openExecution=id;});
    }catch(_){if(mounted)setState((){_message='No se pudo comprobar el recorrido.';_itinerary=null;_openExecution=null;});}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _change(CompanyPrivateOffer offer,String event) async {
    final id=offer.executionId, route=_itinerary;
    if(id==null||route==null||route.executionId!=id||_busy||!widget.current())return;
    if(event=='start'&&(offer.state!='assigned_company'||(offer.helperRequired&&!_startHelpers.contains(id))))return;
    if(event=='finish'&&(offer.state!='in_progress_company'||route.stops.any((s)=>!s.delivered)))return;
    setState(()=>_busy=true);
    try{
      await widget.transition(id,event,_startHelpers.contains(id));
      if(!mounted||!widget.current())return;
      final rows=await widget.load();
      if(!mounted||!widget.current())return;
      final state=event=='start'?'in_progress_company':'completed_company';
      if(!rows.any((x)=>x.id==offer.id&&x.state==state))throw StateError('VERIFY');
      setState((){_offers=rows;_itinerary=null;_openExecution=null;_message=event=='start'?'Recorrido iniciado.':'Recorrido finalizado.';});
    }catch(_){if(mounted)setState((){_itinerary=null;_openExecution=null;_offers=const [];_loaded=false;_message='No se pudo confirmar el cambio. Actualiza antes de reintentar.';});}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Widget _route(CompanyPrivateOffer o,CompanyExecutionItinerary r) => Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Recogida: ${r.pickup}',style:const TextStyle(fontWeight:FontWeight.bold)),
      if(o.state=='assigned_company')...[
        if(o.helperRequired)CheckboxListTile(contentPadding:EdgeInsets.zero,
          title:const Text('Mi ayudante está presente'),
          value:_startHelpers.contains(r.executionId),
          onChanged:_busy?null:(v)=>setState(()=>v==true?_startHelpers.add(r.executionId):_startHelpers.remove(r.executionId))),
        FilledButton(onPressed:_busy||(o.helperRequired&&!_startHelpers.contains(r.executionId))?null:
          ()=>unawaited(_change(o,'start')),child:const Text('Iniciar recorrido')),
      ],
      for(final s in r.stops) Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${s.ordinal}. ${s.recipient}',style:const TextStyle(fontWeight:FontWeight.bold)),
          Text(s.address),Text('Teléfono: ${s.phone}'),
          if(s.alternate!=null)Text('Alternativo: ${s.alternate}'),
          Text('Referencia: ${s.reference}'),
          if(s.delivered)const Text('Entrega confirmada') else const Text('Pendiente de entrega'),
        ])),
      if(o.state=='in_progress_company')FilledButton(onPressed:_busy||r.stops.any((s)=>!s.delivered)?null:
        ()=>unawaited(_change(o,'finish')),child:const Text('Finalizar recorrido')),
    ]);
  @override Widget build(BuildContext context) {
    final authorized=widget.current();
    return Scaffold(appBar:AppBar(title:const Text('Servicios de empresas'),actions:[
      IconButton(tooltip:'Actualizar',onPressed:_busy||!authorized?null:_refresh,icon:const Icon(Icons.refresh))
    ]),body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
      const Text('Ofertas privadas de mensajería y distribución. No se publican en el radar.'),
      if(_message!=null)Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text(_message!)),
      if(!authorized)const Text('El acceso ya no está disponible.'),
      if(_busy)const LinearProgressIndicator(),
      if(authorized&&_loaded&&_offers.isEmpty)const Text('No tienes ofertas privadas.'),
      if(authorized)for(final o in _offers) Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('${o.deliveries} entregas',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
          Text('Salida: ${DateFormat('dd/MM HH:mm').format(o.departure.toLocal())}'),
          Text('Neto: ${(o.netCents/100).toStringAsFixed(2)} CUP',style:const TextStyle(fontWeight:FontWeight.bold)),
          if(o.supportIncluded)const Text('Apoyo incluido'),
          if(o.helperRequired)const Text('Se requiere ayudante.'),
          if(o.state=='assigned_company')const Text('Asignación confirmada'),
          if(o.state=='in_progress_company')const Text('En servicio'),
          if(o.state=='completed_company')const Text('Servicio finalizado'),
          if(o.hasExecution)OutlinedButton(onPressed:_busy?null:()=>unawaited(_view(o)),child:const Text('Ver recorrido')),
          if(o.hasExecution&&_openExecution==o.executionId&&_itinerary!=null)_route(o,_itinerary!),
          if(o.state=='accepted_pending_native')const Text('Pendiente de confirmación y asignación de TukTuk'),
          if(o.state=='declined')const Text('Rechazada'),
          if(o.state=='cancelled'||o.state=='expired'|| (o.state=='pending'&&!o.actionableAt(_now)))const Text('No disponible'),
          if(o.actionableAt(_now)&&o.helperRequired)CheckboxListTile(contentPadding:EdgeInsets.zero,
              value:_helpers.contains(o.id),title:const Text('Confirmo que cuento con un ayudante'),
              onChanged:_busy?null:(v)=>setState(()=>v==true?_helpers.add(o.id):_helpers.remove(o.id))),
          if(o.actionableAt(_now))Wrap(spacing:8,children:[
            FilledButton(onPressed:_busy||(o.helperRequired&&!_helpers.contains(o.id))?null:()=>unawaited(_respond(o,true)),child:const Text('Me interesa')),
            OutlinedButton(onPressed:_busy?null:()=>unawaited(_respond(o,false)),child:const Text('Rechazar')),
          ])
        ])))
    ])));
  }
}
