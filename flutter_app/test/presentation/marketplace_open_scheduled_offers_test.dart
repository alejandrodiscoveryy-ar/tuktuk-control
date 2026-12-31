import 'dart:async';
import 'dart:convert';

import 'package:control_tuk_tuk/main.dart';
import 'package:control_tuk_tuk/services/push_notification_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show User, Supabase, SupabaseClient, PostgrestException, AuthClientOptions, FlutterAuthClientOptions, EmptyLocalStorage;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';

const offerId = '10000000-0000-4000-8000-000000000001';
const otherId = '10000000-0000-4000-8000-000000000002';
const assignmentId = '10000000-0000-4000-8000-000000000003';
const jobId = '10000000-0000-4000-8000-000000000004';

final now = DateTime.utc(2030, 1, 2, 12);
final pickup = now.add(const Duration(hours: 2));
final deadline = pickup.subtract(const Duration(minutes: 20));

Map<String, dynamic> offerRow({String id = offerId}) => {
  'id': id,
  'pickup_at': pickup.toIso8601String(),
  'pickup_local': '2030-01-02 09:00',
  'claim_deadline': deadline.toIso8601String(),
  'deadline_local': '2030-01-02 08:40',
  'origin_area': 'Centro Habana',
  'destination_area': 'Plaza',
  'passenger_count': 3,
  'stop_count': 1,
  'vehicle_code': 'tricycle',
  'distance_km': 3.8,
  'duration_minutes': 18,
  'price_cup': 2500,
  // Unexpected fields never become part of the typed offer.
  'customer_name': 'PRIVADO CLIENTE',
  'origin_text': 'DIRECCIÓN PRIVADA',
  'customer_phone': '+5350000000',
};

MarketplaceOpenScheduledOffer offer({String id = offerId}) =>
    MarketplaceOpenScheduledOffer.fromMap(offerRow(id: id))!;

MarketplaceVehicle vehicle({int capacity = 6, String code = 'tricycle'}) =>
    MarketplaceVehicle(
      id: 'vehicle-synthetic',
      services: const ['passenger'],
      onboardingComplete: true,
      isActive: true,
      isAvailable: false, // currently on another trip; server checks overlap
      acceptingJobs: false,
      categoryCode: code,
      passengerCapacity: capacity,
      marketplaceStatus: 'active',
    );

MarketplaceJob job({String id = jobId, DateTime? at, String status = 'accepted'}) =>
    MarketplaceJob(
      id: id,
      status: status,
      billingMode: MarketplaceBillingMode.walletCommission,
      finalPrice: 2500,
      currency: 'CUP',
      scheduledFor: at ?? pickup,
      stopCount: 1,
    );

MarketplaceOpenScheduledOfferClaim claim({String id = offerId}) =>
    MarketplaceOpenScheduledOfferClaim(
      offerId: id, assignmentId: assignmentId, jobId: jobId, repeated: false,
    );

class _EntryStore extends Fake implements RecordStore {
  @override
  User? get user => const User(
    id: 'fixture-driver', appMetadata: {}, userMetadata: {},
    aud: 'authenticated', createdAt: '2026-01-01',
  );
  @override
  bool get conductorAgencyAccessAllowed => true;
  @override
  VehicleProfile? get activeVehicle => null;
  @override
  String? get marketplaceIncomeReconciliationError => null;
  @override
  Future<void> reconcileMarketplaceIncomes(MarketplaceService service) async {}
}

class _EntryService extends Fake implements MarketplaceService {
  int listReads = 0;
  int claimCalls = 0;
  int markerReads = 0;
  bool claimed = false;
  bool ownerPreview = false;

