import osmium,json,sys,math,hashlib, pathlib
nodes=json.load(open(sys.argv[1]))
ids=sorted({e[4] for e in nodes['edges']}); indices={x:i for i,x in enumerate(ids)}
classes={'motorway':4,'trunk':4,'motorway_link':3,'trunk_link':3,'primary':3,'primary_link':3,'secondary':2,'secondary_link':2,'tertiary':2,'tertiary_link':2,'residential':1,'unclassified':1,'living_street':1,'road':1,'service':0}
def inside(lon,lat):return -82.60<=lon<=-82.10 and 22.87<=lat<=23.23
meta=[None]*len(ids);places=set();coast=[];areas=[]
def coords(w):
  ps=[]
  for n in w.nodes:
   if not n.location.valid():return []
   lon,lat=n.location.lon,n.location.lat
   if not inside(lon,lat):return []
   ps.append([round(lon*1e6),round(lat*1e6)])
  return ps
def simplify(ps,step=25):
 out=[ps[0]]
 for p in ps[1:-1]:
  if (p[0]-out[-1][0])**2+(p[1]-out[-1][1])**2>=step**2:out.append(p)
 out.append(ps[-1])
 return out
class H(osmium.SimpleHandler):
 def way(self,w):
  t=w.tags
  if w.id in indices:
   name=t.get('name','').strip()
   if len(name)>80:name=''
   meta[indices[w.id]]=(classes.get(t.get('highway',''),1),name)
  nat=t.get('natural','')
  if nat=='coastline':
   ps=coords(w)
   if len(ps)>1:coast.append(simplify(ps,30))
  if (nat in ('water','wood') or t.get('leisure') in ('park','garden') or t.get('landuse') in ('forest','grass','recreation_ground')) and w.is_closed():
   ps=coords(w)
   if len(ps)<4 or len(ps)>5000:return
   # Only visible-area public land-cover polygons, excluding tiny ornamental geometry.
   xs=[p[0] for p in ps];ys=[p[1] for p in ps]
   if (max(xs)-min(xs))*(max(ys)-min(ys))<150000:return
   line=simplify(ps,25)
   if len(line)>=4:areas.append([1 if nat=='water' else 2,line])
 def node(self,n):
  if not n.location.valid():return
  lon,lat=n.location.lon,n.location.lat
  if not inside(lon,lat):return
  k=n.tags.get('place','');name=n.tags.get('name','').strip()
  if k in ('suburb','neighbourhood','quarter','borough','town','village','city') and 2<=len(name)<=80:
   places.add((name,round(lon*1e6),round(lat*1e6),0 if k in ('city','town','borough') else 1 if k in ('suburb','quarter') else 2))
h=H();h.apply_file(sys.argv[2],locations=True,idx='flex_mem')
assert all(x is not None for x in meta),(len(meta),sum(x is None for x in meta))
def polygon_area(ps):return abs(sum(a[0]*b[1]-b[0]*a[1] for a,b in zip(ps,ps[1:]+ps[:1])))/2
areas=[a for a in areas if polygon_area(a[1])>3e6]
names=sorted({x[1] for x in meta if x[1]});name_idx={n:i+1 for i,n in enumerate(names)}
out={'version':1,'wayCount':len(ids),'names':names,'ways':[x for cls,name in meta for x in (cls,name_idx.get(name,0))],'places':sorted(places),'coast':coast,'areas':areas}
p=pathlib.Path(sys.argv[3]);p.write_text(json.dumps(out,separators=(',',':'),ensure_ascii=False),encoding='utf-8')
print('way count',len(ids),'names',len(names),'places',len(places),'coasts',len(coast),'areas',len(areas),'size',p.stat().st_size,'sha256',hashlib.sha256(p.read_bytes()).hexdigest())
