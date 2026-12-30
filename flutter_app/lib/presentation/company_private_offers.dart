part of '../main.dart';

/// Local rehearsal of the subscription-only own-fleet workflow. No customer
/// identity, coordinates, actual vehicle ID, transport offer, wallet or I/O.
/// Public zone labels and the work-day grouping are the demonstration data.
class CompanyOwnFleetDaySession {
  static const routeNames = <String>[
    'Vedado y Centro Habana',
    'Cerro, Habana Vieja y Diez de Octubre',
    'Lawton y Arroyo Naranjo',
    'Boyeros',
  ];
  static const routes = <List<String>>[
    ['D y Línea', 'Espada y Zanja', 'Carlos III y Oquendo', 'Benjumeda y Oquendo'],
    ['Matadero y Monte', 'Desamparado y Habana', 'Calzada de Luyanó', 'Santos Suárez'],
    ['Lawton', 'La Solita', 'Párraga', 'Los Pinos'],
    ['Aldabó', 'Miraflores', 'Embil'],
  ];
  static int get total => routes.fold(0, (int sum, stops) => sum + stops.length);
  final _delivered = <int>[0, 0, 0, 0];
  var _accepted = false;
  var _activeRoute = 0;
  var _started = false;
  bool get accepted => _accepted;
  int get activeRoute => _activeRoute;
  bool get started => _started;
  bool get complete => _activeRoute == routes.length;
  int get completedDeliveries => _delivered.fold(0, (sum, count) => sum + count);
  int deliveredOn(int route) => _delivered[route];
  String? get nextStop => complete || !_started || _delivered[_activeRoute] >= routes[_activeRoute].length
      ? null : routes[_activeRoute][_delivered[_activeRoute]];
  void accept() {
    if (_accepted) throw StateError('PREVIEW_STATE');
    _accepted = true;
  }
  void startRoute(int route) {
    if (!_accepted || complete || _started || route != _activeRoute) throw StateError('PREVIEW_STATE');
    _started = true;
  }
  void simulateDelivery(int route, int stop) {
    if (!_accepted || complete || !_started || route != _activeRoute ||
        stop != _delivered[route] || stop >= routes[route].length) {
      throw StateError('PREVIEW_STATE');
    }
    _delivered[route]++;
  }
  void closeRoute(int route) {
    if (!_accepted || complete || !_started || route != _activeRoute ||
        _delivered[route] != routes[route].length) {
      throw StateError('PREVIEW_STATE');
    }
    _started = false;
    _activeRoute++;
  }
}

class CompanyOwnFleetDayPreviewScreen extends StatefulWidget {
  const CompanyOwnFleetDayPreviewScreen({super.key, required this.current});
  final bool Function() current;
  @override
  State<CompanyOwnFleetDayPreviewScreen> createState() => _CompanyOwnFleetDayPreviewScreenState();
}

class _CompanyOwnFleetDayPreviewScreenState extends State<CompanyOwnFleetDayPreviewScreen> {
  var _session = CompanyOwnFleetDaySession();

  void _act(VoidCallback action) {
    if (!widget.current() || !mounted) return;
    try {
      setState(action);
    } on StateError {
      // A stale tap cannot advance a different delivery or route.
    }
  }

