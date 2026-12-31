part of '../main.dart';

class _CompanyMapFrame {
  _CompanyMapFrame(this.size,this.route,this.position,this.zoom,this.pan){
    final pts=[...route.stops,...route.legs.expand((l)=>l.geometry),if(position!=null)position!];
    final x0=pts.map((p)=>p[0]).reduce((a,b)=>a<b?a:b),x1=pts.map((p)=>p[0]).reduce((a,b)=>a>b?a:b);
    final y0=pts.map((p)=>p[1]).reduce((a,b)=>a<b?a:b),y1=pts.map((p)=>p[1]).reduce((a,b)=>a>b?a:b);
    cx=(x0+x1)/2;cy=(y0+y1)/2;
    final dx=max(450.0,(x1-x0)*.92),dy=max(450.0,(y1-y0).toDouble());
    // The right-side toolbar must never cover a marker at the initial fit.
    final toolbarSpace=size.width>=140?52.0:0.0;
    mapCenterX=(size.width-toolbarSpace)/2;
    baseScale=min(max(1,size.width-toolbarSpace-48)/dx,max(1,size.height-48)/dy);
    scale=baseScale*zoom;
  }
  final Size size;
  final CompanyDayMapRoute route;
  final List<int>? position;
  final double zoom;
  final Offset pan;
  late final double cx,cy,baseScale,scale,mapCenterX;
  Offset pos(List<int> p)=>Offset(mapCenterX+pan.dx+(p[0]-cx)*.92*scale,size.height/2+pan.dy-(p[1]-cy)*scale);
  double get west=>cx+(-mapCenterX-pan.dx)/(.92*scale);
  double get east=>cx+(size.width-mapCenterX-pan.dx)/(.92*scale);
  double get south=>cy+(-size.height/2+pan.dy)/scale;
  double get north=>cy+(size.height/2+pan.dy)/scale;
  double get widthMeters=>(east-west)*.102;
}

/// Initial marker positions for phone-size fit regression; not used for routes.
@visibleForTesting
List<Offset> companyPreviewInitialMapMarkers(CompanyDayMapRoute route,Size size,{List<int>? position}){
 final f=_CompanyMapFrame(size,route,position,1,Offset.zero);
 return [...route.stops,if(position!=null)position].map(f.pos).toList(growable:false);
}

class _CompanyStreetPainter extends CustomPainter {
  const _CompanyStreetPainter(this.data,this.route,this.position,this.completed,this.activeLeg,this.zoom,this.pan,this.dark,this.completedLegs,this.incidentLegs,this.notPerformedLegs,this.markerColors);
  final CompanyPreviewMapData data;
  final CompanyDayMapRoute route;
  final List<int>? position;
  final int completed;
  final int? activeLeg;
  final double zoom;
  final Offset pan;
  final bool dark;
  final Set<int>? completedLegs;
  final Set<int> incidentLegs,notPerformedLegs;
  final Map<int,Color> markerColors;
  Color _legColor(int i)=>incidentLegs.contains(i)?Colors.orangeAccent:notPerformedLegs.contains(i)?const Color(0xff8c959f):(completedLegs?.contains(i)??i<completed)?const Color(0xff32cc85):i==activeLeg?Colors.orangeAccent:const Color(0xff438dff);

