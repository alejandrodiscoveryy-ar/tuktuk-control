part of '../main.dart';

class _CompanyMapArea {
  const _CompanyMapArea(this.kind,this.points);
  final int kind;
  final List<List<int>> points;
}
class _CompanyMapPlace {
  const _CompanyMapPlace(this.name,this.point,this.rank);
  final String name;
  final List<int> point;
  final int rank;
}

/// Public street metadata from the same OSM snapshot and ordered way IDs as
/// the directed graph. No addresses, device positions or customer records.
class CompanyPreviewMapMetadata {
  CompanyPreviewMapMetadata(Uint8List bytes,int expectedWays) {
    if(bytes.length>1000000||bytes.length<30)throw StateError('MAP_CONTEXT_SIZE');
    final data=jsonDecode(utf8.decode(bytes));
    if(data is! Map||data['version']!=1||data['wayCount']!=expectedWays||
       data['names'] is! List||data['ways'] is! List||data['places'] is! List||
       data['coast'] is! List||data['areas'] is! List){throw StateError('MAP_CONTEXT');}
    final rawNames=data['names'] as List,rawWays=data['ways'] as List;
    if(rawNames.length>10000||rawWays.length!=expectedWays*2)throw StateError('MAP_CONTEXT_WAYS');
    names=rawNames.map((n){if(n is! String||n.isEmpty||n.length>80)throw StateError('MAP_CONTEXT_NAME');return n;}).toList(growable:false);
    ways=Uint16List(rawWays.length);
    for(var i=0;i<rawWays.length;i++){
      final v=rawWays[i],limit=i.isEven?4:names.length;
      if(v is! int||v<0||v>limit)throw StateError('MAP_CONTEXT_WAYS');ways[i]=v;
    }
    List<int> point(dynamic p){
      if(p is! List||p.length!=2||p[0] is! int||p[1] is! int||p[0]< -82600000||p[0]> -82100000||p[1]<22870000||p[1]>23230000)throw StateError('MAP_CONTEXT_POINT');
      return [p[0] as int,p[1] as int];
    }
    List<List<int>> line(dynamic p){
      if(p is! List||p.length<2||p.length>6000)throw StateError('MAP_CONTEXT_LINE');
      return p.map(point).toList(growable:false);
    }
    final rawPlaces=data['places'] as List,rawCoast=data['coast'] as List,rawAreas=data['areas'] as List;
    if(rawPlaces.length>1000||rawCoast.length>500||rawAreas.length>1000)throw StateError('MAP_CONTEXT_FEATURES');
    _places=rawPlaces.map((p){
      if(p is! List||p.length!=4||p[0] is! String||(p[0] as String).length>80||p[3] is! int||p[3]<0||p[3]>2)throw StateError('MAP_CONTEXT_PLACE');
      return _CompanyMapPlace(p[0] as String,point([p[1],p[2]]),p[3] as int);
    }).toList(growable:false);
    coast=rawCoast.map(line).toList(growable:false);
    _areas=rawAreas.map((p){
      if(p is! List||p.length!=2||p[0] is! int||!(p[0]==1||p[0]==2))throw StateError('MAP_CONTEXT_AREA');
      return _CompanyMapArea(p[0] as int,line(p[1]));
    }).toList(growable:false);
  }
  late final List<String> names;
  late final Uint16List ways;
  late final List<_CompanyMapPlace> _places;
  late final List<List<List<int>>> coast;
  late final List<_CompanyMapArea> _areas;
  int roadClass(int way)=>ways[2*way];
  String? streetName(int way){final n=ways[2*way+1];return n==0?null:names[n-1];}
}

/// Sparse grid index of undirected *display* edges only. The actual directed
/// route solver, turn restrictions and authenticated proof flow are untouched.
class CompanyPreviewStreetIndex {
  CompanyPreviewStreetIndex(this.graph){
    final unique=<int>{};
    for(var e=0;e<graph.from.length;e++){
      final a=graph.from[e],b=graph.to[e],small=min(a,b),large=max(a,b);
      if(!unique.add(small*graph.lat.length+large))continue;
      final x0=_x(min(graph.lon[a],graph.lon[b])),x1=_x(max(graph.lon[a],graph.lon[b]));
      final y0=_y(min(graph.lat[a],graph.lat[b])),y1=_y(max(graph.lat[a],graph.lat[b]));
      for(var y=y0;y<=y1;y++){
        for(var x=x0;x<=x1;x++){(_cells[y*128+x]??=<int>[]).add(e);}
      }
    }
  }
  final CompanyPreviewRoadGraph graph;
  final _cells=<int,List<int>>{};
  static int _x(num n)=>((n+82600000)/5000).floor().clamp(0,100).toInt();
  static int _y(num n)=>((n-22870000)/5000).floor().clamp(0,72).toInt();
  List<int> edges(double west,double south,double east,double north){
    if(!west.isFinite||!south.isFinite||!east.isFinite||!north.isFinite||west>east||south>north||east< -82600000||west> -82100000||north<22870000||south>23230000)return const [];
    final found=<int>{};
    for(var y=_y(south);y<=_y(north);y++){
      for(var x=_x(west);x<=_x(east);x++){final cell=_cells[y*128+x];if(cell!=null)found.addAll(cell);}
    }
    return found.toList(growable:false);
  }
}
class CompanyPreviewMapData {
  CompanyPreviewMapData(CompanyPreviewRoadGraph graph,this.metadata):index=CompanyPreviewStreetIndex(graph);
  final CompanyPreviewStreetIndex index;
  final CompanyPreviewMapMetadata? metadata;
}

Future<CompanyPreviewMapData>? _companyPreviewStreetMapPending;
Future<CompanyPreviewMapData> _loadCompanyPreviewStreetMap() {
  return _companyPreviewStreetMapPending??=()async{
    final graph=await _loadCompanyPreviewRoadGraph();
    CompanyPreviewMapMetadata? metadata;
    try{
      final results=await Future.wait(List.generate(2,(i)=>http.get(Uri.base.resolve('mipyme-map-context-v1.part$i.bin')).timeout(const Duration(seconds:18))));
      final bytes=BytesBuilder(copy:false);
      for(var i=0;i<results.length;i++){
        final r=results[i];
        if(r.statusCode!=200||r.bodyBytes.length!=[327675,282668][i])throw StateError('MAP_CONTEXT_DOWNLOAD');
        bytes.add(r.bodyBytes);
      }
      final raw=bytes.takeBytes();
      if(raw.length!=610343||sha256.convert(raw).toString()!='813dde4d2d4c638bad41f23df76ae6eda4b0121358a991d09a2f3f16fe65815e')throw StateError('MAP_CONTEXT_INTEGRITY');
      metadata=CompanyPreviewMapMetadata(raw,graph._wayBase-1);
    }catch(_){/* Actual road background remains usable without names. */}
    return CompanyPreviewMapData(graph,metadata);
  }().catchError((Object error){_companyPreviewStreetMapPending=null;throw error;});
}
