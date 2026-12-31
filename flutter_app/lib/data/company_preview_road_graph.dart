part of '../main.dart';

// Public ODbL road snapshot. No GPS is sent to a route service.
class CompanyPreviewRoadPath {
  const CompanyPreviewRoadPath(this.geometry,this.meters,this.seconds,this.startSnap,this.endSnap);
  final List<List<int>> geometry;
  final int meters,seconds,startSnap,endSnap;
}

class _CompanyRoadReader {
  _CompanyRoadReader(this.bytes);
  final Uint8List bytes;
  int cursor=4;
  int u(){
    var value=0,mul=1;
    for(var i=0;i<8;i++){
      if(cursor>=bytes.length)throw StateError('GRAPH_EOF');
      final c=bytes[cursor++];value+=(c&127)*mul;
      if(c<128)return value;
      mul*=128;
    }
    throw StateError('GRAPH_INT');
  }
  int z(){final n=u();return n.isOdd?-(n+1)~/2:n~/2;}
}
class _CompanyRoadQueueItem {
  const _CompanyRoadQueueItem(this.key,this.score);
  final int key;
  final double score;
}
class _CompanyRoadHeap {
  final _items=<_CompanyRoadQueueItem>[];
  bool get isNotEmpty=>_items.isNotEmpty;
  void push(_CompanyRoadQueueItem item){
    var i=_items.length;_items.add(item);
    while(i>0){
      final p=(i-1)~/2;
      if(_items[p].score<=item.score)break;
      _items[i]=_items[p];i=p;
    }
    _items[i]=item;
  }
  _CompanyRoadQueueItem pop(){
    final first=_items.first,last=_items.removeLast();
    if(_items.isNotEmpty){
      var i=0;
      while(true){
        var child=i*2+1;
        if(child>=_items.length)break;
        if(child+1<_items.length&&_items[child+1].score<_items[child].score)child++;
        if(_items[child].score>=last.score)break;
        _items[i]=_items[child];i=child;
      }
      _items[i]=last;
    }
    return first;
  }
}
class _CompanyRoadRule {
  final only=<int>{},no=<int>{};
}
class CompanyPreviewRoadGraph {
  CompanyPreviewRoadGraph(Uint8List bytes){
    if(bytes.length<16||bytes.length>12000000||String.fromCharCodes(bytes.take(4))!='HRG1')throw StateError('GRAPH');
    final r=_CompanyRoadReader(bytes);
    final n=r.u(),e=r.u(),nr=r.u();
    if(n<2||n>250000||e<1||e>700000||nr>30000)throw StateError('GRAPH_SIZE');
    lat=Int32List(n);lon=Int32List(n);offsets=Uint32List(n+1);
    from=Uint32List(e);to=Uint32List(e);meters=Uint32List(e);seconds=Uint32List(e);way=Uint32List(e);connected=Uint8List(n);
    var a=0,b=0;
    for(var i=0;i<n;i++){
      a+=r.z();b+=r.z();
      if(a<22870000||a>23230000||b< -82600000||b> -82100000)throw StateError('GRAPH_BBOX');
      lat[i]=a;lon[i]=b;
    }
    var f=0,w=0,maxw=0;
    for(var i=0;i<e;i++){
      f+=r.u();final t=f+r.z(),m=r.u(),s=r.u();w+=r.z();
      if(f>=n||t<0||t>=n||w<0||w>700000||m<1||m>500000||s<1||s>360000)throw StateError('GRAPH_EDGE');
      from[i]=f;to[i]=t;meters[i]=m;seconds[i]=s;way[i]=w;offsets[f+1]++;connected[f]=1;connected[t]=1;
      if(w>maxw)maxw=w;
    }
    for(var i=1;i<=n;i++){offsets[i]+=offsets[i-1];}
    _wayBase=maxw+2;
    for(var i=0;i<nr;i++){
      final fw=r.u(),via=r.u(),tw=r.u(),only=r.u();
      if(fw>maxw||tw>maxw||via>=n||only>1)throw StateError('GRAPH_RULE');
      final rule=_rules.putIfAbsent(via*_wayBase+fw,()=>_CompanyRoadRule());
      (only==1?rule.only:rule.no).add(tw);
    }
    if(r.cursor!=bytes.length)throw StateError('GRAPH_TRAILING');
  }
  late final Int32List lat,lon;
  late final Uint32List offsets,from,to,meters,seconds,way;
  late final Uint8List connected;
  late final int _wayBase;
  final _rules=<int,_CompanyRoadRule>{};
  List<int> _point(int i)=>[lon[i],lat[i]];
  static double distance(List<int> a,List<int> b){
    const rad=pi/180000000;
    final y=(a[1]-b[1])*rad,x=(a[0]-b[0])*rad;
    final sy=sin(y/2),sx=sin(x/2);
    final h=sy*sy+cos(a[1]*rad)*cos(b[1]*rad)*sx*sx;
    return 12742000*asin(sqrt(h.clamp(0.0,1.0)));
  }
  (int,int) _snap(List<int> p){
    var best=-1;var d=301.0;
    for(var i=0;i<lat.length;i++){
      if(connected[i]==0||(lat[i]-p[1]).abs()>3100||(lon[i]-p[0]).abs()>3100)continue;
      final x=distance(p,_point(i));
      if(x<d){d=x;best=i;}
    }
    if(best<0||d>300)throw StateError('UNMAPPED_ROAD');
    return (best,d.ceil());
  }
  bool _allowed(int n,int prev,int next){
    if(prev<0)return true;
    final rule=_rules[n*_wayBase+prev];
    return rule==null||(!rule.no.contains(next)&&(rule.only.isEmpty||rule.only.contains(next)));
  }
  CompanyPreviewRoadPath solve(List<int> a,List<int> b,{int maxVisited=220000}){
    if(a.length!=2||b.length!=2||maxVisited<1||maxVisited>220000)throw StateError('POINT');
    final start=_snap(a),end=_snap(b),base=_wayBase,initial=start.$1*base;
    final heap=_CompanyRoadHeap(),dist=<int,int>{initial:0},previous=<int,(int,int)>{};
    final target=_point(end.$1);
    heap.push(_CompanyRoadQueueItem(initial,.6*distance(_point(start.$1),target)));
    var visited=0,finish=-1;
    while(heap.isNotEmpty){
      if(++visited>maxVisited)throw StateError('ROUTE_BOUND');
      final h=heap.pop(),node=h.key~/base,prev=h.key%base-1,g=dist[h.key]!;
      if(h.score>g+.6*distance(_point(node),target)+.001)continue;
      if(node==end.$1){finish=h.key;break;}
      for(var i=offsets[node];i<offsets[node+1];i++){
        final w=way[i];if(!_allowed(node,prev,w))continue;
        final next=to[i],k=next*base+w+1,d=g+meters[i];
        if(d>=(dist[k]??0x7fffffff))continue;
        dist[k]=d;previous[k]=(h.key,i);
        heap.push(_CompanyRoadQueueItem(k,d+.6*distance(_point(next),target)));
      }
    }
    if(finish<0)throw StateError('NO_MAPPED_ROUTE');
    final edges=<int>[];
    for(var k=finish;k!=initial;){
      final p=previous[k];if(p==null||edges.length>=4970)throw StateError('ROUTE_BOUND');
      edges.add(p.$2);k=p.$1;
    }
    var node=start.$1,prev=-1,m=0,s=0;
    final geometry=<List<int>>[_point(node)];
    for(final i in edges.reversed){
      if(from[i]!=node||!_allowed(node,prev,way[i]))throw StateError('PATH_DISCONTINUITY');
      node=to[i];prev=way[i];m+=meters[i];s+=seconds[i];geometry.add(_point(node));
    }
    if(node!=end.$1||m>500000)throw StateError('PATH_ENDPOINT');
    return CompanyPreviewRoadPath(geometry,m,s,start.$2,end.$2);
  }
}

