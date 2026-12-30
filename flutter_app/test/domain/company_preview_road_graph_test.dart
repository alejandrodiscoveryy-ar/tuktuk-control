import 'dart:io';
import 'dart:typed_data';
import 'package:control_tuk_tuk/main.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main(){
  late CompanyPreviewRoadGraph graph;
  setUpAll((){
    final bytes=BytesBuilder(copy:false);
    for(var i=0;i<6;i++){
      bytes.add(File('web/mipyme-road-v1.part$i.bin').readAsBytesSync());
    }
    final raw=bytes.takeBytes();
    expect(raw.length,1860461);
    expect(sha256.convert(raw).toString(),'a3dced28844f3243a336be625a3a2f34895d23f8bde9141de51dab82eaff3af1');
    graph=CompanyPreviewRoadGraph(raw);
  });
  test('actual ODbL graph matches fifteen directed reference route distances',(){
    for(final r in companyDayMapRoutes){
      for(var i=0;i<r.legs.length;i++){
        final path=graph.solve(r.stops[i],r.stops[i+1]);
        expect(path.meters+path.startSnap+path.endSnap,r.legs[i].meters);
        expect(path.geometry.isNotEmpty,isTrue);
        expect(path.seconds,greaterThan(0));
      }
    }
  });
  test('public arbitrary origin can route through mapped roads; outside rejects',(){
    final origin=[-82380000,23120000];
    final path=graph.solve(origin,companyDayMapRoutes[0].stops[1]);
    expect(path.geometry.length,greaterThan(2));
    expect(path.startSnap,lessThanOrEqualTo(300));
    expect(path.meters,greaterThan(100));
    expect(()=>graph.solve([-80000000,23000000],companyDayMapRoutes[0].stops[1]),throwsStateError);
    expect(()=>graph.solve(origin,companyDayMapRoutes[0].stops[1],maxVisited:1),throwsStateError);
  });
}
