import 'dart:convert';
import 'dart:io';

import 'package:control_tuk_tuk/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(
    'com.alejandrocruz.tuktukcontrol/map_capability',
  );
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('Android graphics capability uses raster when GLES3 is unsupported or unknown',
      () async {
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    for (final supported in [true, false]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'supportsNativeMap');
        return supported;
      });
      expect(await readAndroidNativeMapCapability(), supported);
    }
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await readAndroidNativeMapCapability(), isFalse);
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'UNAVAILABLE');
    });
    expect(await readAndroidNativeMapCapability(), isFalse);
  });

  test('legacy Android uses raster before native view and preserves routes', () {
    final map = File('lib/presentation/marketplace_driver_map.dart').readAsStringSync();
    final renderer = File('lib/presentation/marketplace_driver_vector_map.dart').readAsStringSync();
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(map, contains('snapshot.data == true'));
    expect(map, contains(': MarketplaceDriverRasterMap('));
    expect(renderer, contains('widget.toPickup!'));
    expect(renderer, contains('widget.toDestination!'));
    expect(renderer, contains('marketplaceMapAttribution(_center)'));
    expect(manifest, contains('android:glEsVersion="0x00020000"'));
    expect(manifest, contains('android:required="true"'));
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('toTransform(SingleArtifact.MERGED_MANIFEST)'));
    expect(gradle, contains('verifyLegacyGraphicsManifest'));
    expect(RegExp(r'android:glEsVersion=').allMatches(manifest), hasLength(1));
  });

  const pickup = MarketplaceMapPoint(
    label: 'Recogida',
    lat: 23.08,
    lon: -82.37,
  );
  const destination = MarketplaceMapPoint(
    label: 'Destino',
    lat: 23.10,
    lon: -82.39,
  );
  const driver = MarketplaceMapPoint(
    label: 'Conductor',
    lat: 23.07,
    lon: -82.36,
  );

  test('los pines conservan las coordenadas geograficas Mapbox', () {
    final json = jsonDecode(marketplaceDriverPointGeoJson(pickup)) as Map;
    final features = json['features'] as List;
    expect(features, hasLength(1));
    expect((features.single as Map)['geometry']['coordinates'], [
      -82.37,
      23.08,
    ]);
    expect(
      (jsonDecode(marketplaceDriverPointGeoJson(null)) as Map)['features'],
      isEmpty,
    );
  });

  test('todos los recorridos mantienen contraste nocturno sin borde grueso', () {
    expect(MarketplaceRouteVisualStyle.color.toARGB32(), 0xFFFFD54A);
    expect(MarketplaceRouteVisualStyle.emissiveStrength, 1.0);
    expect(MarketplaceRouteVisualStyle.strokeWidth, 3.5);
    expect(MarketplaceRouteVisualStyle.pickupColor.toARGB32(), 0xFF28C7FF);
    expect(MarketplaceRouteVisualStyle.inactiveWidth, 2.5);
    final picker = File('lib/presentation/marketplace_location_picker.dart')
        .readAsStringSync();
    expect(picker, contains('strokeWidth: MarketplaceRouteVisualStyle.strokeWidth'));
    expect(MarketplaceRouteVisualStyle.outlineWidth -
        MarketplaceRouteVisualStyle.strokeWidth, lessThanOrEqualTo(1.0));
    final renderer = File('lib/presentation/marketplace_driver_vector_map.dart')
        .readAsStringSync();
    expect(renderer, contains("'line-emissive-strength'"));
    expect(renderer, contains('lineEmissiveStrength: MarketplaceRouteVisualStyle.emissiveStrength'));
    expect(renderer, contains('borderStrokeWidth: MarketplaceRouteVisualStyle.borderWidth'));
  });

  test('la polilinea solo se publica con al menos dos puntos', () {
    expect(
      (jsonDecode(marketplaceDriverLineGeoJson([pickup])) as Map)['features'],
      isEmpty,
    );
    final json =
        jsonDecode(marketplaceDriverLineGeoJson([pickup, destination])) as Map;
    final geometry = (json['features'] as List).single['geometry'];
    expect(geometry['type'], 'LineString');
    expect(geometry['coordinates'], [
      [-82.37, 23.08],
      [-82.39, 23.10],
    ]);
  });

  test('se prioriza la recogida hasta llegar al cliente', () {
    expect(marketplaceDriverGoingToPickup('accepted'), isTrue);
    expect(marketplaceDriverGoingToPickup('en_route'), isTrue);
    expect(marketplaceDriverGoingToPickup('pickup'), isTrue);
    expect(marketplaceDriverGoingToPickup('in_progress'), isFalse);
    expect(marketplaceDriverGoingToPickup('settled'), isFalse);
  });

  test('el encuadre considera conductor, recogida y destino', () {
    final center = marketplaceDriverMapCenter(
      pickup: pickup,
      destination: destination,
      driver: driver,
      activeRoute: const [pickup, destination],
    );
    expect(center.latitude, closeTo(23.085, .0001));
    expect(center.longitude, closeTo(-82.375, .0001));
    final zoom = marketplaceDriverMapZoom(
      pickup: pickup,
      destination: destination,
      driver: driver,
      activeRoute: const [pickup, destination],
    );
    expect(zoom, inInclusiveRange(9.0, 14.0));
  });
}