  @override
  Future<bool> companyPrivateOffersReady() async => false;
  @override
  Future<bool> companyOwnerPreviewReady() async => ownerPreview;
  @override
  Future<List<CompanyManualTrackingJournal>> companyManualTrackingList() async => const [];
  int previewStopReads=0;
  @override
  Future<CompanyPreviewStopContact?> companyOwnerPreviewStop(int ordinal) async {previewStopReads++;return CompanyPreviewStopContact.fromMap({'ordinal':ordinal,'recipient':'Receptor sintético','phone':'+5350000000','alternate':'+5370000000','address':'Dirección sintética','note':null,'products':['1 × Producto sintético']},ordinal);}

  @override
  Future<MarketplaceOnboarding> onboarding() async =>
      MarketplaceOnboarding.fromMap({
        'driver_profile_exists': true,
        'driver_status': 'active',
        'display_name': 'Conductor fixture',
        'phone': '+5350000000',
        'driver_photo_asset_id': 'fixture-no-asset',
        'vehicles': [{
          'vehicle_id': 'vehicle-synthetic',
          'name': 'Triciclo fixture',
          'category_code': 'tricycle',
          'services': ['passenger'],
          'passenger_capacity': 6,
          'marketplace_status': 'active',
          'onboarding_complete': true,
          'is_active': true,
          'is_available': false,
          'accepting_jobs': false,
        }],
      });

  @override
  Future<MarketplaceWorkAccess> access(String vehicleId) async =>
      MarketplaceWorkAccess.fromMap({
        'onboarding_complete': true, 'driver_active': true,
        'suite_active': true, 'vehicle_available': false,
        'can_accept_new_job': false, 'trial_active': true,
        'next_billing_mode': 'trial_free',
      });

  @override
  Future<double> walletDebtCup() async => 0;

  @override
  Future<List<MarketplaceJob>> jobs(String scope) async =>
      scope == 'scheduled' && claimed ? [job()] : [];

  @override
  Future<List<MarketplaceAvailableJob>> available(String vehicleId) async => [];

  @override
  Future<bool> openScheduledOffersReady() async => true;

  @override
  Future<List<MarketplaceOpenScheduledOffer>> openScheduledOffers() async {
    listReads++;
    return claimed ? [] : [offer(), offer()];
  }

  @override
  Future<MarketplaceOpenScheduledOfferClaim> claimOpenScheduledOffer(
    String offerId, String vehicleId,
  ) async {
    expect(offerId, idForFixture);
    expect(vehicleId, 'vehicle-synthetic');
    claimCalls++;
    claimed = true;
    return claim();
  }

  @override
  Future<Map<String, MarketplaceOpenScheduledClaimMarker>> myOpenScheduledClaimMarkers() async {
    markerReads++;
    return claimed ? {jobId: MarketplaceOpenScheduledClaimMarker(assignmentId: assignmentId, pickupAt: pickup, pickupLocal: '2030-01-02 09:00', waypoints: const [MarketplaceMapPoint(label: 'Parada uno', lat: 23.1, lon: -82.4)])} : {};
  }
}

const idForFixture = offerId;

class _ComfortWebFixture extends MarketplaceService {
  _ComfortWebFixture(super.client);
  @override
  bool get supportsComfortOffers => true;
}
const _availableV1 = 'list_my_marketplace_available_jobs_with_details';
const _availableV2 = 'list_my_marketplace_available_jobs_with_details_v2';
const _comfortAcceptV2 = 'accept_and_start_my_marketplace_job_v2';
const _standardJobRow = {
  'job_id': 'ordinary', 'service_code': 'passenger', 'final_price': 800,
};
const _comfortJobRow = {
  'job_id': 'comfort', 'service_code': 'passenger',
  'commercial_tier': 'comfort', 'final_price': 1500,
};
const _aliasJobRow = {
  'job_id': 'ambiguous', 'service_code': 'passenger',
  'vehicle_category_code': 'comfort',
};
const _unknownTierRow = {
  'job_id': 'unknown', 'service_code': 'passenger',
  'commercial_tier': 'future',
};

