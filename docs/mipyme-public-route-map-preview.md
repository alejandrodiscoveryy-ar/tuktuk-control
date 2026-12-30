# Mipyme owner-only day preview — public road map fixture

No real delivery addresses, names, phones, vehicle IDs, live GPS, geocoding service, Mapbox calls or extra infrastructure. Chosen public intersections represent the four route zones; not private delivery entrances. OpenStreetMap contributors, ODbL 1.0 (https://www.openstreetmap.org/copyright), derived from the existing project public road/index geodata. Source, license and reproducible data: vrixora-admin-canvas main b19ef54fe2abe160b213e31e3cf398dab116fa3b, public/assets/empresas/ROAD-DATA-LICENSE.md and OPEN-DATA-LICENSE.md, licensed graph parts 0–2 and index. Graph gzip SHA256 44d6a9eca010ea655c257243ed04360050f688bb51f384abadff8a578c8eab4d (Cuba extract 2026-12-29). Not complete streets or live traffic; estimate only. Road segments use verified directed paths, each starts at prior stop, no automatic return to collection point.

Example total: 34.516 km, 5366 seconds driving. Routes: 6831m/986s, 8530m/1279s, 12333m/1989s, 6822m/1112s. No service/wait time. UI labels estimate only, no real assignment/dispatch. This is a private local preview, not turn-by-turn navigation.

Reproduce geometry by saving the script below at the root of the authorized Admin checkout (same main above) and running it with the existing Bun tooling. It checks exact public crossing coordinate pairs, graph hash, directed solve/validate, bounded contextual roads (220 per route) and writes a local JSON. Numeric lon/lat microdegrees; the compiled Flutter fixture is a local read-only projection of that JSON, not a separate network data source.

```ts
import {HavanaRoadGraph} from "./src/features/admin/havana-road-graph";
import {readFileSync,writeFileSync} from "node:fs";
import {createHash} from "node:crypto";
import {gunzipSync} from "node:zlib";
const graphZip=Buffer.concat([0,1,2].map(i=>readFileSync("public/assets/empresas/havana-road-v1.part"+i+".bin")));
if(createHash("sha256").update(graphZip).digest("hex")!=="44d6a9eca010ea655c257243ed04360050f688bb51f384abadff8a578c8eab4d")throw Error("graph hash");
const graph=new HavanaRoadGraph(gunzipSync(graphZip));
const index=JSON.parse(gunzipSync(readFileSync("public/assets/empresas/havana-open-v1.json.gz")).toString());
type Crossing={label:string,streets:[string,string],lat:number,lon:number};
const p=(label:string,a:string,b:string,lat:number,lon:number):Crossing=>({label,streets:[a,b],lat,lon});
const points=[
p("23 y 26","23","avenida 26",23.122526,-82.4057),
p("D y Línea","d","linea 9",23.139854,-82.396049),
p("Espada y Zanja","espada","zanja",23.133564,-82.376429),
p("Carlos III y Oquendo","avenida salvador allende carlos iii","oquendo",23.131634,-82.372084),
p("Benjumeda y Oquendo","benjumeda","oquendo",23.127183,-82.371172),
p("Matadero y Lindero","lindero","matadero",23.122994,-82.367695),
p("Desamparados y Habana","del puerto desamparados","habana",23.129171,-82.350534),
p("Luyanó y Rosa Enríquez","calzada de luyano","rosa enriquez",23.105003,-82.355451),
p("San Julio y Santa Irene","san julio","santa irene",23.102179,-82.371916),
p("María Regla y B","b","maria regla",23.097989,-82.354805),
p("Cortés y Durán","cortes","duran",23.077945,-82.330562),
p("María Luisa y Estela","estela","maria luisa",23.058146,-82.350761),
p("Tuinicú y Guáimaro","calle guaimaro","calle tuinicu",23.056766,-82.375266),
p("Lililoy y Nacional","lililoy","nacional",23.055749,-82.379287),
p("2da y Central","2da","central",23.079702,-82.382279),
p("Embil y 14","14","embil",23.066643,-82.38851),
];
for(const pt of points){const [a,b]=pt.streets;const exists=index.crossings.some(([x,y,lat,lon]:number[])=>lat===Math.round(pt.lat*1e6)&&lon===Math.round(pt.lon*1e6)&&[index.names[x],index.names[y]].sort().join("/") === [a,b].sort().join("/"));if(!exists)throw Error("crossing "+pt.label);}
const ranges=[[0,4],[4,8],[8,12],[12,15]];
const routes=ranges.map(([start,end])=>{
 const stops=points.slice(start,end+1);let meters=0,seconds=0;
 const paths=stops.slice(1).map((pt,i)=>{const leg=graph.solve(stops[i],pt);graph.validate(stops[i],pt,leg.edges);meters+=leg.distanceM;seconds+=leg.seconds;return {point:pt.label,meters:leg.distanceM,seconds:leg.seconds,geometry:leg.geometry.map(([lon,lat])=>[Math.round(lon*1e6),Math.round(lat*1e6)])}});
 // Partial street context, bounded to public edges near the trace. Never
 // implies completeness or turn-by-turn guidance.
 const grid=new Map<string,[number,number][]>();
 for(const leg of paths)for(const [lon,lat] of leg.geometry){const g={x:Math.floor(lon/1000),y:Math.floor(lat/1000)},k=g.x+":"+g.y;const a=grid.get(k)||[];a.push([lon,lat]);grid.set(k,a)}
 const context:{score:number;edge:number;points:number[]}[]=[];const seen=new Set<string>();
 for(let edge=0;edge<graph.to.length;edge++){const a=graph.from[edge],b=graph.to[edge],pair=a<b?a+":"+b:b+":"+a;if(seen.has(pair))continue;seen.add(pair);
  const x1=graph.lon[a],y1=graph.lat[a],x2=graph.lon[b],y2=graph.lat[b],x=(x1+x2)/2,y=(y1+y2)/2,gx=Math.floor(x/1000),gy=Math.floor(y/1000);let score=Infinity;
  for(let dx=-2;dx<=2;dx++)for(let dy=-2;dy<=2;dy++)for(const [px,py] of grid.get((gx+dx)+":"+(gy+dy))||[])score=Math.min(score,Math.hypot((px-x)*.92,py-y));
  if(score<=1600)context.push({score,edge,points:[x1,y1,x2,y2]});
 }
 context.sort((a,b)=>a.score-b.score||a.edge-b.edge);
 return {context:context.slice(0,220).map(x=>x.points),start:stops[0].label,stops:stops.map(x=>({label:x.label,lat:Math.round(x.lat*1e6),lon:Math.round(x.lon*1e6)})),paths,meters,seconds};
});
console.log(routes.map(r=>({start:r.start,stops:r.paths.length,km:r.meters/1000,min:Math.round(r.seconds/60),geometry:r.paths.reduce((n,p)=>n+p.geometry.length,0)})));
writeFileSync("/tmp/mipyme-vial-fixture.json",JSON.stringify({source:"OpenStreetMap, snapshot 2026-12-29",graphSha:"44d6a9eca010ea655c257243ed04360050f688bb51f384abadff8a578c8eab4d",routes}));

```
