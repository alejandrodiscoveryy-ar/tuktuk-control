part of '../main.dart';

// Consistent reservation-only appearance across vector and raster renderers.
// Mapbox Standard night lighting otherwise darkens even opaque yellow layers.
class MarketplaceReservationRouteStyle {
  const MarketplaceReservationRouteStyle._();
  static const color = Color(0xFFFFD54A);
  static const outline = Color(0xFF324250);
  static const strokeWidth = 3.5;
  static const outlineWidth = 4.5;
  static const outlineOpacity = .75;
  static const emissiveStrength = 1.0;
}

// Vector map used exclusively by the driver for an assigned active job.
// Coordinates and route geometries come from the existing protected gateway.
@visibleForTesting
String marketplaceDriverPointGeoJson(MarketplaceMapPoint? point) => jsonEncode({
      'type': 'FeatureCollection',
      'features': point == null
          ? <Object>[]
          : <Object>[
              {
                'type': 'Feature',
                'geometry': {
                  'type': 'Point',
                  'coordinates': [point.lon, point.lat],
                },
                'properties': <String, Object>{},
              },
            ],
    });

@visibleForTesting
String marketplaceDriverLineGeoJson(List<MarketplaceMapPoint> points) =>
    jsonEncode({
      'type': 'FeatureCollection',
      'features': points.length < 2
          ? <Object>[]
          : <Object>[
              {
                'type': 'Feature',
                'geometry': {
                  'type': 'LineString',
                  'coordinates': points
                      .map((point) => <double>[point.lon, point.lat])
                      .toList(growable: false),
                },
                'properties': <String, Object>{},
              },
            ],
    });

@visibleForTesting
bool marketplaceDriverGoingToPickup(String status) =>
    status == 'accepted' || status == 'en_route' || status == 'pickup';

@visibleForTesting
LatLng marketplaceDriverMapCenter({
  required MarketplaceMapPoint pickup,
  required MarketplaceMapPoint destination,
  required MarketplaceMapPoint? driver,
  required List<MarketplaceMapPoint> activeRoute,
}) {
  final pts = <MarketplaceMapPoint>[
    pickup,
    destination,
    if (driver != null) driver,
    ...activeRoute,
  ];
  final minLat = pts.map((p) => p.lat).reduce(min);
  final maxLat = pts.map((p) => p.lat).reduce(max);
  final minLon = pts.map((p) => p.lon).reduce(min);
  final maxLon = pts.map((p) => p.lon).reduce(max);
  return LatLng((minLat + maxLat) / 2, (minLon + maxLon) / 2);
}

@visibleForTesting
double marketplaceDriverMapZoom({
  required MarketplaceMapPoint pickup,
  required MarketplaceMapPoint destination,
  required MarketplaceMapPoint? driver,
  required List<MarketplaceMapPoint> activeRoute,
}) {
  final pts = <MarketplaceMapPoint>[
    pickup,
    destination,
    if (driver != null) driver,
    ...activeRoute,
  ];
  final spanLat =
      pts.map((p) => p.lat).reduce(max) - pts.map((p) => p.lat).reduce(min);
  final spanLon =
      pts.map((p) => p.lon).reduce(max) - pts.map((p) => p.lon).reduce(min);
  final span = max(spanLat * 2.4, spanLon * 1.8);
  if (span > 0.2) return 9;
  if (span > 0.08) return 10;
  if (span > 0.035) return 11;
  if (span > 0.014) return 12;
  if (span > 0.005) return 13;
  return 14;
}

class MarketplaceDriverVectorMap extends StatefulWidget {
  const MarketplaceDriverVectorMap({
    required this.pickup,
    required this.destination,
    required this.driver,
    required this.toPickup,
    required this.toDestination,
    required this.goingToPickup,
    required this.stylePath,
    this.fullBleed = false,
    this.reservationPreview = false,
    required this.idleCenter,
    required this.idleZoom,
    super.key,
  });

  final MarketplaceMapPoint? pickup;
  final MarketplaceMapPoint? destination;
  final MarketplaceMapPoint? driver;
  final MarketplaceRoutePath? toPickup;
  final MarketplaceRoutePath? toDestination;
  final bool goingToPickup;
  final bool fullBleed;
  final bool reservationPreview;
  final String stylePath;
  final LatLng idleCenter;
  final double idleZoom;

  @override
  State<MarketplaceDriverVectorMap> createState() =>
      _MarketplaceDriverVectorMapState();
}