  Widget _metric(String value, String label) => Expanded(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final allowed = widget.current();
    final active = session.activeRoute;
    final activeStop = session.complete ? null : session.deliveredOn(active);
    return Scaffold(
      appBar: AppBar(title: const Text('Paquetería')),
      body: SafeArea(child: !allowed
        ? const Center(child: Text('El acceso ya no está disponible.'))
        : ListView(padding: const EdgeInsets.all(12), children: [
          const Card(child: Padding(padding: EdgeInsets.all(12), child: Text(
            'PRUEBA PRIVADA · Mipyme y zonas de ejemplo. Sin transporte contratado, cobros, GPS ni entregas reales. No contiene datos de clientes.',
            style: TextStyle(fontWeight: FontWeight.w700),
          ))),
          Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Jornada · 30 de diciembre de 2026', style: Theme.of(context).textTheme.labelMedium),
            const Text('Mipyme', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 23)),
            const Text('Flota propia · Tu triciclo Topmaq 2026'),
            const SizedBox(height: 12),
            Row(children: [_metric('4', 'rutas'), _metric('15', 'entregas'), _metric('${session.completedDeliveries}/15', 'simuladas')]),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: session.completedDeliveries / CompanyOwnFleetDaySession.total),
            const SizedBox(height: 12),
            if (!session.accepted)
              SizedBox(width: double.infinity, child: FilledButton(
                key: const ValueKey('own-fleet-preview-accept'),
                onPressed: () => _act(session.accept), child: const Text('Aceptar jornada de prueba'),
              ))
            else Text(session.complete ? 'Jornada de prueba completada' : 'Jornada aceptada · Ruta ${active + 1} de 4',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          ]))),
          if (session.accepted && !session.complete)
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ruta ${active + 1} · ${CompanyOwnFleetDaySession.routeNames[active]}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (!session.started)
                SizedBox(width: double.infinity, child: FilledButton.icon(
                  key: const ValueKey('own-fleet-preview-start'),
                  onPressed: () => _act(() => session.startRoute(active)), icon: const Icon(Icons.play_arrow),
                  label: const Text('Iniciar ruta de prueba')))
              else if (session.nextStop != null) ...[
                Text('Entrega ${session.completedDeliveries + 1} de 15'),
                Text(session.nextStop!, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const Text('Parada de ejemplo · sin destinatario real ni geolocalización'),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: FilledButton.icon(
                  key: const ValueKey('own-fleet-preview-deliver'),
                  onPressed: () => _act(() => session.simulateDelivery(active, activeStop!)), icon: const Icon(Icons.check_circle_outline), label: const Text('Simular entrega'))),
              ] else
                SizedBox(width: double.infinity, child: FilledButton.icon(
                  key: const ValueKey('own-fleet-preview-close'),
                  onPressed: () => _act(() => session.closeRoute(active)), icon: const Icon(Icons.flag_outlined),
                  label: const Text('Cerrar ruta de prueba'))),
            ]))),
          for (var i = 0; i < CompanyOwnFleetDaySession.routes.length; i++)
            Card(child: ExpansionTile(
              key: ValueKey('own-fleet-preview-route-${i + 1}'),
              title: Text('Ruta ${i + 1} · ${CompanyOwnFleetDaySession.routeNames[i]}'),
              subtitle: Text('${session.deliveredOn(i)}/${CompanyOwnFleetDaySession.routes[i].length} entregas · ${i < active ? 'Cerrada' : session.started && i == active ? 'En curso' : 'Pendiente'}'),
              leading: Icon(i < active ? Icons.check_circle : Icons.route_outlined),
              children: [
                for (var j = 0; j < CompanyOwnFleetDaySession.routes[i].length; j++)
                  ListTile(dense: true,
                    leading: Icon(j < session.deliveredOn(i) ? Icons.check_circle_outline : Icons.location_on_outlined),
                    title: Text(CompanyOwnFleetDaySession.routes[i][j])),
              ],
            )),
          if (session.complete)
            const Card(child: Padding(padding: EdgeInsets.all(14), child: Text(
              '15 de 15 entregas simuladas · 4 de 4 rutas cerradas. Sin efecto en la operación real.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ))),
          TextButton(key: const ValueKey('own-fleet-preview-reset'),
            onPressed: () => _act(() => _session = CompanyOwnFleetDaySession()),
            child: const Text('Reiniciar prueba')),
      ])),
    );
  }
}


