import 'dart:async';
import 'dart:io';

import 'package:control_tuk_tuk/main.dart';
import 'package:control_tuk_tuk/services/marketplace_operational_gps_policy.dart';
import 'package:control_tuk_tuk/services/push_notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Store extends Fake implements RecordStore {
  final incomes = <String, String?>{};
  int incomeCalls = 0;
  bool signedIn = true;
  int signInCalls = 0;
  bool? lastReturnToJobs;
  Completer<void>? pendingSignIn;

  @override
  Future<void> signIn({bool returnToJobs = false}) async {
    signInCalls++;
    lastReturnToJobs = returnToJobs;
    await pendingSignIn?.future;
  }
  @override
  String? marketplaceIncomeReconciliationError;

  @override
  Future<void> reconcileMarketplaceJob(
    MarketplaceJob job, {
    double? distanceKm,
  }) async {
    if (job.status != 'settled' ||
        job.isTest != false ||
        job.vehicleId == null) {
      return;
    }
    await ensureMarketplaceJobIncome(
      jobId: job.id,
      amount: job.finalPrice,
      vehicleId: job.vehicleId,
      completedAt: job.completedAt,
    );
  }

  @override
  Future<void> reconcileMarketplaceIncomes(MarketplaceService service) async {
    try {
      for (final job in await service.incomePage()) {
        await reconcileMarketplaceJob(job);
      }
      marketplaceIncomeReconciliationError = null;
    } catch (_) {
      marketplaceIncomeReconciliationError =
          'No se pudieron conciliar algunos ingresos.';
    }
  }

  @override
  User? get user => !signedIn ? null : const User(
    id: 'driver-test',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2026-01-01',
  );

  @override
  bool get conductorAgencyAccessAllowed => signedIn;

  @override
  VehicleProfile? get activeVehicle => null;

  @override
  Future<void> ensureMarketplaceJobIncome({
    required String jobId,
    required double amount,
    String? vehicleId,
    double? distanceKm,
    DateTime? completedAt,
  }) async {
    incomeCalls++;
    incomes[jobId] = vehicleId;
  }
}

class _JobsService extends MarketplaceService {
  _JobsService() : super(Supabase.instance.client);
  int availableCalls = 0;
  int historyCalls = 0;
  bool successfulAccept = false;
  int atomicAcceptCalls = 0;
  int legacyAcceptCalls = 0;
  bool comfortSupport = false;
  int comfortAcceptCalls = 0;
  @override
  bool get supportsComfortOffers => comfortSupport;

  int advanceCalls = 0;
  final advanceKeys = <String>[];
  bool failStartService = false;
  bool loseStartResponse = false;
  bool staleStartRead = false;
  int finishCalls = 0;
  int ratingCalls = 0;
  int privateFinishCalls = 0;
  bool? privateFinishConfirmed;
  MarketplaceScheduledManualFinishPolicy? privateFinishPolicy;
  bool failRating = false;
  final ratingKeys = <String>[];
  final ratedJobs = <String>{};
  String? lastAdvanceAction;
  List<MarketplaceAvailableJob> availableJobs = [offer];
  bool failOnboarding = false;
  bool failWorkAccess = false;
  Completer<List<MarketplaceJob>>? pendingHistory;
  int onboardingCalls = 0;
  bool failAvailable = false;
  bool failActive = false;
  bool failIncome = false;
  int incomePageCalls = 0;
  bool acceptingJobs = true;
  double debtCup = 0;
  int debtQueries = 0;
  bool failDebtQuery = false;
  List<MarketplaceJob> active = [];
  List<MarketplaceJob> history = [];
  int visualPageCalls = 0;
  String? lastHistoryCursor;
  Completer<List<MarketplaceAvailableJob>>? pending;

  @override
  Future<double> walletDebtCup() async {
    debtQueries++;
    if (failDebtQuery) throw const SocketException('offline debt query');
    return debtCup;
  }

  @override
  Future<MarketplaceOnboarding> onboarding() async {
    onboardingCalls++;
    if (failOnboarding) throw const SocketException('offline');
    return MarketplaceOnboarding.fromMap({
        'driver_profile_exists': true,
        'driver_status': 'active',
        'display_name': 'Conductor de prueba',
        'phone': '+5355555555',
        'driver_photo_asset_id': 'driver-photo-test',
        'vehicles': [
          {
            'vehicle_id': 'vehicle-test',
            'name': 'Vehículo de prueba',
            'marketplace_status': 'active',
            'onboarding_complete': true,
            'is_active': true,
            'is_available': acceptingJobs,
            'accepting_jobs': acceptingJobs,
          },
        ],
      });
  }

  @override
  Future<MarketplaceWorkAccess> access(String vehicleId) async {
    if (failWorkAccess) throw const SocketException('offline access');
    return MarketplaceWorkAccess.fromMap({
        'onboarding_complete': true,
        'driver_active': true,
        'suite_active': true,
        'vehicle_available': acceptingJobs,
        'can_accept_new_job': acceptingJobs,
        'trial_active': true,
        'next_billing_mode': 'trial_free',
      });
  }

  @override
  Future<List<MarketplaceJob>> jobs(String scope) async {
    if (scope == 'history') {
      historyCalls++;
      if (pendingHistory != null) return pendingHistory!.future;
    }
    if (scope == 'active' && failActive) {
      throw const SocketException('offline');
    }
    return scope == 'active'
        ? active
        : scope == 'history'
        ? history
        : [];
  }

  @override
  Future<List<MarketplaceJob>> incomePage({MarketplaceJob? after}) async {
    incomePageCalls++;
    if (failIncome) throw const SocketException('income feed unavailable');
    return history;
  }

  @override
  Future<List<MarketplaceJob>> jobsPage(
    String scope, {
    MarketplaceJob? before,
  }) async {
    visualPageCalls++;
    lastHistoryCursor = before?.id;
    return [
      MarketplaceJob.fromMap({
        'job_id': 'older-visible',
        'status': 'settled',
        'is_test': false,
        'final_price': 100,
        'origin_text': 'Origen antiguo visible',
        'created_at': '2026-09-01T00:00:00Z',
      }),
    ];
  }

  @override
  Future<List<MarketplaceAvailableJob>> available(String vehicleId) async {
    availableCalls++;
    if (failAvailable) throw const SocketException('offline');
    return pending == null ? availableJobs : pending!.future;
  }

  @override
  Future<MarketplaceJob> accept(
    String jobId,
    String vehicleId,
    String key,
  ) async {
    legacyAcceptCalls++;
    if (!successfulAccept) {
      throw StateError('INSUFFICIENT_MARKETPLACE_WALLET_BALANCE');
    }
    return MarketplaceJob.fromMap({
      'job_id': jobId,
      'status': 'accepted',
      'final_price': 100,
      'currency': 'CUP',
    });
  }

  @override
  Future<MarketplaceJob> acceptAndStart(
    String jobId,
    String vehicleId,
    String key,
  ) async {
    atomicAcceptCalls++;
    if (!successfulAccept) {
      throw StateError('INSUFFICIENT_MARKETPLACE_WALLET_BALANCE');
    }
    return MarketplaceJob.fromMap({
      'job_id': jobId,
      'status': 'en_route',
      'final_price': 100,
      'currency': 'CUP',
    });
  }

