import 'dart:io';
import 'dart:typed_data';
import 'package:control_tuk_tuk/main.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main(){
 late CompanyPreviewRoadGraph graph;
 late CompanyPreviewMapMetadata metadata;
 late CompanyPreviewMapData data;
 setUpAll((){
   final graphBytes=BytesBuilder(copy:false);
   for(var i=0;i<6;i++){graphBytes.add(File('web/mipyme-road-v1.part$i.bin').readAsBytesSync());}
   graph=CompanyPreviewRoadGraph(graphBytes.takeBytes());
   final meta=BytesBuilder(copy:false);
   for(var i=0;i<2;i++){meta.add(File('web/mipyme-map-context-v1.part$i.bin').readAsBytesSync());}
   final raw=meta.takeBytes();
   expect(sha256.convert(raw).toString(),'813dde4d2d4c638bad41f23df76ae6eda4b0121358a991d09a2f3f16fe65815e');
   metadata=CompanyPreviewMapMetadata(raw,29431);
   data=CompanyPreviewMapData(graph,metadata);
 });
 test('actual Havana public basemap has many streets and street names in a multi-km viewport',(){
   final edges=data.index.edges(-82420000,23100000,-82360000,23142000);
   expect(edges.length,greaterThan(1500));
   final names=edges.map((e)=>metadata.streetName(graph.way[e])).whereType<String>().toSet();
   expect(names.length,greaterThan(60));
   expect(names.any((n)=>n.toLowerCase().contains('línea')||n.toLowerCase().contains('linea')),isTrue);
   expect(edges.any((e)=>metadata.roadClass(graph.way[e])>=2),isTrue);
   expect(data.index.edges(-82000000,23100000,-81900000,23110000),isEmpty);
 });
 testWidgets('actual streets render behind the route at phone size; zoom and recenter work',(tester)async{
   final semantics=tester.ensureSemantics();try{
   tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
   addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
   final origin=[-82380000,23120000],destination=companyDayMapRoutes[0].stops[1],path=graph.solve(origin,destination);
   final route=CompanyDayMapRoute('Origen público',path.meters,path.seconds,[origin,destination],[CompanyDayMapLeg('D y Línea',path.meters,path.seconds,path.geometry)],[]);
   await tester.pumpWidget(MaterialApp(theme:ThemeData.dark(),home:Scaffold(body:CompanyPreviewStreetMap(route:route,completed:0,activeLeg:0,position:origin,loader:()=>Future.value(data)))));
   await tester.pumpAndSettle();
   expect(find.bySemanticsLabel('Mapa de calles de La Habana con recorrido'),findsOneWidget);
   expect(find.byTooltip('Acercar mapa'),findsOneWidget);
   await tester.tap(find.byTooltip('Acercar mapa'));await tester.pumpAndSettle();
   await tester.tap(find.byTooltip('Centrar recorrido'));await tester.pumpAndSettle();
   expect(tester.takeException(),isNull);
   }finally{semantics.dispose();}
 });
}