http.Response _rpcResponse(http.Request request, Object content, int status) =>
    http.Response(jsonEncode(content), status, request: request,
      headers: {'content-type': 'application/json'});

Map<String, Object?> _rpcMissing(String name) => {
  'code': 'PGRST202',
  'message': 'Could not find the function public.$name(target_vehicle_id) in the schema cache',
  'details': null,
  'hint': null,
};

SupabaseClient _comfortClient(MockClient client) => SupabaseClient(
    'https://example.supabase.co', 'test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: client,
  );


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (!marketplaceOpenScheduledOffersBuildEnabled) return;
    if (!kIsWeb) {
      // Supabase initializes its preferences adapter even with EmptyLocalStorage.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/shared_preferences'), (call) async {
        if (call.method == 'getAll') return <String, Object>{};
        return true;
      });
    }
    await initializeDateFormatting('es');
    // Core Work also reads the community and optional visual configuration
    // through Supabase.instance. A synthetic authenticated store alone does
    // not initialize that singleton. MockClient rejects ALL network access.
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      publishableKey: 'test-only',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
      httpClient: MockClient((request) async =>
        http.Response('{"message":"fixture offline"}', 503,
          headers: {'content-type': 'application/json'})),
    );
  });
  tearDownAll(() async {
    if (marketplaceOpenScheduledOffersBuildEnabled) {
      await Supabase.instance.dispose();
      if (!kIsWeb) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/shared_preferences'), null);
      }
    }
  });

  test('capacidad de compilación requiere definir Web o Android explícitamente', () {
    expect(marketplaceOpenScheduledOffersBuildEnabled,
      const bool.fromEnvironment('TUKTUK_OPEN_SCHEDULED_OFFERS_ENABLED') &&
        (kIsWeb || const bool.fromEnvironment('TUKTUK_OPEN_SCHEDULED_ANDROID_CAPABLE')));
  });

  test('actual platform opts into v2 only in WebApp; native filters tiers', () async {
    final requests = <String>[];
    final client = _comfortClient(MockClient((request) async {
      requests.add(request.url.pathSegments.last);
      expect(jsonDecode(request.body), {'target_vehicle_id': 'vehicle-fixture'});
      return _rpcResponse(request, [
        _standardJobRow, _comfortJobRow, _aliasJobRow, _unknownTierRow,
        {
          ..._comfortJobRow, 'job_id': 'future-comfort',
          'scheduled_for': '2099-01-01T00:00:00Z',
        },
      ], 200);
    }));
    addTearDown(client.dispose);
    final service = MarketplaceService(client);
    expect(service.supportsComfortOffers, kIsWeb);
    final rows = await service.available('vehicle-fixture');
    expect(requests, [kIsWeb ? _availableV2 : _availableV1]);
    expect(rows.map((row) => row.id),
        kIsWeb ? ['ordinary', 'comfort'] : ['ordinary']);
    if (!kIsWeb) {
      await expectLater(
        service.acceptComfortAndStart('job', 'vehicle', 'key'),
        throwsStateError,
      );
      expect(requests, [_availableV1]);
    }
  });

  test('WebApp falls back only on missing v2 read and legacy excludes tiers', () async {
    final requests = <String>[];
    final client = _comfortClient(MockClient((request) async {
      final rpc = request.url.pathSegments.last;
      requests.add(rpc);
      return rpc == _availableV2
          ? _rpcResponse(request, _rpcMissing(_availableV2), 404)
          : _rpcResponse(request, [
              _standardJobRow, _comfortJobRow, _aliasJobRow, _unknownTierRow,
            ], 200);
    }));
    addTearDown(client.dispose);
    final service = _ComfortWebFixture(client);
    for (var i = 0; i < 2; i++) {
      expect((await service.available('vehicle-fixture')).map((row) => row.id),
          ['ordinary']);
    }
    expect(requests, [_availableV2, _availableV1, _availableV1]);
  });

  test('nonmissing read errors never downgrade commercial listing', () async {
    for (final body in [
      {'code': '42501', 'message': 'denied'},
      _rpcMissing('different_function'),
      {'code': 'PGRST200', 'message': 'server failure'},
    ]) {
      final requests = <String>[];
      final client = _comfortClient(MockClient((request) async {
        requests.add(request.url.pathSegments.last);
        return _rpcResponse(request, body, 400);
      }));
      addTearDown(client.dispose);
      await expectLater(_ComfortWebFixture(client).available('vehicle-fixture'),
          throwsA(isA<PostgrestException>()));
      expect(requests, [_availableV2]);
    }
  });

  test('standard Auto accepts retain original atomic and scheduled RPCs', () async {
    final requests = <String>[];
    final client = _comfortClient(MockClient((request) async {
      requests.add(request.url.pathSegments.last);
      expect(jsonDecode(request.body), {
        'target_job_id': 'job', 'target_vehicle_id': 'vehicle',
        'target_idempotency_key': 'key',
      });
      return _rpcResponse(request, {
        ..._standardJobRow, 'job_id': 'job', 'status': 'accepted',
      }, 200);
    }));
    addTearDown(client.dispose);
    final service = _ComfortWebFixture(client);
    expect((await service.acceptAndStart('job', 'vehicle', 'key')).isComfort, isFalse);
    expect((await service.accept('job', 'vehicle', 'key')).isComfort, isFalse);
    expect(requests, ['accept_and_start_my_marketplace_job', 'accept_job']);
  });

  test('Confort acceptance uses exactly one versioned write, never legacy', () async {
    final requests = <String>[];
    final client = _comfortClient(MockClient((request) async {
      final rpc = request.url.pathSegments.last;
      requests.add(rpc);
      expect(jsonDecode(request.body), {
        'target_job_id': 'job', 'target_vehicle_id': 'vehicle',
        'target_idempotency_key': 'key',
      });
      if (requests.length == 1) {
        return _rpcResponse(request, {
          ..._comfortJobRow, 'job_id': 'job', 'status': 'en_route',
        }, 200);
      }
      return _rpcResponse(request, _rpcMissing(_comfortAcceptV2), 404);
    }));
    addTearDown(client.dispose);
    final service = _ComfortWebFixture(client);
    final accepted = await service.acceptComfortAndStart('job', 'vehicle', 'key');
    expect(accepted.isComfort, isTrue);
    await expectLater(service.acceptComfortAndStart('job', 'vehicle', 'key'),
        throwsA(isA<PostgrestException>()));
    expect(requests, [_comfortAcceptV2, _comfortAcceptV2]);
  });

  test('modelo sólo campos generales, precio entero y horario UTC comprobable', () {
    final parsed = offer();
    expect(parsed.priceCup, 2500);
    expect(parsed.passengerCount, 3);
    expect(parsed.stopCount, 1);
    expect(parsed.compatibleWith(vehicle()), isTrue);
    expect(parsed.compatibleWith(vehicle(capacity: 2)), isFalse);
    expect(parsed.compatibleWith(vehicle(code: 'motorcycle')), isFalse);
    expect(MarketplaceOpenScheduledOffer.fromMap({...offerRow(), 'price_cup': 2500.1}), isNull);
    expect(MarketplaceOpenScheduledOffer.fromMap({...offerRow(), 'pickup_at': '2030-01-02 09:00'}), isNull);
    expect(MarketplaceOpenScheduledOffer.fromMap({...offerRow(), 'deadline_local': ''}), isNull);
    expect(MarketplaceOpenScheduledOffer.fromMap({...offerRow(), 'claim_deadline': pickup.toIso8601String()}), isNull);
    expect(MarketplaceOpenScheduledOffer.fromMap({...offerRow(), 'passenger_count': 0}), isNull);
    expect(marketplaceCurrentOpenScheduledOffers([parsed, parsed], now: now, vehicle: vehicle()), hasLength(1));
    expect(marketplaceCurrentOpenScheduledOffers([parsed], now: deadline, vehicle: vehicle()), isEmpty);
  });

  test('unprogrammed comfort tier must never become ordinary scheduled Auto', () {
    final regularAuto = {...offerRow(), 'vehicle_code': 'light_car'};
    final parsed = MarketplaceOpenScheduledOffer.fromMap(regularAuto);
    expect(parsed, isNotNull);
    expect(parsed!.compatibleWith(vehicle(code: 'light_car')), isTrue);
    expect(MarketplaceOpenScheduledOffer.fromMap({
      ...regularAuto, 'commercial_tier': 'comfort',
    }), isNull);
    expect(MarketplaceOpenScheduledOffer.fromMap({
      ...regularAuto, 'vehicle_code': 'comfort',
    }), isNull);
    expect(MarketplaceOpenScheduledOffer.fromMap({
      ...regularAuto, 'commercial_tier': 'future_tier',
    }), isNull);
  });

  test('idempotencia estable por actor, oferta y vehículo, validación de éxito', () {
    String key(String actor, String id, String v) =>
        marketplaceOpenScheduledClaimKey(driverId: actor, offerId: id, vehicleId: v);
    expect(key('driver-a', offerId, 'vehicle-a'), key('driver-a', offerId, 'vehicle-a'));
    expect(key('driver-a', offerId, 'vehicle-a'), isNot(key('driver-b', offerId, 'vehicle-a')));
    expect(key('driver-a', offerId, 'vehicle-a'), isNot(key('driver-a', otherId, 'vehicle-a')));
    expect(key('driver-a', offerId, 'vehicle-a'), isNot(key('driver-a', offerId, 'vehicle-b')));
    expect(key('driver-a', offerId, 'vehicle-a'), matches(r'^[0-9a-f]{8}-[0-9a-f]{4}-8[0-9a-f]{3}-8[0-9a-f]{3}-[0-9a-f]{12}$'));
    final row = {
      'offer_id': offerId, 'assignment_id': assignmentId,
      'job_id': jobId, 'status': 'accepted', 'repeated': true,
    };
    expect(MarketplaceOpenScheduledOfferClaim.fromMap(row, offerId)?.repeated, isTrue);
    expect(MarketplaceOpenScheduledOfferClaim.fromMap({...row, 'status': 'pending'}, offerId), isNull);
    expect(MarketplaceOpenScheduledOfferClaim.fromMap(row, otherId), isNull);
    expect(MarketplaceOpenScheduledOfferClaim.fromMap({...row, 'job_id': ''}, offerId), isNull);
  });

  test('sólo marcadores del propio RPC verifican futuras abiertas no bloqueantes', () {
    final markers = marketplaceOpenScheduledClaimMarkers([
      {'job_id': jobId, 'assignment_id': assignmentId, 'pickup_at': pickup.toIso8601String()},
    ], now);
    bool blocks(List<MarketplaceJob> jobs, Map<String, MarketplaceOpenScheduledClaimMarker> known, DateTime time) =>
        marketplaceHasBlockingScheduledJobs(
          jobs: jobs, verifiedOpenClaims: known, now: time,
        );
    expect(blocks([job()], markers, now), isFalse);
    final stops = marketplaceOpenScheduledClaimMarkers([
      {'job_id': jobId, 'assignment_id': assignmentId, 'pickup_at': pickup.toIso8601String(),
        'pickup_local': '2030-01-02 09:00', 'waypoints': [
          {'lat': 23.1, 'lon': -82.4, 'label': 'Parada uno'},
          {'lat': 23.2, 'lon': -82.3, 'label': 'Parada dos'},
        ]},
    ], now);
    expect(stops[jobId]!.waypoints!.map((p) => p.label), ['Parada uno', 'Parada dos']);
    expect(stops[jobId]!.pickupLocal, '2030-01-02 09:00');
    final malformed = marketplaceOpenScheduledClaimMarkers([
      {'job_id': jobId, 'assignment_id': assignmentId, 'pickup_at': pickup.toIso8601String(),
        'waypoints': [{'lat': 200, 'lon': -82.4, 'label': 'Parada'}]},
    ], now);
    expect(malformed[jobId]?.waypoints, isNull);
    expect(blocks([job()], const {}, now), isTrue);
    expect(blocks([job(), job(id: otherId)], markers, now), isTrue);
    expect(blocks([job(status: 'en_route')], markers, now), isTrue);
    expect(blocks([job()], markers, pickup), isTrue);
    expect(blocks([job(at: pickup.add(const Duration(minutes: 1)))], markers, now), isTrue);
    final expired = marketplaceOpenScheduledClaimMarkers([
      {'job_id': jobId, 'assignment_id': assignmentId, 'pickup_at': pickup.toIso8601String()},
    ], pickup);
    expect(expired, isEmpty);
  });

  test('push abierto independiente, ID válido y TTL', () {
    final data = {
      'kind': 'marketplace_scheduled_open_offer',
      'open_scheduled_offer_id': offerId,
      'claim_deadline': deadline.toIso8601String(),
    };
    expect(openScheduledOfferIdFromPush(data, now: now), offerId);
    expect(openScheduledOfferIdFromPush(data, now: deadline), isNull);
    expect(openScheduledOfferIdFromPush({...data, 'claim_deadline': 'invalid'}, now: now), isNull);
    expect(scheduledAssignmentIdFromPush(data), isNull);
    expect(marketplaceJobIdFromPush(data), isNull);
    expect(openScheduledOfferIdFromUrl(Uri.parse(
      'https://example.test/tuktuk/app/?open_scheduled_offer_kind=marketplace_scheduled_open_offer&open_scheduled_offer_id=$offerId',
    )), offerId);
    expect(openScheduledOfferIdFromPush({...data, 'open_scheduled_offer_id': 'bad'}, now: now), isNull);
  });

  Future<void> showScreen(
    WidgetTester tester, {
    List<MarketplaceOpenScheduledOffer>? rows,
    Future<List<MarketplaceOpenScheduledOffer>> Function()? load,
    Future<MarketplaceOpenScheduledOfferClaim> Function(String)? claimOffer,
    ValueChanged<MarketplaceOpenScheduledOfferClaim>? onAccepted,
    bool Function()? accessCurrent,
    MarketplaceVehicle? selectedVehicle,
  }) async {
    await tester.pumpWidget(MaterialApp(home: MarketplaceOpenScheduledOffersScreen(
      vehicle: selectedVehicle ?? vehicle(),
      loadOffers: load ?? () async => rows ?? [offer()],
      claimOffer: claimOffer ?? (id) async => claim(id: id),
      onAccepted: onAccepted ?? (_) {},
      accessCurrent: accessCurrent ?? () => true,
      now: () => now,
    )));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 412.0, 1440.0]) {
    testWidgets('datos generales de la reserva en pantalla $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await showScreen(tester, rows: [offer(), offer()]);
      expect(find.text('Reservas disponibles'), findsOneWidget);
      expect(find.text('2500 CUP'), findsOneWidget);
      expect(find.text('2030-01-02 09:00 · hora de Cuba'), findsOneWidget);
      expect(find.text('Zona de recogida: Centro Habana'), findsOneWidget);
      expect(find.text('Zona de destino: Plaza'), findsOneWidget);
      expect(find.text('3 pasajeros'), findsOneWidget);
      expect(find.text('1 parada intermedia'), findsOneWidget);
      expect(find.text('PRIVADO CLIENTE'), findsNothing);
      expect(find.text('DIRECCIÓN PRIVADA'), findsNothing);
      expect(find.text('+5350000000'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('confirmación explícita y respuesta positiva antes de Programados', (tester) async {
    final response = Completer<MarketplaceOpenScheduledOfferClaim>();
    int calls = 0;
    MarketplaceOpenScheduledOfferClaim? accepted;
    await showScreen(tester,
      claimOffer: (id) {
        expect(id, offerId);
        calls++;
        return response.future;
      },
      onAccepted: (value) => accepted = value,
    );
    final button = find.byKey(const ValueKey('open-scheduled-accept-$offerId'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-scheduled-confirm')));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(accepted, isNull);
    response.complete(claim());
    await tester.pumpAndSettle();
    expect(accepted?.jobId, jobId);
    expect(find.text('Aceptar reserva'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('rechazo concurrente nunca confirma, actualiza lista', (tester) async {
    int reads = 0;
    int successes = 0;
    await showScreen(tester,
      load: () async => reads++ == 0 ? [offer()] : [],
      claimOffer: (_) async => throw StateError('OPEN_SCHEDULED_OFFER_ALREADY_CLAIMED'),
      onAccepted: (_) => successes++,
    );
    final button = find.byKey(const ValueKey('open-scheduled-accept-$offerId'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-scheduled-confirm')));
    await tester.pumpAndSettle();
    expect(successes, 0);
    expect(reads, 2);
    expect(find.textContaining('ya no está disponible'), findsOneWidget);
    expect(find.text('Aceptar reserva'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Web real: Trabajos → menú → reserva disponible → Programados',
      (tester) async {
    try {
    // ignore: avoid_print
    print('WORK FIXTURE begin');
    final service = _EntryService();
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // All marketplace reads are fakes; optional map/community requests use
    // the mock offline Supabase singleton, never a real service.
    Future<void> pumpWork() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MarketplaceJobsScreen(
      store: _EntryStore(), service: service,
    ))));
    await pumpWork();
    final error1 = tester.takeException();
    // ignore: avoid_print
    print('WORK FIXTURE stage 1: error=$error1; reads=${service.listReads}; claim=${service.claimCalls}; widgets=${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().toList()}');
    expect(error1, isNull);
    expect(service.listReads, greaterThan(0));
    expect(find.byKey(const ValueKey('open-scheduled-badge')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('work-map-open-menu')));
    await pumpWork();
    final error2 = tester.takeException();
    // ignore: avoid_print
    print('WORK FIXTURE stage 2: error=$error2; reads=${service.listReads}; claim=${service.claimCalls}; widgets=${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().toList()}');
    expect(error2, isNull);
    expect(find.byKey(const ValueKey('company-private-offers-entry')), findsNothing);
    final entry = find.byKey(const ValueKey('open-scheduled-offers-entry'));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await pumpWork();
    final error3 = tester.takeException();
    // ignore: avoid_print
    print('WORK FIXTURE stage 3: error=$error3; reads=${service.listReads}; claim=${service.claimCalls}; widgets=${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().toList()}');
    expect(error3, isNull);
    expect(find.text('Reservas disponibles'), findsWidgets);
    expect(find.text('2500 CUP'), findsOneWidget);
    final accept = find.byKey(const ValueKey('open-scheduled-accept-$offerId'));
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await pumpWork();
    final error4 = tester.takeException();
    // ignore: avoid_print
    print('WORK FIXTURE stage 4: error=$error4; reads=${service.listReads}; claim=${service.claimCalls}; widgets=${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().toList()}');
    expect(error4, isNull);
    await tester.tap(find.byKey(const ValueKey('open-scheduled-confirm')));
    await pumpWork();
    final error5 = tester.takeException();
    // ignore: avoid_print
    print('WORK FIXTURE stage 5: error=$error5; reads=${service.listReads}; claim=${service.claimCalls}; widgets=${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().toList()}');
    expect(error5, isNull);
    expect(service.claimCalls, 1);
    expect(service.markerReads, greaterThan(0));
    expect(find.text('Programados'), findsWidgets);
    expect(find.text('Parada uno'), findsOneWidget);
    expect(find.text('Ver recorrido en el mapa'), findsNothing);
    expect(find.byKey(const ValueKey('open-scheduled-accept-$offerId')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    } catch (error, stack) {
      // ignore: avoid_print
      print('WORK FIXTURE caught $error\n$stack');
      rethrow;
    }
  }, skip: !marketplaceOpenScheduledOffersBuildEnabled);

  testWidgets('Web real: only the owner preview opens Paquetería in Trabajo',
      (tester) async {
    final service = _EntryService()..ownerPreview = true;
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Future<void> pumpWork() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MarketplaceJobsScreen(
      store: _EntryStore(), service: service,companyPreviewMapLoader:()=>Future.error(StateError('FIXTURE_MAP_OFFLINE')),
    ))));
    await pumpWork();
    await tester.tap(find.byKey(const ValueKey('work-map-open-menu')));
    await pumpWork();
    final entry = find.byKey(const ValueKey('company-private-offers-entry'));
    expect(entry, findsOneWidget);
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await pumpWork();
    expect(find.text('Paquetería'), findsOneWidget);
    expect(find.textContaining('PRUEBA PRIVADA'), findsOneWidget);
    expect(find.text('Mipyme'), findsOneWidget);
    expect(find.text('11/15'), findsOneWidget);
    expect(find.text('Jornada aceptada · Ruta 4 de 4'), findsOneWidget);
    expect(find.text('Flota propia · Tu triciclo Topmaq 2026'), findsOneWidget);
    expect(find.textContaining('Neto:'), findsNothing);
    final mapTitle=find.text('Mapa de referencia');
    await tester.scrollUntilVisible(mapTitle,220);
    expect(mapTitle,findsOneWidget);
    expect(find.textContaining('Sin tráfico ni GPS en vivo'),findsOneWidget);
    final overview=find.byKey(const ValueKey('own-fleet-map-all'));
    expect(tester.widget<ChoiceChip>(overview).selected,isTrue);
    final route=find.byKey(const ValueKey('own-fleet-preview-route-1'));
    await tester.scrollUntilVisible(route,200);
    await tester.ensureVisible(route);await tester.tap(route);await pumpWork();
    final stop=find.byKey(const ValueKey('own-fleet-stop-0-0'));
    if(stop.evaluate().isEmpty)await tester.tap(route);
    await pumpWork();
    await tester.scrollUntilVisible(stop,150);
    await tester.ensureVisible(stop);await tester.tap(stop);await pumpWork();
    expect(find.text('Entrega 1 de 15'),findsOneWidget);
    expect(find.text('Receptor sintético'),findsOneWidget);
    expect(find.text('+5350000000'),findsOneWidget);
    expect(find.text('Alternativo: +5370000000'),findsOneWidget);
    expect(service.previewStopReads,1);
    expect(find.textContaining('Destinatario de prueba'),findsNothing);
    final locate=find.byKey(const ValueKey('own-fleet-locate'));
    if(locate.evaluate().isEmpty)await tester.scrollUntilVisible(locate,150);
    expect(locate,findsOneWidget);
    expect(find.byKey(const ValueKey('own-fleet-navigate')),findsOneWidget);
    expect(service.claimCalls, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !kIsWeb);

  testWidgets('cambio de acceso mientras confirma no muta', (tester) async {
    var allowed = true;
    int calls = 0;
    await showScreen(tester,
      accessCurrent: () => allowed,
      claimOffer: (_) async {calls++; return claim();},
    );
    final button = find.byKey(const ValueKey('open-scheduled-accept-$offerId'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    allowed = false;
    await tester.tap(find.byKey(const ValueKey('open-scheduled-confirm')));
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.textContaining('Acceso no confirmado'), findsOneWidget);
    expect(find.text('Aceptar reserva'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