class _MarketplaceDriverVectorMapState
    extends State<MarketplaceDriverVectorMap> {
  static const _pickupSource = 'tuktuk-driver-v1-pickup';
  static const _destinationSource = 'tuktuk-driver-v1-destination';
  static const _driverSource = 'tuktuk-driver-v1-position';
  static const _pickupRouteSource = 'tuktuk-driver-v1-route-to-pickup';
  static const _destinationRouteSource =
      'tuktuk-driver-v1-route-to-destination';
  mbx.MapboxMap? _map;
  bool _ready = false;
  String? _message;

  List<MarketplaceMapPoint> get _activeRoute =>
      (widget.goingToPickup ? widget.toPickup : widget.toDestination)?.points ??
      const <MarketplaceMapPoint>[];

  double _routeZoom(MarketplaceMapPoint pickup, MarketplaceMapPoint destination) {
    if (!widget.reservationPreview) {
      return marketplaceDriverMapZoom(
        pickup: pickup, destination: destination,
        driver: widget.driver, activeRoute: _activeRoute,
      );
    }
    final points = [pickup, destination, ..._activeRoute];
    final latitude = points.map((p) => p.lat).toList();
    final longitude = points.map((p) => p.lon).toList();
    final latSpan = max(latitude.reduce(max) - latitude.reduce(min), .0001);
    final lonSpan = max(longitude.reduce(max) - longitude.reduce(min), .0001);
    final size = MediaQuery.sizeOf(context);
    // Leave space for the route panel, map markers and safe areas.
    final width = max(120.0, size.width - 100);
    final height = max(160.0, size.height * .58 - 90);
    final latScale = cos((latitude.reduce(max) + latitude.reduce(min)) * pi / 360);
    final scale = min(width * 360 / (512 * lonSpan),
        height * 360 * latScale / (512 * latSpan));
    return (log(scale) / log(2)).clamp(8.0, 16.0).toDouble();
  }

  @override
  void didUpdateWidget(covariant MarketplaceDriverVectorMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pickup != widget.pickup ||
        oldWidget.destination != widget.destination ||
        oldWidget.driver != widget.driver ||
        oldWidget.toPickup != widget.toPickup ||
        oldWidget.toDestination != widget.toDestination ||
        oldWidget.goingToPickup != widget.goingToPickup ||
        oldWidget.idleCenter != widget.idleCenter ||
        oldWidget.idleZoom != widget.idleZoom) {
      unawaited(_refresh());
    }
  }

  @override
  void dispose() {
    _map = null;
    super.dispose();
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null || _ready) return;
    try {
      await map.addSource(
        mbx.GeoJsonSource(
          id: _pickupSource,
          data: marketplaceDriverPointGeoJson(widget.pickup),
        ),
      );
      await map.addSource(
        mbx.GeoJsonSource(
          id: _destinationSource,
          data: marketplaceDriverPointGeoJson(widget.destination),
        ),
      );
      await map.addSource(
        mbx.GeoJsonSource(
          id: _driverSource,
          data: marketplaceDriverPointGeoJson(widget.driver),
        ),
      );
      await map.addSource(
        mbx.GeoJsonSource(
          id: _pickupRouteSource,
          data: marketplaceDriverLineGeoJson(
            widget.toPickup?.points ?? const [],
          ),
        ),
      );
      await map.addSource(
        mbx.GeoJsonSource(
          id: _destinationRouteSource,
          data: marketplaceDriverLineGeoJson(
            widget.toDestination?.points ?? const [],
          ),
        ),
      );
      for (final source in [_pickupRouteSource, _destinationRouteSource]) {
        await map.addLayer(
          mbx.LineLayer(
            id: '$source-outline',
            sourceId: source,
            lineColor: widget.reservationPreview
                ? MarketplaceReservationRouteStyle.outline.toARGB32()
                : 0xFF07131A,
            lineWidth: widget.reservationPreview
                ? MarketplaceReservationRouteStyle.outlineWidth : 9,
            lineCap: widget.reservationPreview ? mbx.LineCap.ROUND : null,
            lineJoin: widget.reservationPreview ? mbx.LineJoin.ROUND : null,
            lineOpacity: widget.reservationPreview
                ? MarketplaceReservationRouteStyle.outlineOpacity
                : source == _pickupRouteSource
                ? (widget.goingToPickup ? 1.0 : 0.25)
                : (widget.goingToPickup ? 0.25 : 1.0),
            slot: 'top',
          ),
        );
        await map.addLayer(
          mbx.LineLayer(
            id: '$source-line',
            sourceId: source,
            lineColor: widget.reservationPreview
                ? MarketplaceReservationRouteStyle.color.toARGB32()
                : source == _pickupRouteSource ? 0xFF28C7FF : 0xFFFFC400,
            lineCap: widget.reservationPreview ? mbx.LineCap.ROUND : null,
            lineJoin: widget.reservationPreview ? mbx.LineJoin.ROUND : null,
            lineEmissiveStrength: widget.reservationPreview
                ? MarketplaceReservationRouteStyle.emissiveStrength : null,
            lineWidth: widget.reservationPreview
                ? MarketplaceReservationRouteStyle.strokeWidth
                : source == _pickupRouteSource
                ? (widget.goingToPickup ? 6.0 : 3.0)
                : (widget.goingToPickup ? 3.0 : 6.0),
            lineOpacity: source == _pickupRouteSource
                ? (widget.goingToPickup ? 1.0 : 0.45)
                : (widget.goingToPickup ? 0.45 : 1.0),
            slot: 'top',
          ),
        );
      }

      if (widget.reservationPreview) {
        // Enforce the style on the WebGL layer as well as its typed Dart
        // declaration. A bright colour alone is insufficient at night.
        await map.setStyleLayerProperty(
          '$_destinationRouteSource-line', 'line-color', '#FFD54A',
        );
        await map.setStyleLayerProperty(
          '$_destinationRouteSource-line', 'line-emissive-strength',
          MarketplaceReservationRouteStyle.emissiveStrength,
        );
      }

      final assets = rootBundle;
      final pickupIcon = await assets.load(
        'assets/map_markers/pickup_green.png',
      );
      final destinationIcon = await assets.load(
        'assets/map_markers/destination_red.png',
      );
      if (!mounted || map != _map) return;
      await map.addImage(
        'tuktuk-driver-pickup-green-v1',
        2.0,
        mbx.StyleImage.bytes(
          pickupIcon.buffer.asUint8List(
            pickupIcon.offsetInBytes,
            pickupIcon.lengthInBytes,
          ),
        ),
      );
      await map.addImage(
        'tuktuk-driver-destination-red-v1',
        2.0,
        mbx.StyleImage.bytes(
          destinationIcon.buffer.asUint8List(
            destinationIcon.offsetInBytes,
            destinationIcon.lengthInBytes,
          ),
        ),
      );
      await map.addLayer(
        mbx.SymbolLayer(
          id: 'tuktuk-driver-v1-pickup-pin',
          sourceId: _pickupSource,
          iconImage: 'tuktuk-driver-pickup-green-v1',
          iconAnchor: mbx.IconAnchor.BOTTOM,
          iconSize: 1,
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          slot: 'top',
        ),
      );
      await map.addLayer(
        mbx.SymbolLayer(
          id: 'tuktuk-driver-v1-destination-pin',
          sourceId: _destinationSource,
          iconImage: 'tuktuk-driver-destination-red-v1',
          iconAnchor: mbx.IconAnchor.BOTTOM,
          iconSize: 1,
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          slot: 'top',
        ),
      );
      await map.addLayer(
        mbx.CircleLayer(
          id: 'tuktuk-driver-v1-location',
          sourceId: _driverSource,
          circleColor: 0xFF278BFF,
          circleRadius: 9,
          circleStrokeColor: 0xFFFFFFFF,
          circleStrokeWidth: 3,
          slot: 'top',
        ),
      );
      if (!mounted || map != _map) return;
      setState(() {
        _ready = true;
        _message = null;
      });
      await _refresh();
    } catch (_) {
      if (mounted && map == _map) {
        setState(() => _message = 'No pudimos dibujar el mapa vectorial.');
      }
    }
  }

  Future<void> _refresh() async {
    final map = _map;
    if (!_ready || map == null) return;
    try {
      final sources = <String, String>{
        _pickupSource: marketplaceDriverPointGeoJson(widget.pickup),
        _destinationSource: marketplaceDriverPointGeoJson(widget.destination),
        _driverSource: marketplaceDriverPointGeoJson(widget.driver),
        _pickupRouteSource: marketplaceDriverLineGeoJson(
          widget.toPickup?.points ?? const [],
        ),
        _destinationRouteSource: marketplaceDriverLineGeoJson(
          widget.toDestination?.points ?? const [],
        ),
      };
      for (final item in sources.entries) {
        final s = await map.getSource(item.key);
        if (s is! mbx.GeoJsonSource) return;
        await s.updateGeoJSON(item.value);
      }
      // Una sola instancia de mapa: actualizar tambiÃ©n el tramo destacado.
      for (final source in [_pickupRouteSource, _destinationRouteSource]) {
        final highlighted =
            (source == _pickupRouteSource) == widget.goingToPickup;
        await map.setStyleLayerProperty(
          '$source-outline',
          'line-opacity',
          widget.reservationPreview
              ? MarketplaceReservationRouteStyle.outlineOpacity
              : highlighted ? 1.0 : 0.25,
        );
        await map.setStyleLayerProperty(
          '$source-line',
          'line-opacity',
          highlighted ? 1.0 : 0.45,
        );
        await map.setStyleLayerProperty(
          '$source-line',
          'line-width',
          widget.reservationPreview
              ? MarketplaceReservationRouteStyle.strokeWidth
              : highlighted ? 6.0 : 3.0,
        );
      }
      final pickup = widget.pickup;
      final destination = widget.destination;
      final center = pickup != null && destination != null
          ? marketplaceDriverMapCenter(
              pickup: pickup,
              destination: destination,
              driver: widget.driver,
              activeRoute: _activeRoute)
          : widget.idleCenter;
      final zoom = pickup != null && destination != null
          ? _routeZoom(pickup, destination)
          : widget.idleZoom;
      await map.setCamera(mbx.CameraOptions(
        center: mbx.Point(
            coordinates: mbx.Position(center.longitude, center.latitude)),
        zoom: zoom,
      ));
    } catch (_) {
      if (mounted && map == _map) {
        setState(() => _message = 'No pudimos actualizar la ruta.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pickup = widget.pickup;
    final destination = widget.destination;
    final center = pickup != null && destination != null
        ? marketplaceDriverMapCenter(
            pickup: pickup,
            destination: destination,
            driver: widget.driver,
            activeRoute: _activeRoute)
        : widget.idleCenter;
    final zoom = pickup != null && destination != null
        ? _routeZoom(pickup, destination)
        : widget.idleZoom;
    return Stack(
      fit: StackFit.expand,
      children: [
        mbx.MapWidget(
          styleUri: 'mapbox://styles/${widget.stylePath}',
          viewport: mbx.CameraViewportState(
            center: mbx.Point(
              coordinates: mbx.Position(center.longitude, center.latitude),
            ),
            zoom: zoom,
            bearing: 0,
            pitch: 0,
          ),
          onMapCreated: (map) {
            _map = map;
            if (widget.fullBleed) {
              // El mapa permanece bajo la navegación; los elementos legales de
              // Mapbox se sitúan POR ENCIMA de la barra, sin duplicarlos ni ocultarlos.
              final bottomMargin =
                  max(MediaQuery.paddingOf(context).bottom, 104.0) + 8;
              unawaited(map.logo.updateSettings(mbx.LogoSettings(
                marginLeft: 12,
                marginBottom: bottomMargin,
              )));
              unawaited(map.attribution.updateSettings(mbx.AttributionSettings(
                marginRight: 12,
                marginBottom: bottomMargin,
              )));
            }
            unawaited(
              map.scaleBar.updateSettings(mbx.ScaleBarSettings(enabled: false)),
            );
          },
          onStyleLoadedListener: (_) => unawaited(_onStyleLoaded()),
          onMapLoadErrorListener: (_) {
            if (mounted) {
              setState(() => _message = 'El mapa no pudo cargar.');
            }
          },
        ),
        if (_message != null)
          Positioned(
            bottom: 8,
            left: 10,
            right: 10,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xE5222732),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(9),
                  child: Text(_message!, textAlign: TextAlign.center),
                ),
              ),
            ),
          ),
      ],
    );
  }
}