/// In-memory, owner-only visual rehearsal. All values are fictitious; no
/// Supabase, wallet, notifications, GPS, real contact or storage operations.
class CompanyOwnerPreviewSession {
  CompanyOwnerPreviewSession({DateTime? now})
      : departure = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 2));
  final DateTime departure;
  static const offerId = '00000000-0000-4000-8000-000000000091';
  static const executionId = '00000000-0000-4000-8000-000000000092';
  static const stopOne = '00000000-0000-4000-8000-000000000093';
  static const stopTwo = '00000000-0000-4000-8000-000000000094';
  String _state = 'pending';
  final Set<String> _delivered = {};
  bool get _assigned => const {'assigned_company','in_progress_company','completed_company'}.contains(_state);
  Future<List<CompanyPrivateOffer>> load() async => [
    CompanyPrivateOffer(id: offerId, departure: departure,
      expires: departure.subtract(const Duration(minutes: 15)), deliveries: 2,
      netCents: 667250, supportIncluded: true, helperRequired: true,
      state: _state, executionId: _assigned ? executionId : null),
  ];
  Future<String> respond(String id, bool accept, bool helper) async {
    if (id != offerId || _state != 'pending' || (accept && !helper)) {
      throw StateError('PREVIEW_STATE');
    }
    _state = accept ? 'assigned_company' : 'declined';
    return _state;
  }
  Future<CompanyExecutionItinerary> itinerary(String id) async {
    if (id != executionId || !_assigned) throw StateError('PREVIEW_STATE');
    return CompanyExecutionItinerary(executionId, 'Almacén de ejemplo', [
      CompanyDeliveryStop(id: stopOne, ordinal: 1, recipient: 'Destinatario de prueba 1',
        address: 'Primera parada de ejemplo', phone: 'No aplica (prueba)',
        alternate: null, reference: 'Entrada de ejemplo', delivered: _delivered.contains(stopOne)),
      CompanyDeliveryStop(id: stopTwo, ordinal: 2, recipient: 'Destinatario de prueba 2',
        address: 'Segunda parada de ejemplo', phone: 'No aplica (prueba)',
        alternate: null, reference: 'Portal de ejemplo', delivered: _delivered.contains(stopTwo)),
    ]);
  }
  Future<void> transition(String id, String event, bool helper) async {
    if (id != executionId) throw StateError('PREVIEW_STATE');
    if (event == 'start' && _state == 'assigned_company' && helper) {
      _state = 'in_progress_company';
    } else if (event == 'finish' && _state == 'in_progress_company' && _delivered.length == 2) {
      _state = 'completed_company';
    } else {
      throw StateError('PREVIEW_STATE');
    }
  }
  Future<void> confirmDelivery(String execution, String parcel, String request,
      String name, Uint8List signature, Uint8List photo) async {
    if (execution != executionId || _state != 'in_progress_company' ||
        !const {stopOne,stopTwo}.contains(parcel) || name.trim().isEmpty ||
        signature.isEmpty || photo.isEmpty) {
      throw StateError('PREVIEW_STATE');
    }
    // Do not retain images or the entered name. Only a locally simulated mark.
    _delivered.add(parcel);
  }
}

class CompanyPrivateOffersScreen extends StatefulWidget {
  const CompanyPrivateOffersScreen({super.key, required this.load, required this.respond,
    required this.current, required this.itinerary, required this.transition, this.confirmDelivery, this.now, this.isPreview = false});
  final bool isPreview;
  final Future<List<CompanyPrivateOffer>> Function() load;
  final Future<String> Function(String,bool,bool) respond;
  final Future<CompanyExecutionItinerary> Function(String) itinerary;
  final Future<void> Function(String,String,bool) transition;
  final Future<void> Function(String,String,String,String,Uint8List,Uint8List)? confirmDelivery;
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

