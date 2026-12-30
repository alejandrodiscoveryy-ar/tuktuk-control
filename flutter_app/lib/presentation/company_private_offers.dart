part of '../main.dart';

class CompanyPrivateOffersScreen extends StatefulWidget {
  const CompanyPrivateOffersScreen({super.key, required this.load, required this.respond,
    required this.current, required this.itinerary, required this.transition, this.confirmDelivery, this.now});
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