  @override
  Future<MarketplaceJob> acceptComfortAndStart(
    String jobId, String vehicleId, String key,
  ) async {
    comfortAcceptCalls++;
    if (!successfulAccept) {
      throw StateError('COMFORT_VEHICLE_NOT_APPROVED');
    }
    return MarketplaceJob.fromMap({
      'job_id': jobId,
      'status': 'en_route',
      'service_code': 'passenger',
      'commercial_tier': 'comfort',
      'final_price': 1500,
      'currency': 'CUP',
    });
  }

  @override
  Future<MarketplaceScheduledManualFinishPolicy?> scheduledManualFinishPolicy(
    String jobId,
  ) async => privateFinishPolicy;

  @override
  Future<void> finishPrivateScheduledWithRating({
    required String jobId,
    required int stars,
    required String idempotencyKey,
    required bool confirmedCompleted,
    String? internalNote,
  }) async {
    privateFinishCalls++;
    privateFinishConfirmed = confirmedCompleted;
    expect(confirmedCompleted, isTrue);
    expect(stars, 5);
    history = [
      MarketplaceJob.fromMap({
        'job_id': jobId,
        'status': 'settled',
        'is_test': false,
        'assigned_vehicle_id': 'assigned-vehicle',
        'final_price': 100,
      }),
    ];
    active = active.where((job) => job.id != jobId).toList();
  }

  @override
  Future<MarketplaceJob> finishJob(String jobId, String idempotencyKey) async {
    finishCalls++;
    return MarketplaceJob.fromMap({
      'job_id': jobId,
      'status': 'settled',
      'is_test': false,
      'assigned_vehicle_id': 'assigned-vehicle',
      'final_price': 100,
      'currency': 'CUP',
    });
  }

  @override
  Future<MarketplaceDriverCustomerRating?> customerRating(String jobId) async =>
      ratedJobs.contains(jobId)
      ? MarketplaceDriverCustomerRating(jobId: jobId, stars: 5)
      : null;

  @override
  Future<MarketplaceDriverCustomerRating> rateCustomer({
    required String jobId,
    required int stars,
    required String idempotencyKey,
    String? internalNote,
  }) async {
    ratingCalls++;
    ratingKeys.add(idempotencyKey);
    if (failRating) throw const SocketException('offline');
    ratedJobs.add(jobId);
    if (!history.any((job) => job.id == jobId)) {
      history = [
        ...history,
        MarketplaceJob.fromMap({
          'job_id': jobId,
          'status': 'settled',
          'is_test': false,
          'assigned_vehicle_id': 'assigned-vehicle',
          'final_price': 100,
        }),
      ];
    }
    active = active.where((job) => job.id != jobId).toList();
    return MarketplaceDriverCustomerRating(jobId: jobId, stars: stars);
  }

  @override
  Future<MarketplaceJob> advance(
    String jobId,
    String action,
    String idempotencyKey,
  ) async {
    advanceCalls++;
    advanceKeys.add(idempotencyKey);
    lastAdvanceAction = action;
    if (action == 'mark_pickup') {
      if (failStartService) throw const SocketException('offline');
      final current = active.firstWhere((job) => job.id == jobId);
      final started = current.withConfirmedServiceStart(
        MarketplaceJob.fromMap({
          'job_id': jobId,
          'status': 'in_progress',
          'next_driver_action': 'complete_service',
        }),
      );
      if (!staleStartRead) {
        active = active.map((job) => job.id == jobId ? started : job).toList();
      }
      if (loseStartResponse) throw const SocketException('response lost');
      // The native RPC returns public.jobs, not a complete itinerary.
      return MarketplaceJob.fromMap({'id': jobId, 'status': 'in_progress'});
    }
    return MarketplaceJob.fromMap({
      'job_id': jobId,
      'status': 'en_route',
      'final_price': 100,
      'currency': 'CUP',
    });
  }
}

const offer = MarketplaceAvailableJob(
  id: '12345678-1234-4123-8123-123456789012',
  serviceCode: 'passenger',
  finalPrice: 100,
  currency: 'CUP',
);