  Future<void> _deliver(CompanyPrivateOffer o,CompanyDeliveryStop s) async {
    final confirm=widget.confirmDelivery,id=o.executionId;
    if(confirm==null||id==null||o.state!='in_progress_company'||s.delivered||_busy||!widget.current())return;
    final done=await showDialog<bool>(context:context,barrierDismissible:false,builder:(_)=>CompanyDeliveryReceiptDialog(
      current:widget.current,
      submit:(request,name,signature,photo) async {
        if(!widget.current())throw StateError('SESSION');
        try { await confirm(id,s.id,request,name,signature,photo); }
        catch(_) {
          if(!widget.current())rethrow;
          final route=await widget.itinerary(id);
          if(!route.stops.any((x)=>x.id==s.id&&x.delivered))rethrow;
        }
      },
    ));
    if(!mounted||!widget.current())return;
    if(done==true)await _view(o);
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
          if(s.delivered)const Text('Entrega confirmada') else ...[
            const Text('Pendiente de entrega'),
            if(o.state=='in_progress_company'&&widget.confirmDelivery!=null)OutlinedButton(
              onPressed:_busy?null:()=>unawaited(_deliver(o,s)),child:const Text('Registrar entrega')),
          ],
        ])),
      if(o.state=='in_progress_company')FilledButton(onPressed:_busy||r.stops.any((s)=>!s.delivered)?null:
        ()=>unawaited(_change(o,'finish')),child:const Text('Finalizar recorrido')),
    ]);
  @override Widget build(BuildContext context) {
    final authorized=widget.current();
    return Scaffold(appBar:AppBar(title:const Text('Paquetería'),actions:[
      IconButton(tooltip:'Actualizar',onPressed:_busy||!authorized?null:_refresh,icon:const Icon(Icons.refresh))
    ]),body:SafeArea(child:ListView(padding:const EdgeInsets.all(12),children:[
      if(widget.isPreview) const Card(child: Padding(padding: EdgeInsets.all(12),
        child: Text('PRUEBA PRIVADA · Datos ficticios. No genera servicios ni cobros reales. Las imágenes y firmas no se envían.',style: TextStyle(fontWeight: FontWeight.bold)))),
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

String _newCompanyReceiptKey() {
 final r=Random.secure(),bytes=List<int>.generate(16,(_)=>r.nextInt(256));
 bytes[6]=(bytes[6]&15)|64;bytes[8]=(bytes[8]&63)|128;
 final h=bytes.map((x)=>x.toRadixString(16).padLeft(2,'0')).join();
 return '${h.substring(0,8)}-${h.substring(8,12)}-${h.substring(12,16)}-${h.substring(16,20)}-${h.substring(20)}';
}
void _paintCompanySignature(Canvas canvas,Size size,List<Offset?> points) {
 canvas.drawRect(Offset.zero&size,Paint()..color=Colors.white);
 final pen=Paint()..color=Colors.black..strokeWidth=3..strokeCap=StrokeCap.round;
 Offset? prev;
 for(final p in points) {
  if(p==null){prev=null;continue;}
  final x=Offset(p.dx*size.width,p.dy*size.height);
  if(prev!=null)canvas.drawLine(prev,x,pen);
  prev=x;
 }
}
class _CompanySignaturePainter extends CustomPainter {
 const _CompanySignaturePainter(this.points);
 final List<Offset?> points;
 @override void paint(Canvas canvas,Size size)=>_paintCompanySignature(canvas,size,points);
 @override bool shouldRepaint(_CompanySignaturePainter old)=>true;
}
class CompanyDeliveryReceiptDialog extends StatefulWidget {
 const CompanyDeliveryReceiptDialog({super.key,required this.current,required this.submit});
 final bool Function() current;
 final Future<void> Function(String,String,Uint8List,Uint8List) submit;
 @override State<CompanyDeliveryReceiptDialog> createState()=>_CompanyDeliveryReceiptDialogState();
}
class _CompanyDeliveryReceiptDialogState extends State<CompanyDeliveryReceiptDialog> {
 final _name=TextEditingController();
 final List<Offset?> _points=[];
 Uint8List? _photo,_signed;
 String? _error;
 String _key=_newCompanyReceiptKey();
 bool _busy=false,_frozen=false;
 @override void dispose(){_name.dispose();super.dispose();}
 void _point(Offset p,Size size) {
  if(_frozen||_busy||!widget.current())return;
  setState(()=>_points.add(Offset((p.dx/size.width).clamp(0.0,1.0).toDouble(),(p.dy/size.height).clamp(0.0,1.0).toDouble())));
 }
 Future<void> _pick() async {
  if(_busy||_frozen||!widget.current())return;
  setState(()=>_busy=true);
  try {
    final f=await ImagePicker().pickImage(source:ImageSource.camera,maxWidth:1600,maxHeight:1600,imageQuality:85);
    if(f==null||!mounted||!widget.current())return;
    final raw=await f.readAsBytes();
    if(raw.length>12000000)throw StateError('PHOTO_SIZE');
    final decoded=img.decodeImage(raw);
    if(decoded==null||decoded.width*decoded.height>12000000)throw StateError('PHOTO');
    final b=Uint8List.fromList(img.encodeJpg(decoded,quality:82));
    if(b.isEmpty||b.length>5242880)throw StateError('PHOTO_SIZE');
    if(mounted)setState(()=>_photo=b);
  }catch(_){if(mounted)setState(()=>_error='No se pudo preparar la foto. Intenta de nuevo.');}
  finally{if(mounted)setState(()=>_busy=false);}
 }
 Future<Uint8List> _signature() async {
   final rec=ui.PictureRecorder();
   _paintCompanySignature(Canvas(rec),const Size(640,280),_points);
   final picture=rec.endRecording();final image=await picture.toImage(640,280);
   try{final bytes=await image.toByteData(format:ui.ImageByteFormat.png);if(bytes==null)throw StateError('SIGNATURE');return bytes.buffer.asUint8List();}
   finally{image.dispose();picture.dispose();}
 }
 Future<void> _submit() async {
  if(_busy||!widget.current())return;
  if(_name.text.trim().isEmpty||_photo==null||_points.whereType<Offset>().length<3) {
    setState(()=>_error='Completa el nombre, la firma y la foto de entrega.');return;
  }
  setState((){_busy=true;_frozen=true;_error=null;});
  try{
   _signed??=await _signature();
   await widget.submit(_key,_name.text.trim(),_signed!,_photo!);
   if(mounted&&widget.current()){setState(()=>_busy=false);Navigator.of(context).pop(true);}
  }catch(_){if(mounted)setState(()=>_error='No se confirmó la entrega. Reintenta sin cambiar el comprobante, o comienza uno nuevo.');}
  finally{if(mounted)setState(()=>_busy=false);}
 }
 @override Widget build(BuildContext context) {
  final allowed=widget.current();
  return PopScope(canPop:!_busy,child:AlertDialog(title:const Text('Comprobante de entrega'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
    if(!allowed)const Text('La sesión ya no está disponible.'),
    if(allowed)...[
      TextField(controller:_name,enabled:!_busy&&!_frozen,maxLength:120,decoration:const InputDecoration(labelText:'Nombre de quien recibe')),
      const Text('Firma de quien recibe'),const SizedBox(height:6),
      SizedBox(width:320,height:140,child:LayoutBuilder(builder:(_,b){
        final size=Size(b.maxWidth,b.maxHeight);
        return Container(decoration:BoxDecoration(border:Border.all(color:Colors.grey)),child:GestureDetector(
          behavior:HitTestBehavior.opaque,
          onPanStart:(d)=>_point(d.localPosition,size),
          onPanUpdate:(d)=>_point(d.localPosition,size),
          onPanEnd:(_){if(!_frozen&&!_busy)setState(()=>_points.add(null));},
          child:CustomPaint(size:size,painter:_CompanySignaturePainter(List.of(_points)))));
      })),
      TextButton(onPressed:_busy||_frozen?null:()=>setState(()=>_points.clear()),child:const Text('Borrar firma')),
      OutlinedButton.icon(onPressed:_busy||_frozen?null:_pick,icon:const Icon(Icons.camera_alt),label:Text(_photo==null?'Tomar foto de entrega':'Cambiar foto')),
      if(_photo!=null)SizedBox(height:100,child:Image.memory(_photo!,fit:BoxFit.contain)),
      if(_error!=null)Text(_error!),
      if(_frozen&&!_busy)TextButton(onPressed:()=>setState((){_frozen=false;_key=_newCompanyReceiptKey();_signed=null;_error=null;}),child:const Text('Comenzar comprobante nuevo')),
      if(_busy)const LinearProgressIndicator(),
    ],
   ])),actions:[
    TextButton(onPressed:_busy?null:()=>Navigator.of(context).pop(false),child:const Text('Cancelar')),
    FilledButton(onPressed:!allowed||_busy?null:_submit,child:const Text('Confirmar entrega')),
   ]));
 }
}
