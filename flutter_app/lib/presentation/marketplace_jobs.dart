part of '../main.dart';

/// Only server-confirmed, current reservations belonging to this driver can
/// advertise the private agency feature. A null/failed read is not an offer.
@visibleForTesting
int marketplaceAgencyReservationCount(
  List<Map<String, dynamic>>? rows,
  String? driverId, {
  bool pendingOnly = true,
}) {
  if (rows == null || driverId == null || driverId.isEmpty) return 0;
  return rows.where((row) =>
      row['driver_id'] == driverId &&
      (row['status'] == 'pending' ||
          (!pendingOnly && row['status'] == 'accepted'))).length;
}

String marketplaceAcceptErrorMessage(Object error) {
  final code = error.toString().toUpperCase();
  if (code.contains('COMFORT_VEHICLE_NOT_APPROVED')) {
    return 'Este vehículo no está homologado para Auto Confort.';
  }
  if (code.contains('COMFORT_NOT_AVAILABLE')) {
    return 'Esta carrera Auto Confort ya no está disponible.';
  }
  if (code.contains('COMFORT_CLIENT_VERSION_REQUIRED')) {
    return 'Auto Confort requiere la versión web compatible.';
  }
  if (code.contains('MARKETPLACE_DEBT_PENDING')) {
    return 'Tienes una deuda de comisiones pendiente. Recarga la billetera de trabajo antes de aceptar otra carrera.';
  }
  if (code.contains('INSUFFICIENT_MARKETPLACE_WALLET_BALANCE')) {
    return 'Saldo insuficiente para aceptar este trabajo. Recarga tu billetera y vuelve a intentarlo.';
  }
  if (code.contains('INCOMPLETE') || code.contains('PROFILE_NOT_COMPLETE')) {
    return 'Completa tu perfil de conductor y los requisitos del vehículo para aceptar trabajos.';
  }
  return 'No se pudo aceptar el trabajo. Puede que ya no esté disponible. Comprueba tu conexión y vuelve a intentarlo.';
}

final ValueNotifier<bool> _marketplaceDriverWorking =
    ValueNotifier<bool>(false);

// El estado Trabajar controla el acceso rapido, sin otro interruptor.
bool marketplaceFloatingVisible({
  required bool isAndroid,
  required bool working,
}) => isAndroid && working;

bool marketplaceFloatingPermissionRequired({
  required bool isAndroid,
  required bool working,
  required bool canDraw,
}) => isAndroid && working && !canDraw;

Future<void> _syncMarketplaceFloatingShortcut() async {
  if (!AndroidFloatingButtonBridge.supported) return;

  final show = marketplaceFloatingVisible(
    isAndroid: AndroidFloatingButtonBridge.supported,
    working: _marketplaceDriverWorking.value,
  );

  final count = marketplaceJobPushPending.value
      ? max(1, _marketplaceAvailableJobCount.value)
      : _marketplaceAvailableJobCount.value;

  await AndroidFloatingButtonBridge.setVisible(
    visible: show,
    count: count,
    attention:
        marketplaceJobPushPending.value || _marketplaceJobsNeedAttention.value,
  );
}

final ValueNotifier<int> _marketplaceAvailableJobCount = ValueNotifier<int>(0);
final ValueNotifier<bool> _marketplaceJobsNeedAttention = ValueNotifier<bool>(
  false,
);
final ValueNotifier<bool> _marketplaceJobsVisible = ValueNotifier<bool>(false);
final ValueNotifier<bool> _marketplaceDriverProfileNeedsSetup =
    ValueNotifier<bool>(false);

typedef _MarketplaceDriverReminderState = ({
  String ownerId,
  MarketplaceDriverProfileReminder reminder,
});

final _marketplaceDriverProfileReminder =
    ValueNotifier<_MarketplaceDriverReminderState?>(null);
int _marketplaceDriverProfileReminderRevision = 0;

void _syncMarketplaceDriverProfileReminder(String userId, MarketplaceOnboarding data) {
  _syncDriverCommunityProfile(userId, data);
  final reminder = MarketplaceDriverProfileReminder.forProfile(data);
  _marketplaceDriverProfileReminder.value =
      reminder == null ? null : (ownerId: userId, reminder: reminder);
}

bool marketplaceDriverOnboardingNeedsSetup(MarketplaceOnboarding data) =>
    !data.driverSuspended &&
    data.driverStatus != 'suspended' &&
    (!data.driverProfileExists ||
        data.displayName?.trim().isNotEmpty != true ||
        !RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(data.phone?.trim() ?? '') ||
        data.driverPhotoAssetId?.trim().isNotEmpty != true ||
        !data.vehicles.any((vehicle) => vehicle.onboardingComplete));

bool _marketplaceJobStartsNow(MarketplaceAvailableJob job) =>
    job.scheduledFor?.isAfter(DateTime.now()) != true;

bool _marketplaceDriverNeedsSetup(MarketplaceOnboarding data) =>
    marketplaceDriverOnboardingNeedsSetup(data);

void _updateMarketplaceDriverProfileNeedsSetup(MarketplaceOnboarding? data) {
  _marketplaceDriverProfileNeedsSetup.value =
      data != null && _marketplaceDriverNeedsSetup(data);
}

void _setMarketplaceAvailableJobCount(int count) {
  marketplaceJobPushPending.value = false;
  final safeCount = count < 0 ? 0 : count;
  final previous = _marketplaceAvailableJobCount.value;

  _marketplaceAvailableJobCount.value = safeCount;

  if (safeCount == 0) {
    _marketplaceJobsNeedAttention.value = false;
    if (_marketplaceJobsVisible.value) {
      unawaited(AndroidFloatingButtonBridge.acknowledgeJobs());
    }
    return;
  }

  if (safeCount > previous && !_marketplaceJobsVisible.value) {
    _marketplaceJobsNeedAttention.value = true;
  }
}

void _acknowledgeMarketplaceJobs() {
  _marketplaceJobsNeedAttention.value = false;
  unawaited(AndroidFloatingButtonBridge.acknowledgeJobs());
}

void _setMarketplaceJobsVisible(bool visible) {
  _marketplaceJobsVisible.value = visible;
  if (visible) {
    _acknowledgeMarketplaceJobs();
  }
}

String _marketplaceJobServiceLabel(String? code, {bool isComfort = false}) {
  if (code == 'passenger' && isComfort) return 'Auto Confort';
  return switch (code) {
    'passenger' => 'Pasajeros',
    'cargo' => 'Carga',
    'courier' => 'Mensajería',
    'tourism' => 'Turismo',
    _ => code?.trim().isNotEmpty == true ? code! : 'Servicio',
  };
}

String _marketplaceJobDateLabel(DateTime? value) {
  if (value == null) return 'Ahora';
  return DateFormat('dd/MM/yyyy · HH:mm').format(value.toLocal());
}

String _marketplaceJobStatusLabel(String status) {
  return switch (status) {
    'accepted' => 'Aceptado',
    'en_route' => 'En camino',
    'pickup' => 'Llegada confirmada',
    'in_progress' => 'En curso',
    'completed' => 'Completado · pendiente de liquidación',
    'settled' => 'Liquidado',
    'cancelled_by_customer' => 'Cancelado por cliente',
    'cancelled_by_driver' => 'Cancelado por conductor',
    'incident' => 'Incidencia',
    _ => status,
  };
}

Color _marketplaceJobStatusColor(BuildContext context, String status) {
  return switch (status) {
    'accepted' => Colors.orange,
    'en_route' => Colors.orange,
    'pickup' => Colors.orange,
    'in_progress' => Colors.orange,
    'completed' => Colors.green,
    'settled' => Colors.green,
    'cancelled_by_customer' => kDanger,
    'cancelled_by_driver' => kDanger,
    'incident' => Colors.redAccent,
    _ => appMutedColor(context),
  };
}

IconData _marketplaceJobStatusIcon(String status) {
  return switch (status) {
    'accepted' => Icons.check_circle_outline_rounded,
    'en_route' => Icons.navigation_rounded,
    'pickup' => Icons.person_pin_circle_rounded,
    'in_progress' => Icons.route_rounded,
    'completed' => Icons.task_alt_rounded,
    'settled' => Icons.task_alt_rounded,
    'cancelled_by_customer' => Icons.cancel_outlined,
    'cancelled_by_driver' => Icons.cancel_outlined,
    'incident' => Icons.warning_amber_rounded,
    _ => Icons.work_outline_rounded,
  };
}

String _marketplaceJobStatusMessage(String status) {
  return switch (status) {
    'accepted' => 'Servicio aceptado · prepárate para salir',
    'en_route' => 'Vas camino al punto de recogida',
    'pickup' => 'Aviso enviado al cliente · confirma la recogida para iniciar',
    'in_progress' => 'Servicio en curso hacia el destino',
    'completed' => 'Servicio finalizado · pendiente de liquidación',
    'settled' => 'Servicio completado y liquidado',
    'cancelled_by_customer' => 'El cliente canceló este servicio',
    'cancelled_by_driver' => 'El conductor canceló este servicio',
    'incident' => 'Hay una incidencia abierta en este servicio',
    _ => 'Estado actual del servicio',
  };
}

int _marketplaceJobProgressIndex(String status) {
  // Visual progress uses two milestones; legacy backend states remain valid.
  return switch (status) {
    'accepted' => -1,
    'en_route' => 0,
    'pickup' => 0,
    'in_progress' => 0,
    'completed' => 1,
    'settled' => 1,
    _ => -1,
  };
}

String _marketplaceJobBillingLabel(MarketplaceJob job) {
  switch (job.billingMode) {
    case MarketplaceBillingMode.trialFree:
      return 'Promoción inicial · sin comisión';
    case MarketplaceBillingMode.platformFree:
      return 'Plataforma sin comisiones · 0 CUP';
    case MarketplaceBillingMode.walletCommission:
      final commission = job.commissionAmountSnapshot;
      if (commission == null) return 'Comisión por billetera';
      return 'Comisión: ${_marketplaceMoneyLabel(commission, job.currency)}';
    case MarketplaceBillingMode.unknown:
      return 'Facturación pendiente';
  }
}

String? _marketplaceJobActionLabel(String? action) {
  return switch (action) {
    'start_en_route' => 'Tocar claxon',
    'mark_pickup' => 'Tocar claxon',
    'start_service' => 'Iniciar servicio',
    'complete_service' => 'Completar servicio',
    _ => null,
  };
}

bool _marketplaceJobCanFinish(MarketplaceJob job) =>
    job.status == 'in_progress';

bool _marketplaceJobCanStartService(MarketplaceJob job) =>
    job.status == 'pickup';

String? _marketplaceJobPrimaryAction(MarketplaceJob job) {
  if (_marketplaceJobCanFinish(job)) return 'finish_service';
  if (_marketplaceJobCanStartService(job)) return 'start_service';
  if ((job.status == 'accepted' && job.nextAction == 'start_en_route') ||
      (job.status == 'en_route' && job.nextAction == 'mark_pickup')) {
    return 'mark_pickup';
  }
  return null;
}

String? _marketplaceJobPrimaryLabel(MarketplaceJob job) =>
    switch (_marketplaceJobPrimaryAction(job)) {
      'finish_service' => 'Finalizar carrera',
      'start_service' => 'Iniciar servicio',
      'mark_pickup' => 'Tocar claxon',
      _ => null,
    };

bool _marketplaceJobCanDriverCancel(MarketplaceJob job) {
  return job.status == 'accepted' ||
      job.status == 'en_route' ||
      job.status == 'pickup';
}

class MarketplaceJobsScreen extends StatefulWidget {
  const MarketplaceJobsScreen({
    required this.store,
    this.service,
    this.isVisible = true,
    this.companyPreviewMapLoader,
    super.key,
  });

  final RecordStore store;
  final MarketplaceService? service;
  final bool isVisible;
  final Future<CompanyPreviewMapData> Function()? companyPreviewMapLoader;

  @override
  State<MarketplaceJobsScreen> createState() => _MarketplaceJobsScreenState();
}