class _PagedService extends MarketplaceService {
  _PagedService() : super(Supabase.instance.client);
  final cursors = <MarketplaceJob?>[];
  @override
  Future<List<MarketplaceJob>> jobsPage(
    String scope, {
    MarketplaceJob? before,
  }) async {
    cursors.add(before);
    if (before != null) {
      return [
        MarketplaceJob.fromMap({
          'job_id': 'older-settlement',
          'status': 'settled',
          'is_test': false,
          'vehicle_id': 'older-vehicle',
          'final_price': 123,
          'created_at': '2026-09-01T00:00:00Z',
        }),
      ];
    }
    return List.generate(
      50,
      (index) => MarketplaceJob.fromMap({
        'job_id': 'page-$index',
        'status': 'settled',
        'is_test': false,
        'vehicle_id': 'vehicle-test',
        'final_price': 100,
        'created_at': '2026-10-08T00:00:00Z',
      }),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _JobsService service;
  late _Store store;

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/shared_preferences'),
          (call) async => call.method == 'getAll' ? <String, dynamic>{} : true,
        );
    await initializeDateFormatting('es');
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      publishableKey: 'test-only',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
    );
  });

  setUp(() {
    service = _JobsService();
    store = _Store();
    marketplaceJobPushPending.value = false;
  });

  tearDownAll(() => Supabase.instance.dispose());

  Future<void> pumpJobs(WidgetTester tester) async {
    // Navigation badges can pulse continuously, so settle only these futures.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MarketplaceJobsScreen(store: store, service: service),
        ),
      ),
    );
    await pumpJobs(tester);
  }

  void notify() => handleForegroundPushData({
    'kind': 'marketplace_job_available',
    'job_id': offer.id,
  });

  Future<void> openWorkPanel(WidgetTester tester, String title) async {
    await tester.tap(find.byKey(const ValueKey('work-map-open-menu')));
    await tester.pump();
    final item = find.text(title);
    await tester.ensureVisible(item);
    await tester.tap(item);
    await pumpJobs(tester);
  }

  testWidgets('la deuda aparece una sola vez al entrar y permite abrir Billetera',
      (tester) async {
    service.debtCup = 360;
    await open(tester);
    expect(find.byKey(const ValueKey('marketplace-startup-debt-alert')),
        findsOneWidget);
    expect(find.textContaining('360 CUP'), findsWidgets);
    expect(service.debtQueries, 1);

    await tester.tap(find.byKey(const ValueKey('marketplace-startup-debt-topup')));
    await pumpJobs(tester);
    expect(find.text('Billetera'), findsOneWidget);
    expect(find.byKey(const ValueKey('marketplace-startup-debt-alert')),
        findsNothing);
    expect(service.debtQueries, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cerrar aviso no lo repite en recargas ni al reanudar',
      (tester) async {
    service.debtCup = 360;
    await open(tester);
    expect(find.byKey(const ValueKey('marketplace-startup-debt-alert')),
        findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await pumpJobs(tester);
    expect(find.byKey(const ValueKey('marketplace-startup-debt-alert')),
        findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpJobs(tester);
    expect(find.byKey(const ValueKey('marketplace-startup-debt-alert')),
        findsNothing);
    expect(service.debtQueries, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin deuda o sin conexión, mapa operativo sin alerta',
      (tester) async {
    service.failDebtQuery = true;
    await open(tester);
    expect(find.byKey(const ValueKey('marketplace-startup-debt-alert')),
        findsNothing);
    expect(find.byKey(const ValueKey('tuktuk-work-map-home')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el aviso no aparece mientras Trabajo está oculto',
      (tester) async {
    service.debtCup = 360;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: MarketplaceJobsScreen(
        store: store, service: service, isVisible: false,
      )),
    ));
    await pumpJobs(tester);
    expect(service.debtQueries, 0);
    expect(find.byKey(const ValueKey('marketplace-startup-debt-alert')),
        findsNothing);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: MarketplaceJobsScreen(
        store: store, service: service, isVisible: true,
      )),
    ));
    await pumpJobs(tester);
    expect(find.byKey(const ValueKey('marketplace-startup-debt-alert')),
        findsOneWidget);
    expect(service.debtQueries, 1);
    await tester.tap(find.text('Entendido'));
    await pumpJobs(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trabajos sin sesión ofrece acceso Google y permite reintentar OAuth', (tester) async {
    store.signedIn = false;
    store.pendingSignIn = Completer<void>();
    await open(tester);

    final action = find.byKey(const ValueKey('work-auth-or-retry'));
    expect(find.text('Inicia sesión con Google para ver Trabajos.'), findsOneWidget);
    expect(find.text('Entrar con Google'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    expect(service.onboardingCalls, 0);

    await tester.tap(action);
    await tester.pump();
    expect(store.signInCalls, 1);
    expect(store.lastReturnToJobs, true);
    expect(tester.widget<FilledButton>(action).onPressed, isNull);

    store.pendingSignIn!.completeError(StateError('OAuth failed'));
    await pumpJobs(tester);
    expect(find.text('No pudimos abrir Google. Comprueba tu conexión e inténtalo de nuevo.'), findsOneWidget);
    expect(tester.widget<FilledButton>(action).onPressed, isNotNull);

    store.pendingSignIn = Completer<void>();
    await tester.tap(action);
    await tester.pump();
    expect(store.signInCalls, 2);
    store.pendingSignIn!.complete();
    await pumpJobs(tester);
    expect(find.text('Entrar con Google'), findsOneWidget);
    expect(service.onboardingCalls, 0);
  });

  testWidgets('slow history does not delay accepting current offers', (tester) async {
    final history = Completer<List<MarketplaceJob>>();
    service.pendingHistory = history;
    await open(tester);
    expect(service.historyCalls, 1);
    expect(service.availableCalls, 1);
    expect(find.text('Aceptar e ir a buscar'), findsOneWidget);
    history.complete([]);
    await pumpJobs(tester);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed work access is not mistaken for missing registration', (tester) async {
    service.failWorkAccess = true;
    await open(tester);
    expect(find.text('SIN CONFIRMAR'), findsOneWidget);
    expect(service.availableCalls, 0);
    expect(find.text('Aceptar e ir a buscar'), findsNothing);
    service.failWorkAccess = false;
    await tester.tap(find.byKey(const ValueKey('work-map-availability-toggle')));
    await pumpJobs(tester);
    expect(find.text('TRABAJANDO'), findsOneWidget);
    expect(service.availableCalls, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Trabajos con sesión conserva Reintentar ante un fallo de conexión', (tester) async {
    service.failOnboarding = true;
    await open(tester);
    final action = find.byKey(const ValueKey('work-auth-or-retry'));
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.text('Entrar con Google'), findsNothing);
    final before = service.onboardingCalls;
    await tester.tap(action);
    await pumpJobs(tester);
    expect(service.onboardingCalls, greaterThan(before));
    expect(store.signInCalls, 0);
  });

  testWidgets('carrera sin saldo visible; aviso solo al tocar Aceptar', (tester) async {
    service.availableJobs = [
      const MarketplaceAvailableJob(
        id: '12345678-1234-4123-8123-123456789012',
        serviceCode: 'passenger',
        finalPrice: 7500,
        currency: 'CUP',
        commissionAmount: 1125,
        missingBalance: 1125,
        canAccept: false,
      ),
    ];
    await open(tester);
    final accept = find.byKey(
      const ValueKey('work-map-offer-accept-12345678-1234-4123-8123-123456789012'),
    );
    expect(accept, findsOneWidget);
    expect(tester.widget<FilledButton>(accept).onPressed, isNotNull);
    expect(find.byKey(const ValueKey('marketplace-accept-wallet-warning')),
        findsNothing);

    await tester.tap(accept);
    await pumpJobs(tester);
    expect(find.byKey(const ValueKey('marketplace-accept-wallet-warning')),
        findsOneWidget);
    expect(find.text('No puedes aceptar esta carrera'), findsOneWidget);
    expect(find.text('Ir a Billetera'), findsOneWidget);
    expect(service.atomicAcceptCalls, 0);
    expect(service.legacyAcceptCalls, 0);

    await tester.tap(find.text('Volver'));
    await pumpJobs(tester);
    expect(find.byKey(const ValueKey('marketplace-accept-wallet-warning')),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ordinary passenger offer keeps the existing label', (tester) async {
    await open(tester);
    expect(find.text('Pasajeros'), findsOneWidget);
    expect(find.text('Auto Confort'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy/native and unknown tiers cannot enter Trabajos as Auto', (tester) async {
    service.availableJobs = [
      MarketplaceAvailableJob.fromMap({
        'job_id': 'comfort-hidden',
        'service_code': 'passenger',
        'commercial_tier': 'comfort',
      }),
      MarketplaceAvailableJob.fromMap({
        'job_id': 'alias-hidden',
        'service_code': 'passenger',
        'vehicle_category_code': 'comfort',
      }),
      MarketplaceAvailableJob.fromMap({
        'job_id': 'unknown-hidden',
        'service_code': 'passenger',
        'commercial_tier': 'other',
      }),
      offer,
    ];
    await open(tester);
    expect(find.text('Auto Confort'), findsNothing);
    expect(find.text('Pasajeros'), findsOneWidget);
    expect(find.byKey(ValueKey('work-map-offer-${offer.id}')), findsOneWidget);
    expect(find.byKey(const ValueKey('work-map-offer-navigation')), findsNothing);
    expect(service.comfortAcceptCalls, 0);
  });

  testWidgets('Confort offer and confirmed active job use only the versioned accept', (tester) async {
    service.comfortSupport = true;
    service.availableJobs = [
      MarketplaceAvailableJob.fromMap({
        'job_id': offer.id,
        'service_code': 'passenger',
        'commercial_tier': 'comfort',
        'vehicle_category_code': 'light_car',
        'final_price': 1500,
        'currency': 'CUP',
      }),
    ];
    await open(tester);
    expect(find.text('Auto Confort'), findsOneWidget);
    expect(find.text('Pasajeros'), findsNothing);

    service.active = [
      MarketplaceJob.fromMap({
        'job_id': offer.id,
        'status': 'en_route',
        'service_code': 'passenger',
        'commercial_tier': 'comfort',
        'final_price': 1500,
        'currency': 'CUP',
      }),
    ];
    service.successfulAccept = true;
    await tester.tap(find.byKey(ValueKey('work-map-offer-accept-${offer.id}')));
    await pumpJobs(tester);
    expect(service.comfortAcceptCalls, 1);
    expect(service.atomicAcceptCalls, 0);
    expect(service.legacyAcceptCalls, 0);
    expect(find.byKey(const ValueKey('work-active-comfort-tier')), findsOneWidget);
    expect(find.text('Auto Confort'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la oferta muestra transferencia antes de aceptar y la carrera conserva el método', (tester) async {
    service.availableJobs = [
      const MarketplaceAvailableJob(
        id: '12345678-1234-4123-8123-123456789012',
        serviceCode: 'passenger',
        finalPrice: 1500,
        currency: 'CUP',
        ridePaymentMethod: 'transfer',
      ),
    ];
    await open(tester);
    expect(find.byKey(const ValueKey('work-map-offer-payment-12345678-1234-4123-8123-123456789012')), findsOneWidget);
    expect(find.text('Pago: Transferencia'), findsOneWidget);
    expect(find.byKey(const ValueKey('work-map-offer-accept-12345678-1234-4123-8123-123456789012')), findsOneWidget);

    service.active = [
      MarketplaceJob.fromMap({
        'job_id': '12345678-1234-4123-8123-123456789012',
        'status': 'en_route',
        'service_code': 'passenger',
        'final_price': 1500,
        'currency': 'CUP',
        'ride_payment_method': 'transfer',
      }),
    ];
    service.successfulAccept = true;
    await tester.tap(find.byKey(const ValueKey('work-map-offer-accept-12345678-1234-4123-8123-123456789012')));
    await pumpJobs(tester);
    expect(service.atomicAcceptCalls, 1);
    expect(find.byKey(const ValueKey('work-active-payment')), findsOneWidget);
    expect(find.text('Pago: Transferencia'), findsOneWidget);
  });

  testWidgets('cargo details stay folded and are accessible before and after accepting', (tester) async {
    const id = '12345678-1234-4123-8123-123456789012';
    const note = 'Muebles delicados. Subir a segunda planta.';
    service.availableJobs = [
      const MarketplaceAvailableJob(
        id: id, serviceCode: 'cargo', finalPrice: 1500, currency: 'CUP',
        customerNotes: note, cargoWeightKg: 150, cargoVolumeM3: 1.5,
        loadHelp: true, unloadHelp: true, cargoLengthCm: 120,
      ),
    ];
    await open(tester);
    final toggle = find.byKey(const ValueKey('work-map-offer-toggle-12345678-1234-4123-8123-123456789012'));
    final accept = find.byKey(const ValueKey('work-map-offer-accept-12345678-1234-4123-8123-123456789012'));
    expect(find.text(note), findsNothing);
    expect(find.text('Más detalles · notas del cliente'), findsOneWidget);
    expect(accept, findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await pumpJobs(tester);
    expect(find.text('Especificaciones del servicio'), findsOneWidget);
    expect(find.text(note), findsOneWidget);
    expect(find.text('Peso: 150 kg'), findsOneWidget);
    expect(find.text('Requiere ayuda para cargar'), findsOneWidget);
    expect(accept, findsOneWidget);
    await tester.tap(toggle);
    await pumpJobs(tester);
    expect(find.text(note), findsNothing);
    service.active = [
      MarketplaceJob.fromMap({
        'job_id': id, 'status': 'en_route', 'service_code': 'cargo',
        'final_price': 1500, 'currency': 'CUP',
        'customer_notes': note, 'cargo_weight_kg': 150,
        'cargo_volume_m3': 1.5, 'load_help': true, 'unload_help': true,
      }),
    ];
    service.successfulAccept = true;
    await tester.tap(find.byKey(const ValueKey('work-map-offer-accept-12345678-1234-4123-8123-123456789012')));
    await pumpJobs(tester);
    expect(service.atomicAcceptCalls, 1);
    expect(find.text(note), findsNothing);
    final activeToggle = find.byKey(const ValueKey('work-map-toggle-details'));
    await tester.ensureVisible(activeToggle);
    await tester.tap(activeToggle);
    await pumpJobs(tester);
    expect(find.text(note), findsOneWidget);
    expect(find.text('Requiere ayuda para descargar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('visual history fetches only one page', () async {
    final paged = _PagedService();
    final jobs = await paged.jobs('history');
    expect(jobs.length, 50);
    expect(paged.cursors.length, 1);
  });

  testWidgets('older visual history loads one page only when requested', (
    tester,
  ) async {
    service.history = List.generate(
      50,
      (index) => MarketplaceJob.fromMap({
        'job_id': 'visible-${index.toString().padLeft(2, '0')}',
        'status': 'settled',
        'is_test': false,
        'final_price': 100,
        'created_at': '2026-10-08T00:00:00Z',
      }),
    );
    await open(tester);
    await openWorkPanel(tester, 'Historial');
    await pumpJobs(tester);
    expect(service.visualPageCalls, 0);
    final more = find.byKey(const ValueKey('marketplace-history-more'));
    await tester.scrollUntilVisible(
      more,
      1000,
      scrollable: find
          .descendant(
            of: find.byType(RefreshIndicator).last,
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 60,
    );
    final incomeCalls = service.incomePageCalls;
    await tester.tap(more);
    await pumpJobs(tester);
    expect(service.visualPageCalls, 1);
    expect(service.lastHistoryCursor, 'visible-49');
    expect(service.incomePageCalls, incomeCalls);
    expect(find.text('Origen antiguo visible'), findsOneWidget);
    expect(more, findsNothing);
  });

  for (final actor in ['customer', 'admin']) {
    testWidgets(
      '$actor settlement reconciles on reconnect with assigned vehicle',
      (tester) async {
        await open(tester);
        service.failActive = true;
        notify();
        await pumpJobs(tester);
        expect(store.incomes, isEmpty);
        service.failActive = false;
        service.history = [
          MarketplaceJob.fromMap({
            'job_id': offer.id,
            'status': 'settled',
            'is_test': false,
            'vehicle_id': 'historical-vehicle',
            'final_price': 100,
            'completed_at': '2026-10-08T12:00:00Z',
          }),
        ];
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await pumpJobs(tester);
        expect(store.incomes[offer.id], 'historical-vehicle');
        notify();
        await pumpJobs(tester);
        expect(store.incomes.length, 1);
      },
    );
  }

  testWidgets('unsettled or unassigned history does not invent income', (
    tester,
  ) async {
    service.history = [
      MarketplaceJob.fromMap({
        'job_id': 'pending',
        'status': 'completed',
        'vehicle_id': 'vehicle-test',
        'final_price': 100,
      }),
      MarketplaceJob.fromMap({
        'job_id': 'missing-vehicle',
        'status': 'settled',
        'is_test': false,
        'final_price': 100,
      }),
    ];
    await open(tester);
    expect(store.incomeCalls, 0);
  });

  testWidgets('income errors do not block visual jobs or offers', (
    tester,
  ) async {
    service.failIncome = true;
    await open(tester);
    expect(find.text('Aceptar e ir a buscar'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('work-map-open-menu')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('marketplace-income-error')),
      findsOneWidget,
    );
    await tester.tap(find.text('Historial'));
    await pumpJobs(tester);
    expect(find.text('Tu historial está vacío'), findsOneWidget);
    service.failIncome = false;
    notify();
    await pumpJobs(tester);
    expect(find.byKey(const ValueKey('tuktuk-work-map-home')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('work-map-open-menu')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('marketplace-income-error')),
      findsNothing,
    );
  });

  testWidgets('abandoning the direct rating never closes or records income', (
    tester,
  ) async {
    service.active = [
      MarketplaceJob.fromMap({
        'job_id': offer.id,
        'status': 'in_progress',
        'final_price': 100,
      }),
    ];
    await open(tester);
    expect(find.byKey(const ValueKey('tuktuk-work-map-home')), findsOneWidget);
    await tester.tap(find.text('Finalizar carrera'));
    await pumpJobs(tester);
    expect(find.text('Evalúa al cliente'), findsOneWidget);
    expect(find.text('¿Finalizar carrera?'), findsNothing);
    await tester.tap(find.text('Volver a carrera'));
    await pumpJobs(tester);
    expect(service.finishCalls, 0);
    expect(service.ratingCalls, 0);
    expect(store.incomes, isEmpty);
    expect(find.text('Finalizar carrera'), findsOneWidget);
  });

  test('onboarding requires driver data and at least one complete vehicle', () {
    MarketplaceOnboarding onboarding({required bool vehicleComplete}) =>
        MarketplaceOnboarding.fromMap({
          'driver_profile_exists': true,
          'driver_status': 'active',
          'display_name': 'Conductor de prueba',
          'phone': '+5355555555',
          'driver_photo_asset_id': 'driver-photo-test',
          'vehicles': [
            {
              'vehicle_id': 'vehicle-test',
              'name': 'Vehículo de prueba',
              'marketplace_status': vehicleComplete ? 'active' : 'onboarding',
              'onboarding_complete': vehicleComplete,
              'is_active': vehicleComplete,
              'is_available': vehicleComplete,
              'main_photo_asset_id': vehicleComplete
                  ? 'vehicle-photo-test'
                  : null,
            },
          ],
        });

    expect(
      marketplaceDriverOnboardingNeedsSetup(
        MarketplaceOnboarding.fromMap({
          'driver_profile_exists': true,
          'driver_status': 'active',
          'display_name': 'Conductor de prueba',
          'phone': '+5355555555',
          'driver_photo_asset_id': 'driver-photo-test',
          'vehicles': const [],
        }),
      ),
      isTrue,
    );
    expect(
      marketplaceDriverOnboardingNeedsSetup(onboarding(vehicleComplete: false)),
      isTrue,
    );
    expect(
      marketplaceDriverOnboardingNeedsSetup(onboarding(vehicleComplete: true)),
      isFalse,
    );
  });
  test('acceptance messages distinguish wallet, profile and other errors', () {
    expect(
      marketplaceAcceptErrorMessage('MARKETPLACE_DEBT_PENDING'),
      contains('deuda de comisiones pendiente'),
    );
    expect(
      marketplaceAcceptErrorMessage('INSUFFICIENT_MARKETPLACE_WALLET_BALANCE'),
      'Saldo insuficiente para aceptar este trabajo. Recarga tu billetera y vuelve a intentarlo.',
    );
    expect(
      marketplaceAcceptErrorMessage('DRIVER_PROFILE_INCOMPLETE'),
      contains('Completa tu perfil'),
    );
    expect(
      marketplaceAcceptErrorMessage('network error'),
      contains('Comprueba tu conexión'),
    );
  });

  testWidgets(
    'availability card keeps the switch at the top right and shows active state',
    (tester) async {
      await open(tester);

      expect(
        find.byKey(const ValueKey('tuktuk-work-map-home')),
        findsOneWidget,
      );
      expect(find.text('TRABAJANDO'), findsOneWidget);

      final availabilitySwitch = find.byKey(
        const ValueKey('work-map-availability-toggle'),
      );
      final menu = find.byKey(const ValueKey('work-map-open-menu'));

      expect(availabilitySwitch, findsOneWidget);
      expect(menu, findsOneWidget);
      expect(
        tester.getSize(availabilitySwitch).width,
        greaterThanOrEqualTo(110),
      );
      expect(
        tester.getSize(availabilitySwitch).height,
        greaterThanOrEqualTo(56),
      );

      expect(
        tester.getTopLeft(availabilitySwitch).dx,
        greaterThan(tester.getTopLeft(menu).dx),
      );
      expect(
        (tester.getTopLeft(availabilitySwitch).dy - tester.getTopLeft(menu).dy)
            .abs(),
        lessThan(30),
      );
    },
  );

  testWidgets('immediate acceptance starts route automatically', (
    tester,
  ) async {
    service.successfulAccept = true;
    await open(tester);

    await tester.ensureVisible(find.text('Aceptar e ir a buscar'));
    await tester.tap(find.text('Aceptar e ir a buscar'));
    await pumpJobs(tester);

    expect(service.atomicAcceptCalls, 1);
    expect(service.legacyAcceptCalls, 0);
    expect(service.advanceCalls, 0);
  });

  testWidgets('future scheduled acceptance does not start route', (
    tester,
  ) async {
    service.successfulAccept = true;
    service.availableJobs = [
      MarketplaceAvailableJob(
        id: offer.id,
        serviceCode: 'passenger',
        finalPrice: 100,
        currency: 'CUP',
        scheduledFor: DateTime.utc(2099, 1, 1),
      ),
    ];
    await open(tester);

    await tester.ensureVisible(find.text('Aceptar trabajo'));
    await tester.tap(find.text('Aceptar trabajo'));
    await pumpJobs(tester);

    expect(service.atomicAcceptCalls, 0);
    expect(service.legacyAcceptCalls, 1);
    expect(service.advanceCalls, 0);
  });

  testWidgets('availability card shows a distinct resting state', (
    tester,
  ) async {
    service.acceptingJobs = false;
    await open(tester);

    expect(find.text('DESCANSANDO'), findsOneWidget);
    expect(find.text('Toca para trabajar'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('work-map-availability-toggle')),
      findsOneWidget,
    );
    expect(find.text('Esperando solicitudes'), findsNothing);
    expect(find.text('Activa Trabajar para recibir solicitudes'), findsNothing);
    expect(find.text('Aceptar e ir a buscar'), findsNothing);
  });
  testWidgets(
    'active ride is managed from main map without additional milestones',
    (tester) async {
      service.active = [
        MarketplaceJob.fromMap({
          'job_id': offer.id,
          'status': 'en_route',
          'next_driver_action': 'mark_pickup',
          'service_code': 'passenger',
          'origin_text': 'Origen de prueba',
          'destination_text': 'Destino de prueba',
          'final_price': 100,
          'currency': 'CUP',
        }),
      ];

      await open(tester);
      expect(
        find.byKey(const ValueKey('tuktuk-work-map-home')),
        findsOneWidget,
      );

      expect(find.text('En camino a recoger'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('work-map-advance-job')),
        findsOneWidget,
      );
      expect(find.text('Aceptado'), findsNothing);
      expect(find.text('Recogida'), findsOneWidget);
      expect(find.text('Tocar claxon'), findsOneWidget);
    },
  );

  testWidgets('private scheduled finish requires confirmation before rating', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    service.active = [
      MarketplaceJob.fromMap({
        'job_id': offer.id,
        'status': 'en_route',
        'next_driver_action': 'mark_pickup',
        'scheduled_for': '2026-12-01T21:30:00Z',
        'service_code': 'passenger',
        'origin_text': 'Origen de prueba',
        'destination_text': 'Destino de prueba',
        'final_price': 100,
        'currency': 'CUP',
      }),
    ];
    service.privateFinishPolicy = const MarketplaceScheduledManualFinishPolicy(
      allowed: true,
      wait: Duration.zero,
    );

    await open(tester);
    expect(find.text('Tocar claxon'), findsOneWidget);
    final finish = find.byKey(const ValueKey('work-map-private-manual-finish'));
    await tester.ensureVisible(finish);
    await tester.tap(finish);
    await pumpJobs(tester);

    final submit = find.byKey(const ValueKey('marketplace-submit-customer-rating'));
    final confirmation = find.byKey(
      const ValueKey('confirm-private-scheduled-completed'),
    );
    expect(confirmation, findsOneWidget);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    expect(service.privateFinishCalls, 0);
    await tester.ensureVisible(confirmation);
    await tester.tap(confirmation);
    await tester.pump();
    final stars = find.byTooltip('5 estrellas');
    await tester.ensureVisible(stars);
    await tester.tap(stars);
    await tester.pump();
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await pumpJobs(tester);

    expect(service.privateFinishCalls, 1);
    expect(service.privateFinishConfirmed, isTrue);
    expect(service.ratingCalls, 0);
    expect(service.advanceCalls, 0);
    expect(service.finishCalls, 0);
    expect(store.incomes[offer.id], 'assigned-vehicle');
  }, skip: !const bool.fromEnvironment('TUKTUK_PRIVATE_RESERVATIONS_ENABLED'));

  MarketplaceJob pickupFixture({String status = 'pickup'}) => MarketplaceJob.fromMap({
    'job_id': offer.id,
    'status': status,
    'next_driver_action': status == 'pickup' ? 'start_service' : 'mark_pickup',
    'service_code': 'passenger',
    'origin_text': 'Origen de prueba',
    'destination_text': 'Destino de prueba',
    'final_price': 100,
    'currency': 'CUP',
  });

  Future<void> tapClaxon(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Tocar claxon'));
    await tester.tap(find.text('Tocar claxon'));
    await pumpJobs(tester);
  }

  testWidgets('one manual claxon confirms pickup and starts the destination leg before rating',
      (tester) async {
    service.active = [pickupFixture(status: 'en_route')];
    await open(tester);
    expect(find.byKey(const ValueKey('tuktuk-work-map-home')), findsOneWidget);
    expect(find.text('Tocar claxon'), findsOneWidget);
    expect(find.text('Finalizar carrera'), findsNothing);
    expect(service.advanceCalls, 0);
    await tapClaxon(tester);
    expect(service.advanceCalls, 1);
    expect(service.lastAdvanceAction, 'mark_pickup');
    expect(service.active.single.status, 'in_progress');
    expect(find.text('Finalizar carrera'), findsOneWidget);
    expect(find.text('Tocar claxon'), findsNothing);
    expect(find.text('Iniciar servicio'), findsNothing);
    expect(service.ratingCalls, 0);
    expect(store.incomes, isEmpty);
    expect(marketplaceDriverGoingToPickup('pickup'), isTrue);
    expect(marketplaceDriverGoingToPickup('in_progress'), isFalse);
    await tester.ensureVisible(find.text('Finalizar carrera'));
    await tester.tap(find.text('Finalizar carrera'));
    await pumpJobs(tester);
    expect(find.text('Evalúa al cliente'), findsOneWidget);
    await tester.tap(find.byTooltip('5 estrellas'));
    await tester.ensureVisible(find.text('Enviar evaluación'));
    await tester.tap(find.text('Enviar evaluación'));
    await pumpJobs(tester);
    expect(service.advanceCalls, 1);
    expect(service.finishCalls, 0);
    expect(service.ratingCalls, 1);
    expect(store.incomes[offer.id], 'assigned-vehicle');
  });

  testWidgets('automatic GPS arrival never starts without manual claxon, then one tap starts',
      (tester) async {
    service.active = [pickupFixture()];
    await open(tester);
    expect(find.text('Llegada confirmada'), findsOneWidget);
    expect(find.text('Tocar claxon'), findsOneWidget);
    expect(find.text('Finalizar carrera'), findsNothing);
    expect(find.text('Iniciar servicio'), findsNothing);
    expect(service.advanceCalls, 0);
    await tapClaxon(tester);
    expect(service.advanceCalls, 1);
    expect(service.lastAdvanceAction, 'mark_pickup');
    expect(service.active.single.status, 'in_progress');
    expect(find.text('Finalizar carrera'), findsOneWidget);
    expect(find.text('Tocar claxon'), findsNothing);
    expect(service.ratingCalls, 0);
  });

  testWidgets('offline claxon retries same idempotency key, with no finish or rating',
      (tester) async {
    service.active = [pickupFixture()];
    service.failStartService = true;
    await open(tester);
    await tapClaxon(tester);
    expect(service.advanceCalls, 1);
    expect(service.active.single.status, 'pickup');
    expect(find.text('Tocar claxon'), findsOneWidget);
    expect(find.text('Finalizar carrera'), findsNothing);
    expect(service.ratingCalls, 0);
    service.failStartService = false;
    await tapClaxon(tester);
    expect(service.advanceCalls, 2);
    expect(service.advanceKeys.toSet(), hasLength(1));
    expect(find.text('Finalizar carrera'), findsOneWidget);
    expect(service.ratingCalls, 0);
    expect(store.incomes, isEmpty);
  });

  testWidgets('lost claxon response is confirmed by readback without duplicate action',
      (tester) async {
    service.active = [pickupFixture()];
    service.loseStartResponse = true;
    await open(tester);
    await tapClaxon(tester);
    expect(service.advanceCalls, 1);
    expect(service.active.single.status, 'in_progress');
    expect(find.text('Finalizar carrera'), findsOneWidget);
    expect(find.text('Tocar claxon'), findsNothing);
    expect(service.ratingCalls, 0);
  });

  testWidgets('stale GPS pickup read cannot undo a confirmed manual claxon or lose itinerary',
      (tester) async {
    service.active = [pickupFixture()];
    service.staleStartRead = true;
    await open(tester);
    await tapClaxon(tester);
    expect(service.advanceCalls, 1);
    expect(find.text('Finalizar carrera'), findsOneWidget);
    expect(find.text('Tocar claxon'), findsNothing);
    expect(find.textContaining('Destino de prueba'), findsWidgets);
    expect(store.incomes, isEmpty);
  });

  testWidgets('ongoing ride finishes without intermediate steps', (
    tester,
  ) async {
    service.active = [
      MarketplaceJob.fromMap({
        'job_id': offer.id,
        'status': 'in_progress',
        'next_driver_action': 'complete_service',
        'service_code': 'passenger',
        'origin_text': 'Origen de prueba',
        'destination_text': 'Destino de prueba',
        'final_price': 100,
        'currency': 'CUP',
      }),
    ];

    await open(tester);
    expect(find.byKey(const ValueKey('tuktuk-work-map-home')), findsOneWidget);

    expect(find.text('Finalizar carrera'), findsOneWidget);
    expect(find.text('Confirmar recogida'), findsNothing);

    await tester.ensureVisible(find.text('Finalizar carrera'));
    await tester.tap(find.text('Finalizar carrera'));
    await pumpJobs(tester);

    expect(service.finishCalls, 0);
    expect(find.text('Evalúa al cliente'), findsOneWidget);
    expect(find.text('¿Finalizar carrera?'), findsNothing);
    expect(store.incomes, isEmpty);
    await tester.tap(find.byTooltip('5 estrellas'));
    await tester.ensureVisible(find.text('Enviar evaluación'));
    await tester.tap(find.text('Enviar evaluación'));
    await pumpJobs(tester);

    expect(service.finishCalls, 0);
    expect(service.ratingCalls, 1);
    expect(store.incomes[offer.id], 'assigned-vehicle');
    expect(service.advanceCalls, 0);
  });
  testWidgets(
    'offline rating retries the same payload without standalone finish',
    (tester) async {
      service.active = [
        MarketplaceJob.fromMap({
          'job_id': offer.id,
          'status': 'in_progress',
          'final_price': 100,
        }),
      ];
      service.failRating = true;
      await open(tester);
      expect(
        find.byKey(const ValueKey('tuktuk-work-map-home')),
        findsOneWidget,
      );
      await tester.tap(find.text('Finalizar carrera'));
      await pumpJobs(tester);
      await tester.tap(find.byTooltip('5 estrellas'));
      await tester.ensureVisible(find.text('Enviar evaluación'));
      await tester.tap(find.text('Enviar evaluación'));
      await pumpJobs(tester);
      expect(store.incomes, isEmpty);
      expect(service.active.single.status, 'in_progress');
      service.failRating = false;
      await tester.tap(find.text('Enviar evaluación'));
      await pumpJobs(tester);
      expect(service.ratingKeys.toSet(), hasLength(1));
      expect(service.ratingCalls, 2);
      expect(service.finishCalls, 0);
      expect(store.incomes, {offer.id: 'assigned-vehicle'});
    },
  );

  for (final actor in ['customer', 'admin']) {
    testWidgets('pending driver rating from history after $actor closure', (
      tester,
    ) async {
      service.history = [
        MarketplaceJob.fromMap({
          'job_id': offer.id,
          'status': 'settled',
          'is_test': false,
          'assigned_vehicle_id': 'assigned-vehicle',
          'final_price': 100,
        }),
      ];
      await open(tester);
      await openWorkPanel(tester, 'Historial');
      await pumpJobs(tester);
      await tester.ensureVisible(find.text('Valorar cliente'));
      await tester.tap(find.text('Valorar cliente'));
      await pumpJobs(tester);
      await tester.tap(find.byTooltip('5 estrellas'));
      await tester.ensureVisible(find.text('Enviar evaluación'));
      await tester.tap(find.text('Enviar evaluación'));
      await pumpJobs(tester);
      expect(service.ratingCalls, 1);
      expect(service.finishCalls, 0);
      expect(service.history, hasLength(1));
      expect(store.incomes, {offer.id: 'assigned-vehicle'});
      expect(find.text('Valorar cliente'), findsNothing);
    });
  }

  testWidgets('advance button is unique on main map below route', (
    tester,
  ) async {
    service.active = [
      MarketplaceJob.fromMap({
        'job_id': offer.id,
        'status': 'accepted',
        'next_driver_action': 'start_en_route',
        'service_code': 'passenger',
        'origin_text': 'Origen de prueba',
        'destination_text': 'Destino de prueba',
        'final_price': 100,
        'currency': 'CUP',
      }),
    ];
    await open(tester);
    expect(find.byKey(const ValueKey('tuktuk-work-map-home')), findsOneWidget);
    expect(find.text('Vehículo activo'), findsNothing);
    expect(find.text('Trabajando'), findsNothing);
    final action = find.text('Tocar claxon');
    expect(action, findsOneWidget);
    expect(find.byKey(const ValueKey('work-map-advance-job')), findsOneWidget);
    final routeText = find.textContaining('Origen de prueba');
    expect(routeText, findsOneWidget);
    expect(
      tester.getTopLeft(action).dy,
      greaterThan(tester.getTopLeft(routeText).dy),
    );
  });

  test('GPS distingue rechazo de jornada, de hora, y fallos de red', () {
    expect(marketplaceGpsDeliveryIssue(Exception('DRIVER_LOCATION_NOT_ALLOWED')),
        MarketplaceGpsIssue.shiftRejected);
    expect(marketplaceGpsDeliveryIssue(Exception('DRIVER_LOCATION_TIMESTAMP_INVALID')),
        MarketplaceGpsIssue.invalidTime);
    expect(marketplaceGpsDeliveryIssue(Exception('DRIVER_LOCATION_STALE_FIX_REJECTED')),
        MarketplaceGpsIssue.staleFix);
    expect(marketplaceGpsDeliveryIssue(const SocketException('offline')),
        MarketplaceGpsIssue.deliveryFailed);
    expect(marketplaceGpsRejectionDelay(MarketplaceGpsIssue.deliveryFailed, 3),
        Duration.zero);
    expect(marketplaceGpsRejectionDelay(MarketplaceGpsIssue.invalidTime, 0),
        const Duration(seconds: 15));
    expect(marketplaceGpsRejectionDelay(MarketplaceGpsIssue.shiftRejected, 90),
        const Duration(minutes: 3));
  });

  testWidgets(
    'foreground refresh coalesces pushes and revalidates stale offers before acceptance',
    (tester) async {
      await open(tester);
      expect(service.availableCalls, 1);
      expect(service.historyCalls, 1);
      service.pending = Completer<List<MarketplaceAvailableJob>>();
      notify();
      await tester.pump();
      expect(marketplaceJobPushPending.value, isTrue);
      expect(service.availableCalls, 2);
      notify();
      notify();
      await tester.pump();
      expect(service.availableCalls, 2);
      service.failAvailable = true;
      service.pending!.complete([offer]);
      await pumpJobs(tester);
      expect(service.availableCalls, 3);
      expect(service.historyCalls, 3);
      expect(marketplaceJobPushPending.value, isFalse);
      expect(find.text('Aceptar e ir a buscar'), findsNothing);
      final refreshOffer = find.text('Pendiente · Actualizar');
      expect(refreshOffer, findsOneWidget);
      service.pending = null;
      service.failAvailable = false;
      service.availableJobs = [];
      await tester.tap(refreshOffer);
      await pumpJobs(tester);
      expect(service.atomicAcceptCalls, 0);
      expect(service.legacyAcceptCalls, 0);
      expect(service.availableCalls, 4);
      expect(refreshOffer, findsNothing);
      expect(find.byKey(const ValueKey('work-map-offers-pager')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      final calls = service.availableCalls;
      notify();
      await tester.pump();
      expect(service.availableCalls, calls);
    },
  );

  testWidgets('the first tap after outage refreshes and never accepts', (tester) async {
    await open(tester);
    service.failAvailable = true;
    notify();
    await pumpJobs(tester);
    service.failAvailable = false;
    await tester.tap(find.text('Pendiente · Actualizar'));
    await pumpJobs(tester);
    expect(service.atomicAcceptCalls, 0);
    expect(service.legacyAcceptCalls, 0);
    expect(find.text('Aceptar e ir a buscar'), findsOneWidget);
  });

  testWidgets(
    'resume rechecks offers and acceptance shows insufficient balance',
    (tester) async {
      await open(tester);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await pumpJobs(tester);
      expect(service.availableCalls, 2);
      expect(service.historyCalls, 2);
      await tester.ensureVisible(find.text('Aceptar e ir a buscar'));
      await tester.tap(find.text('Aceptar e ir a buscar'));
      await pumpJobs(tester);
      expect(
        find.text(
          'Saldo insuficiente para aceptar este trabajo. Recarga tu billetera y vuelve a intentarlo.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'unverified active jobs block acceptance without querying availability',
    (tester) async {
      await open(tester);
      service.failActive = true;
      notify();
      await pumpJobs(tester);
      expect(service.availableCalls, 1);
      expect(marketplaceJobPushPending.value, isFalse);
      expect(find.text('Aceptar e ir a buscar'), findsNothing);
    },
  );

  testWidgets('resting vehicle remains ineligible after a push', (
    tester,
  ) async {
    service.acceptingJobs = false;
    await open(tester);
    notify();
    await pumpJobs(tester);
    expect(service.availableCalls, 0);
    expect(marketplaceJobPushPending.value, isFalse);
    expect(find.text('Aceptar e ir a buscar'), findsNothing);
  });

  testWidgets('incoming push returns from history to the work map', (
    tester,
  ) async {
    await open(tester);
    await openWorkPanel(tester, 'Historial');
    expect(find.text('Tu historial está vacío'), findsOneWidget);

    notify();
    await pumpJobs(tester);

    expect(find.byKey(const ValueKey('tuktuk-work-map-home')), findsOneWidget);
    expect(find.text('Aceptar e ir a buscar'), findsOneWidget);
  });

  testWidgets('hidden Jobs refreshes without building maps or navigating', (
    tester,
  ) async {
    service.active = [
      MarketplaceJob.fromMap({
        'job_id': offer.id,
        'status': 'accepted',
        'next_driver_action': 'start_en_route',
        'origin_lat': 23.1,
        'origin_lon': -82.4,
        'destination_lat': 23.2,
        'destination_lon': -82.5,
      }),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              MarketplaceJobsScreen(
                store: _Store(),
                service: service,
                isVisible: false,
              ),
              const Text('Otra sección'),
            ],
          ),
        ),
      ),
    );
    await pumpJobs(tester);
    notify();
    await pumpJobs(tester);
    expect(find.text('Otra sección'), findsOneWidget);
    expect(find.byType(MarketplaceDriverMap), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(service.historyCalls, 2);
    expect(service.availableCalls, 0);
  });
  testWidgets('oferta: precio fijo y marcador verde/rojo al abrir detalles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    service.availableJobs = [
      const MarketplaceAvailableJob(
        id: 'precio-visible',
        serviceCode: 'passenger',
        finalPrice: 3100,
        currency: 'CUP',
        originText: '97 Conuco, Diez de Octubre, La Habana, Cuba',
        destinationText: 'San Indalecio, Diez de Octubre, La Habana, Cuba',
      ),
    ];
    await open(tester);
    final price = find.byKey(
      const ValueKey('work-map-offer-price-precio-visible'),
    );
    final accept = find.byKey(
      const ValueKey('work-map-offer-accept-precio-visible'),
    );
    expect(price, findsOneWidget);
    expect(accept, findsOneWidget);
    expect(find.text('Recogida'), findsOneWidget);
    expect(find.text('Destino'), findsOneWidget);
    expect(tester.getTopLeft(price).dy, lessThan(tester.getTopLeft(accept).dy));

    final toggle = find.byKey(
      const ValueKey('work-map-offer-toggle-precio-visible'),
    );
    await tester.tap(toggle);
    await pumpJobs(tester);
    expect(find.text('Solicitud para ahora'), findsOneWidget);
    expect(price, findsOneWidget);
    expect(accept, findsOneWidget);
    expect(tester.getTopLeft(price).dy, lessThan(tester.getTopLeft(accept).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('varias ofertas: anterior y siguiente sin aceptar ni rechazar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    service.availableJobs = [
      offer,
      const MarketplaceAvailableJob(
        id: 'segundo-precio',
        serviceCode: 'passenger',
        finalPrice: 4300,
        currency: 'CUP',
        originText: 'A',
        destinationText: 'B',
      ),
    ];
    await open(tester);
    final pager = find.byKey(const ValueKey('work-map-offers-pager'));
    final previous = find.byKey(const ValueKey('work-map-offer-previous'));
    final next = find.byKey(const ValueKey('work-map-offer-next'));
    expect(pager, findsOneWidget);
    expect(find.text('1 de 2 viajes'), findsOneWidget);
    expect(tester.widget<TextButton>(previous).onPressed, isNull);
    expect(tester.widget<TextButton>(next).onPressed, isNotNull);

    await tester.tap(next);
    await pumpJobs(tester);
    expect(find.text('2 de 2 viajes'), findsOneWidget);
    expect(find.byKey(const ValueKey('work-map-offer-price-segundo-precio')), findsOneWidget);
    expect(find.byKey(const ValueKey('work-map-offer-accept-segundo-precio')), findsOneWidget);
    expect(tester.widget<TextButton>(next).onPressed, isNull);
    expect(tester.widget<TextButton>(previous).onPressed, isNotNull);

    // A swipe no longer changes or dismisses the current offer.
    await tester.drag(pager, const Offset(240, 0));
    await pumpJobs(tester);
    expect(find.text('2 de 2 viajes'), findsOneWidget);
    await tester.tap(previous);
    await pumpJobs(tester);
    expect(find.text('1 de 2 viajes'), findsOneWidget);
    expect(service.atomicAcceptCalls, 0);
    expect(service.legacyAcceptCalls, 0);
    expect(service.availableJobs.length, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('telefono pequeno: contacto visible y detalles plegables', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    service.active = [
      MarketplaceJob.fromMap({
        'job_id': offer.id,
        'status': 'en_route',
        'next_driver_action': 'mark_pickup',
        'origin_text': '97 Conuco, Diez de Octubre, La Habana',
        'destination_text': 'Cadiz, El Cerro, La Habana',
        'final_price': 2000,
        'currency': 'CUP',
      }),
    ];
    await open(tester);
    expect(
      find.byKey(const ValueKey('work-map-contact-customer')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('work-map-advance-job')), findsOneWidget);
    expect(find.text('Recogida'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('work-map-toggle-details')),
    );
    await tester.tap(find.byKey(const ValueKey('work-map-toggle-details')));
    await pumpJobs(tester);
    expect(find.byKey(const ValueKey('work-map-cancel-job')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('solicitud plegable conserva accion de aceptar', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await open(tester);
    expect(find.text('Aceptar e ir a buscar'), findsOneWidget);
    expect(find.byKey(const ValueKey('work-map-offer-navigation')), findsNothing);
    final toggle = find.byKey(ValueKey('work-map-offer-toggle-${offer.id}'));
    expect(toggle, findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await pumpJobs(tester);
    expect(find.text('Solicitud para ahora'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
