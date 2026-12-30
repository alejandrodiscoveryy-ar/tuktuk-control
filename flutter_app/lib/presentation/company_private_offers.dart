part of '../main.dart';

class CompanyPrivateOffersScreen extends StatefulWidget {
  const CompanyPrivateOffersScreen({super.key, required this.load, required this.respond,
    required this.current, this.now});
  final Future<List<CompanyPrivateOffer>> Function() load;
  final Future<String> Function(String,bool) respond;
  final bool Function() current;
  final DateTime Function()? now;
  @override State<CompanyPrivateOffersScreen> createState()=>_CompanyPrivateOffersScreenState();
}
class _CompanyPrivateOffersScreenState extends State<CompanyPrivateOffersScreen> {
  List<CompanyPrivateOffer> _offers=const [];
  bool _busy=false, _loaded=false;
  String? _message;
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
      setState((){_offers=list;_loaded=true;});
    }catch(_){if(mounted)setState((){_offers=const [];_loaded=false;_message='No se pudo comprobar el acceso. Actualiza.';});}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _respond(CompanyPrivateOffer offer,bool accept) async {
    if(_busy||!widget.current()||!offer.actionableAt(_now))return;
    setState(()=>_busy=true);
    try {
      final r=await widget.respond(offer.id,accept);
      if(!mounted)return;
      if(!widget.current())throw StateError('SESSION');
      final rows=await widget.load();
      if(!mounted)return;
      if(!widget.current()||!rows.any((x)=>x.id==offer.id&&x.state==r))throw StateError('VERIFY');
      setState((){_offers=rows;_loaded=true;_message=r=='accepted_pending_native'?
        'Interés registrado. Espera la confirmación de TukTuk; todavía no es una asignación.':
        r=='declined'?'Respuesta registrada.':'La oferta ya venció.';});
    }catch(_){if(mounted)setState((){_offers=const [];_loaded=false;_message='No se pudo confirmar tu respuesta. Actualiza antes de reintentar.';});}
    finally{if(mounted)setState(()=>_busy=false);}
  }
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
          if(o.state=='accepted_pending_native')const Text('Pendiente de confirmación y asignación de TukTuk'),
          if(o.state=='declined')const Text('Rechazada'),
          if(o.state=='cancelled'||o.state=='expired'|| (o.state=='pending'&&!o.actionableAt(_now)))const Text('No disponible'),
          if(o.actionableAt(_now))Wrap(spacing:8,children:[
            FilledButton(onPressed:_busy?null:()=>unawaited(_respond(o,true)),child:const Text('Me interesa')),
            OutlinedButton(onPressed:_busy?null:()=>unawaited(_respond(o,false)),child:const Text('Rechazar')),
          ])
        ])))
    ])));
  }
}