/// Lightweight raster renderer for Android GPUs that cannot create Mapbox's
/// OpenGL ES 3 view. Uses the same protected route results and public style.
class MarketplaceDriverRasterMap extends StatefulWidget {
  const MarketplaceDriverRasterMap({
    required this.pickup, required this.destination, required this.driver,
    required this.toPickup, required this.toDestination,
    required this.goingToPickup, required this.configuration,
    required this.stylePath, required this.idleCenter, required this.idleZoom,
    this.fullBleed = false, this.frameRoute = false, super.key,
  });

  final MarketplaceMapPoint? pickup, destination, driver;
  final MarketplaceRoutePath? toPickup, toDestination;
  final bool goingToPickup, fullBleed, frameRoute;
  final MarketplaceMapVisualConfiguration configuration;
  final String stylePath;
  final LatLng idleCenter;
  final double idleZoom;

  @override
  State<MarketplaceDriverRasterMap> createState() =>
      _MarketplaceDriverRasterMapState();
}

class _MarketplaceDriverRasterMapState extends State<MarketplaceDriverRasterMap> {
  final _controller = MapController();
  bool _ready = false;

  List<MarketplaceMapPoint> get _activeRoute =>
      (widget.goingToPickup ? widget.toPickup : widget.toDestination)?.points ??
      const [];