  @override
  void paint(Canvas canvas,Size size){
    if(size.width<30||size.height<30||route.stops.isEmpty)return;
    final f=_CompanyMapFrame(size,route,position,zoom,pan),g=data.index.graph,m=data.metadata;
    final viewport=Offset.zero&size;
    canvas.save();canvas.clipRect(viewport);
    final background=dark?const Color(0xff17282d):const Color(0xffe9eee8);
    canvas.drawRect(viewport,Paint()..color=background);
    ui.Path pathOf(List<List<int>> points){
      final first=f.pos(points.first),p=ui.Path()..moveTo(first.dx,first.dy);
      for(final point in points.skip(1)){final q=f.pos(point);p.lineTo(q.dx,q.dy);}return p;
    }
    if(m!=null){
      for(final area in m._areas){
        final p=pathOf(area.points)..close();
        if(!p.getBounds().overlaps(viewport))continue;
        canvas.drawPath(p,Paint()..color=(area.kind==1?(dark?const Color(0xff17455b):const Color(0xff99c9e3)):(dark?const Color(0xff244737):const Color(0xffc9dfbc))));
      }
      for(final line in m.coast){final p=pathOf(line);if(p.getBounds().overlaps(viewport))canvas.drawPath(p,Paint()..color=(dark?const Color(0xff558da9):const Color(0xff62a6c9))..style=PaintingStyle.stroke..strokeWidth=2);}
    }
    final roads=List.generate(5,(_)=>ui.Path());
    final labels=<String,(Offset,int,double)>{};
    final visible=data.index.edges(f.west,f.south,f.east,f.north);
    for(final edge in visible){
      final a=g.from[edge],b=g.to[edge],way=g.way[edge];
      final kind=m?.roadClass(way)??1;
      if(f.widthMeters>22000&&kind<2||f.widthMeters>13000&&kind==0)continue;
      final pa=f.pos([g.lon[a],g.lat[a]]),pb=f.pos([g.lon[b],g.lat[b]]);
      final bounds=Rect.fromPoints(pa,pb).inflate(1);
      if(!bounds.overlaps(viewport))continue;
      roads[kind].moveTo(pa.dx,pa.dy);roads[kind].lineTo(pb.dx,pb.dy);
      if(m==null)continue;
      final name=m.streetName(way);
      if(name==null||(f.widthMeters>8000&&kind<2)||(f.widthMeters>3500&&kind==0))continue;
      final mid=(pa+pb)/2,length=(pa-pb).distance;
      if(!viewport.deflate(12).contains(mid)||length<3)continue;
      final old=labels[name];
      if(old==null||kind>old.$2||kind==old.$2&&length>old.$3)labels[name]=(mid,kind,length);
    }
    final roadColors=dark?const [Color(0xff3f5158),Color(0xff52656e),Color(0xff71848e),Color(0xff9ba9b2),Color(0xffbec8ce)]:const [Color(0xffc8d0c8),Color(0xffc1c9c5),Color(0xffa5b2ae),Color(0xff8c9a99),Color(0xff788a8a)];
    final widths=f.widthMeters>9000?[.55,.75,1.25,1.85,2.4]:[.7,1.1,1.75,2.5,3.2];
    for(var i=0;i<5;i++){canvas.drawPath(roads[i],Paint()..color=roadColors[i]..strokeWidth=widths[i]..style=PaintingStyle.stroke..strokeCap=StrokeCap.round);}
    final occupied=<Rect>[];
    final labelColor=dark?const Color(0xffe1e9eb):const Color(0xff31474e);
    void drawLabel(String name,Offset point,{required bool place}){
      if(name.length>30||!viewport.deflate(14).contains(point))return;
      final tp=TextPainter(text:TextSpan(text:name,style:TextStyle(color:labelColor,fontSize:place?11:9.5,fontWeight:place?FontWeight.w800:FontWeight.w600)),textDirection:ui.TextDirection.ltr,maxLines:1)..layout(maxWidth:145);
      final rect=Rect.fromCenter(center:point,width:tp.width+7,height:tp.height+4);
      if(!viewport.contains(rect.topLeft)||!viewport.contains(rect.bottomRight)||occupied.any((r)=>r.inflate(2).overlaps(rect))){tp.dispose();return;}
      occupied.add(rect);
      canvas.drawRRect(RRect.fromRectAndRadius(rect,const Radius.circular(3)),Paint()..color=background.withValues(alpha:.88));
      tp.paint(canvas,Offset(point.dx-tp.width/2,point.dy-tp.height/2));tp.dispose();
    }
    if(m!=null){
      final places=m._places.where((p)=>f.widthMeters<8000||p.rank<2).toList()..sort((a,b)=>a.rank.compareTo(b.rank));
      for(final p in places){if(occupied.length>=12)break;drawLabel(p.name,f.pos(p.point),place:true);}
      final ranked=labels.entries.toList()..sort((a,b){final byClass=b.value.$2.compareTo(a.value.$2);return byClass!=0?byClass:b.value.$3.compareTo(a.value.$3);});
      for(final entry in ranked){if(occupied.length>=(f.widthMeters<4000?38:24))break;drawLabel(entry.key,entry.value.$1,place:false);}
    }
    // Keep an explicit colored route overlay and use only actual directed geometry.
    for(var i=0;i<route.legs.length;i++){
      final geometry=route.legs[i].geometry;if(geometry.length<2)continue;
      final p=pathOf(geometry),color=_legColor(i);
      canvas.drawPath(p,Paint()..color=Colors.black.withValues(alpha:.48)..strokeWidth=8..style=PaintingStyle.stroke..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round);
      canvas.drawPath(p,Paint()..color=color..strokeWidth=4.2..style=PaintingStyle.stroke..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round);
    }
    for(var i=0;i<route.stops.length;i++){
      final label=route.markerLabel(i);if(label==null)continue;
      final p=f.pos(route.stops[i]);if(!viewport.inflate(14).contains(p))continue;
      final color=markerColors[i]??(i==0?const Color(0xff438dff):_legColor(i-1));
      canvas.drawCircle(p,12,Paint()..color=Colors.white);
      canvas.drawCircle(p,10,Paint()..color=color);
      final tp=TextPainter(text:TextSpan(text:label,style:const TextStyle(color:Colors.black,fontSize:10,fontWeight:FontWeight.w800)),textDirection:ui.TextDirection.ltr)..layout();
      tp.paint(canvas,Offset(p.dx-tp.width/2,p.dy-tp.height/2));tp.dispose();
    }
    if(position!=null){final p=f.pos(position!);canvas.drawCircle(p,10,Paint()..color=Colors.white);canvas.drawCircle(p,8,Paint()..color=Colors.blueAccent);}
    // A north indicator and scale help orient the driver without decorative clutter.
    const north=Offset(15,17);
    final tp=TextPainter(text:TextSpan(text:'N ↑',style:TextStyle(color:labelColor,fontSize:11,fontWeight:FontWeight.w800)),textDirection:ui.TextDirection.ltr)..layout();
    tp.paint(canvas,north);tp.dispose();
    canvas.restore();
  }
  @override bool shouldRepaint(covariant _CompanyStreetPainter old)=>old.data!=data||old.route!=route||old.position!=position||old.completed!=completed||old.activeLeg!=activeLeg||old.zoom!=zoom||old.pan!=pan||old.dark!=dark||old.completedLegs!=completedLegs||old.incidentLegs!=incidentLegs||old.notPerformedLegs!=notPerformedLegs||old.markerColors!=markerColors;
}