class _MarketplaceJobsScreenState extends State<MarketplaceJobsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final MarketplaceService _service;
  late final TabController _tabController;
  int _workPanelIndex = -1;
  bool _workDrawerOpen = false;
  String? _debtNoticeCheckedUserId;
  String? _debtNoticeLoadingUserId;
  bool _workDrawerIdentityVerified = false;
  String? _workDrawerVerificationUserId;
  int _workDrawerVerificationRevision = 0;
  bool _workRideDetailsExpanded = false;
  MarketplaceMapVisualConfiguration? _workMapVisual;
  LatLng? _workMapPosition;
  double _workMapZoom = 13.5;
  bool _workMapFallback = false;
  bool _workMapLoading = false;
  int _workMapFailures = 0;
  Timer? _workMapRetryTimer;

  void _scheduleWorkMapRetry() {
    if (!mounted || !widget.isVisible ||
        _operationalLifecycleState != AppLifecycleState.resumed ||
        _workMapRetryTimer?.isActive == true) {
      return;
    }
    const delays = [5, 15, 30, 60];
    final delay = delays[min(_workMapFailures, delays.length - 1)];
    _workMapFailures++;
    _workMapRetryTimer = Timer(Duration(seconds: delay), () {
      _workMapRetryTimer = null;
      if (mounted && widget.isVisible &&
          _operationalLifecycleState == AppLifecycleState.resumed) {
        unawaited(_prepareWorkMap());
      }
    });
  }

  MarketplaceOnboarding? _onboarding;
  String? _workOnboardingUserId;
  String? _workDriverPhotoKey;
  Future<Uint8List>? _workDriverPhotoRequest;
  String? _selectedVehicleId;
  List<MarketplaceAvailableJob> _available = const [];
  bool _offersPending = false;
  Timer? _pendingOfferExpiry;
  int _offerEpoch = 0;

  // Memory only. Never reuse an offer for another account, shift or vehicle.
  void _forgetOffers() {
    _offerEpoch++;
    _pendingOfferExpiry?.cancel();
    _pendingOfferExpiry = null;
    _offersPending = false;
    _available = const [];
  }

  bool get _sameWorkingDriver {
    final vehicle = _vehicleById(_selectedVehicleId);
    return widget.store.user?.id != null &&
        widget.store.user?.id == _workOnboardingUserId &&
        _vehicleReadyForWork(vehicle) &&
        vehicle?.isAvailable == true && vehicle?.acceptingJobs == true &&
        _active.isEmpty && !_hasBlockingScheduledJobs;
  }

  void _offersUnavailable(Object cause, String message) {
    final denied = cause is AuthException ||
        cause is PostgrestException &&
            const {'42501', 'PGRST301', 'PGRST302', 'PGRST303'}.contains(cause.code);
    setState(() {
      _error = message;
      if (denied || !_sameWorkingDriver || _available.isEmpty) {
        _forgetOffers();
        return;
      }
      _offersPending = true;
      // Do not extend the deadline on every failed poll.
      _pendingOfferExpiry ??= Timer(const Duration(minutes: 2), () {
        if (!mounted || !_offersPending) return;
        setState(_forgetOffers);
        _setMarketplaceAvailableJobCount(0);
      });
    });
    _setMarketplaceAvailableJobCount(_available.length);
  }

  bool _supportsAvailableOffer(MarketplaceAvailableJob job) =>
      !job.hasCommercialTier ||
      (_service.supportsComfortOffers && job.isComfort &&
          _marketplaceJobStartsNow(job));

  bool _offerCurrent(MarketplaceAvailableJob job) =>
      !_offersPending && _sameWorkingDriver && _workAccess != null &&
      _available.contains(job) && _supportsAvailableOffer(job) && _scopeErrors['active'] == null &&
      _scopeErrors['scheduled'] == null;

  List<MarketplaceJob> _active = const [];
  List<MarketplaceJob> _scheduled = const [];
  List<MarketplaceJob> _history = const [];
  bool _historyHasMore = false;
  bool _loadingMoreHistory = false;
  String? _historyMoreError;
  List<MarketplaceDriverRatingEntry> _ratings = const [];
  MarketplaceDriverRatingSummary? _ratingSummary;
  bool _loadingRatings = false;
  bool _ratingsLoaded = false;
  String? _ratingsError;

  final Set<String> _loadingScopes = <String>{};
  final Map<String, String> _scopeErrors = <String, String>{};

  bool _loading = true;
  bool _signingInFromJobs = false;
  String? _jobsSignInError;
  String? _error;
  String? _incomeError;
  String? _acceptingJobId;
  String? _busyJobId;
  bool _updatingAvailability = false;
  bool _requestingFloatingPermission = false;
  bool _webAlertVerified = false;
  MarketplaceWorkAccess? _workAccess;

  Timer? _operationalLocationTimer;
  String? _companyTrackingExecutionId, _companyTrackingActor, _companyTrackingVehicle;
  bool _companyTrackingManual=false;
  OwnFleetApi? _companyTrackingOwnApi;
  final ValueNotifier<String?> _companyTrackingShared=ValueNotifier(null);
  Position? _companyTrackingLastPosition;
  DateTime? _companyTrackingSentAt;
  Timer? _presenceHeartbeatTimer;
  Timer? _availableRecoveryTimer;
  String? _recoveredOffersOwnerId;
  final Set<String> _recoveredOfferIds = <String>{};
  bool _presenceHeartbeatInFlight = false;
  DateTime? _lastOperationalRecoverySync;
  StreamSubscription<Position>? _activeOperationalLocationSubscription;
  bool? _operationalLocationStreamActiveService;
  bool _operationalLocationStreamStarting = false;
  int _operationalLocationStreamGeneration = 0;
  bool _activeOperationalLocationPublishInFlight = false;
  bool _operationalLocationInFlight = false;
  late final MarketplaceOperationalGpsIo _operationalGpsIo;
  AppLifecycleState _operationalLifecycleState = AppLifecycleState.resumed;
  Position? _lastOperationalPosition;
  DateTime? _lastOperationalSentAt;
  DateTime? _lastArrivalStateSyncAt;
  MarketplaceGpsIssue? _operationalGpsIssue;
  Timer? _operationalGpsReadinessTimer;
  Timer? _operationalGpsRecoveryWatchdog;
  DateTime? _lastOperationalRecoveryAttemptAt;

  final Map<String, String> _acceptKeys = {};
  final Map<String, String> _operationKeys = {};
  final Set<String> _autoEnRouteInFlight = <String>{};
  final Set<String> _ratedHistoryJobs = {};
  final Map<String, MarketplaceCustomerContact> _contacts = {};
  final Map<String, MarketplaceJobCancellationDetail> _cancellationDetails = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(_onMarketplaceTabChanged);
    _service = widget.service ?? MarketplaceService(Supabase.instance.client);
    _operationalGpsIo = MarketplaceOperationalGpsIo(
      sender: (payload) => _service.updateDriverOperationalLocation(
        vehicleId: payload.vehicleId,
        latitude: payload.latitude,
        longitude: payload.longitude,
        accuracyM: payload.accuracyM,
        headingDegrees: payload.headingDegrees,
        speedMps: payload.speedMps,
        capturedAt: payload.capturedAt,
      ).timeout(const Duration(seconds: 15)),
    );
    if (widget.isVisible) unawaited(_prepareWorkMap());
    // Reutiliza el supervisor para vigilar el servicio sin sondeo de red.
    _operationalGpsRecoveryWatchdog = Timer.periodic(
      const Duration(seconds: 45),
      (_) => _checkOperationalGps(),
    );
    _operationalLifecycleState =
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    marketplaceJobRefreshRequests.addListener(_refreshAvailability);
    _scheduledAssignmentPushId.addListener(_refreshPrivateReservationAccess);
    if (marketplaceOpenScheduledOffersBuildEnabled) {
      marketplaceOpenScheduledRefreshRequests.addListener(_refreshOpenScheduledOffersSignal);
      _openScheduledOfferPushId.addListener(_refreshOpenScheduledOffersSignal);
      _openScheduledPoll = Timer.periodic(const Duration(seconds: 60), (_) {
        if (mounted && widget.isVisible &&
            _operationalLifecycleState == AppLifecycleState.resumed) {
          unawaited(_refreshOpenScheduledOffers());
        }
      });
    }
    _presenceHeartbeatTimer = motionConfig.periodic('presence_heartbeat_seconds', (_) {
      unawaited(_sendPresenceHeartbeat());
    });
    // Recover published offers in foreground if FCM was missed on Web or Android.
    if (kIsWeb || _androidOperationalLocation) {
      _availableRecoveryTimer = motionConfig.periodic(
        'offer_recovery_seconds',
        (_) => _recoverAvailableWhileWorking(),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _refreshPrivateReservationAccess();
        unawaited(_refreshOpenScheduledOffers());
        unawaited(_load());
      }
    });
  }

  @override
  void didUpdateWidget(covariant MarketplaceJobsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!oldWidget.isVisible && widget.isVisible) {
      _refreshPrivateReservationAccess();
      unawaited(_refreshOpenScheduledOffers());
      if (_workMapVisual == null) unawaited(_prepareWorkMap());
      unawaited(_load(refreshHistory: false));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_showDebtNoticeOnEntry());
      });
      _syncOperationalLocationSampling(
        immediate: true,
        requestPermission: true,
      );
    }
  }

  @override
  void dispose() {
    final tracking=_companyTrackingExecutionId;
    if(tracking!=null)unawaited(_stopCompanyTrackingRemote(tracking,_companyTrackingManual,_companyTrackingVehicle,_companyTrackingOwnApi).catchError((_)=>false));
    _companyTrackingExecutionId=null;_companyTrackingActor=null;
    _companyTrackingShared.dispose();
    _stopOperationalLocationSampling();
    _operationalGpsReadinessTimer?.cancel();
    _operationalGpsRecoveryWatchdog?.cancel();
    _presenceHeartbeatTimer?.cancel();
    _availableRecoveryTimer?.cancel();
    _pendingOfferExpiry?.cancel();
    _workMapRetryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    marketplaceJobRefreshRequests.removeListener(_refreshAvailability);
    _scheduledAssignmentPushId.removeListener(_refreshPrivateReservationAccess);
    marketplaceOpenScheduledRefreshRequests.removeListener(_refreshOpenScheduledOffersSignal);
    _openScheduledOfferPushId.removeListener(_refreshOpenScheduledOffersSignal);
    _openScheduledPoll?.cancel();
    _tabController.removeListener(_onMarketplaceTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onMarketplaceTabChanged() {
    if (_tabController.index == 3 && !_tabController.indexIsChanging) {
      unawaited(_loadRatings(force: true));
    }
  }

  Future<void> _loadRatings({bool force = false}) async {
    if (_loadingRatings || (_ratingsLoaded && !force)) return;

    if (mounted) {
      setState(() {
        _loadingRatings = true;
        _ratingsError = null;
      });
    }

    try {
      final ratings = await _service.ratings();
      final summary = await _service.ratingSummary();

      if (!mounted) return;

      setState(() {
        _ratings = ratings;
        _ratingSummary = summary;
        _ratingsLoaded = true;
        _ratingsError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _ratingsError =
            'No pudimos cargar tus evaluaciones. Inténtalo nuevamente.';
      });
    } finally {
      if (mounted) {
        setState(() => _loadingRatings = false);
      }
    }
  }

  // Real server contact is independent of GPS and never reopens a closed shift.
  Future<void> _sendPresenceHeartbeat() async {
    final vehicleId = _selectedVehicleId;
    final userId = widget.store.user?.id;
    final vehicle = _vehicleById(vehicleId);
    if (!mounted ||
        _operationalLifecycleState != AppLifecycleState.resumed ||
        _presenceHeartbeatInFlight || _updatingAvailability ||
        vehicleId == null || userId == null ||
        _workOnboardingUserId != userId ||
        !_vehicleReadyForWork(vehicle) || vehicle?.acceptingJobs != true) {
      return;
    }
    _presenceHeartbeatInFlight = true;
    try {
      final working = await _service.sendDriverPresenceHeartbeat(vehicleId: vehicleId)
          .timeout(const Duration(seconds: 12));
      if (!mounted || widget.store.user?.id != userId ||
          _selectedVehicleId != vehicleId || _updatingAvailability) {
        return;
      }
      if (!working) {
        // Reload authoritative state rather than writing accepting_jobs=true.
        await _load();
      } else if (_awaitingGpsShiftConfirmation) {
        _confirmGpsShift();
        _syncOperationalLocationSampling(immediate: true);
      }
    } catch (_) {
      // Offline or older backend: preserve local state; retry on next contact.
    } finally {
      _presenceHeartbeatInFlight = false;
    }
  }

  void _refreshAvailability() {
    if (marketplaceJobPushPending.value) {
      if (!_marketplaceJobsVisible.value) {
        _marketplaceJobsNeedAttention.value = true;
      }
      if (mounted && (_workPanelIndex != -1 || _workDrawerOpen)) {
        setState(() {
          _workPanelIndex = -1;
          _workDrawerOpen = false;
        });
      }
    }
    unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _operationalLifecycleState = state;

    if (state == AppLifecycleState.resumed) {
      if (_requestingFloatingPermission) {
        _requestingFloatingPermission = false;
        unawaited(_completeFloatingPermissionRequest());
      } else {
        unawaited(_syncMarketplaceFloatingShortcut());
      }
    }

    if (state == AppLifecycleState.resumed) {
      if (!_privateReservationScreenOpen) unawaited(_reloadPrivateAgenda());
      unawaited(_refreshOpenScheduledOffers());
      if (widget.isVisible && _workMapVisual == null) unawaited(_prepareWorkMap());
      _refreshAvailability();
      unawaited(_sendPresenceHeartbeat());
      _recoverStalledOperationalGpsForeground();
      _syncOperationalLocationSampling(
        immediate: true,
        requestPermission: widget.isVisible,
      );
    } else if (_operationalActiveJob() == null &&
        !_availableForegroundLocationRunning) {
      // En navegador (o sin servicio GPS iniciado) no simular presencia.
      _stopOperationalLocationSampling();
    } else {
      // Si Android ya inicio el servicio visible, seguir en segundo plano.
      _operationalLocationTimer?.cancel();
      _operationalLocationTimer = null;
    }
  }

  // The wallet tab is recreated after activation so its totals are current.
  int _managementRevision = 0;

  void _onManagementChanged() {
    if (!mounted) return;
    setState(() => _managementRevision++);
    unawaited(_load());
  }

  // Aviso informativo una sola vez por sesión y conductor, sin tocar GPS,
  // ofertas, billeteras ni el bloqueo de deuda del servidor.
  Future<void> _showDebtNoticeOnEntry() async {
    final userId = widget.store.user?.id;
    if (!mounted || !widget.isVisible || userId == null ||
        _workOnboardingUserId != userId || _workPanelIndex != -1 ||
        _workDrawerOpen || _active.isNotEmpty ||
        _debtNoticeCheckedUserId == userId ||
        _debtNoticeLoadingUserId == userId) {
      return;
    }
    _debtNoticeLoadingUserId = userId;
    try {
      final debt = await _service.walletDebtCup();
      if (!mounted || widget.store.user?.id != userId ||
          !widget.isVisible || _workPanelIndex != -1 ||
          _workDrawerOpen || _active.isNotEmpty) {
        return;
      }
      if (!debt.isFinite || debt < 0) return;
      _debtNoticeCheckedUserId = userId;
      if (debt == 0) return;

      final openWallet = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          key: const ValueKey('marketplace-startup-debt-alert'),
          title: const Text('Tienes una deuda pendiente'),
          content: Text(
            'Debes ${_marketplaceMoneyLabel(debt, 'CUP')} de comisiones. '
            'Recarga tu billetera de trabajo para saldarla antes de aceptar '
            'otra carrera. Después necesitarás saldo para la próxima comisión.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Entendido'),
            ),
            FilledButton.icon(
              key: const ValueKey('marketplace-startup-debt-topup'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              icon: const Icon(Icons.add_card),
              label: const Text('Recargar ahora'),
            ),
          ],
        ),
      );
      if (openWallet == true && mounted &&
          widget.store.user?.id == userId) {
        _openWorkPanel(4);
      }
    } catch (_) {
      // Un fallo de red no debe ocultar el mapa ni interrumpir el trabajo.
    } finally {
      if (_debtNoticeLoadingUserId == userId) {
        _debtNoticeLoadingUserId = null;
      }
    }
  }

  MarketplaceVehicle? _vehicleById(String? id) {
    if (id == null) return null;

    for (final vehicle in _onboarding?.vehicles ?? const []) {
      if (vehicle.id == id) return vehicle;
    }

    return null;
  }

  bool _vehicleReadyForWork(MarketplaceVehicle? vehicle) {
    final access = _workAccess;

    return vehicle != null &&
        access != null &&
        access.onboardingComplete &&
        access.driverActive &&
        access.suiteActive &&
        vehicle.isActive &&
        vehicle.marketplaceStatus == 'active';
  }

  MarketplaceJob? _operationalActiveJob() {
    for (final job in _active) {
      if (MarketplaceOperationalLocationPolicy.isActiveServiceStatus(
        job.status,
      )) {
        return job;
      }
    }
    return null;
  }

  Map<String, int> _operationalMotionSnapshot() {
    final job = _operationalActiveJob();
    final owner = widget.store.user?.id;
    if (job != null && owner != null) {
      return activeMotionPin.forJob(owner, job.id);
    }
    return motionConfig.snapshot();
  }

  MarketplaceVehicle? _operationalLocationVehicle() {
    final activeJob = _operationalActiveJob();

    if (activeJob?.vehicleId != null) {
      final jobVehicle = _vehicleById(activeJob!.vehicleId);
      if (jobVehicle != null) return jobVehicle;
    }

    return _vehicleById(_selectedVehicleId);
  }

  bool get _androidOperationalLocation =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _availableForegroundLocationRunning =>
      _androidOperationalLocation &&
      _activeOperationalLocationSubscription != null &&
      _operationalLocationStreamActiveService == false;

  bool _awaitingGpsShiftConfirmation = false;

  void _confirmGpsShift() {
    if (!_awaitingGpsShiftConfirmation) return;
    _awaitingGpsShiftConfirmation = false;
    _resetGpsRejections();
  }

  int _gpsRejections = 0;
  DateTime? _gpsRetryAt;

  void _resetGpsRejections() {
    _gpsRejections = 0;
    _gpsRetryAt = null;
  }

  bool get _gpsDeliveryPaused =>
      _gpsRetryAt?.isAfter(DateTime.now().toUtc()) ?? false;

  void _gpsDeliveryFailed(Object error) {
    final issue = marketplaceGpsDeliveryIssue(error);
    _setOperationalGpsIssue(issue);
    if (marketplaceStopIdleGpsAfterRejection(
      issue: issue,
      idleServiceRunning: _availableForegroundLocationRunning,
      background: _operationalLifecycleState != AppLifecycleState.resumed,
      activeRide: _operationalActiveJob() != null,
      changingAvailability: _updatingAvailability,
    )) {
      // Stop collecting after a server-side rest. A return to the foreground
      // must first confirm work through the existing heartbeat or onboarding.
      _awaitingGpsShiftConfirmation = true;
      _stopOperationalLocationSampling();
      return;
    }
    final delay = marketplaceGpsRejectionDelay(issue, _gpsRejections);
    if (delay == Duration.zero) return;
    _gpsRetryAt = DateTime.now().toUtc().add(delay);
    _gpsRejections = min(_gpsRejections + 1, 4);
    if (issue == MarketplaceGpsIssue.shiftRejected &&
        !_updatingAvailability && _loadRequest == null &&
        _operationalLifecycleState == AppLifecycleState.resumed) {
      // Consultar la jornada sin reactivarla ni modificar un servicio.
      unawaited(_load(refreshHistory: false));
    }
  }

  bool _canPublishCompanyTracking() => kIsWeb && mounted && _companyTrackingExecutionId!=null &&
      _companyTrackingActor!=null && widget.store.user?.id==_companyTrackingActor &&
      _companyOfferScreenOpen && _operationalLifecycleState==AppLifecycleState.resumed &&
      _operationalActiveJob()==null && (!_companyTrackingManual || (_selectedVehicleId==_companyTrackingVehicle && _vehicleById(_companyTrackingVehicle)?.acceptingJobs==false));
  bool _canPublishOperationalLocation() {
    if(_companyTrackingExecutionId!=null)return _canPublishCompanyTracking();
    if (widget.store.user == null ||
        widget.store.user?.id != _workOnboardingUserId) {
      return false;
    }

    final onboarding = _onboarding;
    final vehicle = _operationalLocationVehicle();
    final activeJob = _operationalActiveJob();

    if (_awaitingGpsShiftConfirmation && activeJob == null) return false;
    if (_operationalLifecycleState != AppLifecycleState.resumed &&
        activeJob == null &&
        !_availableForegroundLocationRunning) {
      return false;
    }

    if (onboarding == null ||
        vehicle == null ||
        !onboarding.driverProfileExists ||
        onboarding.driverStatus != 'active' ||
        onboarding.driverSuspended ||
        !vehicle.isActive ||
        vehicle.marketplaceStatus != 'active') {
      return false;
    }

    return vehicle.acceptingJobs || activeJob != null;
  }

  void _setOperationalGpsIssue(MarketplaceGpsIssue issue) {
    if (!mounted || _operationalGpsIssue == issue) return;
    setState(() => _operationalGpsIssue = issue);
  }

  void _markOperationalGpsPublished(Position position, DateTime nowUtc) {
    if (!mounted) return;
    final needsRefresh = marketplaceGpsNeedsAttention(
      locationExpected: true,
      lastConfirmedAt: _lastOperationalSentAt,
      nowUtc: nowUtc,
      hasFailure: _operationalGpsIssue != null,
      activeService: _operationalActiveJob() != null,
    );
    _resetGpsRejections();
    _lastOperationalPosition = position;
    _lastOperationalSentAt = nowUtc;
    _lastOperationalRecoveryAttemptAt = null;
    _lastBackgroundRead = null;
    _operationalGpsIssue = null;
    _operationalGpsReadinessTimer?.cancel();
    // Si cesan los envíos, advertir aunque el stream siga abierto.
    _operationalGpsReadinessTimer = Timer(
      _operationalActiveJob() != null
          ? const Duration(seconds: 76)
          : const Duration(minutes: 5, seconds: 1),
      () {
        if (mounted && _canPublishOperationalLocation()) setState(() {});
      },
    );
    if (needsRefresh) setState(() {});
  }

  DateTime? _gpsExpectedSince;
  DateTime? _lastBackgroundRead;
  bool _powerSaving = false;
  bool _backgroundReadBusy = false;

  void _resetGpsWindow() {
    _awaitingGpsShiftConfirmation = false;
    _gpsExpectedSince = null;
    _lastBackgroundRead = null;
    _lastOperationalRecoveryAttemptAt = null;
    _lastOperationalSentAt = null;
    _lastOperationalPosition = null;
    _operationalGpsIssue = null;
    _operationalGpsReadinessTimer?.cancel();
    _powerSaving = false;
  }

  Future<void> _checkGpsPowerSaving() async {
    if (!_androidOperationalLocation ||
        _operationalLifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final owner = widget.store.user?.id;
    final vehicleId = _operationalLocationVehicle()?.id;
    try {
      final status = await AndroidDriverAlertBridge.inspect()
          .timeout(const Duration(seconds: 5));
      if (!mounted || widget.store.user?.id != owner ||
          _operationalLocationVehicle()?.id != vehicleId ||
          !_canPublishOperationalLocation()) {
        return;
      }
      setState(() => _powerSaving = status?.batterySaver == true);
    } catch (_) {
      // El diagnóstico de batería es opcional y no bloquea una lectura.
    }
  }

  void _checkOperationalGps() {
    if (!mounted || _updatingAvailability || _gpsDeliveryPaused ||
        !_canPublishOperationalLocation()) {
      return;
    }
    if (_operationalLifecycleState == AppLifecycleState.resumed) {
      _recoverStalledOperationalGpsForeground();
      return;
    }
    // Do not start a service from background or synthesize a heartbeat.
    if (!_androidOperationalLocation || _backgroundReadBusy ||
        _activeOperationalLocationPublishInFlight ||
        _operationalLocationStreamStarting || _operationalLocationInFlight) {
      return;
    }
    final ride = _operationalActiveJob() != null;
    final now = DateTime.now().toUtc();
    if (!marketplaceBackgroundReadDue(
      serviceRunning: _activeOperationalLocationSubscription != null &&
          _operationalLocationStreamActiveService == ride,
      blocked: _operationalGpsIssue == MarketplaceGpsIssue.permissionDenied ||
          _operationalGpsIssue == MarketplaceGpsIssue.permissionDeniedForever ||
          _operationalGpsIssue == MarketplaceGpsIssue.locationDisabled ||
          _operationalGpsIssue == MarketplaceGpsIssue.shiftRejected,
      confirmedOrStarted: _lastOperationalSentAt ?? _gpsExpectedSince,
      attempted: _lastBackgroundRead,
      now: now,
      activeRide: ride,
    )) {
      return;
    }
    _lastBackgroundRead = now;
    unawaited(_readFromRunningService(ride));
  }

  Future<void> _readFromRunningService(bool ride) async {
    final generation = _operationalLocationStreamGeneration;
    final owner = widget.store.user?.id;
    final vehicleId = _operationalLocationVehicle()?.id;
    final before = _lastOperationalSentAt;
    bool current() => mounted && generation == _operationalLocationStreamGeneration &&
        _activeOperationalLocationSubscription != null &&
        _operationalLocationStreamActiveService == ride &&
        _lastOperationalSentAt == before && owner != null &&
        widget.store.user?.id == owner && vehicleId != null &&
        _operationalLocationVehicle()?.id == vehicleId &&
        !_updatingAvailability && _canPublishOperationalLocation();
    _backgroundReadBusy = true;
    try {
      final issue = await _operationalGpsIo.checkAccess(requestPermission: false)
          .timeout(const Duration(seconds: 6));
      if (!current()) return;
      if (issue != null) {
        _setOperationalGpsIssue(issue);
        return;
      }
      final position = await _operationalGpsIo.readPosition(
        activeService: ride, isWeb: false, allowCache: false,
      ).timeout(const Duration(seconds: 12));
      if (!current()) return;
      await _publishStreamingOperationalPosition(position, activeService: ride);
    } catch (_) {
      if (current()) _setOperationalGpsIssue(MarketplaceGpsIssue.deliveryFailed);
    } finally {
      _backgroundReadBusy = false;
    }
  }

  void _recoverStalledOperationalGpsForeground() {
    if ((!_androidOperationalLocation && !kIsWeb) || _gpsDeliveryPaused ||
        _operationalLocationStreamStarting ||
        _activeOperationalLocationPublishInFlight ||
        _operationalLocationInFlight ||
        !_canPublishOperationalLocation()) {
      return;
    }
    final issue = _operationalGpsIssue;
    final now = DateTime.now().toUtc();
    if (!marketplaceGpsForegroundRecoveryDue(
      foreground: _operationalLifecycleState == AppLifecycleState.resumed,
      locationExpected: true,
      activeService: _operationalActiveJob() != null,
      permissionOrSensorBlocked: issue == MarketplaceGpsIssue.locationDisabled ||
          issue == MarketplaceGpsIssue.permissionDenied ||
          issue == MarketplaceGpsIssue.permissionDeniedForever,
      lastConfirmedAt: _lastOperationalSentAt ?? _gpsExpectedSince,
      lastAttemptAt: _lastOperationalRecoveryAttemptAt,
      nowUtc: now,
    )) {
      return;
    }
    _lastOperationalRecoveryAttemptAt = now;
    if (mounted) setState(() {});
    unawaited(_checkGpsPowerSaving());
    // No reiniciar el servicio desde el segundo plano: Android 12+ lo bloquea.
    // Conservamos ultima posicion y no publicamos coordenadas sinteticas.
    _stopOperationalLocationSampling();
    _syncOperationalLocationSampling(immediate: true);
  }

  void _openOperationalGpsHelp() {
    if (_androidOperationalLocation &&
        _operationalGpsIssue == MarketplaceGpsIssue.permissionDeniedForever) {
      unawaited(Geolocator.openAppSettings());
      return;
    }
    if (_androidOperationalLocation &&
        _operationalGpsIssue == MarketplaceGpsIssue.locationDisabled) {
      unawaited(Geolocator.openLocationSettings());
      return;
    }
    _retryOperationalGpsCheck();
  }

  void _retryOperationalGpsCheck() {
    _resetGpsRejections();
    if (_operationalGpsIssue == MarketplaceGpsIssue.shiftRejected) {
      unawaited(_load(refreshHistory: false));
      return;
    }
    // Android necesita reiniciar su stream; Web usa una lectura inmediata.
    if (_androidOperationalLocation) _stopOperationalLocationSampling();
    _syncOperationalLocationSampling(immediate: true, requestPermission: true);
  }

  void _stopOperationalLocationSampling() {
    // Invalida arranques asincronos al descansar, cerrar sesion o cambiar modo.
    _operationalLocationStreamGeneration++;
    _operationalLocationTimer?.cancel();
    _operationalLocationTimer = null;
    _activeOperationalLocationSubscription?.cancel();
    _activeOperationalLocationSubscription = null;
    _operationalLocationStreamActiveService = null;
  }

  Future<void> _publishStreamingOperationalPosition(
    Position position, {
    required bool activeService,
  }) async {
    final currentActiveService = _operationalActiveJob() != null;
    if (_companyTrackingExecutionId!=null || _activeOperationalLocationPublishInFlight ||
        _gpsDeliveryPaused ||
        !_canPublishOperationalLocation() ||
        currentActiveService != activeService ||
        _operationalLocationStreamActiveService != activeService) {
      return;
    }

    final vehicle = _operationalLocationVehicle();
    if (vehicle == null) return;

    if (!_operationalGpsIo.validCoordinates(position)) return;
    final latitude = position.latitude;
    final longitude = position.longitude;
    final ownerId = widget.store.user?.id;
    final generation = _operationalLocationStreamGeneration;

    _activeOperationalLocationPublishInFlight = true;
    try {
      final nowUtc = DateTime.now().toUtc();
      if (!MarketplaceOperationalLocationPolicy.isFreshStreamFix(
        capturedAt: position.timestamp,
        nowUtc: nowUtc,
        activeService: activeService,
      )) {
        return;
      }
      if (_operationalGpsIo.shouldPublish(
        position: position,
        lastPosition: _lastOperationalPosition,
        lastSentAt: _lastOperationalSentAt,
        nowUtc: nowUtc,
        activeService: activeService,
        motion: _operationalMotionSnapshot(),
      )) {
        await _operationalGpsIo.publishPosition(
          vehicleId: vehicle.id,
          position: position,
        );
        if (!mounted || widget.store.user?.id != ownerId ||
            generation != _operationalLocationStreamGeneration ||
            _operationalLocationVehicle()?.id != vehicle.id ||
            !_canPublishOperationalLocation()) {
          return;
        }
        _markOperationalGpsPublished(position, nowUtc);

        final approaching = _active.where((job) =>
          job.status == 'en_route' &&
          job.vehicleId == vehicle.id &&
          job.originLat != null &&
          job.originLon != null).toList();

        if (activeService &&
            approaching.isNotEmpty &&
            position.accuracy <= 35 &&
            Geolocator.distanceBetween(
              latitude, longitude,
              approaching.first.originLat!,
              approaching.first.originLon!,
            ) <= 140 &&
            (_lastArrivalStateSyncAt == null ||
             nowUtc.difference(_lastArrivalStateSyncAt!) >=
               const Duration(seconds: 20))) {
          _lastArrivalStateSyncAt = nowUtc;
          unawaited(_refreshAfterJobMutation().catchError((_) {}));
        }
      }
    } catch (error) {
      if (mounted && widget.store.user?.id == ownerId &&
          generation == _operationalLocationStreamGeneration &&
          _operationalLocationVehicle()?.id == vehicle.id) {
        _gpsDeliveryFailed(error);
      }
      // Sin cobertura no se inventa ubicacion; reintentar con la siguiente muestra.
    } finally {
      _activeOperationalLocationPublishInFlight = false;
    }
  }

  // Reintentar solo con actividad visible: Android impide iniciar ciertos
  // servicios de ubicacion desde segundo plano. No usar sondeos constantes.
  void _scheduleOperationalLocationStreamRetry({required bool activeService}) {
    if (!mounted ||
        _operationalLifecycleState != AppLifecycleState.resumed ||
        !_canPublishOperationalLocation()) {
      return;
    }
    _operationalLocationTimer?.cancel();
    _operationalLocationTimer = Timer(
      MarketplaceOperationalLocationPolicy.failureRetryDelay(
        activeService: activeService,
      ),
      () {
        _operationalLocationTimer = null;
        if (mounted &&
            _operationalLifecycleState == AppLifecycleState.resumed &&
            _canPublishOperationalLocation()) {
          _syncOperationalLocationSampling();
        }
      },
    );
  }

  Future<void> _ensureOperationalLocationStream({
    bool requestPermission = false,
  }) async {
    if (_operationalLocationStreamStarting ||
        !_canPublishOperationalLocation()) {
      return;
    }

    final activeService = _operationalActiveJob() != null;
    if (!MarketplaceOperationalLocationPolicy.usesContinuousStream(
      isAndroid: _androidOperationalLocation,
      activeService: activeService,
    )) {
      return;
    }

    if (_activeOperationalLocationSubscription != null &&
        _operationalLocationStreamActiveService == activeService) {
      return;
    }

    // Android 12+ exige iniciar el FGS de ubicacion con actividad visible.
    if (_operationalLifecycleState != AppLifecycleState.resumed) return;

    if (_activeOperationalLocationSubscription != null) {
      _stopOperationalLocationSampling();
    }

    _operationalLocationStreamStarting = true;
    final generation = ++_operationalLocationStreamGeneration;
    var syncChangedState = false;
    try {
      final accessIssue = await _operationalGpsIo.checkAccess(
        requestPermission: requestPermission && widget.isVisible,
      );
      if (accessIssue != null) {
        _setOperationalGpsIssue(accessIssue);
        if (accessIssue == MarketplaceGpsIssue.locationDisabled) {
          _scheduleOperationalLocationStreamRetry(activeService: activeService);
        }
        return;
      }

      if (!mounted ||
          generation != _operationalLocationStreamGeneration ||
          _operationalLifecycleState != AppLifecycleState.resumed ||
          !_canPublishOperationalLocation() ||
          (_operationalActiveJob() != null) != activeService) {
        syncChangedState = true;
        return;
      }

      final stream = _operationalGpsIo.positionStream(
        isAndroid: _androidOperationalLocation,
        activeService: activeService,
        motion: _operationalMotionSnapshot(),
      );

      late final StreamSubscription<Position> subscription;
      void onStreamClosed() {
        if (_activeOperationalLocationSubscription != subscription) return;
        _setOperationalGpsIssue(MarketplaceGpsIssue.deliveryFailed);
        _stopOperationalLocationSampling();
        // Si estamos en segundo plano, recuperar al volver a primer plano.
        _scheduleOperationalLocationStreamRetry(activeService: activeService);
      }

      subscription = stream.listen(
        (position) => unawaited(
          _publishStreamingOperationalPosition(
            position,
            activeService: activeService,
          ),
        ),
        onError: (_) {
          if (!mounted || _activeOperationalLocationSubscription != subscription) {
            return;
          }
          // An error is not necessarily end-of-stream. Preserve the existing
          // Android foreground service until onDone or an explicit stop.
          if (_androidOperationalLocation &&
              _operationalLifecycleState != AppLifecycleState.resumed) {
            _setOperationalGpsIssue(MarketplaceGpsIssue.deliveryFailed);
            return;
          }
          onStreamClosed();
        },
        onDone: onStreamClosed,
      );
      _activeOperationalLocationSubscription = subscription;
      _operationalLocationStreamActiveService = activeService;
    } catch (_) {
      _setOperationalGpsIssue(MarketplaceGpsIssue.deliveryFailed);
      _scheduleOperationalLocationStreamRetry(activeService: activeService);
    } finally {
      _operationalLocationStreamStarting = false;
      if (syncChangedState &&
          mounted &&
          _operationalLifecycleState == AppLifecycleState.resumed &&
          _canPublishOperationalLocation()) {
        _syncOperationalLocationSampling();
      }
    }
  }

  void _scheduleNextOperationalLocationSample({Duration? overrideDelay}) {
    _stopOperationalLocationSampling();

    if (!_canPublishOperationalLocation()) return;

    final activeService = _companyTrackingExecutionId!=null || _operationalActiveJob() != null;
    final interval = overrideDelay ??
        MarketplaceOperationalLocationPolicy.sampleInterval(
          activeService: activeService,
          motion: _operationalMotionSnapshot(),
        );

    _operationalLocationTimer = Timer(
      interval,
      () => unawaited(_sampleOperationalLocation()),
    );
  }

  void _syncOperationalLocationSampling({
    bool immediate = false,
    bool requestPermission = false,
  }) {
    if (!_canPublishOperationalLocation()) {
      _stopOperationalLocationSampling();
      return;
    }

    if(_companyTrackingExecutionId!=null){
      if(_activeOperationalLocationSubscription!=null)_stopOperationalLocationSampling();
      if(immediate&&!_operationalLocationInFlight){
        _operationalLocationTimer?.cancel();_operationalLocationTimer=null;
        unawaited(_sampleOperationalLocation(requestPermission:requestPermission));
      }else if(_operationalLocationTimer==null){_scheduleNextOperationalLocationSample();}
      return;
    }
    _gpsExpectedSince ??= DateTime.now().toUtc();
    final activeService = _operationalActiveJob() != null;
    if (MarketplaceOperationalLocationPolicy.usesContinuousStream(
      isAndroid: _androidOperationalLocation,
      activeService: activeService,
    )) {
      _operationalLocationTimer?.cancel();
      _operationalLocationTimer = null;
      if (_activeOperationalLocationSubscription != null &&
          _operationalLocationStreamActiveService != activeService) {
        _stopOperationalLocationSampling();
      }
      unawaited(
        _ensureOperationalLocationStream(requestPermission: requestPermission),
      );
      return;
    }

    // Web disponible: conserva muestreo original; no simular GPS en background.
    if (_activeOperationalLocationSubscription != null) {
      _stopOperationalLocationSampling();
    }

    if (immediate && !_operationalLocationInFlight) {
      _operationalLocationTimer?.cancel();
      _operationalLocationTimer = null;
      unawaited(
        _sampleOperationalLocation(requestPermission: requestPermission),
      );
      return;
    }

    if (_operationalLocationTimer == null) {
      _scheduleNextOperationalLocationSample();
    }
  }

  Future<bool> _stopCompanyTrackingRemote(String execution,bool manual,String? vehicle,[OwnFleetApi? own])=>own!=null?own.trackingShare(execution,false):manual?_service.companyManualTrackingShare(execution,vehicle,false):_service.companyTrackingShare(execution,false);
  Future<bool> _setCompanyTracking(String execution,bool share,{bool manual=false,OwnFleetApi? own}) async {
    if(!kIsWeb||!_companyOfferScreenOpen||!mounted)throw StateError('Sesión no confirmada');
    if(!share){
      final vehicle=_companyTrackingVehicle;
      final ownApi=own??_companyTrackingOwnApi;
      if(_companyTrackingExecutionId==execution){
        _companyTrackingExecutionId=null;_companyTrackingActor=null;_companyTrackingVehicle=null;_companyTrackingManual=false;_companyTrackingOwnApi=null;_companyTrackingLastPosition=null;_companyTrackingSentAt=null;_companyTrackingShared.value=null;
        _stopOperationalLocationSampling();
      }
      final result=await _stopCompanyTrackingRemote(execution,manual,vehicle,ownApi);
      if(mounted)_syncOperationalLocationSampling();
      return result;
    }
    final actor=widget.store.user?.id,vehicle=_selectedVehicleId;
    if(actor==null||_operationalActiveJob()!=null||_companyTrackingExecutionId!=null||(manual&&(_vehicleById(vehicle)?.acceptingJobs!=false)))throw StateError('Servicio no confirmado; cambia a Descansando');
    final issue=await _operationalGpsIo.checkAccess(requestPermission:true);
    if(issue!=null||!mounted||widget.store.user?.id!=actor||!_companyOfferScreenOpen)throw StateError('GPS no autorizado');
    if(own!=null){await own.trackingShare(execution,true);}else if(manual){await _service.companyManualTrackingShare(execution,vehicle,true);}else{await _service.companyTrackingShare(execution,true);}
    if(!mounted||widget.store.user?.id!=actor||!_companyOfferScreenOpen){
      if(widget.store.user?.id==actor)unawaited(_stopCompanyTrackingRemote(execution,manual,vehicle,own).catchError((_)=>false));
      throw StateError('Sesión cambió');
    }
    _companyTrackingExecutionId=execution;_companyTrackingActor=actor;_companyTrackingManual=manual;_companyTrackingVehicle=vehicle;_companyTrackingOwnApi=own;_companyTrackingShared.value=execution;
    _companyTrackingLastPosition=null;_companyTrackingSentAt=null;
    _stopOperationalLocationSampling();
    _syncOperationalLocationSampling(immediate:true,requestPermission:true);
    return true;
  }

  Future<void> _sampleCompanyTracking({required bool requestPermission}) async {
    final execution=_companyTrackingExecutionId,vehicle=_companyTrackingVehicle;
    final manual=_companyTrackingManual;
    final own=_companyTrackingOwnApi;
    if(execution==null||_operationalLocationInFlight||!_canPublishCompanyTracking())return;
    bool current()=>_companyTrackingExecutionId==execution&&_canPublishCompanyTracking();
    _operationalLocationInFlight=true;
    Duration? retry;
    try{
      final issue=await _operationalGpsIo.checkAccess(requestPermission:requestPermission);
      if(!current()||issue!=null){retry=const Duration(seconds:30);return;}
      final fix=await _operationalGpsIo.readPosition(activeService:true,isWeb:true,allowCache:false);
      if(!current()||!_operationalGpsIo.validCoordinates(fix))return;
      final now=DateTime.now().toUtc();
      if(!MarketplaceOperationalLocationPolicy.isFreshStreamFix(capturedAt:fix.timestamp,nowUtc:now,activeService:true))return;
      if(_operationalGpsIo.shouldPublish(position:fix,lastPosition:_companyTrackingLastPosition,lastSentAt:_companyTrackingSentAt,nowUtc:now,activeService:true,motion:motionConfig.snapshot())){
        final sent=own!=null?await own.trackingPublish(execution,fix):manual?await _service.companyManualTrackingPublish(execution,fix):await _service.companyTrackingPublish(execution,fix);
        if(current()&&sent){_companyTrackingLastPosition=fix;_companyTrackingSentAt=now;}
      }
    }catch(error){
      if(current()&&error is PostgrestException&&error.code=='42501'){
        _companyTrackingExecutionId=null;_companyTrackingActor=null;_companyTrackingManual=false;_companyTrackingVehicle=null;_companyTrackingOwnApi=null;_companyTrackingLastPosition=null;_companyTrackingSentAt=null;_companyTrackingShared.value=null;
        _stopOperationalLocationSampling();
        if(own!=null){_companyOfferScreenOpen=false;}
        unawaited(_stopCompanyTrackingRemote(execution,manual,vehicle,own).catchError((_)=>false));
      }else{retry=const Duration(seconds:30);}
    }
    finally{
      _operationalLocationInFlight=false;
      if(current()){_scheduleNextOperationalLocationSample(overrideDelay:retry);}
      else if(mounted&&_companyTrackingExecutionId==null){_syncOperationalLocationSampling();}
    }
  }

  Future<void> _sampleOperationalLocation({
    bool requestPermission = false,
  }) async {
    if(_companyTrackingExecutionId!=null){await _sampleCompanyTracking(requestPermission:requestPermission);return;}
    if (_operationalLocationInFlight || !_canPublishOperationalLocation()) {
      return;
    }

    final vehicle = _operationalLocationVehicle();
    if (vehicle == null) return;

    final activeService = _operationalActiveJob() != null;
    final ownerId = widget.store.user?.id;
    var shouldReschedule = true;
    Duration? retryDelay;

    _operationalLocationInFlight = true;

    try {
      if (_gpsDeliveryPaused) {
        retryDelay = _gpsRetryAt!.difference(DateTime.now().toUtc());
        return;
      }
      final accessIssue = await _operationalGpsIo.checkAccess(
        requestPermission: requestPermission && widget.isVisible,
      );
      if (accessIssue != null) {
        _setOperationalGpsIssue(accessIssue);
        shouldReschedule = false;
        return;
      }
      final position = await _operationalGpsIo.readPosition(
        activeService: activeService,
        isWeb: kIsWeb,
      );

      if (_companyTrackingExecutionId!=null || !mounted || widget.store.user?.id != ownerId ||
          _operationalLocationVehicle()?.id != vehicle.id ||
          !_canPublishOperationalLocation()) {
          return;
        }

      if (!_operationalGpsIo.validCoordinates(position)) return;

      final nowUtc = DateTime.now().toUtc();
      if (_operationalGpsIo.shouldPublish(
        position: position,
        lastPosition: _lastOperationalPosition,
        lastSentAt: _lastOperationalSentAt,
        nowUtc: nowUtc,
        activeService: activeService,
        motion: _operationalMotionSnapshot(),
      )) {
        await _operationalGpsIo.publishPosition(
          vehicleId: vehicle.id,
          position: position,
        );
        if (!mounted || widget.store.user?.id != ownerId ||
            _operationalLocationVehicle()?.id != vehicle.id ||
            !_canPublishOperationalLocation()) {
          return;
        }
        _markOperationalGpsPublished(position, nowUtc);
        if (mounted && kIsWeb) setState(() {});

        // Una consulta iniciada antes del nuevo GPS puede devolver cero
        // ofertas. Al publicar correctamente la ubicacion, reconsultar
        // tras la peticion anterior sin cambiar las reglas del backend.
        if (!activeService) {
          final previousAvailableRequest = _availableRequest;
          if (previousAvailableRequest != null) {
            await previousAvailableRequest;
          }
          if (mounted &&
              _selectedVehicleId == vehicle.id &&
              _canPublishOperationalLocation()) {
            await _loadAvailable();
          }
        }
      }
    } catch (error) {
      if (!mounted || widget.store.user?.id != ownerId ||
          _operationalLocationVehicle()?.id != vehicle.id ||
          !_canPublishOperationalLocation()) {
        return;
      }
      _gpsDeliveryFailed(error);
      // Un fallo transitorio de GPS/red no debe detener el seguimiento.
      // Reintentamos con backoff para no castigar batería ni datos móviles.
      retryDelay = MarketplaceOperationalLocationPolicy.failureRetryDelay(
        activeService: activeService,
      );
    } finally {
      _operationalLocationInFlight = false;

      if (mounted && shouldReschedule && _canPublishOperationalLocation()) {
        _scheduleNextOperationalLocationSample(overrideDelay: retryDelay);
      }
    }
  }

  Future<void> _clearOperationalLocationBestEffort() async {
    _stopOperationalLocationSampling();
    _resetGpsWindow();
    _resetGpsRejections();

    try {
      await _service.clearDriverOperationalLocation();
    } catch (_) {
      // La privacidad visual también está protegida por frescura en backend.
    }
  }

  Future<void> _loadWorkAccess(String? vehicleId) async {
    final ownerId = widget.store.user?.id;
    if (vehicleId == null) {
      if (!mounted) return;

      setState(() => _workAccess = null);
      return;
    }

    try {
      final access = await _service.access(vehicleId).timeout(const Duration(seconds: 15));

      if (!mounted || vehicleId != _selectedVehicleId ||
          widget.store.user?.id != ownerId) {
        return;
      }

      setState(() => _workAccess = access);
    } catch (_) {
      if (!mounted || vehicleId != _selectedVehicleId ||
          widget.store.user?.id != ownerId) {
        return;
      }

      setState(() => _workAccess = null);
    }
  }

  Future<void>? _loadRequest;
  bool _loadAgain = false;
  bool _reloadHistory = false;

  Future<void> _load({bool refreshHistory = true}) {
    _reloadHistory = _reloadHistory || refreshHistory;
    if (_loadRequest != null) {
      _loadAgain = true;
      return _loadRequest!;
    }
    return _loadRequest = _drainLoads().whenComplete(() {
      _loadRequest = null;
    });
  }

  Future<void> _drainLoads() async {
    do {
      _loadAgain = false;
      final refreshHistory = _reloadHistory;
      _reloadHistory = false;
      await _fetchLoad(refreshHistory: refreshHistory);
    } while (mounted && _loadAgain);
  }

  Future<void> _fetchLoad({required bool refreshHistory}) async {
    if (widget.store.user == null) {
      if (!mounted) return;
      configureMarketplaceWebJobAlerts(false);
      _marketplaceDriverWorking.value = false;
      _recoveredOffersOwnerId = null;
      _recoveredOfferIds.clear();

      _stopOperationalLocationSampling();
      _marketplaceDriverProfileReminder.value = null;
      _updateMarketplaceDriverProfileNeedsSetup(null);
      _setMarketplaceAvailableJobCount(0);

      setState(() {
        _forgetOffers();
        _resetGpsRejections();
        _onboarding = null;
        _workOnboardingUserId = null;
        _openScheduledRevision++;
        _openScheduledApprovedUser = null;
        _openScheduledOffers = const [];
        _verifiedOpenScheduledClaimOwner = null;
        _verifiedOpenScheduledClaims = const {};
        _workDrawerVerificationRevision++;
        _workDrawerVerificationUserId = null;
        _workDrawerIdentityVerified = false;
        _workDriverPhotoKey = null;
        _workDriverPhotoRequest = null;
        _loading = false;
        _error = 'Inicia sesión con Google para ver Trabajos.';
      });
      return;
    }

    final userId = widget.store.user?.id;
    setState(() {
      _loading = true;
      if (!_offersPending) _error = null;
      if (userId != _workOnboardingUserId) {
        _forgetOffers();
        _resetGpsRejections();
      }
    });

    try {
      final profileReminderRevision = _marketplaceDriverProfileReminderRevision;
      final onboarding = await _service.onboarding().timeout(const Duration(seconds: 15));
      if (!mounted || widget.store.user?.id != userId) return;
      if (userId != null && profileReminderRevision == _marketplaceDriverProfileReminderRevision) {
        _syncMarketplaceDriverProfileReminder(userId, onboarding);
      }
      _updateMarketplaceDriverProfileNeedsSetup(onboarding);

      // Dar prioridad al vehiculo verdaderamente habilitado para carreras.
      // No seleccionar un borrador si ya hay otro vehiculo operativo.
      final vehicleId = marketplaceSingleOperationalVehicle(
        onboarding.vehicles,
        preferredId: _selectedVehicleId ?? widget.store.activeVehicle?.id,
      )?.id;

      if (!mounted) return;

      setState(() {
        if (_selectedVehicleId != vehicleId || _workOnboardingUserId != userId) {
          _stopOperationalLocationSampling();
          _resetGpsWindow();
          _workAccess = null;
          _forgetOffers();
          _resetGpsRejections();
        }
        _onboarding = onboarding;
        _workOnboardingUserId = userId;
        _selectedVehicleId = vehicleId;
        if (!_sameWorkingDriver || _marketplaceDriverNeedsSetup(onboarding)) {
          _forgetOffers();
        }
      });

      if (_marketplaceDriverNeedsSetup(onboarding)) {
        _marketplaceDriverWorking.value = false;
        _stopOperationalLocationSampling();
        _setMarketplaceAvailableJobCount(0);
        setState(() => _loading = false);
        return;
      }
      _maybeOpenScheduledOfferFromPush();
      await _loadWorkAccess(vehicleId);
      if (!mounted || widget.store.user?.id != userId) return;

      final workingVehicle = _vehicleById(vehicleId);
      _marketplaceDriverWorking.value = _vehicleReadyForWork(workingVehicle) &&
          workingVehicle?.acceptingJobs == true;
      if (_marketplaceDriverWorking.value) _confirmGpsShift();
      unawaited(_sendPresenceHeartbeat());

      await Future.wait([
        _loadScope('active'),
        _loadScope('scheduled'),
      ]);
      // The historical list must never delay loading operational services.

      if (!mounted || widget.store.user?.id != userId) return;

      if (_workAccess == null || _scopeErrors.containsKey('active') ||
          _scopeErrors.containsKey('scheduled')) {
        throw StateError('Job availability could not be verified');
      }
      await _loadAvailable();
      if (refreshHistory && mounted && widget.store.user?.id == userId) {
        unawaited(_loadScope('history'));
      }
      unawaited(_refreshIncome());

      if (mounted) {
        setState(() => _loading = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_showDebtNoticeOnEntry());
        });
        _syncOperationalLocationSampling(
          immediate: true,
          requestPermission: widget.isVisible,
        );
      }
    } catch (error) {
      if (!mounted || widget.store.user?.id != userId) return;
      _loading = false;
      _offersUnavailable(error,
          'No pudimos cargar los trabajos. Comprueba tu conexión e inténtalo de nuevo.');
    }
  }

  void _recoverAvailableWhileWorking() {
    if (!mounted ||
        _operationalLifecycleState != AppLifecycleState.resumed ||
        _loading ||
        _updatingAvailability ||
        _loadRequest != null ||
        _availableRequest != null ||
        _scopeRequests.isNotEmpty ||
        _busyJobId != null ||
        _acceptingJobId != null ||
        widget.store.user?.id == null) {
      return;
    }
    final vehicle = _vehicleById(_selectedVehicleId);
    final working = vehicle?.acceptingJobs == true;
    final hasService = _active.isNotEmpty || _scheduled.isNotEmpty;
    final failed = _error != null ||
        _scopeErrors.containsKey('active') ||
        _scopeErrors.containsKey('scheduled') ||
        _workAccess == null;
    final now = DateTime.now().toUtc();
    if ((working || hasService || widget.isVisible) &&
        (failed || hasService || _onboarding == null) &&
        (_lastOperationalRecoverySync == null ||
            now.difference(_lastOperationalRecoverySync!) >=
                const Duration(seconds: 60))) {
      _lastOperationalRecoverySync = now;
      // Never retry mutations automatically. Reload the authoritative service
      // without history or changing the driver's availability.
      unawaited(_reconcileOperationalState());
      return;
    }
    if (_active.isNotEmpty ||
        _hasBlockingScheduledJobs ||
        _scopeErrors.containsKey('active') ||
        _scopeErrors.containsKey('scheduled') ||
        _workOnboardingUserId != widget.store.user?.id) {
      return;
    }
    if (_vehicleReadyForWork(vehicle) &&
        vehicle?.isAvailable == true &&
        vehicle?.acceptingJobs == true) {
      unawaited(_loadAvailable());
    }
  }

  Future<void> _reconcileOperationalState() async {
    final ownerId = widget.store.user?.id;
    final before = _active.map((job) => job.id).toSet();
    await _load(refreshHistory: false);
    if (!mounted || widget.store.user?.id != ownerId ||
        _scopeErrors.containsKey('active')) {
      return;
    }
    if (before.difference(_active.map((job) => job.id).toSet()).isNotEmpty) {
      await _load();
    }
  }

  void _alertRecoveredOffers(
    List<MarketplaceAvailableJob> jobs,
    String? userId,
  ) {
    if ((!kIsWeb && !_androidOperationalLocation) || userId == null) return;
    if (_recoveredOffersOwnerId != userId) {
      _recoveredOffersOwnerId = userId;
      _recoveredOfferIds.clear();
    }
    final vehicle = _vehicleById(_selectedVehicleId);
    if (!_vehicleReadyForWork(vehicle) ||
        vehicle?.isAvailable != true ||
        vehicle?.acceptingJobs != true ||
        _active.isNotEmpty ||
        _hasBlockingScheduledJobs) {
      return;
    }
    for (final job in jobs) {
      if (_recoveredOfferIds.add(job.id)) {
        if (kIsWeb) {
          notifyMarketplaceRecoveredWebJob(job.id);
        } else {
          unawaited(notifyMarketplaceRecoveredAndroidJob(job.id).then((shown) {
            if (!shown && mounted && _recoveredOffersOwnerId == userId) {
              _recoveredOfferIds.remove(job.id);
            }
          }));
        }
      }
    }
  }

  Future<void>? _availableRequest;

  Future<void> _loadAvailable() =>
      _availableRequest ??= _fetchAvailable().whenComplete(() {
        _availableRequest = null;
      });

  Future<void> _fetchAvailable() async {
    if (_active.isNotEmpty || _hasBlockingScheduledJobs) {
      configureMarketplaceWebJobAlerts(false);
      if (!mounted) return;

      setState(() {
        _forgetOffers();
        _error = null;
      });

      _setMarketplaceAvailableJobCount(0);
      return;
    }

    final vehicleId = _selectedVehicleId;

    if (vehicleId == null) {
      if (!mounted) return;
      configureMarketplaceWebJobAlerts(false);

      setState(_forgetOffers);
      _setMarketplaceAvailableJobCount(0);
      return;
    }

    final vehicle = _vehicleById(vehicleId);
    configureMarketplaceWebJobAlerts(
      _vehicleReadyForWork(vehicle) &&
          vehicle?.isAvailable == true &&
          vehicle?.acceptingJobs == true,
    );

    if (!_vehicleReadyForWork(vehicle) || vehicle?.isAvailable != true ||
        vehicle?.acceptingJobs != true) {
      if (!mounted) return;

      setState(() {
        _forgetOffers();
        _error = null;
      });

      _setMarketplaceAvailableJobCount(0);
      return;
    }

    final requestUserId = widget.store.user?.id;
    final epoch = _offerEpoch;
    try {
      final serverJobs =
          await _service.available(vehicleId).timeout(const Duration(seconds: 15));
      // Also filter at the UI boundary (legacy/native clients never present a
      // commercial row even if a malformed response were to include one).
      final jobs = serverJobs.where(_supportsAvailableOffer).toList();

      if (!mounted ||
          vehicleId != _selectedVehicleId ||
          widget.store.user?.id != requestUserId) {
        return;
      }

      if (epoch != _offerEpoch || !_sameWorkingDriver) return;
      setState(() {
        _forgetOffers();
        _available = jobs;
        _error = null;
      });

      _setMarketplaceAvailableJobCount(jobs.length);
      _alertRecoveredOffers(jobs, requestUserId);
    } catch (error) {
      if (!mounted || epoch != _offerEpoch || vehicleId != _selectedVehicleId ||
          widget.store.user?.id != requestUserId) {
        return;
      }
      _offersUnavailable(error,
          'No pudimos actualizar los trabajos. Desliza hacia abajo para intentarlo de nuevo.');
    }
  }

  final Map<String, Future<void>> _scopeRequests = {};

  Future<void> _loadScope(String scope) =>
      _scopeRequests[scope] ??= _fetchScope(scope).whenComplete(() {
        _scopeRequests.remove(scope);
      });

  Future<void> _fetchScope(String scope) async {
    if (!mounted) return;
    final requestUserId = widget.store.user?.id;

    setState(() {
      _loadingScopes.add(scope);
      _scopeErrors.remove(scope);
    });

    try {
      final jobs = await _service.jobs(scope).timeout(const Duration(seconds: 15));
      if (widget.store.user?.id != requestUserId) return;

      List<MarketplaceJobCancellationDetail> cancellationDetails = const [];

      if (scope == 'history') {
        final cancelledIds = jobs
            .where(
              (job) =>
                  job.status == 'cancelled_by_driver' ||
                  job.status == 'cancelled_by_customer',
            )
            .map((job) => job.id)
            .toList();

        if (cancelledIds.isNotEmpty) {
          try {
            cancellationDetails = await _service.cancellationDetails(
              cancelledIds,
            ).timeout(const Duration(seconds: 10));
          } catch (_) {
            cancellationDetails = const [];
          }
        }
      }

      if (!mounted || widget.store.user?.id != requestUserId) return;

      setState(() {
        switch (scope) {
          case 'active':
            _active = jobs;
            break;

          case 'scheduled':
            _scheduled = jobs;
            _verifiedOpenScheduledClaimOwner = null;
            _verifiedOpenScheduledClaims = const {};
            break;

          case 'history':
            _history = jobs;
            _historyHasMore = jobs.length == 50;
            _historyMoreError = null;
            _cancellationDetails
              ..clear()
              ..addEntries(
                cancellationDetails.map(
                  (detail) => MapEntry(detail.jobId, detail),
                ),
              );
            break;
        }

        _loadingScopes.remove(scope);
        _scopeErrors.remove(scope);
      });

      if (scope == 'scheduled') {
        await _refreshOpenScheduledClaimMarkers(requestUserId);
      }
      if (scope == 'active') {
        for (final job in jobs) {
          if (job.status == 'accepted' &&
              job.nextAction == 'start_en_route') {
            unawaited(_ensureEnRouteInternally(job));
          }
        }
        _syncOperationalLocationSampling(
          immediate: true,
          requestPermission: widget.isVisible,
        );

        if (jobs.isEmpty && mounted && !_loading) {
          await _loadAvailable();
        }
      }
    } catch (_) {
      if (!mounted || widget.store.user?.id != requestUserId) return;

      setState(() {
        _loadingScopes.remove(scope);
        if (scope == 'scheduled') {
          _verifiedOpenScheduledClaimOwner = null;
          _verifiedOpenScheduledClaims = const {};
        }
        _scopeErrors[scope] =
            'No se pudieron actualizar los trabajos de esta sección.';
      });
    }
  }

  List<MarketplaceJob> _jobsForScope(String scope) {
    return switch (scope) {
      'active' => _active,
      'scheduled' => _scheduled,
      'history' => _history,
      _ => const <MarketplaceJob>[],
    };
  }

  Future<void> _loadMoreHistory() async {
    if (_loadingMoreHistory || !_historyHasMore || _history.isEmpty) return;
    final cursor = _history.last;
    final ownerId = widget.store.user?.id;
    setState(() {
      _loadingMoreHistory = true;
      _historyMoreError = null;
    });
    try {
      if (cursor.createdAt == null) throw StateError('INVALID_HISTORY_CURSOR');
      final page = await _service.jobsPage('history', before: cursor);
      if (!mounted ||
          widget.store.user?.id != ownerId ||
          _history.isEmpty ||
          _history.last.id != cursor.id) {
        return;
      }
      if (page.isNotEmpty && page.last.id == cursor.id) {
        throw StateError('INVALID_HISTORY_CURSOR');
      }
      final cancelledIds = page
          .where(
            (job) =>
                job.status == 'cancelled_by_driver' ||
                job.status == 'cancelled_by_customer',
          )
          .map((job) => job.id);
      if (cancelledIds.isNotEmpty) {
        try {
          final details = await _service.cancellationDetails(cancelledIds);
          if (!mounted || widget.store.user?.id != ownerId) return;
          _cancellationDetails.addEntries(
            details.map((detail) => MapEntry(detail.jobId, detail)),
          );
        } catch (_) {
          /* Cancellation details do not block history. */
        }
      }
      if (!mounted || widget.store.user?.id != ownerId) return;
      final ids = _history.map((job) => job.id).toSet();
      setState(() {
        _history = [..._history, ...page.where((job) => ids.add(job.id))];
        _historyHasMore = page.length == 50;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _historyMoreError =
              'No se pudo cargar más historial. Inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _loadingMoreHistory = false);
    }
  }

  Future<void> _changeVehicle(String? vehicleId) async {
    if (vehicleId == null || vehicleId == _selectedVehicleId) return;

    _stopOperationalLocationSampling();
    _resetGpsWindow();
    setState(() {
      _selectedVehicleId = vehicleId;
      _forgetOffers();
      _resetGpsRejections();
      _error = null;
      _workAccess = null;
    });

    _setMarketplaceAvailableJobCount(0);

    await _loadWorkAccess(vehicleId);
    await _loadAvailable();

    _syncOperationalLocationSampling(
      immediate: true,
      requestPermission: widget.isVisible,
    );
  }

  Future<MarketplaceWebAlertReadiness> _checkWebJobAlerts() async {
    final userId = widget.store.user?.id;
    if (userId == null) {
      return MarketplaceWebAlertReadiness.registrationFailed;
    }

    final result = await verifyMarketplaceWebAlertReadiness(
      checkPermission: () async =>
          (await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      ))
              .authorizationStatus,
      requestToken: () => getPushTokenSafely(
        isWeb: true,
        getToken: ({vapidKey, serviceWorkerScriptPath}) =>
            FirebaseMessaging.instance.getToken(
          vapidKey: vapidKey,
          serviceWorkerScriptPath: serviceWorkerScriptPath,
        ),
      ),
      registerToken: (token) => SupabasePushDeviceTokenRepository(
        Supabase.instance.client,
      ).register(
        userId: userId,
        token: token,
        platform: 'web',
        now: DateTime.now().toUtc(),
      ),
    );

    if (mounted) {
      setState(() {
        _webAlertVerified = result == MarketplaceWebAlertReadiness.ready;
      });
    }
    return result;
  }

  Future<bool> _verifyWebJobAlerts() async {
    if (!kIsWeb) return true;
    final result = await _checkWebJobAlerts();
    if (!mounted) return false;
    if (result == MarketplaceWebAlertReadiness.ready) return true;

    final recovered = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => MarketplaceWebAlertSetupDialog(
        initialStatus: result,
        recheck: _checkWebJobAlerts,
        playSound: playMarketplaceWebJobSoundTest,
      ),
    );
    return mounted && recovered == true;
  }

  Future<bool> _checkAndroidJobAlerts() async {
    // Native Android only. Never activates Working until the device can
    // present audible alerts and Firebase has an active registered token.
    try {
      final permission = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (permission.authorizationStatus != AuthorizationStatus.authorized) {
        return false;
      }
      final status = await AndroidDriverAlertBridge.inspect();
      if (status?.ready != true) return false;
      final userId = widget.store.user?.id;
      if (userId == null) return false;
      final token = await FirebaseMessaging.instance.getToken().timeout(
            const Duration(seconds: 12),
          );
      if (token == null || token.isEmpty) return false;
      await SupabasePushDeviceTokenRepository(Supabase.instance.client)
          .register(
            userId: userId,
            token: token,
            platform: 'android',
            now: DateTime.now().toUtc(),
          )
          .timeout(const Duration(seconds: 12));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _verifyAndroidJobAlerts() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    if (await _checkAndroidJobAlerts()) return true;
    if (!mounted) return false;
    final initialStatus = await AndroidDriverAlertBridge.inspect();
    if (!mounted) return false;
    final recovered = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => MarketplaceAndroidAlertSetupDialog(
        initialStatus: initialStatus,
        recheck: _checkAndroidJobAlerts,
        openSettings: AndroidDriverAlertBridge.openSettings,
      ),
    );
    return mounted && recovered == true;
  }

  Future<void> _completeFloatingPermissionRequest() async {
    if (!mounted || !_marketplaceDriverWorking.value) return;

    if (await AndroidFloatingButtonBridge.canDraw()) {
      // Android ya autorizo el permiso. No pedir un segundo toque.
      await _syncMarketplaceFloatingShortcut();
    } else if (mounted) {
      toast(
        context,
        'TukTuk sigue trabajando. Activa "Mostrar sobre otras apps" '
        'cuando quieras utilizar el acceso rápido.',
      );
    }
  }

  Future<void> _offerAutomaticFloatingShortcut() async {
    if (!AndroidFloatingButtonBridge.supported ||
        !mounted ||
        !_marketplaceDriverWorking.value ||
        _requestingFloatingPermission) {
      return;
    }

    final canDraw = await AndroidFloatingButtonBridge.canDraw();
    if (!mounted || !_marketplaceDriverWorking.value) return;
    if (!marketplaceFloatingPermissionRequired(
      isAndroid: AndroidFloatingButtonBridge.supported,
      working: _marketplaceDriverWorking.value,
      canDraw: canDraw,
    )) {
      await _syncMarketplaceFloatingShortcut();
      return;
    }

    // Android no permite conceder este permiso sin la accion del usuario.
    final autorizar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Activa el botón rápido de TukTuk'),
        content: const Text(
          'Al minimizar TukTuk, verás un acceso flotante para volver '
          'a tus carreras.\n\n'
          'Pulsa "Activar" y habilita "Mostrar sobre otras aplicaciones" '
          'en los ajustes de Android. Solo tendrás que hacerlo una vez.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Activar'),
          ),
        ],
      ),
    );
    if (!mounted || !_marketplaceDriverWorking.value || autorizar != true) {
      return;
    }

    _requestingFloatingPermission = true;
    final abierto = await AndroidFloatingButtonBridge.openPermission();
    if (!abierto && mounted) {
      _requestingFloatingPermission = false;
      toast(context, 'No se pudieron abrir los permisos del botón flotante.');
    }
  }
  Future<void> _setAcceptingJobs(bool acceptingJobs) async {
    final vehicle = _vehicleById(_selectedVehicleId);

    if (vehicle == null ||
        !_vehicleReadyForWork(vehicle) ||
        _updatingAvailability) {
      return;
    }

    // Debe ejecutarse dentro del toque del usuario: navegador permite audio.
    if (acceptingJobs) prepareMarketplaceWebJobAlertActivation();
    setState(() => _updatingAvailability = true);

    try {
      // WebApp: no declarar Trabajando sin permiso y token push registrado.
      // Android se verificara en su APK despues de aprobar las pruebas web.
      if (acceptingJobs && kIsWeb && !(await _verifyWebJobAlerts())) return;
      if (acceptingJobs &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          !(await _verifyAndroidJobAlerts())) {
        return;
      }
      if (!mounted) return;

      if (acceptingJobs &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        if (!await Geolocator.isLocationServiceEnabled()) {
          if (mounted) {
            toast(context, 'Activa el GPS para aparecer disponible en TukTuk.');
          }
          return;
        }
        var gpsPermission = await Geolocator.checkPermission();
        if (gpsPermission == LocationPermission.denied) {
          gpsPermission = await Geolocator.requestPermission();
        }
        if (gpsPermission == LocationPermission.denied ||
            gpsPermission == LocationPermission.deniedForever) {
          if (mounted) {
            toast(context, 'Concede permiso de ubicacion para trabajar.');
          }
          return;
        }
      }
      if (!mounted) return;

      final updated = await _service.setAcceptingJobs(
        vehicle.id,
        acceptingJobs,
      );

      if (!mounted) return;

      setState(() {
        _onboarding = updated;
        _resetGpsRejections();
        _error = null;

        if (acceptingJobs && _operationalActiveJob() == null) {
          _resetGpsWindow();
        }
        if (!acceptingJobs) {
          _forgetOffers();
          _webAlertVerified = false;
        }
      });

      configureMarketplaceWebJobAlerts(acceptingJobs);
      _marketplaceDriverWorking.value = acceptingJobs;
      await _loadWorkAccess(vehicle.id);

      if (!mounted) return;

      if (acceptingJobs) {
        _syncOperationalLocationSampling(
          immediate: true,
          requestPermission: true,
        );
        toast(
          context,
          'Jornada activa. Comprobando tu ubicación para el radar.',
        );

        // Con permiso previo aparece automaticamente; sin permiso, guia una vez.
        unawaited(_offerAutomaticFloatingShortcut());
        await _loadAvailable();
      } else {
        _setMarketplaceAvailableJobCount(0);

        if (_operationalActiveJob() == null) {
          unawaited(_clearOperationalLocationBestEffort());
        } else {
          _syncOperationalLocationSampling(
            immediate: true,
            requestPermission: widget.isVisible,
          );
        }

        toast(context, 'Estás descansando. No recibirás nuevas solicitudes.');
      }
    } catch (_) {
      if (mounted) {
        toast(
          context,
          acceptingJobs
              ? 'No pudimos activar Trabajando. Inténtalo de nuevo.'
              : 'No pudimos activar Descansando. Inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _updatingAvailability = false);
      }
    }
  }

  Future<void> _openActivation() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (routeContext) => Scaffold(
          appBar: AppBar(title: const Text('Activación de Trabajos')),
          body: MarketplaceOnboardingScreen(
            store: widget.store,
            managementSection: MarketplaceManagementSection.activation,
            initialVehicleId: _selectedVehicleId,
            onManagementChanged: _onManagementChanged,
          ),
        ),
      ),
    );

    if (!mounted) return;

    await _load();
  }

  Future<void> _acceptJob(MarketplaceAvailableJob job) async {
    final vehicleId = _selectedVehicleId;

    if (vehicleId == null || _acceptingJobId != null) return;
    if (!_offerCurrent(job)) {
      if (!_loading) await _load(refreshHistory: false);
      return;
    }
    if (job.canAccept == false) {
      final commissionText = (job.commissionAmount ?? 0) > 0
          ? ' Comisión prevista: ${_marketplaceMoneyLabel(job.commissionAmount!, job.currency)}.'
          : '';
      final openWallet = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const ValueKey('marketplace-accept-wallet-warning'),
          title: const Text('No puedes aceptar esta carrera'),
          content: Text(
            'Esta carrera aparece en Trabajos, pero tu saldo o una deuda '
            'pendiente no permite aceptarla ahora.$commissionText '
            'Consulta tu Billetera para regularizarlo.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Ir a Billetera'),
            ),
          ],
        ),
      );
      if (openWallet == true && mounted) _openWorkPanel(4);
      return;
    }

    setState(() => _acceptingJobId = job.id);

    final key = _acceptKeys[job.id] ?? _marketplaceUuidV4();
    _acceptKeys[job.id] = key;

    try {
      if (job.usesInitialCredit) {
        final approved = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Primera carrera a crédito'),
            content: Text(
              'Comisión prevista: ${_marketplaceMoneyLabel(job.commissionAmount!, job.currency)}. '
              'El saldo que falta (${_marketplaceMoneyLabel(job.missingBalance!, job.currency)}) '
              'podrá quedar como deuda. Tendrás que regularizarla para continuar aceptando carreras. '
              '¿Aceptas estas condiciones?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Volver'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Aceptar a crédito'),
              ),
            ],
          ),
        );
        if (approved != true || !mounted) return;
      }
      if (!_offerCurrent(job) || vehicleId != _selectedVehicleId) {
        toast(context, 'La oferta cambió. Actualiza y vuelve a comprobarla.');
        return;
      }
      if (job.isComfort) {
        await _service.acceptComfortAndStart(job.id, vehicleId, key);
      } else if (_marketplaceJobStartsNow(job)) {
        await _service.acceptAndStart(job.id, vehicleId, key);
      } else {
        await _service.accept(job.id, vehicleId, key);
      }

      _acceptKeys.remove(job.id);

      if (!mounted) return;

      setState(() {
        _forgetOffers();
        _error = null;
      });

      _setMarketplaceAvailableJobCount(0);

      await Future.wait([
        _loadScope('active'),
        _loadScope('scheduled'),
        _loadScope('history'),
      ]);

      if (!mounted) return;

      _syncOperationalLocationSampling(
        immediate: true,
        requestPermission: widget.isVisible,
      );

      if (_scheduled.any((item) => item.id == job.id)) {
        _tabController.animateTo(1);
      }
    } catch (error) {
      if (mounted) {
        toast(context, marketplaceAcceptErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _acceptingJobId = null);
      }
    }
  }

  String _operationKey(String jobId, String action) {
    final mapKey = '$jobId:$action';
    final existing = _operationKeys[mapKey];
    if (existing != null) return existing;

    final created = _marketplaceUuidV4();
    _operationKeys[mapKey] = created;
    return created;
  }

  // Paso interno, nunca visible. Necesario para que la proximidad GPS
  // y el claxon manual compartan el mismo estado del servidor.
  Future<void> _ensureEnRouteInternally(MarketplaceJob job) async {
    if (job.status != 'accepted' ||
        job.nextAction != 'start_en_route' ||
        !_autoEnRouteInFlight.add(job.id)) {
      return;
    }
    final keyName = '${job.id}:start_en_route';
    try {
      await _service.advance(job.id, 'start_en_route',
          _operationKey(job.id, 'start_en_route'));
      _operationKeys.remove(keyName);
      if (mounted) await _loadScope('active');
    } catch (_) {
      // Un fallo de red no bloquea la carrera ni oculta el claxon manual.
      // La actualizacion de Trabajos puede reintentarlo mas adelante.
    } finally {
      _autoEnRouteInFlight.remove(job.id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _refreshAfterJobMutation() async {
    await _load();
  }

  Future<void> _rateHistoryJob(MarketplaceJob job) async {
    if (_busyJobId != null) return;
    final userId = widget.store.user?.id;
    setState(() => _busyJobId = job.id);
    try {
      final existing = await _service.customerRating(job.id);
      if (!mounted || widget.store.user?.id != userId) return;
      if (existing != null) {
        setState(() => _ratedHistoryJobs.add(job.id));
        toast(context, 'Ya has valorado esta carrera.');
        return;
      }
      await _showCustomerRatingSurvey(job.id);
      _ratingsLoaded = false;
      await _refreshAfterJobMutation();
    } catch (_) {
      if (mounted) {
        toast(context, 'No pudimos consultar la valoración. Reintenta.');
      }
    } finally {
      if (mounted) setState(() => _busyJobId = null);
    }
  }

  Future<void> _showCustomerRatingSurvey(
    String jobId, {
    bool forFinishing = false,
    bool manualScheduledFinish = false,
  }) async {
    final noteController = TextEditingController();
    final requestUserId = widget.store.user?.id;
    ModalRoute<void>? ratingRoute;

    var stars = 0;
    var sending = false;
    var confirmedCompleted = false;
    String? error;

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: .48),
        builder: (sheetContext) {
          ratingRoute = ModalRoute.of<void>(sheetContext);
          return StatefulBuilder(
            builder: (context, setSheetState) {
              Future<void> submit() async {
                if (manualScheduledFinish && !confirmedCompleted) return;
                if (stars < 1 || stars > 5) {
                  setSheetState(
                    () => error = 'Selecciona entre 1 y 5 estrellas.',
                  );
                  return;
                }

                setSheetState(() {
                  sending = true;
                  error = null;
                });

                try {
                  if (widget.store.user?.id != requestUserId) return;
                  final note = noteController.text.trim();
                  final kind = manualScheduledFinish ? 'manual-finish' : 'rating';
                  final ratingAction = '$kind:${jsonEncode([stars, note])}';
                  final idempotencyKey = _operationKey(jobId, ratingAction);

                  if (manualScheduledFinish) {
                    await _service.finishPrivateScheduledWithRating(
                      jobId: jobId,
                      stars: stars,
                      internalNote: note.isEmpty ? null : note,
                      idempotencyKey: idempotencyKey,
                      confirmedCompleted: confirmedCompleted,
                    );
                  } else {
                    await _service.rateCustomer(
                      jobId: jobId,
                      stars: stars,
                      internalNote: note.isEmpty ? null : note,
                      idempotencyKey: idempotencyKey,
                    );
                  }

                  if (mounted && widget.store.user?.id == requestUserId) {
                    setState(() => _ratedHistoryJobs.add(jobId));
                  }

                  if (sheetContext.mounted) {
                    Navigator.of(sheetContext).pop(true);
                  }
                } catch (_) {
                  if (!sheetContext.mounted) return;

                  setSheetState(() {
                    sending = false;
                    error =
                        'No pudimos guardar la evaluación. Inténtalo nuevamente.';
                  });
                }
              }

              return SafeArea(
                top: false,
                child: _WorkMapGlassPanel(
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  padding: EdgeInsets.fromLTRB(
                    20,
                    14,
                    20,
                    20 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Evalúa al cliente',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '¿Cómo fue tu experiencia durante este servicio?',
                          style: TextStyle(color: appMutedColor(context)),
                        ),
                        if (forFinishing)
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text(
                              'La carrera se cierra al enviar tu evaluación.',
                              style: TextStyle(
                                  fontSize: 12, color: Color(0xFF98F7DE)),
                            ),
                          ),
                        if (manualScheduledFinish)
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            key: const ValueKey('confirm-private-scheduled-completed'),
                            value: confirmedCompleted,
                            onChanged: sending
                                ? null
                                : (value) => setSheetState(
                                      () => confirmedCompleted = value == true,
                                    ),
                            title: const Text(
                              'Ya recogí al cliente, lo llevé al destino y la carrera terminó.',
                            ),
                          ),
                        const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (index) {
                            final value = index + 1;

                            return IconButton(
                              tooltip: '$value estrellas',
                              onPressed: sending
                                  ? null
                                  : () {
                                      setSheetState(() {
                                        stars = value;
                                        error = null;
                                      });
                                    },
                              iconSize: 38,
                              icon: Icon(
                                value <= stars
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: kTertiary,
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: noteController,
                          enabled: !sending,
                          maxLength: 1000,
                          minLines: 2,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Nota interna (opcional)',
                            helperText:
                                'Solo será visible para la gestión de TUKTUK.',
                            alignLabelWithHint: true,
                          ),
                        ),
                        if (error != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            error!,
                            style: const TextStyle(
                              color: kDanger,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          key: const ValueKey('marketplace-submit-customer-rating'),
                          onPressed:
                              sending || (manualScheduledFinish && !confirmedCompleted)
                                  ? null
                                  : submit,
                          icon: sending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.star_rounded),
                          label: const Text('Enviar evaluación'),
                        ),
                        TextButton(
                          onPressed: sending
                              ? null
                              : () => Navigator.of(sheetContext).pop(),
                          child: Text(
                              forFinishing ? 'Volver a carrera' : 'Ahora no'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      // The pop future resolves before the sheet's exit animation finishes.
      // Keep its controller alive until the route removes the TextField.
      await ratingRoute?.completed;
      noteController.dispose();
    }
  }

  Future<void> _refreshIncome() async {
    await widget.store.reconcileMarketplaceIncomes(_service);
    if (mounted) {
      setState(
        () => _incomeError = widget.store.marketplaceIncomeReconciliationError,
      );
    }
  }

  Widget? _manualFinishAction(MarketplaceJob? job) {
    final userId = widget.store.user?.id;
    if (!_marketplacePrivateReservationsEnabled ||
        !widget.store.conductorAgencyAccessAllowed ||
        userId == null ||
        job == null ||
        job.scheduledFor == null ||
        (job.status != 'accepted' && job.status != 'en_route')) {
      return null;
    }
    return MarketplaceScheduledManualFinishButton(
      key: ValueKey('private-finish:$userId:${job.id}:${job.status}'),
      busy: _busyJobId != null || _autoEnRouteInFlight.contains(job.id),
      loadPolicy: () => _service.scheduledManualFinishPolicy(job.id),
      onFinish: () => unawaited(_finishPrivateScheduled(job)),
    );
  }

  Future<void> _finishPrivateScheduled(MarketplaceJob job) async {
    final userId = widget.store.user?.id;
    if (userId == null || _busyJobId != null ||
        _autoEnRouteInFlight.contains(job.id)) {
      return;
    }
    setState(() => _busyJobId = job.id);
    try {
      final policy = await _service.scheduledManualFinishPolicy(job.id);
      if (!mounted || widget.store.user?.id != userId) return;
      if (policy?.allowed != true) {
        toast(context, 'Todavía no está disponible el cierre manual.');
        return;
      }
      await _showCustomerRatingSurvey(
        job.id,
        forFinishing: true,
        manualScheduledFinish: true,
      );
      _ratingsLoaded = false;
      if (mounted && widget.store.user?.id == userId) {
        await _refreshAfterJobMutation();
        if (mounted && _active.isEmpty && _workPanelIndex == 0) {
          setState(() => _workPanelIndex = -1);
        }
        await _refreshIncome();
      }
    } catch (_) {
      if (mounted && widget.store.user?.id == userId) {
        toast(context, 'No pudimos verificar el cierre. Actualiza Trabajos antes de reintentar.');
      }
    } finally {
      if (mounted) setState(() => _busyJobId = null);
    }
  }

  // A background scope request may have started before a mutation. Wait for
  // it, then issue a fresh read so a late pickup response cannot be mistaken
  // for a failed (or a new) start.
  Future<void> _refreshStartedService(String userId) async {
    final pending = _scopeRequests['active'];
    if (pending != null) await pending;
    if (!mounted || widget.store.user?.id != userId) return;
    await _loadScope('active');
  }

  Future<void> _advanceJob(MarketplaceJob job) async {
    final action = _marketplaceJobPrimaryAction(job);
    final finishing = action == 'finish_service';
    final starting = action == 'start_service';
    final requestUserId = widget.store.user?.id;
    if (requestUserId == null || action == null || _busyJobId != null ||
        _autoEnRouteInFlight.contains(job.id)) {
      return;
    }

    setState(() => _busyJobId = job.id);

    final keyName = '${job.id}:$action';
    final key = _operationKey(job.id, action);
    try {
      if (starting) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('¿Iniciar servicio?'),
            content: Text(job.serviceCode == 'passenger'
                ? 'Confirma que el cliente ya está a bordo. El recorrido hacia el destino comenzará ahora.'
                : 'Confirma que la recogida ya está completada para iniciar el recorrido hacia el destino.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const ValueKey('confirm-start-service'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Confirmar inicio'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted ||
            widget.store.user?.id != requestUserId) {
          return;
        }
        // The driver may have reopened/refreshed this ride on another device
        // while deciding. Never start another ride or a terminal state.
        final pending = _scopeRequests['active'];
        if (pending != null) await pending;
        if (!mounted || widget.store.user?.id != requestUserId) return;
        final stillPickup = _active.any((latest) =>
            latest.id == job.id && _marketplaceJobCanStartService(latest));
        if (!stillPickup) {
          toast(context, 'El estado de la carrera cambió. Revisa el servicio.');
          return;
        }
      }
      if (finishing) {
        await _showCustomerRatingSurvey(job.id, forFinishing: true);
        _ratingsLoaded = false;
        if (mounted && widget.store.user?.id == requestUserId) {
          await _refreshAfterJobMutation();
          // Si se ha cerrado desde una pantalla anterior, vuelve al mapa.
          // Si el backend mantiene la carrera activa, no ocultar el servicio.
          if (mounted && _active.isEmpty && _workPanelIndex == 0) {
            setState(() => _workPanelIndex = -1);
          }
          await _refreshIncome();
        }
        return;
      }
      if (job.status == 'accepted') {
        final startKeyName = '${job.id}:start_en_route';
        await _service.advance(job.id, 'start_en_route',
            _operationKey(job.id, 'start_en_route'));
        _operationKeys.remove(startKeyName);
      }
      final advance = _service.advance(job.id, action, key);
      final advanced = await (starting
          ? advance.timeout(const Duration(seconds: 15))
          : advance);
      if (!mounted || widget.store.user?.id != requestUserId) return;
      if (starting) {
        if (advanced.id != job.id || advanced.status != 'in_progress') {
          throw StateError('START_SERVICE_NOT_CONFIRMED');
        }
        await _refreshStartedService(requestUserId);
        if (!mounted || widget.store.user?.id != requestUserId) return;
        // If the fresh read failed or still returned the old pickup state,
        // the successful server mutation itself is authoritative for this
        // same active ride. Never resurrect a ride no longer in the list.
        if (_active.any((latest) =>
            latest.id == job.id && latest.status == 'pickup')) {
          setState(() => _active = _active.map((latest) =>
              latest.id == job.id
                  ? latest.withConfirmedServiceStart(advanced)
                  : latest).toList());
        }
        _operationKeys.remove(keyName);
        if (_active.any((latest) =>
            latest.id == job.id && latest.status == 'in_progress')) {
          toast(context, 'Servicio iniciado. Continúa hacia el destino.');
        }
        return;
      }
      _operationKeys.remove(keyName);
      await _refreshAfterJobMutation();
      if (mounted && action == 'mark_pickup') {
        toast(context, 'Llegada confirmada: el cliente recibirá el aviso.');
      }
    } catch (error) {
      if (!mounted || widget.store.user?.id != requestUserId) return;

      if (starting) {
        // A timeout can occur after the server commits. Do not send a new
        // key, start automatically, or open rating from an uncertain state.
        await _refreshStartedService(requestUserId);
        if (!mounted || widget.store.user?.id != requestUserId) return;
        if (_active.any((latest) =>
            latest.id == job.id && latest.status == 'in_progress')) {
          _operationKeys.remove(keyName);
          toast(context, 'El inicio del servicio está confirmado.');
        } else {
          toast(context, 'No pudimos confirmar el inicio. Actualiza y vuelve a intentarlo.');
        }
        return;
      }
      if (finishing) {
        toast(
          context,
          'No pudimos confirmar el cierre. '
          'Actualiza los trabajos para comprobar su estado '
          'antes de volver a intentarlo.',
        );
        await _refreshAfterJobMutation();
      } else {
        if (action == 'mark_pickup') {
          try {
            await _refreshAfterJobMutation();
            if (!mounted) return;
            if (_active.any((latest) =>
              latest.id == job.id &&
              (latest.status == 'pickup' ||
               latest.status == 'in_progress'))) {
              toast(context, 'La llegada ya estaba confirmada por GPS.');
              return;
            }
          } catch (_) {}
        }
        toast(
          context,
          'No se pudo actualizar el trabajo. '
          'Actualiza la sección y vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyJobId = null);
      }
    }
  }

  Future<void> _cancelJob(MarketplaceJob job) async {
    if (_busyJobId != null || !_marketplaceJobCanDriverCancel(job)) return;

    bool noShowAllowed = false;
    int? waitMinutes;
    if (job.status == 'pickup') {
      try {
        final policy = await _service.cancellationPolicy(job.id);
        noShowAllowed = policy['no_show_allowed'] == true;
        waitMinutes = policy['no_show_wait_minutes'] is num
            ? (policy['no_show_wait_minutes'] as num).toInt()
            : null;
      } catch (_) {
        // Unverified arrival/wait never unlocks the no-show reason.
      }
      if (!mounted || _busyJobId != null) return;
    }
    final reasons = [
      if (noShowAllowed) 'Cliente no se presentó',
      'Problema con el vehículo',
      'No puedo realizar el servicio',
      'Dirección o punto de recogida incorrecto',
      'Acuerdo con el cliente',
      'Emergencia',
      'Otro',
    ];

    final otherController = TextEditingController();
    String? selectedReason;
    String? validationMessage;

    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .48),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final isOther = selectedReason == 'Otro';

            return SafeArea(
              top: false,
              child: _WorkMapGlassPanel(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                padding: EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  20 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.outlineVariant,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Cancelar viaje',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Selecciona el motivo. Quedará registrado '
                        'en el historial del servicio.',
                        style: TextStyle(color: appMutedColor(context)),
                      ),
                      if (!noShowAllowed) ...[
                        const SizedBox(height: 8),
                        Text(
                          job.status != 'pickup'
                              ? 'Puedes indicar que el cliente no se presentó después de notificar tu llegada.'
                              : 'La ausencia del cliente se habilita tras la espera de ${waitMinutes == null ? "la política vigente" : "$waitMinutes minutos"}. Vuelve a abrir este menú para actualizar.',
                          style: TextStyle(fontSize: 12, color: appMutedColor(context)),
                        ),
                      ],
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Motivo de cancelación',
                        ),
                        items: reasons
                            .map(
                              (reason) => DropdownMenuItem(
                                value: reason,
                                child: Text(reason),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          setSheetState(() {
                            selectedReason = value;
                            validationMessage = null;
                          });
                        },
                      ),
                      if (isOther) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: otherController,
                          maxLines: 3,
                          maxLength: 180,
                          decoration: const InputDecoration(
                            labelText: 'Explica el motivo',
                            alignLabelWithHint: true,
                          ),
                          onChanged: (_) {
                            if (validationMessage != null) {
                              setSheetState(() {
                                validationMessage = null;
                              });
                            }
                          },
                        ),
                      ],
                      if (validationMessage != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          validationMessage!,
                          style: const TextStyle(
                            color: kDanger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(sheetContext).pop(),
                              child: const Text('Volver'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: kDanger,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () {
                                final selected = selectedReason;

                                if (selected == null) {
                                  setSheetState(() {
                                    validationMessage = 'Selecciona el motivo.';
                                  });
                                  return;
                                }

                                final resolved = selected == 'Otro'
                                    ? otherController.text.trim()
                                    : selected;

                                if (resolved.isEmpty) {
                                  setSheetState(() {
                                    validationMessage =
                                        'Escribe el motivo de cancelación.';
                                  });
                                  return;
                                }

                                Navigator.of(sheetContext).pop(resolved);
                              },
                              child: const Text('Cancelar viaje'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    otherController.dispose();

    if (reason == null || reason.trim().isEmpty || !mounted) return;

    setState(() => _busyJobId = job.id);

    final keyName = '${job.id}:cancel';
    final key = _operationKey(job.id, 'cancel');

    try {
      await _service.cancel(job.id, reason.trim(), key);

      _operationKeys.remove(keyName);

      if (!mounted) return;

      await _refreshAfterJobMutation();
    } catch (error) {
      if (!mounted) return;
      toast(
        context,
        error.toString().contains('MARKETPLACE_NO_SHOW_WAIT_REQUIRED')
            ? 'Todavía no puedes declarar la ausencia del cliente. Espera el tiempo indicado.'
            : 'No se pudo cancelar el trabajo. Actualiza la sección y vuelve a intentarlo.',
      );
    } finally {
      if (mounted) {
        setState(() => _busyJobId = null);
      }
    }
  }

  Future<void> _contactJob(MarketplaceJob job) async {
    if (_busyJobId != null) return;

    setState(() => _busyJobId = job.id);

    try {
      final contact = _contacts[job.id] ?? await _service.contact(job.id);

      _contacts[job.id] = contact;

      if (!mounted) return;

      setState(() => _busyJobId = null);

      await _showContactSheet(contact);
    } catch (_) {
      if (!mounted) return;

      toast(context, 'No se pudo consultar el contacto del cliente.');
    } finally {
      if (mounted && _busyJobId == job.id) {
        setState(() => _busyJobId = null);
      }
    }
  }

  Future<void> _showContactSheet(MarketplaceCustomerContact contact) {
    final name =
        contact.name?.trim().isNotEmpty == true ? contact.name! : 'Cliente';
    final phone = contact.phone?.trim();
    final initial = name.isEmpty ? 'C' : name.substring(0, 1).toUpperCase();

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .48),
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;

        return SafeArea(
          top: false,
          child: _WorkMapGlassPanel(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: appPrimaryColor(
                          sheetContext,
                        ).withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: appPrimaryColor(
                            sheetContext,
                          ).withValues(alpha: 0.45),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        initial,
                        style: TextStyle(
                          color: appPrimaryColor(sheetContext),
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Cliente del servicio',
                            style: TextStyle(
                              color: appMutedColor(sheetContext),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            phone?.isNotEmpty == true
                                ? phone!
                                : 'Teléfono no disponible',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (phone?.isNotEmpty == true) ...[
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: () {
                              Navigator.of(sheetContext).pop();
                              unawaited(_openWhatsApp(phone!));
                            },
                            icon: const FaIcon(
                              FontAwesomeIcons.whatsapp,
                              size: 22,
                            ),
                            label: const Text(
                              'WhatsApp',
                              style: TextStyle(fontWeight: FontWeight.w900),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 56,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.primaryContainer,
                              foregroundColor: colors.onPrimaryContainer,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: () {
                              Navigator.of(sheetContext).pop();
                              unawaited(_callPhone(phone!));
                            },
                            icon: const Icon(Icons.call_rounded),
                            label: const Text(
                              'Llamar',
                              style: TextStyle(fontWeight: FontWeight.w900),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () {
                      unawaited(Clipboard.setData(ClipboardData(text: phone!)));
                      toast(context, 'Número copiado.');
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Copiar número'),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.42,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 17,
                        color: appMutedColor(sheetContext),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'El contacto se muestra únicamente mientras '
                          'el servicio está asignado a tu cuenta.',
                          style: TextStyle(
                            color: appMutedColor(sheetContext),
                            fontSize: 11,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openWhatsApp(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) {
      toast(context, 'El número del cliente no es válido.');
      return;
    }

    final opened = await launchUrl(
      Uri.parse('https://wa.me/$digits'),
      mode: LaunchMode.externalApplication,
    );

    if (!opened && mounted) {
      toast(context, 'No se pudo abrir WhatsApp.');
    }
  }

  Future<void> _callPhone(String phone) async {
    final number = phone.replaceAll(RegExp(r'[^0-9+]'), '');

    if (number.isEmpty) {
      toast(context, 'El número del cliente no es válido.');
      return;
    }

    final opened = await launchUrl(
      Uri(scheme: 'tel', path: number),
      mode: LaunchMode.externalApplication,
    );

    if (!opened && mounted) {
      toast(context, 'No se pudo abrir el marcador.');
    }
  }

  Widget _buildVehicleAvailabilityCard(BuildContext context) {
    final onboarding = _onboarding;

    if (onboarding == null || onboarding.vehicles.isEmpty) {
      return const SizedBox.shrink();
    }

    final selectedVehicle = _vehicleById(_selectedVehicleId);

    if (selectedVehicle == null) {
      return const SizedBox.shrink();
    }

    final vehicleReady = _vehicleReadyForWork(selectedVehicle);
    final acceptingJobs = selectedVehicle.acceptingJobs;

    final vehicleName = selectedVehicle.name?.trim().isNotEmpty == true
        ? selectedVehicle.name!.trim()
        : selectedVehicle.id;

    final restingColor = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFFF6B3D)
        : const Color(0xFFD94A24);
    final statusColor = acceptingJobs ? appPrimaryColor(context) : restingColor;
    final statusTitle = acceptingJobs ? 'En servicio' : 'Descansando';
    final statusMessage = acceptingJobs
        ? 'Recibiendo nuevas solicitudes'
        : 'No estás recibiendo solicitudes';
    final statusIcon =
        acceptingJobs ? Icons.wifi_tethering_rounded : Icons.pause_rounded;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: appPrimaryColor(context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.directions_car_filled_rounded,
                  color: appPrimaryColor(context),
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Vehículo activo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: appMutedColor(context),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      vehicleName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              if (vehicleReady) ...[
                const SizedBox(width: 10),
                Semantics(
                  label: acceptingJobs
                      ? 'Descansar: dejar de recibir solicitudes'
                      : 'Trabajar: empezar a recibir solicitudes',
                  toggled: acceptingJobs,
                  enabled: !_updatingAvailability,
                  onTap: _updatingAvailability
                      ? null
                      : () => unawaited(_setAcceptingJobs(!acceptingJobs)),
                  child: ExcludeSemantics(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey('marketplace-availability-switch'),
                        borderRadius: BorderRadius.circular(32),
                        onTap: _updatingAvailability
                            ? null
                            : () =>
                                unawaited(_setAcceptingJobs(!acceptingJobs)),
                        child: Container(
                          width: 112,
                          height: 58,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: statusColor.withValues(
                              alpha: acceptingJobs ? 0.12 : 0.18,
                            ),
                            borderRadius: BorderRadius.circular(32),
                            border: Border.all(
                              color: statusColor.withValues(
                                alpha: acceptingJobs ? 0.36 : 0.58,
                              ),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: statusColor.withValues(
                                  alpha: acceptingJobs ? 0.12 : 0.24,
                                ),
                                blurRadius: acceptingJobs ? 10 : 16,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Transform.scale(
                            scale: 1.24,
                            child: IgnorePointer(
                              child: Switch.adaptive(
                                value: acceptingJobs,
                                // Todo el toque lo gestiona el InkWell exterior.
                                onChanged:
                                    _updatingAvailability ? null : (_) {},
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          if (vehicleReady)
            AnimatedContainer(
              key: const ValueKey('marketplace-availability-status'),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: statusColor.withValues(
                  alpha: acceptingJobs ? 0.11 : 0.16,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: statusColor.withValues(
                    alpha: acceptingJobs ? 0.32 : 0.52,
                  ),
                  width: acceptingJobs ? 1 : 1.5,
                ),
                boxShadow: acceptingJobs
                    ? null
                    : [
                        BoxShadow(
                          color: statusColor.withValues(alpha: 0.12),
                          blurRadius: 18,
                          spreadRadius: 1,
                        ),
                      ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(
                        alpha: acceptingJobs ? 0.15 : 0.22,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(statusIcon, size: 22, color: statusColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: Text(
                            statusTitle,
                            key: ValueKey(statusTitle),
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusMessage,
                          style: TextStyle(
                            color: acceptingJobs
                                ? appMutedColor(context)
                                : statusColor.withValues(alpha: 0.92),
                            fontSize: 12,
                            fontWeight: acceptingJobs
                                ? FontWeight.w600
                                : FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _openActivation,
                icon: const Icon(Icons.verified_user_outlined, size: 17),
                label: const Text('Activar'),
              ),
            ),
          if (onboarding.vehicles.length > 1) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedVehicleId,
              isExpanded: true,
              items: onboarding.vehicles
                  .map(
                    (vehicle) => DropdownMenuItem<String>(
                      value: vehicle.id,
                      child: Text(
                        vehicle.name?.trim().isNotEmpty == true
                            ? vehicle.name!
                            : vehicle.id,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _acceptingJobId == null && !_updatingAvailability
                  ? _changeVehicle
                  : null,
              decoration: InputDecoration(
                labelText: 'Cambiar vehículo',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
          if (!vehicleReady) ...[
            const SizedBox(height: 8),
            Text(
              'Completa la activación para poder recibir solicitudes.',
              style: TextStyle(color: appMutedColor(context), fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRatingStars(int? stars, {double size = 20}) {
    if (stars == null) {
      return Text(
        'Pendiente',
        style: TextStyle(
          color: appMutedColor(context),
          fontWeight: FontWeight.w700,
        ),
      );
    }

    final safeStars = stars.clamp(1, 5);

    return Semantics(
      label: '$safeStars de 5 estrellas',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          5,
          (index) => Icon(
            index < safeStars ? Icons.star_rounded : Icons.star_outline_rounded,
            size: size,
            color: kTertiary,
          ),
        ),
      ),
    );
  }

  Widget _buildRatingsTab(BuildContext context) {
    if (!_ratingsLoaded && _loadingRatings) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!_ratingsLoaded && _ratingsError == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final summary = _ratingSummary;
    final averageStars = summary?.averageStars;
    final rankText = summary == null
        ? 'Ranking no disponible'
        : summary.rankingEligible && summary.rankPosition != null
            ? 'Ranking #${summary.rankPosition} de ${summary.rankedDriverCount}'
            : 'Ranking disponible desde ${summary.minimumRatings} evaluaciones';

    return RefreshIndicator(
      onRefresh: () => _loadRatings(force: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_ratingsError != null)
            GlassCard(
              child: Column(
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 40),
                  const SizedBox(height: 10),
                  Text(_ratingsError!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _loadRatings(force: true),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Reintentar'),
                  ),
                ],
              ),
            )
          else ...[
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Mi valoración',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 14),
                  if (averageStars != null) ...[
                    Row(
                      children: [
                        Text(
                          averageStars.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(width: 12),
                        _buildRatingStars(averageStars.round(), size: 25),
                      ],
                    ),
                  ] else
                    Text(
                      'Aún no tienes evaluaciones',
                      style: TextStyle(
                        color: appMutedColor(context),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  const SizedBox(height: 10),
                  Text(
                    '${summary?.ratingCount ?? 0} evaluaciones',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    rankText,
                    style: TextStyle(
                      color: appMutedColor(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_ratings.isEmpty)
              const GlassCard(
                child: Column(
                  children: [
                    Icon(Icons.star_outline_rounded, size: 42),
                    SizedBox(height: 12),
                    Text(
                      'Todavía no tienes evaluaciones por carrera',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              )
            else
              ..._ratings.map(
                (rating) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _marketplaceJobServiceLabel(rating.serviceCode),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            if (rating.isTest)
                              const Text(
                                'Prueba',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                          ],
                        ),
                        if (rating.serviceDate != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _marketplaceJobDateLabel(rating.serviceDate),
                            style: TextStyle(
                              color: appMutedColor(context),
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Cliente → Tú',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            _buildRatingStars(rating.receivedStars),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Tú → Cliente',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            _buildRatingStars(rating.givenStars),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildServiceTab(BuildContext context) {
    final Widget content;

    if (_active.isNotEmpty) {
      content = _buildAssignedTab(
        context,
        scope: 'active',
        icon: Icons.route_outlined,
        emptyTitle: 'No tienes servicios activos',
        emptyMessage: 'Las nuevas solicitudes aparecerán aquí.',
      );
    } else if (_hasBlockingScheduledJobs) {
      content = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              children: [
                const Icon(
                  Icons.event_available_outlined,
                  size: 42,
                  color: Colors.blue,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Tienes un servicio programado',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text(
                  'Consulta los detalles en Agenda.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: appMutedColor(context)),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      content = _buildAvailableTab(context);
    }

    final onboarding = _onboarding;
    final showVehicleControl = !_loading &&
        _active.isEmpty &&
        onboarding != null &&
        onboarding.vehicles.isNotEmpty;

    return Column(
      children: [
        if (showVehicleControl)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _buildVehicleAvailabilityCard(context),
          ),
        Expanded(child: content),
      ],
    );
  }

  Future<void> _prepareWorkMap() async {
    if (!mounted || _workMapLoading || !widget.isVisible) return;
    _workMapRetryTimer?.cancel();
    _workMapRetryTimer = null;
    setState(() => _workMapLoading = true);
    try {
      final config = await MarketplaceMapService(
        Supabase.instance.client,
      ).runtimeVisualConfiguration();
      if (!mounted) return;
      if (config != null && config.token.startsWith('pk.')) {
        if (await marketplaceNativeMapAvailable()) {
          if (!mounted) return;
          mbx.MapboxOptions.setAccessToken(config.token);
        }
        if (!mounted) return;
        setState(() {
          _workMapVisual = config;
          _workMapFallback = false;
        });
        _workMapFailures = 0;
      } else {
        // A definitive unavailable/disabled response is not a valid map.
        setState(() => _workMapVisual = null);
      }
    } catch (_) {
      // A transient failure cannot discard an already loaded map.
    } finally {
      if (mounted) {
        setState(() => _workMapLoading = false);
        if (_workMapVisual == null) _scheduleWorkMapRetry();
      }
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return;
      }
      final position = await Geolocator.getLastKnownPosition()
          .timeout(const Duration(seconds: 3));
      if (!mounted || position == null) return;
      setState(
        () => _workMapPosition = LatLng(position.latitude, position.longitude),
      );
    } catch (_) {
      // No se pide permiso al cargar el mapa; el conductor decide cuando ubicarlo.
    }
  }

  Future<void> _centerWorkMap() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) toast(context, 'Activa la ubicación del teléfono.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          toast(context, 'Autoriza la ubicación para centrar el mapa.');
        }
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      final center = LatLng(position.latitude, position.longitude);
      setState(() => _workMapPosition = center);
      setState(() {
        _workMapZoom = 15;
      });
    } catch (_) {
      if (mounted) toast(context, 'No se pudo obtener tu ubicación.');
    }
  }

  void _openWorkPanel(int panel) {
    setState(() {
      _workDrawerOpen = false;
      _workPanelIndex = panel;
    });
    if (panel == 1) unawaited(_reloadPrivateAgenda());
    if (panel == 3) unawaited(_loadRatings(force: true));
  }

  void _backToWorkMap() {
    setState(() => _workPanelIndex = -1);
    unawaited(_load());
  }

  Widget _workMenuItem(IconData icon, String name, int panel) => ListTile(
        leading: Icon(icon, color: kPrimary),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => _openWorkPanel(panel),
      );

  Future<void> _refreshWorkDrawerVerification() async {
    final userId = widget.store.user?.id;
    final revision = ++_workDrawerVerificationRevision;
    if (!mounted) return;
    setState(() {
      _workDrawerIdentityVerified = false;
      _workDrawerVerificationUserId = userId;
    });
    if (userId == null) return;
    bool verified = false;
    try {
      final response = await Supabase.instance.client
          .rpc('get_my_marketplace_impulsa_application_v1')
          .timeout(const Duration(seconds: 12));
      verified = response is Map && response['verified'] == true;
    } catch (_) {
      // En ausencia de una confirmación del servidor nunca mostrar palomita.
    }
    if (!mounted || revision != _workDrawerVerificationRevision ||
        widget.store.user?.id != userId) {
      return;
    }
    setState(() {
      _workDrawerVerificationUserId = userId;
      _workDrawerIdentityVerified = verified;
    });
  }

  Widget _workDrawerDriverHeader() {
    final googleUser = widget.store.user;
    final photo = _googleProfilePhotoUrl(googleUser);
    final googleName = googleUser?.userMetadata?['full_name']?.toString() ??
        googleUser?.userMetadata?['name']?.toString();
    final driverName = marketplaceDriverHeaderName(
      registeredName: _onboarding?.displayName,
      googleName: googleName,
    );
    final phone = _onboarding?.phone?.trim();
    final email = googleUser?.email?.trim();
    final showVerifiedBadge = _workDrawerIdentityVerified &&
        _workDrawerVerificationUserId == googleUser?.id;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: kSurfaceHigh,
              shape: BoxShape.circle,
            ),
            clipBehavior: Clip.antiAlias,
            child: _workDriverAvatarImage(
              googlePhoto: photo,
              size: 48,
              fallbackIcon: Icons.person_outline_rounded,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(child: Text(
                    driverName,
                    key: const ValueKey('work-drawer-driver-name'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  )),
                  if (showVerifiedBadge) ...[
                    const SizedBox(width: 5),
                    const Tooltip(
                      message: 'Conductor verificado por Agencia TukTuk',
                      child: Icon(
                        Icons.verified_rounded,
                        key: ValueKey('work-drawer-verified-badge'),
                        color: Color(0xFF1D9BF0),
                        size: 21,
                      ),
                    ),
                  ],
                ]),
                const SizedBox(height: 3),
                Text(
                  phone == null || phone.isEmpty
                      ? 'Teléfono no registrado'
                      : phone,
                  key: const ValueKey('work-drawer-driver-phone'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: kMuted),
                ),
                Text(
                  email == null || email.isEmpty
                      ? 'Correo de Google no disponible'
                      : email,
                  key: const ValueKey('work-drawer-google-email'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: kMuted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cerrar menú de Trabajo',
            onPressed: () => setState(() => _workDrawerOpen = false),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Future<void> _openWorkDrawerPage(BuildContext context, String title, Widget child) {
    setState(() => _workDrawerOpen = false);
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: AppBackground(child: SafeArea(child: child)),
        ),
      ),
    ).then((_) {
      if (title == 'Impulsa' && mounted) {
        unawaited(_refreshWorkDrawerVerification());
      }
    });
  }

  void _openWorkReferrals(BuildContext context) {
    final store = widget.store;
    store.beginReferralView();
    unawaited(_openWorkDrawerPage(
      context,
      'Mis referidos',
      AnimatedBuilder(
        animation: widget.store,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [_ReferralCard(store: widget.store)],
        ),
      ),
    ).whenComplete(store.endReferralView));
  }

  Widget _buildWorkDrawer(BuildContext context) => Positioned.fill(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('work-map-dismiss-menu'),
                onTap: () => setState(() => _workDrawerOpen = false),
                child: Container(color: Colors.black.withValues(alpha: .63)),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: .85,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Material(
                    color: kSurface,
                    elevation: 18,
                    child: SafeArea(
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(
                          0,
                          15,
                          0,
                          MediaQuery.sizeOf(context).width < 1100
                              ? MediaQuery.paddingOf(context).bottom + 140
                              : 15,
                        ),
                        children: [
                          _workDrawerDriverHeader(),

                          const Divider(),
                          ListTile(
                            key: const ValueKey('work-drawer-mi-tuktuk'),
                            leading: const Icon(
                              Icons.campaign_outlined,
                              color: kPrimary,
                            ),
                            title: const Text(
                              'Impulsa',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: const Text('Verificación, tarjetas y enlace personal'),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _openWorkDrawerPage(
                              context,
                              'Impulsa',
                              MarketplaceDriverPromotionScreen(store: widget.store),
                            ),
                          ),
                          const Divider(),
                          if (_incomeError != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              child: Text(
                                _incomeError ?? '',
                                key: const ValueKey('marketplace-income-error'),
                                style: const TextStyle(color: kDanger),
                              ),
                            ),
                          // Las carreras se gestionan desde el mapa principal.
                          _workMenuItem(Icons.event_outlined, 'Programados', 1),
                          if (_openScheduledOffersReady) _openScheduledOffersTile(),
                          if (_companyPrivateOffersVisible) _companyPrivateOffersTile(),
                          if (kIsWeb && _companyManualJournals.isNotEmpty && _companyAccessActor==widget.store.user?.id) _companyManualTrackingTile(),
                          if (ownFleetDriverBuildEnabled) _ownFleetEntry(visible: widget.isVisible && _workDrawerOpen),
                          _workMenuItem(Icons.history_rounded, 'Historial', 2),
                          _workMenuItem(
                            Icons.star_outline_rounded,
                            'Evaluaciones',
                            3,
                          ),
                          _workMenuItem(
                            Icons.account_balance_wallet_outlined,
                            'Billetera',
                            4,
                          ),
                          _workMenuItem(
                            Icons.badge_outlined,
                            'Conductor y vehículo',
                            5,
                          ),
                          _workMenuItem(
                              Icons.insights_outlined, 'Mi actividad', 6),
                          ListTile(
                            key: const ValueKey('work-drawer-referrals'),
                            leading: const Icon(
                              Icons.people_alt_outlined,
                              color: kPrimary,
                            ),
                            title: const Text(
                              'Mis referidos',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _openWorkReferrals(context),
                          ),
                          ListTile(
                            key: const ValueKey('work-drawer-permissions'),
                            leading: const Icon(
                              Icons.verified_user_outlined,
                              color: kPrimary,
                            ),
                            title: const Text(
                              'Permisos de la aplicación',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _openWorkDrawerPage(
                              context,
                              'Permisos de la aplicación',
                              const MarketplaceDriverPermissionsScreen(),
                            ),
                          ),
                          const Divider(),
                          ListTile(
                            leading: const Icon(Icons.refresh_rounded),
                            title: const Text('Actualizar trabajos'),
                            onTap: () {
                              setState(() => _workDrawerOpen = false);
                              unawaited(_load());
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _workMapSurface(BuildContext context) {
    final center = _workMapPosition ?? const LatLng(23.1136, -82.3666);
    final active = _active.isNotEmpty ? _active.first : null;
    final config = _workMapVisual;
    if (config == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_workMapLoading)
                const CircularProgressIndicator(strokeWidth: 2)
              else
                const Icon(Icons.map_outlined, size: 32),
              const SizedBox(height: 12),
              Text(
                _workMapLoading ? 'Conectando con el mapa…' :
                    'Mapa temporalmente no disponible. Reintentaremos automáticamente.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _workMapLoading ? null : () => unawaited(_prepareWorkMap()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar mapa'),
              ),
            ],
          ),
        ),
      );
    }
    // Conserva el mismo Mapbox al aceptar, avanzar o finalizar una carrera.
    final style = _workMapFallback ? 'mapbox/dark-v11' : config.stylePath;
    return MarketplaceDriverMap(
      job: active,
      showLegend: false,
      fullBleed: true,
      idleCenter: center,
      idleZoom: _workMapZoom,
      showIdleLocation: _workMapPosition != null,
      configuration: config,
      stylePath: style,
    );
  }

  // La foto privada del conductor se muestra antes que el avatar Google.
  // Se reutiliza la descarga y solo se invalida cuando cambia el asset o la cuenta.
  Future<Uint8List>? _registeredWorkDriverPhoto() {
    final userId = widget.store.user?.id;
    final photoId = _onboarding?.driverPhotoAssetId;
    if (userId == null ||
        _workOnboardingUserId != userId ||
        photoId == null) {
      _workDriverPhotoKey = null;
      _workDriverPhotoRequest = null;
      return null;
    }

    for (final asset in _onboarding?.assets ?? const <MarketplaceMediaAsset>[]) {
      if (asset.id != photoId) continue;
      if (!asset.isAvailable ||
          asset.storageBucket != 'marketplace-media' ||
          asset.storagePath == null ||
          asset.storagePath!.isEmpty) {
        break;
      }
      if (!widget.store.conductorAgencyAccessAllowed) break;
      final cacheKey = '$userId:$photoId:${asset.storagePath}';
      if (_workDriverPhotoKey != cacheKey) {
        _workDriverPhotoKey = cacheKey;
        _workDriverPhotoRequest = null;
      }
      _workDriverPhotoRequest = widget.store.marketplaceOwnPhotoCache.load(
        owner: userId,
        assetId: asset.id,
        path: asset.storagePath!,
        kind: 'driver_photo',
        authorized: () => widget.store.conductorAgencyAccessAllowed &&
            widget.store.user?.id == userId,
        download: () => Supabase.instance.client.storage
            .from('marketplace-media')
            .download(asset.storagePath!),
      );
      return _workDriverPhotoRequest;
    }

    _workDriverPhotoKey = null;
    _workDriverPhotoRequest = null;
    return null;
  }

  Widget _workDriverAvatarImage({
    required String? googlePhoto,
    required double size,
    required IconData fallbackIcon,
  }) {
    Widget fallback() => googlePhoto == null
        ? Icon(fallbackIcon, color: kPrimary)
        : Image.network(
            googlePhoto,
            width: size,
            height: size,
            fit: BoxFit.cover,
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            errorBuilder: (_, __, ___) => Icon(fallbackIcon, color: kPrimary),
          );

    final savedPhoto = _registeredWorkDriverPhoto();
    if (savedPhoto == null) return fallback();
    return FutureBuilder<Uint8List>(
      key: ObjectKey(savedPhoto),
      future: savedPhoto,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return Image.memory(
            snapshot.data!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallback(),
          );
        }
        // Mientras carga o falla el archivo privado, usar Google y luego icono.
        return fallback();
      },
    );
  }

  // TUKTUK Trabajo V3: avatar y estado premium sobre la cartografia.
  Widget _workPremiumAvatar(String? photo) {
    final count = _openScheduledOfferCount;
    final avatar = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .32),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: const Color(0xF219303C),
          shape: CircleBorder(
            side: BorderSide(
              color: const Color(0xFF51E0C1).withValues(alpha: .70),
              width: 1.5,
            ),
          ),
          child: InkWell(
            key: const ValueKey('work-map-open-menu'),
            customBorder: const CircleBorder(),
            onTap: () {
              setState(() => _workDrawerOpen = true);
              unawaited(_refreshWorkDrawerVerification());
              unawaited(_refreshCompanyDrawerAccess());
            },
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: ClipOval(
                child: SizedBox.square(
                  dimension: 44,
                  child: _workDriverAvatarImage(
                    googlePhoto: photo,
                    size: 44,
                    fallbackIcon: Icons.person_outline_rounded,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    return Tooltip(
      message: count > 0
          ? 'Abrir menú de Trabajo · $count reservas disponibles'
          : 'Abrir menú de Trabajo',
      child: count == 0
          ? avatar
          : Badge(
              label: Text(count > 99 ? '99+' : '$count',
                key: const ValueKey('open-scheduled-badge')),
              child: avatar,
            ),
    );
  }

  Widget _workPremiumAvailability({
    required bool available,
    required bool valid,
    required bool onRide,
  }) {
    final accessUnknown = _workAccess == null;
    final operationalUnconfirmed = (available || onRide) &&
        (accessUnknown || _error != null ||
            _scopeErrors.containsKey('active') ||
            _scopeErrors.containsKey('scheduled') ||
            marketplaceGpsNeedsAttention(
              locationExpected: true,
              lastConfirmedAt: _lastOperationalSentAt,
              nowUtc: DateTime.now().toUtc(),
              hasFailure: _operationalGpsIssue != null,
              activeService: onRide,
            ));
    final accent = operationalUnconfirmed
        ? const Color(0xFFE6BD81)
        : onRide
        ? const Color(0xFF8CB9FF)
        : !valid || !available
            ? const Color(0xFFE6BD81)
            : const Color(0xFF43E4BB);
    final label = onRide
        ? 'EN CARRERA'
        : accessUnknown
            ? 'SIN CONFIRMAR'
            : !valid
            ? 'ACTIVAR'
            : available
                ? 'TRABAJANDO'
                : 'DESCANSANDO';
    final subtitle = _updatingAvailability
        ? 'Actualizando estado...'
        : accessUnknown && !onRide
            ? 'Toca para comprobar'
        : operationalUnconfirmed
            ? 'Conexión o GPS sin confirmar'
        : onRide
            ? 'Servicio en curso'
            : !valid
                ? 'Completa la activación'
                : available
                    ? 'Toca para descansar'
                    : 'Toca para trabajar';
    final interactive = !onRide && !_updatingAvailability;
    return Semantics(
      button: true,
      toggled: available,
      enabled: interactive,
      label: onRide
          ? 'En carrera. Estado bloqueado durante el servicio'
          : accessUnknown
              ? 'Acceso sin confirmar. Reintentar conexión'
              : !valid
              ? 'Completar activación para trabajar'
              : available
                  ? 'Trabajando. Toca para descansar'
                  : 'Descansando. Toca para trabajar',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xF51A2F3B), Color(0xF313222D)],
          ),
          border: Border.all(color: accent.withValues(alpha: .58), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .28),
              blurRadius: 18,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey('work-map-availability-toggle'),
            borderRadius: BorderRadius.circular(20),
            excludeFromSemantics: true,
            onTap: !interactive
                ? null
                : accessUnknown
                    ? () => unawaited(_load(refreshHistory: false))
                    : valid
                    ? () => unawaited(_setAcceptingJobs(!available))
                    : _openActivation,
            child: SizedBox(
              height: MediaQuery.sizeOf(context).width < 375 ? 64 : 70,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 6, 7, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              letterSpacing: .3,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: .78),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 5),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent,
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: .26),
                            blurRadius: 9,
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: _updatingAvailability
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: Color(0xFF142733),
                              ),
                            )
                          : Icon(
                              onRide
                                  ? Icons.route_rounded
                                  : !valid
                                      ? Icons.settings_rounded
                                      : available
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                              size: 31,
                              color: const Color(0xFF142733),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _workPremiumMapAction({
    required String actionKey,
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey(actionKey),
            borderRadius: BorderRadius.circular(15),
            onTap: onPressed,
            child: SizedBox(
              width: 46,
              height: 46,
              child: Icon(icon, color: const Color(0xFFE1FFF5), size: 23),
            ),
          ),
        ),
      ),
    );
  }

  Widget _workPremiumMapTools() {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xF51A303D), Color(0xF3112530)],
        ),
        border: Border.all(
          color: const Color(0xFF61CDB5).withValues(alpha: .40),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .28),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _workPremiumMapAction(
              actionKey: 'work-map-locate',
              label: 'Centrar en mi ubicación',
              icon: Icons.my_location_rounded,
              onPressed: () => unawaited(_centerWorkMap()),
            ),
            Container(
              width: 22,
              height: 1,
              color: Colors.white.withValues(alpha: .13),
            ),
            _workPremiumMapAction(
              actionKey: 'work-map-zoom-in',
              label: 'Acercar mapa',
              icon: Icons.add_rounded,
              onPressed: () => setState(() {
                _workMapZoom = (_workMapZoom + 1).clamp(3, 19).toDouble();
              }),
            ),
            Container(
              width: 22,
              height: 1,
              color: Colors.white.withValues(alpha: .13),
            ),
            _workPremiumMapAction(
              actionKey: 'work-map-zoom-out',
              label: 'Alejar mapa',
              icon: Icons.remove_rounded,
              onPressed: () => setState(() {
                _workMapZoom = (_workMapZoom - 1).clamp(3, 19).toDouble();
              }),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _contactAgencyForRide(MarketplaceJob job) async {
    final action = widget.store.supportWhatsAppAction();
    if (action == null) {
      toast(context, 'El contacto de soporte no está disponible.');
      return;
    }
    final send = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Asistencia de la agencia'),
        content: const Text(
          'Abre WhatsApp para informar una incidencia de esta carrera. '
          'Se incluirá su identificador. No es un servicio de emergencias; '
          'si existe peligro inmediato, contacta a los servicios de emergencia.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Abrir WhatsApp'),
          ),
        ],
      ),
    );
    if (send != true || !mounted || !_active.any((ride) => ride.id == job.id)) return;
    final message = action.uri.queryParameters['text'] ?? '';
    final uri = action.uri.replace(queryParameters: {
      ...action.uri.queryParameters,
      'text': '$message\nAsistencia durante el servicio. Carrera: ${job.id}',
    });
    await _launchWhatsApp(
      context,
      WhatsAppContactAction(buttonText: action.buttonText, uri: uri),
    );
  }

  Widget _activeRideDetailsLayout({
    required bool scrollInCard,
    required List<Widget> children,
  }) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    if (scrollInCard) return content;
    return Flexible(
      fit: FlexFit.loose,
      child: SingleChildScrollView(primary: false, child: content),
    );
  }

  Widget _activeRideCardLayout({
    required bool scrollAll,
    required List<Widget> children,
  }) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    // Make the entire card scroll when the extra private action is present,
    // so the button never clips on short screens or with larger text.
    return scrollAll
        ? SingleChildScrollView(primary: false, child: content)
        : content;
  }

  Widget _buildWorkMapHome(BuildContext context) {
    final vehicle = _vehicleById(_selectedVehicleId);
    final valid = _vehicleReadyForWork(vehicle);
    final available = vehicle?.acceptingJobs == true;
    final active = _active.isNotEmpty ? _active.first : null;
    final onRide = active != null;
    final primaryAction = active == null ? null : _marketplaceJobPrimaryAction(active);
    final canFinish = primaryAction == 'finish_service';
    final canNotify = primaryAction == 'mark_pickup';
    final canStartService = primaryAction == 'start_service';
    final manualFinishAction = _manualFinishAction(active);
    final canCancel = active != null && _marketplaceJobCanDriverCancel(active);
    final busy = active != null &&
        (_busyJobId == active.id || _autoEnRouteInFlight.contains(active.id));
    final photo = _googleProfilePhotoUrl(widget.store.user);
    final gpsNeedsAttention = marketplaceGpsNeedsAttention(
      locationExpected: available || onRide,
      lastConfirmedAt: _lastOperationalSentAt,
      nowUtc: DateTime.now().toUtc(),
      hasFailure: _operationalGpsIssue != null,
      activeService: onRide,
    );
    final gpsWarningText = marketplaceGpsStatusText(
      issue: _operationalGpsIssue,
      confirmedOrStarted: _lastOperationalSentAt ?? _gpsExpectedSince,
      now: DateTime.now().toUtc(),
      activeRide: onRide,
      powerSaving: _powerSaving,
    );
    final bottomNavInset = MediaQuery.paddingOf(context).bottom;
    final compactBooking = onRide || _available.isNotEmpty || _scheduled.isNotEmpty ||
        _error != null || MediaQuery.sizeOf(context).height < 520;
    final pendingAgencyCount = marketplaceAgencyReservationCount(
      _privateAgenda, widget.store.user?.id,
    );
    final showAgencyShortcut = _privateReservationsReady && pendingAgencyCount > 0;
    Widget booking() => _BookingShortcut(
      key: const ValueKey('work-private-scheduled-offers'),
      compact: compactBooking,
      count: pendingAgencyCount,
      onTap: () => unawaited(_openPrivateReservations()),
    );
    return Stack(
      key: const ValueKey('tuktuk-work-map-home'),
      fit: StackFit.expand,
      children: [
        _workMapSurface(context),
        if (showAgencyShortcut && !compactBooking)
          Positioned(left: 12, right: 84, bottom: bottomNavInset + 16,
            child: Align(alignment: Alignment.centerLeft, child: booking())),
        Positioned(
          left: 12,
          right: 12,
          top: 12,
          child: Row(
            children: [
              _workPremiumAvatar(photo),
              if (showAgencyShortcut && compactBooking) ...[
                const SizedBox(width: 6),
                booking(),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 238),
                    child: _workPremiumAvailability(
                      available: available,
                      valid: valid,
                      onRide: onRide,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (kIsWeb && available && !onRide && !_webAlertVerified)
          Positioned(
            left: 12,
            right: 12,
            top: 96,
            child: Material(
              color: const Color(0xF03E2D20),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: const ValueKey('work-web-alert-check'),
                borderRadius: BorderRadius.circular(14),
                onTap: _updatingAvailability
                    ? null
                    : () => unawaited(_verifyWebJobAlerts()),
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(Icons.notification_important_outlined,
                          color: Color(0xFFFFC47B)),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Alertas de trabajo sin verificar. Toca para comprobar.',
                          style: TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        // Web y Android: no confundir Trabajando con GPS confirmado.
        // No cambia el estado ni las reglas de asignacion del servidor.
        if (gpsNeedsAttention)
          Positioned(
            left: 12,
            right: 12,
            top: kIsWeb && available && !onRide && !_webAlertVerified
                ? 166
                : 96,
            child: Material(
              color: const Color(0xF03E3020),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: const ValueKey('work-gps-readiness-warning'),
                borderRadius: BorderRadius.circular(14),
                onTap: _openOperationalGpsHelp,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.gps_off_rounded, color: Color(0xFFFFC47B)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          gpsWarningText,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (!onRide && _workMapVisual != null)
          Positioned(
            right: 12,
            bottom: bottomNavInset +
                (_available.isNotEmpty
                    ? 288
                    : (_scheduled.isNotEmpty || _error != null ? 128 : 16)),
            child: _workPremiumMapTools(),
          ),
        // Sin solicitudes ni incidencias, el mapa permanece despejado.
        // Las ofertas reales tienen prioridad sobre el recordatorio de agenda.
        if (onRide ||
            _available.isNotEmpty ||
            _scheduled.isNotEmpty ||
            _error != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: bottomNavInset + 12,
            child: onRide
                ? ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          (MediaQuery.sizeOf(context).height * .48).clamp(
                        300.0,
                        410.0,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 13, sigmaY: 13),
                        child: Container(
                          key: const ValueKey('work-map-glass-active-card'),
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xC00A2833), Color(0xD20B1925)],
                            ),
                            border: Border.all(
                              color: const Color(0x804AE5D1),
                              width: 1.1,
                            ),
                          ),
                          child: _activeRideCardLayout(
                            scrollAll: manualFinishAction != null,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.navigation_rounded,
                                    color: Color(0xFF77E9DF),
                                    size: 21,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      active.status == 'en_route'
                                          ? 'En camino a recoger'
                                          : _marketplaceJobStatusLabel(
                                              active.status,
                                            ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        _marketplaceMoneyLabel(
                                          active.finalPrice,
                                          active.currency,
                                        ),
                                        key: const ValueKey(
                                          'work-active-price',
                                        ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 21,
                                          color: Color(0xFF58E6B3),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (active.isComfort)
                                const Text(
                                  'Auto Confort',
                                  key: ValueKey('work-active-comfort-tier'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFFFD326),
                                  ),
                                ),
                              const SizedBox(height: 5),
                              _RidePaymentLabel(
                                key: const ValueKey('work-active-payment'),
                                method: active.ridePaymentMethod,
                              ),
                              const Divider(height: 16),
                              _activeRideDetailsLayout(
                                scrollInCard: manualFinishAction != null,
                                children: [
                                _WorkMapLocationRow(
                                  pickup: true,
                                  address: active.originText ??
                                      'Sin dirección',
                                  expanded: _workRideDetailsExpanded,
                                ),
                                const SizedBox(height: 6),
                                _WorkMapLocationRow(
                                  pickup: false,
                                  address: active.destinationText ??
                                      'Sin dirección',
                                  expanded: _workRideDetailsExpanded,
                                ),
                                if (_workRideDetailsExpanded)
                                  _CustomerServiceSpecifications(
                                    notes: active.customerNotes,
                                    passengers: active.passengerCount,
                                    weight: active.cargoWeightKg,
                                    volume: active.cargoVolumeM3,
                                    length: active.cargoLengthCm,
                                    width: active.cargoWidthCm,
                                    height: active.cargoHeightCm,
                                    bodyType: active.requiredBodyType,
                                    loadHelp: active.loadHelp,
                                    unloadHelp: active.unloadHelp,
                                    urgent: active.urgent,
                                    stopCount: active.stopCount,
                                  ),
                                TextButton.icon(
                                  key: const ValueKey(
                                    'work-map-toggle-details',
                                  ),
                                  onPressed: () => setState(
                                    () => _workRideDetailsExpanded =
                                        !_workRideDetailsExpanded,
                                  ),
                                  icon: Icon(
                                    _workRideDetailsExpanded
                                        ? Icons.expand_less_rounded
                                        : Icons.expand_more_rounded,
                                  ),
                                  label: Text(
                                    _workRideDetailsExpanded
                                        ? 'Ocultar detalles'
                                        : active.customerNotes?.trim().isNotEmpty == true
                                            ? 'Ver detalles y notas del cliente'
                                            : 'Ver detalles de la ruta',
                                  ),
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(
                                      0xFF98F7DE,
                                    ),
                                    alignment: Alignment.centerLeft,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                                if (_workRideDetailsExpanded && canCancel)
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      key: const ValueKey(
                                        'work-map-cancel-job',
                                      ),
                                      onPressed: busy
                                          ? null
                                          : () => unawaited(
                                                _cancelJob(active),
                                              ),
                                      icon: const Icon(
                                        Icons.cancel_outlined,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'Cancelar servicio',
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor: const Color(
                                          0xFFCFDEE6,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  key: const ValueKey('work-map-ride-assistance'),
                                  onPressed: () => unawaited(_contactAgencyForRide(active)),
                                  icon: const Icon(Icons.support_agent_rounded, size: 18),
                                  label: const Text('Asistencia'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xFF98F7DE),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              ),
                              if (canFinish || canNotify || canStartService) ...[
                                SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: FilledButton.icon(
                                    key: const ValueKey('work-map-advance-job'),
                                    onPressed: busy
                                        ? null
                                        : () => unawaited(_advanceJob(active)),
                                    icon: busy
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Icon(
                                            canFinish
                                                ? Icons.check_circle_outline_rounded
                                                : canStartService
                                                    ? Icons.route_rounded
                                                    : Icons.volume_up_rounded,
                                          ),
                                    label: Text(
                                      _marketplaceJobPrimaryLabel(active)!,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (manualFinishAction != null) manualFinishAction,
                              SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: OutlinedButton.icon(
                                  key: const ValueKey(
                                    'work-map-contact-customer',
                                  ),
                                  onPressed: busy
                                      ? null
                                      : () => unawaited(_contactJob(active)),
                                  icon: const Icon(Icons.contact_phone_rounded),
                                  label: const Text(
                                    'Contactar cliente',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF98F7DE),
                                    side: const BorderSide(
                                      color: Color(0xFF58E6B3),
                                      width: 1.6,
                                    ),
                                  ),
                                ),
                              ),
                              if (!canFinish && !canNotify && !canStartService && !canCancel)
                                TextButton(
                                  onPressed: () => _openWorkPanel(0),
                                  child: const Text(
                                    'Ver opciones del servicio',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : _available.isNotEmpty
                    ? SizedBox(
                        // Una oferta por pagina: precio y aceptar permanecen
                        // dentro de la misma ficha, incluso en pantallas pequenas.
                        height: (MediaQuery.sizeOf(context).height * .56).clamp(
                          308.0,
                          410.0,
                        ),
                        child: _AvailableJobsNavigator(
                          key: const ValueKey('work-map-offers-pager'),
                          jobs: _available,
                          pending: _offersPending,
                          acceptingJobId: _acceptingJobId,
                          onAccept: _acceptJob,
                        ),
                      )
                    : _scheduled.isNotEmpty
                        ? _BookingSurface(
                            onTap: () => _openWorkPanel(1),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.event_available_rounded,
                                    color: _bookingGold, size: 24),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(
                                    _scheduled.length == 1
                                        ? '1 trabajo programado'
                                        : '${_scheduled.length} trabajos programados',
                                    style: const TextStyle(fontSize: 15,
                                      fontWeight: FontWeight.w800),
                                  )),
                                  const Icon(Icons.chevron_right_rounded,
                                    color: _bookingGold),
                                ],
                              ),
                            ),
                          )
                        : GlassCard(
                            child: ListTile(
                              leading: const Icon(Icons.warning_amber_rounded),
                              title: const Text(
                                  'No pudimos actualizar las carreras'),
                              subtitle: Text(_error ?? ''),
                              trailing: IconButton(
                                tooltip: 'Reintentar actualización',
                                icon: const Icon(Icons.refresh_rounded),
                                onPressed: () => unawaited(_load()),
                              ),
                              onTap: () => unawaited(_load()),
                            ),
                          ),
          ),
        if (_workDrawerOpen) _buildWorkDrawer(context),
      ],
    );
  }

  Widget _buildWorkPanel(BuildContext context) {
    final names = <String>[
      'Trabajos y servicio',
      'Programados',
      'Historial',
      'Evaluaciones',
      'Billetera',
      'Conductor y vehículo',
      'Mi actividad',
    ];
    final panel = _workPanelIndex;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('work-map-back'),
                tooltip: 'Volver al mapa de Trabajo',
                onPressed: _backToWorkMap,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: Text(
                  names[panel],
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: () {
                  if (panel == 1) {
                    unawaited(_reloadPrivateAgenda());
                    unawaited(_refreshOpenScheduledOffers());
                  }
                  unawaited(_load());
                },
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: switch (panel) {
            0 => _buildServiceTab(context),
            1 => _buildAssignedTab(
                context,
                scope: 'scheduled',
                icon: Icons.event_outlined,
                emptyTitle: 'No tienes trabajos programados',
                emptyMessage: 'Los servicios futuros aparecerán aquí.',
              ),
            2 => _buildAssignedTab(
                context,
                scope: 'history',
                icon: Icons.history_rounded,
                emptyTitle: 'Tu historial está vacío',
                emptyMessage: 'Aquí aparecen las carreras finalizadas.',
              ),
            3 => _buildRatingsTab(context),
            4 => MarketplaceOnboardingScreen(
                key:
                    ValueKey('wallet-$_selectedVehicleId-$_managementRevision'),
                store: widget.store,
                managementSection: MarketplaceManagementSection.wallet,
                initialVehicleId: _selectedVehicleId,
              ),
            5 => MarketplaceOnboardingScreen(
                store: widget.store,
                onManagementChanged: _onManagementChanged,
              ),
            6 => StatsScreen(store: widget.store),
            _ => const SizedBox.shrink(),
          },
        ),
      ],
    );
  }

  // Los paneles y formularios mantienen la zona segura; el mapa es la excepcion.
  Widget _workNonMapSafeArea(Widget content) =>
      SafeArea(top: false, left: false, right: false, child: content);

  Future<bool> _shareOwnFleetTracking(OwnFleetApi api,String execution,bool share) async {
    if(share){
      if(_companyOfferScreenOpen||_companyTrackingExecutionId!=null)throw StateError('Ya hay seguimiento activo');
      _companyOfferScreenOpen=true;
      try{return await _setCompanyTracking(execution,true,own:api);}catch(_){_companyOfferScreenOpen=false;rethrow;}
    }
    if(_companyTrackingExecutionId!=execution){if(_companyTrackingExecutionId==null){_companyOfferScreenOpen=false;}return false;}
    try{return await _setCompanyTracking(execution,false,own:api);}finally{_companyOfferScreenOpen=false;}
  }
  Widget _ownFleetEntry({required bool visible,Widget? fallback})=>OwnFleetWorkEntry(
    store:widget.store,visible:visible,fallback:fallback,
    trackingShare:_shareOwnFleetTracking,trackingCurrent:(id)=>_companyTrackingExecutionId==id,
    trackingChanges:_companyTrackingShared,
    trackingPosition:(id)=>_companyTrackingExecutionId==id?_companyTrackingLastPosition:null,
  );

  Widget _withOwnFleetFallback(Widget fallback) => ownFleetDriverBuildEnabled
      ? _ownFleetEntry(visible:widget.isVisible,fallback:fallback)
      : fallback;

  @override
  Widget build(BuildContext context) {
    // La pestaña Trabajo mantiene su estado y su muestreo previo de GPS.
    if (!widget.isVisible) return const SizedBox.shrink();
    if (_loading && _onboarding == null) {
      return _withOwnFleetFallback(const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(strokeWidth: 2),
              SizedBox(height: 14),
              Text('Conectando con Trabajos…', textAlign: TextAlign.center),
              SizedBox(height: 6),
              Text('Comprobando tu perfil. Puedes seguir usando tus registros.',
                textAlign: TextAlign.center),
            ],
          ),
        ),
      ));
    }
    final onboarding = _onboarding;
    if (onboarding == null) {
      return _withOwnFleetFallback(_workNonMapSafeArea(_buildAvailableTab(context)));
    }
    if (_marketplaceDriverNeedsSetup(onboarding)) {
      return _withOwnFleetFallback(_workNonMapSafeArea(
        MarketplaceOnboardingScreen(
          store: widget.store,
          onManagementChanged: _onManagementChanged,
        ),
      ));
    }
    if (_workPanelIndex >= 0) {
      return _workNonMapSafeArea(_buildWorkPanel(context));
    }
    return _buildWorkMapHome(context);
  }

  Future<void> _signInFromJobs() async {
    if (_signingInFromJobs) return;
    setState(() {
      _signingInFromJobs = true;
      _jobsSignInError = null;
    });
    try {
      await widget.store.signIn(returnToJobs: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _jobsSignInError =
            'No pudimos abrir Google. Comprueba tu conexión e inténtalo de nuevo.';
      });
    } finally {
      if (mounted) setState(() => _signingInFromJobs = false);
    }
  }

  Widget _buildAvailableTab(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final onboarding = _onboarding;

    if (onboarding == null) {
      final needsLogin = widget.store.user == null;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              children: [
                Icon(
                  needsLogin ? Icons.account_circle_outlined : Icons.cloud_off_outlined,
                  size: 42,
                ),
                const SizedBox(height: 12),
                Text(
                  needsLogin
                      ? 'Inicia sesión con Google para ver Trabajos.'
                      : _error ?? 'No se pudieron cargar Trabajos.',
                  textAlign: TextAlign.center,
                ),
                if (needsLogin && _jobsSignInError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _jobsSignInError!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const ValueKey('work-auth-or-retry'),
                  onPressed: needsLogin
                      ? (_signingInFromJobs ? null : _signInFromJobs)
                      : _load,
                  icon: _signingInFromJobs && needsLogin
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(needsLogin ? Icons.login : Icons.refresh),
                  label: Text(needsLogin
                      ? 'Entrar con Google'
                      : 'Reintentar'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (onboarding.vehicles.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          GlassCard(
            child: Text(
              'Necesitas un vehículo configurado para recibir trabajos.',
            ),
          ),
        ],
      );
    }

    final selectedVehicle = _vehicleById(_selectedVehicleId);

    final vehicleReady = _vehicleReadyForWork(selectedVehicle);
    final acceptingJobs = selectedVehicle?.acceptingJobs == true;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (vehicleReady && !acceptingJobs) ...[
            const SizedBox(height: 12),
            GlassCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: appMutedColor(context).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.bedtime_outlined,
                      color: appMutedColor(context),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'Estás descansando. Activa Trabajando cuando quieras '
                        'recibir nuevas solicitudes.',
                        style: TextStyle(
                          color: appMutedColor(context),
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_error != null) ...[
            const SizedBox(height: 12),
            GlassCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.info_outline_rounded,
                      color: Colors.orange,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (vehicleReady &&
              acceptingJobs &&
              _error == null &&
              _available.isEmpty)
            GlassCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: 8,
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.work_outline_rounded,
                      size: 38,
                      color: appPrimaryColor(context),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'No hay trabajos disponibles',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Cuando aparezca una nueva solicitud, la verás aquí.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: appMutedColor(context),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (vehicleReady && acceptingJobs && _available.isNotEmpty)
            ..._available.map(
              (job) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _AvailableJobCard(
                  job: job,
                  accepting: _acceptingJobId == job.id,
                  acceptanceLocked: _acceptingJobId != null,
                  pending: _offersPending,
                  onAccept: () => _acceptJob(job),
                  position: 1,
                  total: 1,
                ),
              ),
            ),
        ],
      ),
    );
  }

  bool _companyOfferScreenOpen=false;
  List<CompanyManualTrackingJournal> _companyManualJournals=const [];
  bool _companyRealReady=false, _companyPreviewReady=false;
  String? _companyAccessActor;
  int _companyAccessRevision=0;
  bool get _companyPrivateOffersVisible => kIsWeb && widget.isVisible &&
      widget.store.conductorAgencyAccessAllowed && _companyAccessActor != null &&
      widget.store.user?.id == _companyAccessActor &&
      ((companyPrivateOffersBuildEnabled && _companyRealReady) || _companyPreviewReady);
  Future<void> _refreshCompanyDrawerAccess() async {
    if (!kIsWeb || !mounted) return;
    final actor = widget.store.user?.id;
    if (actor == null || !widget.store.conductorAgencyAccessAllowed) return;
    final revision = ++_companyAccessRevision;
    setState(() {
      _companyAccessActor = actor;
      _companyRealReady = false;
      _companyPreviewReady = false;
      _companyManualJournals=const [];
    });
    bool real = false, preview = false;
    final manualFuture=_service.companyManualTrackingList();
    try {
      real = companyPrivateOffersBuildEnabled && await _service.companyPrivateOffersReady();
      preview = !real && await _service.companyOwnerPreviewReady();
    } catch (_) {
      // An unavailable capability must not impair the existing Trabajo drawer.
      real = false;
      preview = false;
    }
    if (!mounted || revision != _companyAccessRevision ||
        widget.store.user?.id != actor) {
      return;
    }
    setState(() {
      _companyRealReady = real;
      _companyPreviewReady = preview;
    });
    final manual=await manualFuture;
    if(!mounted||revision!=_companyAccessRevision||widget.store.user?.id!=actor)return;
    setState(()=>_companyManualJournals=manual);
  }
  Widget _companyManualTrackingTile()=>ListTile(
    key:const ValueKey('company-manual-tracking-entry'),leading:const Icon(Icons.location_on_outlined,color:kPrimary),
    title:const Text('Jornadas asignadas',style:TextStyle(fontWeight:FontWeight.w800)),
    subtitle:const Text('Seguimiento privado de hoy'),trailing:const Icon(Icons.chevron_right_rounded),
    onTap:()=>unawaited(_openCompanyManualTracking()),
  );
  Future<void> _openCompanyManualTracking() async {
    if(!kIsWeb||!mounted||_companyOfferScreenOpen||_companyAccessActor!=widget.store.user?.id)return;
    final actor=widget.store.user?.id;
    bool current()=>mounted&&widget.store.user?.id==actor&&_companyOfferScreenOpen;
    _companyOfferScreenOpen=true;
    try{
      final rows=await _service.companyManualTrackingList();
      if(!mounted||!current()||rows.isEmpty)return;
      if(_workDrawerOpen)setState(()=>_workDrawerOpen=false);
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>CompanyManualTrackingScreen(
        journals:rows,current:current,share:(id,enabled)=>_setCompanyTracking(id,enabled,manual:true),
        sharing:(id)=>_companyTrackingExecutionId==id,
        canStart:()=>_operationalActiveJob()==null&&_vehicleById(_selectedVehicleId)?.acceptingJobs==false,
      )));
    }finally{
      final execution=_companyTrackingExecutionId;
      if(execution!=null){try{await _setCompanyTracking(execution,false,manual:_companyTrackingManual);}catch(_){}}
      _companyOfferScreenOpen=false;
    }
  }
  Widget _companyPrivateOffersTile()=>ListTile(
    key:const ValueKey('company-private-offers-entry'),
    leading:const Icon(Icons.local_shipping_outlined,color:kPrimary),
    title:const Text('Paquetería',style:TextStyle(fontWeight:FontWeight.w800)),
    subtitle:Text(_companyPreviewReady && !_companyRealReady ? 'Prueba privada del propietario' : 'Servicios privados de empresas'),
    trailing:const Icon(Icons.chevron_right_rounded),
    onTap:()=>unawaited(_openCompanyPrivateOffers()),
  );
  Future<void> _openCompanyPrivateOffers() async {
    if(!_companyPrivateOffersVisible||_companyOfferScreenOpen||_openScheduledScreenOpen||_privateReservationScreenOpen)return;
    final actor=widget.store.user?.id;
    bool current()=>mounted&&_companyPrivateOffersVisible&&widget.store.user?.id==actor;
    _companyOfferScreenOpen=true;
    try {
      if (_companyPreviewReady && !_companyRealReady) {
        if (!await _service.companyOwnerPreviewReady() || !mounted || !current()) {
          if (mounted) unawaited(_refreshCompanyDrawerAccess());
          return;
        }
        if (_workDrawerOpen) setState(()=>_workDrawerOpen=false);
        await Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>
          CompanyOwnFleetDayPreviewScreen(
            current:()=>current() && _companyPreviewReady && !_companyRealReady,
            mapLoader:widget.companyPreviewMapLoader,
            contactLoader:(ordinal) async {
              if(!current())return null;
              return _service.companyOwnerPreviewStop(ordinal);
            },
          )));
        return;
      }
      if(!await _service.companyPrivateOffersReady()){
        if(mounted && current()) {
          toast(context,'Solo conductores verificados con saldo disponible.');
          unawaited(_refreshCompanyDrawerAccess());
        }
        return;
      }
      if(!mounted || !current())return;
      if(_workDrawerOpen)setState(()=>_workDrawerOpen=false);
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>
        CompanyPrivateOffersScreen(
          current:current,
          load:() async {
            if(!current())throw StateError('SESSION');
            return _service.companyPrivateOffers();
          },
          respond:(id,accept,helper) async {
            if(!current())throw StateError('SESSION');
            return _service.respondCompanyPrivateOffer(id,accept,helper);
          },
          itinerary:(id) async {
            if(!current())throw StateError('SESSION');
            return _service.companyExecutionItinerary(id);
          },
          confirmDelivery:(execution,parcel,request,name,signature,photo) async {
            if(!current())throw StateError('SESSION');
            await _service.companyConfirmDelivery(execution,parcel,request,name,signature,photo);
          },
          shareLocation:_setCompanyTracking,
          transition:(id,event,helper) async {
            if(!current())throw StateError('SESSION');
            await _service.companyExecutionTransition(id,event,helper);
          },
        )));
    } finally {
      final execution=_companyTrackingExecutionId;
      if(execution!=null){
        try{await _setCompanyTracking(execution,false);}catch(_){}
      }
      _companyOfferScreenOpen=false;
    }
  }

  // Open scheduled bookings are independent from the immediate radar and the
  // private reservation inbox. No reads or notifications on native builds.
  Timer? _openScheduledPoll;
  bool _openScheduledScreenOpen = false;
  bool _openScheduledRefreshing = false;
  int _openScheduledRevision = 0;
  String? _openScheduledApprovedUser;
  List<MarketplaceOpenScheduledOffer> _openScheduledOffers = const [];

  String? _verifiedOpenScheduledClaimOwner;
  Map<String, MarketplaceOpenScheduledClaimMarker> _verifiedOpenScheduledClaims = const {};

  bool get _hasBlockingScheduledJobs => marketplaceHasBlockingScheduledJobs(
        jobs: _scheduled,
        verifiedOpenClaims: marketplaceOpenScheduledOffersBuildEnabled &&
                _verifiedOpenScheduledClaimOwner == widget.store.user?.id
            ? _verifiedOpenScheduledClaims : const {},
        now: DateTime.now(),
      );

  Future<void> _refreshOpenScheduledClaimMarkers(String? actor) async {
    // A failed read leaves the existing fail-closed rule for all scheduled jobs.
    if (!marketplaceOpenScheduledOffersBuildEnabled || actor == null ||
        _scheduled.isEmpty || widget.store.user?.id != actor) {
      return;
    }
    try {
      final claims = await _service.myOpenScheduledClaimMarkers();
      if (!mounted || widget.store.user?.id != actor) return;
      setState(() {
        _verifiedOpenScheduledClaimOwner = actor;
        _verifiedOpenScheduledClaims = claims;
      });
    } catch (_) {
      if (!mounted || widget.store.user?.id != actor) return;
      setState(() {
        _verifiedOpenScheduledClaimOwner = null;
        _verifiedOpenScheduledClaims = const {};
      });
    }
  }

  bool get _openScheduledOffersReady =>
      marketplaceOpenScheduledOffersBuildEnabled &&
      widget.isVisible &&
      widget.store.conductorAgencyAccessAllowed &&
      widget.store.user?.id != null &&
      widget.store.user?.id == _openScheduledApprovedUser;

  List<MarketplaceOpenScheduledOffer> get _compatibleOpenScheduledOffers {
    final vehicle = _vehicleById(_selectedVehicleId);
    if (!_openScheduledOffersReady || vehicle == null) return const [];
    return marketplaceCurrentOpenScheduledOffers(
      _openScheduledOffers, now: DateTime.now(), vehicle: vehicle,
    );
  }

  int get _openScheduledOfferCount => _compatibleOpenScheduledOffers.length;

  void _refreshOpenScheduledOffersSignal() =>
      unawaited(_refreshOpenScheduledOffers());

  Future<void> _refreshOpenScheduledOffers() async {
    if (!marketplaceOpenScheduledOffersBuildEnabled || !mounted ||
        !widget.isVisible || _openScheduledRefreshing ||
        _openScheduledScreenOpen) {
      return;
    }
    final actor = widget.store.user?.id;
    if (actor == null || !widget.store.conductorAgencyAccessAllowed) {
      if (_openScheduledApprovedUser != null || _openScheduledOffers.isNotEmpty) {
        setState(() {
          _openScheduledApprovedUser = null;
          _openScheduledOffers = const [];
        });
      }
      return;
    }
    final revision = ++_openScheduledRevision;
    _openScheduledRefreshing = true;
    bool current() => mounted && widget.isVisible &&
        revision == _openScheduledRevision && widget.store.user?.id == actor &&
        widget.store.conductorAgencyAccessAllowed;
    try {
      final ready = await _service.openScheduledOffersReady();
      if (!current()) return;
      if (!ready) {
        setState(() {
          _openScheduledApprovedUser = null;
          _openScheduledOffers = const [];
        });
        return;
      }
      final rows = await _service.openScheduledOffers();
      if (!current()) return;
      setState(() {
        _openScheduledApprovedUser = actor;
        _openScheduledOffers = rows;
      });
      _maybeOpenScheduledOfferFromPush();
    } catch (_) {
      if (!current()) return;
      setState(() {
        _openScheduledApprovedUser = null;
        _openScheduledOffers = const [];
      });
    } finally {
      _openScheduledRefreshing = false;
    }
  }

  void _maybeOpenScheduledOfferFromPush() {
    final id = _openScheduledOfferPushId.value;
    if (id == null || !_openScheduledOffersReady ||
        _openScheduledScreenOpen || _privateReservationScreenOpen ||
        _selectedVehicleId == null ||
        _workOnboardingUserId != widget.store.user?.id) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_openScheduledOffersReady ||
          _openScheduledScreenOpen || _privateReservationScreenOpen ||
          _openScheduledOfferPushId.value != id) {
        return;
      }
      unawaited(_openAvailableScheduledOffers(targetId: id));
    });
  }

  Widget _openScheduledOffersTile() {
    final count = _openScheduledOfferCount;
    return ListTile(
      key: const ValueKey('open-scheduled-offers-entry'),
      leading: const Icon(Icons.event_available_outlined, color: kPrimary),
      title: const Text('Reservas disponibles',
        style: TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(count == 0
          ? 'Consulta los servicios programados'
          : '$count ${count == 1 ? "reserva compatible" : "reservas compatibles"}'),
      trailing: Badge(
        isLabelVisible: count > 0,
        label: Text(count > 99 ? '99+' : '$count'),
        child: const Icon(Icons.chevron_right_rounded),
      ),
      onTap: () => unawaited(_openAvailableScheduledOffers()),
    );
  }

  Future<void> _openAvailableScheduledOffers({String? targetId}) async {
    if (!_openScheduledOffersReady || _openScheduledScreenOpen ||
        _privateReservationScreenOpen) {
      return;
    }
    final actor = widget.store.user?.id;
    final vehicle = _vehicleById(_selectedVehicleId);
    bool current() => mounted && _openScheduledOffersReady &&
        widget.store.user?.id == actor &&
        _selectedVehicleId == vehicle?.id;
    _openScheduledScreenOpen = true;
    MarketplaceOpenScheduledOfferClaim? result;
    try {
      if (!await _service.openScheduledOffersReady()) return;
      if (!mounted || !current()) return;
      if (_workDrawerOpen && mounted) setState(() => _workDrawerOpen = false);
      if (targetId != null && _openScheduledOfferPushId.value == targetId) {
        _openScheduledOfferPushId.value = null;
      }
      result = await Navigator.of(context).push<MarketplaceOpenScheduledOfferClaim>(
        MaterialPageRoute<MarketplaceOpenScheduledOfferClaim>(
          builder: (screenContext) => MarketplaceOpenScheduledOffersScreen(
            targetId: targetId,
            vehicle: vehicle,
            accessCurrent: current,
            loadOffers: () async {
              if (!current() || !await _service.openScheduledOffersReady()) {
                if (mounted && widget.store.user?.id == actor) {
                  setState(() {
                    _openScheduledApprovedUser = null;
                    _openScheduledOffers = const [];
                  });
                }
                throw StateError('Acceso a reservas no confirmado.');
              }
              final rows = await _service.openScheduledOffers();
              if (!current()) throw StateError('La sesión cambió.');
              return rows;
            },
            claimOffer: (offerId) async {
              if (!current() || vehicle == null) {
                throw StateError('Selecciona un vehículo activo en Trabajos.');
              }
              try {
                return await _service.claimOpenScheduledOffer(offerId, vehicle.id);
              } catch (_) {
                // A timeout may have committed. Never announce success from an
                // error, but reload the authoritative agenda for reconciliation.
                if (mounted && widget.store.user?.id == actor) {
                  unawaited(_loadScope('scheduled'));
                }
                rethrow;
              }
            },
            onAccepted: (claim) {
              if (current()) Navigator.of(screenContext).pop(claim);
            },
          ),
        ),
      );
      if (result != null && current()) {
        await _loadScope('scheduled');
        if (!mounted || widget.store.user?.id != actor) return;
        unawaited(_reloadPrivateAgenda());
        unawaited(_loadAvailable());
        _openWorkPanel(1);
        toast(context, 'Reserva confirmada. Consulta Programados.');
      }
    } finally {
      _openScheduledScreenOpen = false;
      if (mounted) {
        unawaited(_refreshOpenScheduledOffers());
        _queueScheduledAssignmentPush();
      }
    }
  }

  List<Map<String, dynamic>>? _privateAgenda;
  bool _agendaFailed = false;
  int _agendaRevision = 0;

  Future<void> _reloadPrivateAgenda() async {
    if (!mounted || !_privateReservationsReady || !widget.isVisible) return;
    final actor = _privateReservationsApprovedUser;
    final revision = ++_agendaRevision;
    bool current() => mounted && revision == _agendaRevision &&
        _privateReservationsReady && actor == widget.store.user?.id;
    try {
      final rows = await _service.scheduledAssignments();
      if (!current()) return;
      setState(() {
        _privateAgenda = rows.where((row) => row['driver_id'] == actor).toList();
        _agendaFailed = false;
      });
    } catch (_) {
      if (!current()) return;
      setState(() {
        _privateAgenda = null;
        _agendaFailed = true;
      });
    }
  }

  bool _privateReservationScreenOpen = false;
  String? _privateReservationsApprovedUser;
  int _privateReservationAccessRequest = 0;

  bool get _privateReservationsReady =>
      _marketplacePrivateReservationsEnabled &&
      widget.store.conductorAgencyAccessAllowed &&
      widget.store.user?.id != null &&
      widget.store.user?.id == _privateReservationsApprovedUser;

  void _refreshPrivateReservationAccess() {
    if (_privateReservationScreenOpen && _scheduledAssignmentPushId.value == null) return;
    unawaited(_verifyPrivateReservationAccess());
  }

  Future<bool> _verifyPrivateReservationAccess({bool openPending = true}) async {
    final request = ++_privateReservationAccessRequest;
    ++_agendaRevision;
    final user = widget.store.user?.id;
    if (_privateReservationsApprovedUser != null && mounted) {
      setState(() {
        _privateReservationsApprovedUser = null;
        _privateAgenda = null;
        _agendaFailed = false;
      });
    }
    if (!_marketplacePrivateReservationsEnabled ||
        !widget.isVisible ||
        user == null ||
        !widget.store.conductorAgencyAccessAllowed) {
      return false;
    }
    final ready = await _service.scheduledAssignmentsReady();
    if (!mounted ||
        request != _privateReservationAccessRequest ||
        widget.store.user?.id != user ||
        !widget.store.conductorAgencyAccessAllowed ||
        !ready) {
      return false;
    }
    setState(() => _privateReservationsApprovedUser = user);
    if (openPending) {
      if (_scheduledAssignmentPushId.value == null) unawaited(_reloadPrivateAgenda());
      _queueScheduledAssignmentPush();
    }
    return true;
  }

  void _queueScheduledAssignmentPush() {
    if (!_privateReservationsReady || _scheduledAssignmentPushId.value == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.isVisible || widget.store.user == null ||
          !_privateReservationsReady || _privateReservationScreenOpen) {
        return;
      }
      final id = _scheduledAssignmentPushId.value;
      if (id == null) return;
      unawaited(_openPrivateReservations(targetId: id));
    });
  }

  VoidCallback? _confirmedReservationMap(Map<String, dynamic>? row) {
    if (!_privateReservationsReady || row == null) return null;
    final driverId = _marketText(row['driver_id']);
    final pickup = _bookingPoint(row, 'origin');
    final destination = _bookingPoint(row, 'destination');
    if (driverId == null || driverId != widget.store.user?.id ||
        pickup == null || destination == null ||
        (pickup.lat == destination.lat && pickup.lon == destination.lon)) {
      return null;
    }
    return () {
      if (!mounted || !_privateReservationsReady ||
          driverId != widget.store.user?.id) {
        return;
      }
      unawaited(Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => _BookingRouteScreen(
          pickup: pickup,
          destination: destination,
          driverId: driverId,
          price: _marketInt(row['price_cup']),
          vehicle: _marketText(row['vehicle_code']),
        ),
      )));
    };
  }

  Future<void> _openPrivateReservations({String? targetId, bool confirmedOnly = false}) async {
    if (_privateReservationScreenOpen || _openScheduledScreenOpen ||
        !_privateReservationsReady) {
      return;
    }
    _privateReservationScreenOpen = true;
    try {
      if (!await _verifyPrivateReservationAccess(openPending: false) || !mounted) {
        return;
      }
      if (targetId != null && _scheduledAssignmentPushId.value == targetId) {
        _scheduledAssignmentPushId.value = null;
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => MarketplaceScheduledAssignmentsScreen(
          targetId: targetId,
          confirmedOnly: confirmedOnly,
          pendingOnly: targetId == null && !confirmedOnly,
          loadAssignments: _service.scheduledAssignments,
          respond: _service.respondToScheduledAssignment,
          confirmCommercial: (reservationId) async {
            final vehicleId = _selectedVehicleId;
            if (vehicleId == null) throw StateError('Selecciona un vehículo en Trabajos.');
            await _service.confirmCommercialScheduledAssignment(reservationId, vehicleId);
            if (mounted) unawaited(_loadScope('scheduled'));
          },
        ),
      ));
    } finally {
      _privateReservationScreenOpen = false;
      if (mounted) {
        unawaited(_reloadPrivateAgenda());
        _queueScheduledAssignmentPush();
        unawaited(_refreshOpenScheduledOffers());
      }
    }
  }

  Widget _buildAssignedTab(
    BuildContext context, {
    required String scope,
    required IconData icon,
    required String emptyTitle,
    required String emptyMessage,
  }) {
    final jobs = _jobsForScope(scope);
    final loading = _loadingScopes.contains(scope);
    final error = _scopeErrors[scope];

    final showAgenda = scope == 'scheduled' && _privateReservationsReady;
    final agencyCount = marketplaceAgencyReservationCount(
      _privateAgenda, widget.store.user?.id, pendingOnly: false,
    );
    return RefreshIndicator(
      onRefresh: () async {
        if (showAgenda) unawaited(_reloadPrivateAgenda());
        if (scope == 'scheduled') unawaited(_refreshOpenScheduledOffers());
        await _loadScope(scope);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (scope == 'scheduled' && _openScheduledOffersReady) ...[
            GlassCard(child: _openScheduledOffersTile()),
            const SizedBox(height: 12),
          ],
          if (showAgenda && agencyCount > 0) ...[
            _BookingAgenda(
              key: const ValueKey('work-private-scheduled-assignments'),
              rows: _privateAgenda,
              failed: _agendaFailed,
              retry: () => unawaited(_reloadPrivateAgenda()),
              open: (confirmed) => unawaited(_openPrivateReservations(confirmedOnly: confirmed)),
            ),
            const SizedBox(height: 12),
          ],
          if (loading && jobs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (error != null) ...[
              GlassCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline_rounded),
                    const SizedBox(width: 10),
                    Expanded(child: Text(error)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (jobs.isEmpty && (!showAgenda || _agendaFailed ||
                (_privateAgenda != null && agencyCount == 0)))
              GlassCard(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  child: Column(
                    children: [
                      Icon(icon, size: 42, color: appPrimaryColor(context)),
                      const SizedBox(height: 12),
                      Text(
                        emptyTitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        emptyMessage,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: appMutedColor(context),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...jobs.map(
                (job) {
                  final reservation = showAgenda && _privateReservationsReady
                      ? marketplaceAcceptedReservationForJob(job.id, _privateAgenda)
                      : null;
                  final ownMarker = scope == 'scheduled' &&
                      _verifiedOpenScheduledClaimOwner == widget.store.user?.id
                      ? _verifiedOpenScheduledClaims[job.id] : null;
                  final openMarker = ownMarker != null &&
                      ownMarker.pickupAt.isAfter(DateTime.now().toUtc()) &&
                      job.scheduledFor?.isAtSameMomentAs(ownMarker.pickupAt) == true &&
                      job.status == 'accepted' ? ownMarker : null;
                  final waypoints = openMarker?.waypoints;
                  final completeItinerary = openMarker != null &&
                      waypoints != null && waypoints.length == (job.stopCount ?? 0);
                  return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _AssignedJobCard(
                    agencyReservation: reservation != null || openMarker != null,
                    scheduledWaypoints: completeItinerary ? waypoints : null,
                    incompleteItinerary: openMarker != null && !completeItinerary,
                    onPreview: marketplaceOpenScheduledOffersBuildEnabled &&
                            scope == 'scheduled' && (job.stopCount ?? 0) > 0
                        ? null
                        : openMarker == null || (completeItinerary && waypoints.isEmpty)
                          ? _confirmedReservationMap(reservation) : null,
                    job: job,
                    scope: scope,
                    scheduledCubaLabel: openMarker?.pickupLocal != null
                        ? '${openMarker!.pickupLocal} · Cuba'
                        : showAgenda
                          ? marketplaceScheduledJobHavanaLabel(job.id, _privateAgenda)
                          : null,
                    cancellationDetail: _cancellationDetails[job.id],
                    busy: _busyJobId == job.id ||
                        _autoEnRouteInFlight.contains(job.id),
                    showMap: scope == 'active',
                    manualFinishAction: scope == 'active'
                        ? _manualFinishAction(job)
                        : null,
                    onContact:
                        scope == 'history' ? null : () => _contactJob(job),
                    onAdvance: scope == 'active' &&
                            _marketplaceJobPrimaryAction(job) != null
                        ? () => _advanceJob(job)
                        : null,
                    onCancel: scope != 'history' &&
                            _marketplaceJobCanDriverCancel(job)
                        ? () => _cancelJob(job)
                        : null,
                    onRating: scope == 'history' &&
                            job.status == 'settled' &&
                            !_ratedHistoryJobs.contains(job.id) &&
                            !_ratings.any(
                              (r) => r.jobId == job.id && r.givenStars != null,
                            )
                        ? () => _rateHistoryJob(job)
                        : null,
                  ),
                );
                },
              ),
            if (scope == 'history' && _historyMoreError != null)
              Text(_historyMoreError!),
            if (scope == 'history' && _historyHasMore)
              TextButton(
                key: const ValueKey('marketplace-history-more'),
                onPressed: _loadingMoreHistory ? null : _loadMoreHistory,
                child: Text(
                  _loadingMoreHistory ? 'Cargando…' : 'Cargar más historial',
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// Customer requirements must stay visible before acceptance and during the ride.
class _CustomerServiceSpecifications extends StatelessWidget {
  const _CustomerServiceSpecifications({
    this.compact = false,
    this.notes,
    this.passengers,
    this.weight,
    this.volume,
    this.length,
    this.width,
    this.height,
    this.bodyType,
    this.loadHelp = false,
    this.unloadHelp = false,
    this.urgent = false,
    this.stopCount,
  });

  final bool compact;
  final String? notes;
  final int? passengers;
  final double? weight, volume, length, width, height;
  final String? bodyType;
  final bool loadHelp, unloadHelp, urgent;
  final int? stopCount;

  String _quantity(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();

  @override
  Widget build(BuildContext context) {
    final lines = <String>[
      if (passengers != null && passengers! > 0)
        '${passengers!} pasajero(s)',
      if (weight != null && weight! > 0) 'Peso: ${_quantity(weight!)} kg',
      if (volume != null && volume! > 0) 'Volumen: ${_quantity(volume!)} m³',
      if (length != null && length! > 0) 'Largo: ${_quantity(length!)} cm',
      if (width != null && width! > 0) 'Ancho: ${_quantity(width!)} cm',
      if (height != null && height! > 0) 'Alto: ${_quantity(height!)} cm',
      if (bodyType?.trim().isNotEmpty == true) 'Carrocería: ${bodyType!.trim()}',
      if (loadHelp) 'Requiere ayuda para cargar',
      if (unloadHelp) 'Requiere ayuda para descargar',
      if (urgent) 'Servicio urgente',
      if (stopCount != null && stopCount! > 0) 'Paradas adicionales: $stopCount',
    ];
    final comment = notes?.trim() ?? '';
    if (lines.isEmpty && comment.isEmpty) return const SizedBox.shrink();
    if (compact) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (lines.isNotEmpty)
            Text(lines.join(' · '), style: const TextStyle(fontSize: 13)),
          if (comment.isNotEmpty) ...[
            const SizedBox(height: 5),
            const Text('Notas del cliente', style: TextStyle(
              color: _bookingGold, fontSize: 12, fontWeight: FontWeight.w800)),
            Text(comment, key: const ValueKey('work-customer-notes'),
              style: const TextStyle(fontSize: 13), softWrap: true),
          ],
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF58E6B3).withValues(alpha: .08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF58E6B3).withValues(alpha: .30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.assignment_outlined, size: 16, color: Color(0xFF58E6B3)),
                SizedBox(width: 7),
                Expanded(child: Text('Especificaciones del servicio', style: TextStyle(fontWeight: FontWeight.w800))),
              ],
            ),
            for (final line in lines)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(line)),
            if (comment.isNotEmpty) ...[
              const SizedBox(height: 7),
              const Text('Notas del cliente', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(comment, key: const ValueKey('work-customer-notes'), softWrap: true),
            ],
          ],
        ),
      ),
    );
  }
}

class _RidePaymentLabel extends StatelessWidget {
  const _RidePaymentLabel({required this.method, super.key});

  final String? method;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(
            method == 'transfer'
                ? Icons.account_balance_outlined
                : method == 'cash'
                    ? Icons.payments_outlined
                    : Icons.help_outline_rounded,
            size: 17,
            color: appPrimaryColor(context),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Pago: ${marketplaceRidePaymentLabel(method)}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: appPrimaryColor(context),
              ),
            ),
          ),
        ],
      );
}

// Explicit navigation: changing the displayed offer never accepts or rejects it.
class _AvailableJobsNavigator extends StatefulWidget {
  const _AvailableJobsNavigator({
    required this.jobs,
    required this.acceptingJobId,
    required this.pending,
    required this.onAccept,
    super.key,
  });

  final List<MarketplaceAvailableJob> jobs;
  final String? acceptingJobId;
  final bool pending;
  final ValueChanged<MarketplaceAvailableJob> onAccept;

  @override
  State<_AvailableJobsNavigator> createState() => _AvailableJobsNavigatorState();
}

class _AvailableJobsNavigatorState extends State<_AvailableJobsNavigator> {
  String? _selectedJobId;

  @override
  void initState() {
    super.initState();
    _selectedJobId = widget.jobs.isEmpty ? null : widget.jobs.first.id;
  }

  @override
  void didUpdateWidget(covariant _AvailableJobsNavigator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.jobs.any((job) => job.id == _selectedJobId)) {
      _selectedJobId = widget.jobs.isEmpty ? null : widget.jobs.first.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.jobs.isEmpty) return const SizedBox.shrink();
    final found = widget.jobs.indexWhere((job) => job.id == _selectedJobId);
    final index = found < 0 ? 0 : found;
    final job = widget.jobs[index];
    final locked = widget.acceptingJobId != null;
    void select(int next) => setState(() => _selectedJobId = widget.jobs[next].id);

    return Align(
      alignment: Alignment.bottomCenter,
      child: _AvailableJobCard(
        key: ValueKey('work-map-offer-${job.id}'),
        job: job,
        accepting: widget.acceptingJobId == job.id,
        acceptanceLocked: locked,
        pending: widget.pending,
        onAccept: () => widget.onAccept(job),
        position: index + 1,
        total: widget.jobs.length,
        onPrevious: !locked && index > 0 ? () => select(index - 1) : null,
        onNext: !locked && index + 1 < widget.jobs.length
            ? () => select(index + 1)
            : null,
      ),
    );
  }
}

class _AvailableJobCard extends StatefulWidget {
  const _AvailableJobCard({
    required this.job,
    required this.accepting,
    required this.acceptanceLocked,
    required this.pending,
    required this.onAccept,
    required this.position,
    required this.total,
    this.onPrevious,
    this.onNext,
    super.key,
  });

  final MarketplaceAvailableJob job;
  final bool accepting;
  final bool acceptanceLocked;
  final bool pending;
  final VoidCallback onAccept;
  final int position;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  State<_AvailableJobCard> createState() => _AvailableJobCardState();
}

class _AvailableJobCardState extends State<_AvailableJobCard> {
  bool _detailsExpanded = false;

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final origin = job.originText?.trim().isNotEmpty == true
        ? job.originText!
        : 'Origen no disponible';
    final destination = job.destinationText?.trim().isNotEmpty == true
        ? job.destinationText!
        : 'Destino no disponible';

    return _WorkMapGlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                job.isComfort ? Icons.diamond_outlined : Icons.local_taxi_rounded,
                color: job.isComfort
                    ? const Color(0xFFFFD326)
                    : const Color(0xFF68B4FF),
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _marketplaceJobServiceLabel(job.serviceCode, isComfort: job.isComfort),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    _marketplaceMoneyLabel(job.finalPrice, job.currency),
                    key: ValueKey('work-map-offer-price-${job.id}'),
                    style: const TextStyle(
                      color: Color(0xFF58E6B3),
                      fontWeight: FontWeight.w900,
                      fontSize: 21,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (widget.total > 1)
            SizedBox(
              height: 44,
              child: Row(
                key: const ValueKey('work-map-offer-navigation'),
                children: [
                  Expanded(
                    child: TextButton(
                      key: const ValueKey('work-map-offer-previous'),
                      onPressed: widget.onPrevious,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF98D4FF),
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.chevron_left_rounded, size: 18),
                            Text('Anterior', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${widget.position} de ${widget.total} viajes',
                        key: const ValueKey('work-map-offer-count'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFFADC8D2),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      key: const ValueKey('work-map-offer-next'),
                      onPressed: widget.onNext,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF98D4FF),
                        minimumSize: Size.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Siguiente', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            Icon(Icons.chevron_right_rounded, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 5),
          _RidePaymentLabel(
            key: ValueKey('work-map-offer-payment-${job.id}'),
            method: job.ridePaymentMethod,
          ),
          if ((job.commissionAmount ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Comisión: ${_marketplaceMoneyLabel(job.commissionAmount!, job.currency)}'
                ' · Neto estimado: ${_marketplaceMoneyLabel(job.finalPrice - job.commissionAmount!, job.currency)}',
                key: ValueKey('work-map-offer-commission-${job.id}'),
                style: const TextStyle(fontSize: 12, color: Color(0xFFADC8D2)),
              ),
            ),
          const Divider(height: 16),
          Flexible(
            fit: FlexFit.loose,
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _WorkMapLocationRow(
                    pickup: true,
                    address: origin,
                    expanded: _detailsExpanded,
                  ),
                  const SizedBox(height: 6),
                  _WorkMapLocationRow(
                    pickup: false,
                    address: destination,
                    expanded: _detailsExpanded,
                  ),
                  if (_detailsExpanded) ...[
                    const Divider(height: 12),
                    Text(
                      job.scheduledFor == null
                          ? 'Solicitud para ahora'
                          : 'Programado: ${_marketplaceJobDateLabel(job.scheduledFor)}',
                    ),
                  ],
                  if (_detailsExpanded)
                    _CustomerServiceSpecifications(
                      notes: job.customerNotes,
                      passengers: job.passengerCount,
                      weight: job.cargoWeightKg,
                      volume: job.cargoVolumeM3,
                      length: job.cargoLengthCm,
                      width: job.cargoWidthCm,
                      height: job.cargoHeightCm,
                      bodyType: job.requiredBodyType,
                      loadHelp: job.loadHelp,
                      unloadHelp: job.unloadHelp,
                      urgent: job.urgent,
                      stopCount: job.stopCount,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              key: ValueKey('work-map-offer-accept-${job.id}'),
              onPressed: widget.acceptanceLocked && !widget.accepting
                   ? null
                   : widget.onAccept,
              icon: widget.accepting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(widget.pending ? Icons.refresh : Icons.check_circle_outline),
              label: Text(
                widget.accepting
                    ? 'Aceptando...'
                    : widget.pending
                        ? 'Pendiente · Actualizar'
                        : _marketplaceJobStartsNow(job)
                        ? 'Aceptar e ir a buscar'
                        : 'Aceptar trabajo',
              ),
            ),
          ),
          TextButton.icon(
            key: ValueKey('work-map-offer-toggle-${job.id}'),
            onPressed: () =>
                setState(() => _detailsExpanded = !_detailsExpanded),
            icon: Icon(
              _detailsExpanded
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded,
              size: 18,
            ),
            label: Text(
              _detailsExpanded
                  ? 'Ocultar detalles'
                  : job.customerNotes?.trim().isNotEmpty == true
                      ? 'Más detalles · notas del cliente'
                      : 'Más detalles',
            ),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              alignment: Alignment.center,
              foregroundColor: const Color(0xFF66B7FF),
            ),
          ),
        ],
      ),
    );
  }
}