CompanyPreviewRoadGraph? _companyPreviewRoadCache;
Future<CompanyPreviewRoadGraph>? _companyPreviewRoadPending;
Future<CompanyPreviewRoadGraph> _loadCompanyPreviewRoadGraph(){
  if(_companyPreviewRoadCache!=null)return Future.value(_companyPreviewRoadCache!);
  return _companyPreviewRoadPending??=_downloadCompanyPreviewRoadGraph().whenComplete(()=>_companyPreviewRoadPending=null);
}
Future<CompanyPreviewRoadGraph> _downloadCompanyPreviewRoadGraph() async {
  if(!kIsWeb)throw StateError('WEB_PREVIEW_ONLY');
  final responses=await Future.wait(List.generate(6,(i)=>http.get(Uri.base.resolve('mipyme-road-v1.part$i.bin')).timeout(const Duration(seconds:18))));
  final bytes=BytesBuilder(copy:false);
  for(var i=0;i<responses.length;i++){
    final response=responses[i];
    final expected=i<5?327675:222086;
    if(response.statusCode!=200||response.bodyBytes.length!=expected)throw StateError('GRAPH_DOWNLOAD');
    bytes.add(response.bodyBytes);
  }
  final raw=bytes.takeBytes();
  if(raw.length!=1860461||sha256.convert(raw).toString()!='a3dced28844f3243a336be625a3a2f34895d23f8bde9141de51dab82eaff3af1')throw StateError('GRAPH_INTEGRITY');
  return _companyPreviewRoadCache=CompanyPreviewRoadGraph(raw);
}