/// Interactive, on-device map from the actual OSM road network. The first
/// request fetches public map assets only; neither GPS nor destination is sent.
class CompanyPreviewStreetMap extends StatefulWidget {
  const CompanyPreviewStreetMap({super.key,required this.route,required this.completed,this.activeLeg,this.position,this.height=240,this.loader,this.allowExpand=true,this.completedLegs,this.incidentLegs=const {},this.notPerformedLegs=const {},this.markerColors=const {}});
  final CompanyDayMapRoute route;
  final int completed;
  final int? activeLeg;
  final Set<int>? completedLegs;
  final Set<int> incidentLegs,notPerformedLegs;
  final Map<int,Color> markerColors;
  final List<int>? position;
  final double height;
  final bool allowExpand;
  final Future<CompanyPreviewMapData> Function()? loader;
  @override State<CompanyPreviewStreetMap> createState()=>_CompanyPreviewStreetMapState();
}
class _CompanyPreviewStreetMapState extends State<CompanyPreviewStreetMap> {
  late Future<CompanyPreviewMapData> _load;
  double _zoom=1,_startZoom=1;
  Offset _pan=Offset.zero,_startPan=Offset.zero,_focal=Offset.zero;
  @override void initState(){super.initState();_load=(widget.loader??_loadCompanyPreviewStreetMap)();}
  @override void didUpdateWidget(covariant CompanyPreviewStreetMap old){
    super.didUpdateWidget(old);
    if(old.route.origin!=widget.route.origin||old.route.meters!=widget.route.meters||!_samePoint(old.position,widget.position)||!_samePoint(old.route.stops.last,widget.route.stops.last)){
      _zoom=1;_pan=Offset.zero;
    }
  }
  bool _samePoint(List<int>? a,List<int>? b)=>a==null||b==null?a==b:a.length==b.length&&a[0]==b[0]&&a[1]==b[1];
  void _center(){setState((){_zoom=1;_pan=Offset.zero;});}
  void _zoomBy(double factor){setState(()=>_zoom=(_zoom*factor).clamp(.7,12).toDouble());}
  @override
  Widget build(BuildContext context){
    final colors=Theme.of(context).colorScheme;
    final dark=Theme.of(context).brightness==Brightness.dark;
    return FutureBuilder<CompanyPreviewMapData>(future:_load,builder:(context,state){
      final data=state.data;
      return ClipRRect(
        borderRadius:BorderRadius.circular(14),
        child:SizedBox(height:widget.height,width:double.infinity,child:Stack(fit:StackFit.expand,children:[
          if(data!=null)
            Semantics(label:'Mapa de calles de La Habana con recorrido',child:GestureDetector(
              behavior:HitTestBehavior.opaque,onScaleStart:(d){_startZoom=_zoom;_startPan=_pan;_focal=d.localFocalPoint;},
              onScaleUpdate:(d){setState((){_zoom=(_startZoom*d.scale).clamp(.7,12).toDouble();final delta=d.localFocalPoint-_focal;_pan=Offset((_startPan.dx+delta.dx).clamp(-5000.0,5000.0).toDouble(),(_startPan.dy+delta.dy).clamp(-5000.0,5000.0).toDouble());});},
              child:CustomPaint(painter:_CompanyStreetPainter(data,widget.route,widget.position,widget.completed,widget.activeLeg,_zoom,_pan,dark,widget.completedLegs,widget.incidentLegs,widget.notPerformedLegs,widget.markerColors)),
            ))
          else ColoredBox(color:colors.surfaceContainerHigh,child:CustomPaint(painter:_CompanyDayMapPainter(widget.route,widget.completed,Colors.blue.shade600,Colors.green.shade600,colors.outlineVariant,colors.onPrimary,currentPosition:widget.position,activeLeg:widget.activeLeg,completedLegs:widget.completedLegs,incidentLegs:widget.incidentLegs,notPerformedLegs:widget.notPerformedLegs,markerColors:widget.markerColors))),
          if(data!=null)Positioned(right:6,top:6,child:Material(color:colors.surface.withValues(alpha:.93),borderRadius:BorderRadius.circular(12),child:Column(mainAxisSize:MainAxisSize.min,children:[
            IconButton(tooltip:'Acercar mapa',onPressed:()=>_zoomBy(1.6),icon:const Icon(Icons.add),visualDensity:VisualDensity.compact),
            IconButton(tooltip:'Alejar mapa',onPressed:()=>_zoomBy(1/1.6),icon:const Icon(Icons.remove),visualDensity:VisualDensity.compact),
            IconButton(tooltip:'Centrar recorrido',onPressed:_center,icon:const Icon(Icons.center_focus_strong),visualDensity:VisualDensity.compact),
            if(widget.allowExpand)IconButton(tooltip:'Ampliar mapa',onPressed:()=>Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>Scaffold(appBar:AppBar(title:const Text('Mapa del recorrido')),body:SafeArea(child:LayoutBuilder(builder:(_,b)=>CompanyPreviewStreetMap(route:widget.route,completed:widget.completed,activeLeg:widget.activeLeg,position:widget.position,completedLegs:widget.completedLegs,incidentLegs:widget.incidentLegs,notPerformedLegs:widget.notPerformedLegs,markerColors:widget.markerColors,height:b.maxHeight,loader:()=>Future.value(data),allowExpand:false)))))),icon:const Icon(Icons.open_in_full),visualDensity:VisualDensity.compact),
          ]))),
          if(state.connectionState!=ConnectionState.done||data==null||data.metadata==null)
            Positioned(left:5,bottom:5,right:5,child:Align(alignment:Alignment.bottomLeft,child:Material(color:colors.surface.withValues(alpha:.92),borderRadius:BorderRadius.circular(6),child:Padding(padding:const EdgeInsets.symmetric(horizontal:6,vertical:4),child:Text(state.connectionState!=ConnectionState.done?'Cargando calles…':data==null?'Mapa de calles no disponible · trazado de referencia':'Calles sin nombres disponibles',style:const TextStyle(fontSize:10)))))),
        ])),
      );
    });
  }
}