  LatLng get _center => widget.pickup != null && widget.destination != null
      ? marketplaceDriverMapCenter(pickup: widget.pickup!,
          destination: widget.destination!, driver: widget.driver,
          activeRoute: _activeRoute)
      : widget.idleCenter;

  double get _zoom => widget.pickup != null && widget.destination != null
      ? marketplaceDriverMapZoom(pickup: widget.pickup!,
          destination: widget.destination!, driver: widget.driver,
          activeRoute: _activeRoute)
      : widget.idleZoom;

  @override
  void didUpdateWidget(covariant MarketplaceDriverRasterMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pickup != widget.pickup ||
        oldWidget.destination != widget.destination ||
        oldWidget.driver != widget.driver ||
        oldWidget.toPickup != widget.toPickup ||
        oldWidget.toDestination != widget.toDestination ||
        oldWidget.goingToPickup != widget.goingToPickup ||
        oldWidget.idleCenter != widget.idleCenter ||
        oldWidget.idleZoom != widget.idleZoom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _ready) {
          _controller.move(_center, _zoom);
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Polyline _line(MarketplaceRoutePath route, Color color, bool active) =>
      Polyline(
        points: route.points.map((point) => point.latLng).toList(growable: false),
        color: (widget.frameRoute
            ? MarketplaceReservationRouteStyle.color : color)
            .withValues(alpha: active ? 1 : .45),
        strokeWidth: widget.frameRoute
            ? MarketplaceReservationRouteStyle.strokeWidth : active ? 6 : 3,
        borderColor: widget.frameRoute
            ? MarketplaceReservationRouteStyle.outline.withValues(
                alpha: MarketplaceReservationRouteStyle.outlineOpacity)
            : const Color(0xFF07131A),
        borderStrokeWidth: widget.frameRoute ? .5 : 2,
      );

  Marker _pin(MarketplaceMapPoint point, bool pickup) => Marker(
    point: point.latLng,
    width: 42, height: 50, alignment: Alignment.topCenter,
    child: Image.asset(pickup ? 'assets/map_markers/pickup_green.png'
        : 'assets/map_markers/destination_red.png', fit: BoxFit.contain),
  );

  @override
  Widget build(BuildContext context) {
    // Static Tiles API uses 256-pixel tiles at the equivalent FlutterMap zoom.
    final style = marketplaceMapboxStylePath(widget.stylePath) ?? 'mapbox/dark-v11';
    final configuration = MarketplaceMapVisualConfiguration(
      token: widget.configuration.token, stylePath: style, tileSize: 256,
    );
    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: _center, initialZoom: _zoom,
        initialCameraFit: widget.frameRoute && widget.pickup != null && widget.destination != null
            ? CameraFit.coordinates(
                coordinates: [
                  widget.pickup!.latLng,
                  widget.destination!.latLng,
                  ..._activeRoute.map((point) => point.latLng),
                ],
                padding: const EdgeInsets.fromLTRB(36, 60, 36, 50),
                maxZoom: 17,
              )
            : null,
        minZoom: 3, maxZoom: 20,
        backgroundColor: const Color(0xFF13232C),
        onMapReady: () => _ready = true,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        TileLayer(
          key: ValueKey(style),
          urlTemplate: configuration.tileUrlTemplate,
          userAgentPackageName: 'com.alejandrocruz.tuktukcontrol',
          maxNativeZoom: 20,
        ),
        PolylineLayer(polylines: [
          if (widget.toPickup != null && widget.toPickup!.points.length > 1)
            _line(widget.toPickup!, const Color(0xFF28C7FF), widget.goingToPickup),
          if (widget.toDestination != null && widget.toDestination!.points.length > 1)
            _line(widget.toDestination!, const Color(0xFFFFC400), !widget.goingToPickup),
        ]),
        MarkerLayer(markers: [
          if (widget.pickup != null) _pin(widget.pickup!, true),
          if (widget.destination != null) _pin(widget.destination!, false),
          if (widget.driver != null)
            Marker(point: widget.driver!.latLng, width: 24, height: 24,
              child: Container(decoration: BoxDecoration(
                shape: BoxShape.circle, color: const Color(0xFF278BFF),
                border: Border.all(color: Colors.white, width: 3),
              ))),
        ]),
        Padding(
          padding: EdgeInsets.only(bottom: widget.fullBleed
              ? max(MediaQuery.paddingOf(context).bottom, 104.0) + 8 : 0),
          child: marketplaceMapAttribution(_center),
        ),
      ],
    );
  }
}
