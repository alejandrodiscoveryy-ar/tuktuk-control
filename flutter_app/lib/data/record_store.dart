part of '../main.dart';

enum ConductorAppAccessState { checking, allowed, suspended, unavailable }

enum ConductorSyncIndicator { checking, synchronized, pending, syncing, offline, signedOut }

@visibleForTesting
ConductorSyncIndicator conductorSyncIndicator({
  required bool authenticated,
  required ConductorAppAccessState access,
  required bool syncing,
  bool quiet = false,
  required bool failed,
  required int pending,
  required bool hasLastSync,
}) {
  if (!authenticated) return ConductorSyncIndicator.signedOut;
  if (access == ConductorAppAccessState.checking) return ConductorSyncIndicator.checking;
  if (access != ConductorAppAccessState.allowed || failed) {
    return ConductorSyncIndicator.offline;
  }
  if (syncing && !quiet) return ConductorSyncIndicator.syncing;
  if (pending > 0 || !hasLastSync) return ConductorSyncIndicator.pending;
  return ConductorSyncIndicator.synchronized;
}

@visibleForTesting
bool conductorRoutineSyncDue({
  required bool hasPending,
  required bool requiresRecovery,
  required bool failed,
  required bool historyVerified,
  required Duration? sinceLastSync,
  required Duration interval,
}) => hasPending || requiresRecovery || failed || !historyVerified ||
    sinceLastSync == null || sinceLastSync >= interval;

@visibleForTesting
bool conductorLocalAccessBlocked({
  required bool suspensionCached,
  required ConductorAppAccessState access,
}) => suspensionCached || access == ConductorAppAccessState.suspended;

enum ExchangeRateDirection { up, down, same }

/// Proyección pura. Las lecturas manuales son absolutas; solo los trabajos
/// con distancia fuente válida generan odómetros derivados. Jamás reescribe
/// ingresos ni inventa distancias a partir de lecturas manuales.
Map<String, double> marketplaceRebasedOdometers(Iterable<DailyRecord> records) {
  final timeline = records.where((r) => !r.isDeleted).toList()
    ..sort((a, b) {
      final order = a.date.compareTo(b.date);
      if (order != 0) return order;
      // Una anotación manual del día es referencia antes de las carreras
      // cuando no se dispone de una hora específica en su fecha.
      if (a.isMarketplaceJobIncome != b.isMarketplaceJobIncome) {
        return a.isMarketplaceJobIncome ? 1 : -1;
      }
      return a.id.compareTo(b.id);
    });
  var baseline = 0.0;
  final values = <String, double>{};
  for (final record in timeline) {
    if (!record.isMarketplaceJobIncome) {
      if (record.odometer > 0 && record.odometer.isFinite) {
        baseline = record.odometer;
      }
      continue;
    }
    final km = record.marketplaceDistanceKm;
    if (km == null || !km.isFinite || km < 0) continue;
    baseline += km;
    values[record.id] = baseline;
  }
  return values;
}

double marketplaceIncomeOdometerFromHistory({
  required Iterable<DailyRecord> records,
  double? distanceKm,
}) {
  DailyRecord? previous;

  for (final record in records) {
    if (record.isDeleted || record.odometer <= 0) continue;

    if (previous == null) {
      previous = record;
      continue;
    }

    final dateOrder = record.date.compareTo(previous.date);
    if (dateOrder > 0 ||
        (dateOrder == 0 && record.updatedAt.isAfter(previous.updatedAt))) {
      previous = record;
    }
  }

  final previousOdometer = previous?.odometer ?? 0;
  final tripDistance = distanceKm != null && distanceKm > 0 ? distanceKm : 0.0;

  return previousOdometer + tripDistance;
}

bool marketplaceRebaseNeedsUpdate(DailyRecord record, double targetOdometer) =>
    !record.isDeleted &&
    record.isMarketplaceJobIncome &&
    (record.odometer - targetOdometer).abs() >= 0.000001;

ExchangeRateDirection exchangeRateDirectionFor(
  double? previousRate,
  double currentRate,
) {
  if (previousRate == null || currentRate == previousRate) {
    return ExchangeRateDirection.same;
  }
  return currentRate > previousRate
      ? ExchangeRateDirection.up
      : ExchangeRateDirection.down;
}

class RecordStore extends ChangeNotifier {
  static const _licenseValidationInterval = Duration(minutes: 15);
  static const _licenseRetryInterval = Duration(minutes: 2);
  static const _resumeRefreshMinInterval = Duration(minutes: 5);
  Duration get _automaticSyncInterval => runtimeConfig.duration('sync_interval_seconds');
  Duration get _financialAuditInterval => runtimeConfig.duration('financial_audit_seconds');
  static const _welcomeCompletedKey = 'welcomeCompletedV2';

  RecordStore({
    PushTokenRegistrationCoordinator? pushTokenCoordinator,
    AppLinks? referralAppLinks,
  }) : _pushTokenCoordinator = pushTokenCoordinator {
    _licenseService = SupabaseLicenseService(client: _supabase, cache: _meta);
    _whatsAppSettingsService = WhatsAppSettingsService(
      projectId: _projectId,
      cache: HiveWhatsAppSettingsCache(_meta),
      loadRemote: (projectId) => _supabase.rpc(
        'get_public_whatsapp_settings',
        params: {'target_project_id': projectId},
      ),
    );
    _referralRemoteService = ReferralRemoteService(_supabase);
    _pendingReferralClaims = PendingReferralClaimController(
      HivePendingReferralCodeStore(_meta),
    );
    if (!kIsWeb && referralAppLinks != null) {
      _referralLinkListener = ReferralLinkListener(
        appLinks: referralAppLinks,
        onUri: _captureReferralUri,
      );
    }
    _initialReferralCapture = kIsWeb
        ? _pendingReferralClaims.capture(Uri.base)
        : (_referralLinkListener?.start() ?? Future<void>.value()).then(
            (_) => false,
          );
    whatsAppSettings = _whatsAppSettingsService.cachedSettings();
    _supabaseGateway = SupabaseSyncGateway(
      client: _supabase,
      payloadFor: _payloadForOperation,
    );
    _syncCoordinator = SyncCoordinator(
      queue: _syncQueue,
      gateway: _supabaseGateway,
    );
    _restoreCachedProjectIdentity();
    _restoreCachedIdentityAndLicense();
    _restoreCachedExchangeRate();
    final blockedUser = _meta.get(_conductorAppBlockedUserKey)?.toString();
    _blockedConductorUserId =
        blockedUser == null || blockedUser.isEmpty ? null : blockedUser;
    if (_supabase.auth.currentUser == null) {
      conductorAppAccessState = _blockedConductorUserId == null
          ? ConductorAppAccessState.allowed
          : ConductorAppAccessState.suspended;
    }
    _conductorAppAccessTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (initialized && _supabase.auth.currentUser != null &&
          _conductorAccessRetryTimer?.isActive != true) {
        unawaited(refreshConductorAppAccess());
      }
    });
    _authSubscription = _supabase.auth.onAuthStateChange.listen((state) {
      final nextUser = state.session?.user;
      if (!initialized) {
        _hasPendingAuthState = true;
        _pendingAuthUser = nextUser;
        return;
      }
      final currentUser = user;

      // Una renovacion normal del token conserva el mismo usuario.
      // No debe reiniciar perfil, push, Realtime, licencia y sync.
      if (currentUser != null && nextUser?.id == currentUser.id) {
        user = nextUser;
        return;
      }

      unawaited(_handleAuthState(nextUser));
    }, onError: _handleAuthStreamError);
    // Adelantar la verificación mientras se terminan de preparar los datos
    // locales; no permite usar carreras hasta obtener autorización remota.
    final restoredUser = _supabase.auth.currentUser;
    if (restoredUser != null) {
      _startupAccessUserId = restoredUser.id;
      _startupAccessFuture = _checkConductorAppAccess(restoredUser);
    }
    _load();
    unawaited(_initialize());
  }

  final Box _box = Hive.box(_recordsBox);
  final Box _maintenanceBox = Hive.box(_maintenanceRecordsBox);
  final Box _meta = Hive.box(_metaBox);
  late final MarketplaceOwnPhotoCache marketplaceOwnPhotoCache =
      MarketplaceOwnPhotoCache(_meta);
  final SyncQueueStore _syncQueue = SyncQueueStore();
  final SupabaseClient _supabase = Supabase.instance.client;
  late final SupabaseSyncGateway _supabaseGateway;
  late final SyncCoordinator _syncCoordinator;
  late final SupabaseLicenseService _licenseService;
  late final WhatsAppSettingsService _whatsAppSettingsService;
  late final ReferralRemoteService _referralRemoteService;
  late final PendingReferralClaimController _pendingReferralClaims;
  late final Future<bool> _initialReferralCapture;
  ReferralLinkListener? _referralLinkListener;
  Future<void>? _pendingReferralClaimFuture;
  bool _installReferrerAttemptedThisSession = false;
  Timer? _referralRetryTimer;
  Timer? _installReferrerRetryTimer;
  int _installReferrerFailures = 0;
  bool _disposed = false;
  bool _referralsDisposed = false;
  static const _installReferrerCheckedKey = 'referral:installReferrerChecked';
  final PushTokenRegistrationCoordinator? _pushTokenCoordinator;
  StreamSubscription<AuthState>? _authSubscription;
  bool _hasPendingAuthState = false;
  User? _pendingAuthUser;
  RealtimeChannel? _realtimeChannel;
  int _realtimeGeneration = 0;
  bool _realtimeSubscribed = false;
  Timer? _automaticSyncTimer;
  Timer? _conductorAppAccessTimer;
  Future<bool>? _conductorAppAccessRequest;
  String? _conductorAppAccessRequestUserId;
  Timer? _conductorAccessRetryTimer;
  int _conductorAccessFailures = 0;
  bool get conductorAccessChecking => _conductorAppAccessRequest != null;

  void _resetConductorAccessRetry() {
    _conductorAccessRetryTimer?.cancel();
    _conductorAccessRetryTimer = null;
    _conductorAccessFailures = 0;
  }

  void _scheduleConductorAccessRetry(String userId) {
    if (_disposed || _supabase.auth.currentUser?.id != userId ||
        conductorAppAccessState == ConductorAppAccessState.suspended ||
        _conductorAccessRetryTimer?.isActive == true) {
      return;
    }
    // Stagger automatic recovery across devices; manual retry remains available.
    const delays = [5, 15, 30, 60, 120];
    final seconds = delays[min(_conductorAccessFailures, delays.length - 1)] +
        Random().nextInt(6);
    _conductorAccessFailures++;
    _conductorAccessRetryTimer = Timer(Duration(seconds: seconds), () {
      _conductorAccessRetryTimer = null;
      if (!_disposed && _supabase.auth.currentUser?.id == userId &&
          conductorAppAccessState == ConductorAppAccessState.unavailable) {
        unawaited(refreshConductorAppAccess());
      }
    });
  }
  Future<bool>? _startupAccessFuture;
  String? _startupAccessUserId;
  static const _conductorAppBlockedUserKey = 'conductorAppBlockedUser';
  String? _blockedConductorUserId;
  ConductorAppAccessState conductorAppAccessState =
      ConductorAppAccessState.checking;
  String? conductorAppSuspensionReason;
  bool get conductorAppAuthenticated =>
      _supabase.auth.currentUser != null;
  bool get conductorAppAccessGateVisible => conductorLocalAccessBlocked(
        suspensionCached: _blockedConductorUserId != null,
        access: conductorAppAccessState,
      );
  bool get conductorAgencyAccessAllowed =>
      !conductorAppAccessGateVisible &&
      user != null &&
      conductorAppAccessState == ConductorAppAccessState.allowed &&
      _supabase.auth.currentUser?.id == user?.id;
  bool get conductorLocalOnly =>
      !conductorAppAccessGateVisible &&
      (conductorAppAuthenticated || user != null) &&
      !conductorAgencyAccessAllowed;
  bool _syncFailed = false;
  bool _quietSync = false;
  final _syncClock = Stopwatch()..start();
  Duration? _lastSuccessfulSync;
  Duration? _lastFinancialAudit;
  ConductorSyncIndicator get syncIndicator => conductorSyncIndicator(
        authenticated: conductorAppAuthenticated && user != null,
        access: conductorAppAccessState,
        syncing: syncing,
        quiet: _quietSync,
        failed: _syncFailed,
        pending: pendingSyncCount + (financialHistoryMismatch ? 1 : 0),
        hasLastSync: lastSyncAt != null &&
            _historyVerifiedUserId == user?.id && !_fullRecoveryRequested &&
            financialHistoryFresh && !financialHistoryMismatch,
      );
  Timer? _syncDebounceTimer;
  Timer? _retrySyncTimer;
  int _consecutiveSyncFailures = 0;
  bool _syncRequestedWhileRunning = false;
  bool _fullRecoveryRequested = false;
  String? _historyVerifiedUserId;
  FinancialHistorySnapshot? _financialSnapshot;
  Future<void>? _financialRefresh;
  bool _financialRefreshIsRoutine = false;
  String? _financialRefreshScope;
  int _financialRefreshGeneration = 0;
  bool _financialHistoryFresh = false;

  String _financialCacheKey(String owner, String vehicle) =>
      'verifiedFinancialHistory:$owner:$vehicle';

  FinancialHistorySnapshot? get _activeFinancialSnapshot {
    final owner = user?.id;
    final vehicle = activeVehicleIdOrNull;
    if (owner == null || vehicle == null) return null;
    final snapshot = _financialSnapshot;
    if (snapshot != null && snapshot.userId == owner &&
        snapshot.vehicleId == vehicle) {
      return snapshot;
    }
    final raw = _meta.get(_financialCacheKey(owner, vehicle));
    if (raw is! Map) return null;
    try {
      final cached = FinancialHistorySnapshot.fromCache(raw,
        userId: owner, vehicleId: vehicle);
      _financialSnapshot = cached;
      _financialHistoryFresh = false;
      return cached;
    } catch (_) {
      return null;
    }
  }

  bool get financialHistoryFresh =>
      _activeFinancialSnapshot != null && _financialHistoryFresh;
  bool get financialHistoryMismatch {
    final snapshot = _activeFinancialSnapshot;
    return financialHistoryFresh && snapshot != null &&
        !snapshot.matchesLocal(records, maintenanceRecords);
  }

  Metrics get financialMetrics {
    final snapshot = _activeFinancialSnapshot;
    if (snapshot == null) return Metrics(records, maintenanceRecords);
    final queue = Hive.box(_syncQueueBox);
    bool pending(SyncEntityType type, String id, SyncStatus status) =>
        status != SyncStatus.synced ||
        queue.containsKey(HistoryRecoveryPolicy.key(type, id));
    return snapshot.withPending(
      _allDailyRecords.where((r) => r.userId == snapshot.userId &&
          r.vehicleId == snapshot.vehicleId &&
          pending(SyncEntityType.dailyRecord, r.id, r.syncStatus)),
      _allMaintenanceRecords.where((r) => r.userId == snapshot.userId &&
          r.vehicleId == snapshot.vehicleId &&
          pending(SyncEntityType.maintenance, r.id, r.syncStatus)),
    );
  }

  String? get financialHistoryNotice {
    if (user == null) return null;
    if (_activeFinancialSnapshot == null) {
      return _financialRefreshScope != null
          ? 'Consultando historial del servidor · Datos locales provisionales'
          : 'Datos locales · Historial pendiente de verificar';
    }
    if (!financialHistoryFresh) {
      return 'Última consulta al servidor · Sin verificación actual';
    }
    if (pendingSyncCount > 0) return 'Datos del servidor y cambios locales pendientes';
    if (financialHistoryMismatch) {
      return 'Datos verificados del servidor · Historial local por conciliar';
    }
    return null;
  }

  /// Independent, read-only financial verification: no cursor rewrites,
  /// no synthetic transactions and no replacement of unsent local edits.
  Future<void> refreshFinancialHistory({bool ifStale = false}) async {
    final owner = user?.id;
    final vehicle = activeVehicleIdOrNull;
    if (_disposed || owner == null || vehicle == null ||
        !conductorAgencyAccessAllowed) {
      return;
    }
    final scope = '$owner/$vehicle';
    final running = _financialRefresh;
    if (running != null && _financialRefreshScope == scope) {
      final needsNewRead = !ifStale && _financialRefreshIsRoutine;
      await running;
      // An audit started before a real write must not stand in for its
      // post-write verification. Coalesce callers into one fresh read.
      if (needsNewRead && !_disposed && user?.id == owner &&
          activeVehicleIdOrNull == vehicle && conductorAgencyAccessAllowed) {
        await refreshFinancialHistory();
      }
      return;
    }
    final previousAudit = _lastFinancialAudit;
    final verified = financialHistoryFresh && !financialHistoryMismatch;
    if (ifStale && verified && previousAudit != null &&
        _syncClock.elapsed - previousAudit < _financialAuditInterval) {
      return;
    }
    final generation = ++_financialRefreshGeneration;
    _financialRefreshScope = scope;
    _financialRefreshIsRoutine = ifStale;
    // A routine check keeps the last confirmed snapshot visible until it
    // succeeds or fails. Real changes still invalidate freshness immediately.
    if (!ifStale || !verified) _financialHistoryFresh = false;
    notifyListeners();
    bool current() => !_disposed && generation == _financialRefreshGeneration &&
        user?.id == owner && activeVehicleIdOrNull == vehicle &&
        conductorAgencyAccessAllowed;
    Future<void> read() async {
      try {
        final changes = await _supabaseGateway.readFinancialHistory(
          userId: owner, vehicleId: vehicle,
        ).timeout(const Duration(seconds: 20));
        if (!current()) return;
        final validId = RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        );
        final automatic = <String, String>{};
        for (final change in changes) {
          if (change.entityType != SyncEntityType.dailyRecord ||
              change.deletedAt != null ||
              !change.entityId.startsWith('marketplace-job-')) {
            continue;
          }
          final id = change.entityId.substring('marketplace-job-'.length);
          if (validId.hasMatch(id)) automatic[id.toLowerCase()] = change.entityId;
        }
        final jobIds = automatic.keys.toList()..sort();
        final verified = <String>{};
        final service = MarketplaceService(_supabase);
        for (var i = 0; i < jobIds.length; i += 50) {
          final chunk = jobIds.skip(i).take(50).toList();
          final rows = await service.incomeVerification(chunk)
              .timeout(const Duration(seconds: 10));
          if (!current()) return;
          for (final row in rows) {
            final id = '${row['job_id']}'.toLowerCase();
            if (chunk.contains(id) && row['status'] == 'settled' &&
                row['is_test'] == false && row['is_deleted'] == false) {
              verified.add(automatic[id]!);
            }
          }
        }
        final snapshot = FinancialHistorySnapshot(
          userId: owner, vehicleId: vehicle, changes: changes,
          verifiedMarketplaceIds: verified,
        );
        if (!current()) return;
        _financialSnapshot = snapshot;
        _financialHistoryFresh = true;
        _lastFinancialAudit = _syncClock.elapsed;
        // Publish the complete, active history before any optional repair.
        notifyListeners();
        try {
          await _meta.put(_financialCacheKey(owner, vehicle), snapshot.toCache());
        } catch (_) {
          // Persistence failure cannot hide the verified online result.
        }
        if (!current()) return;
        // The confirmed figures stay available even if an unresolved local
        // conflict prevents a safe cache repair.
        if (financialHistoryMismatch) {
          try {
            final topology = await _supabaseGateway
                .readFinancialVehicleTopology(owner)
                .timeout(const Duration(seconds: 10));
            if (!current()) return;
            final redirects = HistoryRecoveryPolicy.confirmedVehicleRedirects(
              topology, owner,
            );
            await _applyRemoteChanges(changes, repairHistory: true,
              vehicleRedirects: redirects, verifiedReadOnly: true);
            if (!current()) return;
            // Deleted history cannot prevent active records from displaying
            // or being recovered. Read it only after the active import.
            final deletions = await _supabaseGateway.readFinancialDeletions(
              userId: owner, vehicleId: vehicle,
            ).timeout(const Duration(seconds: 10));
            if (!current()) return;
            await _applyRemoteChanges(deletions, repairHistory: true,
              vehicleRedirects: redirects, verifiedReadOnly: true);
            if (!current()) return;
            final suppression = _marketplaceSuppressedIncomeIds(owner);
            for (final change in [...changes, ...deletions]) {
              if (change.entityType != SyncEntityType.dailyRecord ||
                  !change.entityId.startsWith('marketplace-job-')) {
                continue;
              }
              if (change.deletedAt == null && !verified.contains(change.entityId)) {
                suppression.add(change.entityId);
              } else {
                suppression.remove(change.entityId);
              }
            }
            await _meta.put('marketplaceIncomeSuppressed:$owner',
              suppression.toList(growable: false));
            if (!current()) return;
            _load();
          } catch (_) {
            // Keep confirmed figures; the mismatch indicator stays visible.
          }
        }
      } catch (_) {
        if (current()) {
          _financialHistoryFresh = false;
          // Do not clear the most recent confirmed snapshot on a failed read.
        }
      }
    }
    final future = read();
    _financialRefresh = future;
    try {
      await future;
    } finally {
      if (generation == _financialRefreshGeneration) {
        _financialRefresh = null;
        _financialRefreshIsRoutine = false;
        _financialRefreshScope = null;
        if (!_disposed) notifyListeners();
      }
    }
  }
  String? _ensuredProfileFingerprint;
  DateTime? _lastBackgroundRefreshAt;
  DateTime? _lastLicenseRefreshAttemptAt;
  Future<LicenseSnapshot>? _licenseRefreshFuture;
  String? _licenseRefreshUserId;
  final List<DailyRecord> _records = [];
  final List<MaintenanceRecord> _maintenanceRecords = [];
  User? user;
  bool initialized = false;
  bool syncing = false;
  String syncMessage = 'Cambios locales pendientes de sincronización';
  LicenseSnapshot license = LicenseSnapshot.local;
  late WhatsAppSettings whatsAppSettings;
  ReferralProgram? referralProgram;
  List<ReferralEntry> referrals = const [];
  ReferralLoadState referralLoadState = ReferralLoadState.idle;
  String? referralError;
  bool referralClaimNeedsRetry = false;
  String? get referralClaimMessage {
    if (!_pendingReferralClaims.hasPending) return null;
    final assigned = _pendingReferralClaims.assignedUserId;
    if (assigned != null && assigned != user?.id) {
      return 'La invitación pendiente pertenece a otra cuenta. Inicia sesión con esa cuenta.';
    }
    return _pendingReferralClaims.rejection;
  }

  String? _referralLoadUserId;
  Future<void>? _referralLoadFuture;
  static const _referralCacheTtl = Duration(minutes: 5);
  Duration? _referralLastRead;
  String? _referralCacheUserId;
  int _referralViewsOpen = 0;
  Future<void>? _projectIdentityRefreshFuture;
  Duration? _lastIdentityRead;
  Duration? _lastExchangeRead;
  String? _lastExchangeUser;
  Future<void>? _exchangeRefreshFuture;
  String? _exchangeRefreshUser;

  ProjectIdentity projectIdentity = ProjectIdentity.fallback;

  double? exchangeRate;
  String exchangeRateBaseCurrency = 'USD';
  String exchangeRateChargeCurrency = 'CUP';
  String exchangeRateSource = 'elTOQUE';
  DateTime? exchangeRateUpdatedAt;
  ExchangeRateDirection exchangeRateDirection = ExchangeRateDirection.same;

  bool get canWrite => !conductorAppAccessGateVisible; // Control local permanente.
  bool get isReadOnly => conductorAppAccessGateVisible;

  void _restoreCachedProjectIdentity() {
    final cached = ProjectIdentity.fromCache({
      'name': _meta.get('projectIdentity:name'),
      'logoUrl': _meta.get('projectIdentity:logoUrl'),
      'iconUrl': _meta.get('projectIdentity:iconUrl'),
      'primaryColor': _meta.get('projectIdentity:primaryColor'),
      'secondaryColor': _meta.get('projectIdentity:secondaryColor'),
      'updatedAt': _meta.get('projectIdentity:updatedAt'),
      'exteriorOverride': _meta.get('projectIdentity:exteriorOverride'),
      'logoOverride': _meta.get('projectIdentity:logoOverride'),
      'startupOverride': _meta.get('projectIdentity:startupOverride'),
      'mascotOverride': _meta.get('projectIdentity:mascotOverride'),
    });
    projectIdentity = cached ?? ProjectIdentity.fallback;
    _applyProjectIdentityToPlatform();
  }

  Future<void> refreshProjectIdentity({bool routine = false}) {
    final last = _lastIdentityRead;
    if (routine && last != null &&
        _syncClock.elapsed - last < runtimeConfig.duration('identity_cache_seconds')) {
      return Future<void>.value();
    }
    final inFlight = _projectIdentityRefreshFuture;
    if (inFlight != null) return inFlight;
    final future = _refreshProjectIdentity();
    _projectIdentityRefreshFuture = future;
    return future.whenComplete(() {
      if (identical(_projectIdentityRefreshFuture, future)) {
        _projectIdentityRefreshFuture = null;
      }
    });
  }

  Future<void> _refreshProjectIdentity() async {
    try {
      final response = await _supabase.rpc(
        'get_public_project_identity',
        params: {'target_project_id': _projectId},
      );
      final legacy = ProjectIdentity.fromRpc(response);
      if (legacy == null || legacy.projectId != _projectId) return;
      final previous = projectIdentity;
      final refreshed = legacy.withBrandOverrides(
        exterior: previous.exteriorOverride, logo: previous.logoOverride,
        startup: previous.startupOverride, mascot: previous.mascotOverride,
      );
      await _meta.putAll(refreshed.toCacheMap());
      projectIdentity = refreshed;
      _lastIdentityRead = _syncClock.elapsed;
      _applyProjectIdentityToPlatform(clearMissingIcon: true);
      notifyListeners();
      unawaited(_refreshScopedProjectBrand(refreshed));
    } catch (_) {
      // La identidad cacheada/local permanece activa sin conexión.
    }
  }

  Future<void> _refreshScopedProjectBrand(ProjectIdentity legacySnapshot) async {
      try {
        final rows = await _supabase.rpc('get_public_app_brand_assets_v1',
          params: {'target_project_id': _projectId, 'target_app_key': 'conductor'},
        ).timeout(const Duration(seconds: 4));
        if (rows is List) {
          final urls = <String, String>{};
          for (final row in rows) {
            if (row is! Map) continue;
            final key = row['asset_key'];
            final path = row['object_path'];
            if (key is! String || path is! String) continue;
            final pattern = key == 'exterior'
              ? RegExp('^$_projectId/favicon-[0-9a-fA-F-]{36}\\.png\$')
              : RegExp('^$_projectId/logo-[0-9a-fA-F-]{36}\\.(png|webp)\$');
            if (!['exterior', 'logo', 'startup', 'mascot'].contains(key) || !pattern.hasMatch(path)) continue;
            urls[key] = _supabase.storage.from('project-branding').getPublicUrl(path);
          }
          if (!identical(projectIdentity, legacySnapshot)) return;
          final scoped = legacySnapshot.withBrandOverrides(exterior: urls['exterior'],
            logo: urls['logo'], startup: urls['startup'], mascot: urls['mascot']);
          await _meta.putAll(scoped.toCacheMap());
          if (!identical(projectIdentity, legacySnapshot)) return;
          projectIdentity = scoped;
          _applyProjectIdentityToPlatform(clearMissingIcon: true, applyStartup: true);
          notifyListeners();
        }
      } catch (_) {
        // The optional catalog is backward compatible; retain the last known
        // independent overrides rather than substituting another surface.
      }
  }

  void _applyProjectIdentityToPlatform({bool clearMissingIcon = false, bool applyStartup = false}) {
    applyProjectIdentityToPlatform(
      name: projectIdentity.name == 'TukTuk Control' ? 'TukTuk Conductor' : projectIdentity.name,
      iconUrl: projectIdentity.exteriorIconUrl,
      // HTML already has its own versioned cache. Only an authoritative
      // scoped refresh may replace it; legacy/cached overrides can be stale.
      startupUrl: applyStartup ? projectIdentity.startupOverride : null,
      clearMissingIcon: applyStartup && clearMissingIcon,
    );
  }

  void _restoreCachedIdentityAndLicense() {
    final restoredUser = _supabase.auth.currentUser;
    if (restoredUser != null) {
      user = restoredUser;
      license = _licenseService.cachedLicense(restoredUser.id);
      return;
    }

    // Sin una sesión Google activa, el dispositivo vuelve a su espacio local.
    // Nunca mostramos ni reutilizamos la licencia de la cuenta anterior.
    license = LicenseSnapshot.local;
  }

  void _restoreCachedExchangeRate() {
    final cachedRate = _meta.get('exchangeRate:value');
    exchangeRate = cachedRate is num
        ? cachedRate.toDouble()
        : double.tryParse('${cachedRate ?? ''}');

    final base = _meta.get('exchangeRate:base')?.toString().trim();
    final charge = _meta.get('exchangeRate:charge')?.toString().trim();
    final source = _meta.get('exchangeRate:source')?.toString().trim();
    final updated = _meta.get('exchangeRate:updatedAt')?.toString();
    final direction = _meta.get('exchangeRate:direction')?.toString();

    if (base != null && base.isNotEmpty) {
      exchangeRateBaseCurrency = base;
    }
    if (charge != null && charge.isNotEmpty) {
      exchangeRateChargeCurrency = charge;
    }
    if (source != null && source.isNotEmpty) {
      exchangeRateSource = source;
    }
    exchangeRateUpdatedAt = updated == null ? null : DateTime.tryParse(updated);
    exchangeRateDirection = switch (direction) {
      'up' => ExchangeRateDirection.up,
      'down' => ExchangeRateDirection.down,
      _ => ExchangeRateDirection.same,
    };
  }

  Future<void> refreshExchangeRate({bool routine = false}) {
    final actor = user?.id;
    if (actor == null || _supabase.auth.currentUser?.id != actor || _disposed) {
      return Future<void>.value();
    }
    final pending = _exchangeRefreshFuture;
    if (pending != null && _exchangeRefreshUser == actor) return pending;
    final last = _lastExchangeRead;
    if (routine && _lastExchangeUser == actor && last != null &&
        _syncClock.elapsed - last < runtimeConfig.duration('exchange_cache_seconds')) {
      return Future<void>.value();
    }
    _exchangeRefreshUser = actor;
    final future = _refreshExchangeRate(actor);
    _exchangeRefreshFuture = future;
    return future.whenComplete(() {
      if (identical(_exchangeRefreshFuture, future)) {
        _exchangeRefreshFuture = null;
        _exchangeRefreshUser = null;
      }
    });
  }

  Future<void> _refreshExchangeRate(String actor) async {
    try {
      final response = await _supabase.rpc(
        'get_my_project_exchange_rate',
        params: {'target_project_id': _projectId},
      );

      dynamic rawRow;
      if (response is List && response.isNotEmpty) {
        rawRow = response.first;
      } else if (response is Map) {
        rawRow = response;
      }

      if (rawRow is! Map || _disposed || user?.id != actor ||
          _supabase.auth.currentUser?.id != actor) {
        return;
      }

      final row = Map<String, dynamic>.from(rawRow);
      final rawRate = row['rate'];

      final rate = rawRate is num
          ? rawRate.toDouble()
          : double.tryParse('${rawRate ?? ''}');

      if (rate == null || rate <= 0) return;

      final base = row['base_currency']?.toString().trim();
      final charge = row['charge_currency']?.toString().trim();
      final source = row['rate_source']?.toString().trim();
      final updated = DateTime.tryParse('${row['rate_updated_at'] ?? ''}');

      final previousRate = exchangeRate;
      exchangeRateDirection = exchangeRateDirectionFor(previousRate, rate);
      exchangeRate = rate;

      if (base != null && base.isNotEmpty) {
        exchangeRateBaseCurrency = base;
      }
      if (charge != null && charge.isNotEmpty) {
        exchangeRateChargeCurrency = charge;
      }
      if (source != null && source.isNotEmpty) {
        exchangeRateSource = source;
      }

      exchangeRateUpdatedAt = updated;
      _lastExchangeUser = actor;
      _lastExchangeRead = _syncClock.elapsed;

      await _meta.putAll({
        'exchangeRate:value': exchangeRate,
        'exchangeRate:base': exchangeRateBaseCurrency,
        'exchangeRate:charge': exchangeRateChargeCurrency,
        'exchangeRate:source': exchangeRateSource,
        'exchangeRate:direction': exchangeRateDirection.name,
        'exchangeRate:updatedAt': exchangeRateUpdatedAt?.toIso8601String(),
      });

      notifyListeners();
    } catch (_) {
      // La última tasa cacheada permanece visible si no hay conexión.
    }
  }

  void _handleAuthStreamError(Object error, StackTrace stackTrace) {
    _syncFailed = true;
    syncMessage = 'Sin conexion. La sesion y los datos locales siguen activos';
    notifyListeners();
    _scheduleSyncRetry();
  }

  void handleAppResumed() {
    if (_supabase.auth.currentUser != null) {
      unawaited(refreshConductorAppAccess());
    }
    if (conductorAppAccessState != ConductorAppAccessState.allowed) return;
    unawaited(_resumeReferralAttribution());
    final now = DateTime.now().toUtc();
    final lastRefresh = _lastBackgroundRefreshAt;
    final forceExpiredLicenseValidation =
        user != null &&
        LicenseResumeRefreshPolicy.requiresImmediateValidation(license);

    if (forceExpiredLicenseValidation) {
      unawaited(_refreshLicenseIfNeeded(force: true));
    }

    final lastSync = _lastSuccessfulSync;
    if (user != null && !syncing && conductorRoutineSyncDue(
      hasPending: pendingSyncCount > 0,
      requiresRecovery: _fullRecoveryRequested || _historyVerifiedUserId != user?.id ||
          !_realtimeSubscribed,
      failed: _syncFailed,
      historyVerified: financialHistoryFresh && !financialHistoryMismatch,
      sinceLastSync: lastSync == null ? null : _syncClock.elapsed - lastSync,
      interval: _automaticSyncInterval,
    )) {
      unawaited(syncNow(routine: true));
    }

    if (lastRefresh != null &&
        now.difference(lastRefresh).compareTo(_resumeRefreshMinInterval) < 0) {
      return;
    }

    _lastBackgroundRefreshAt = now;
    if (user != null && _referralViewsOpen > 0) unawaited(loadReferrals());
    unawaited(refreshWhatsAppSettings(routine: true));
    unawaited(refreshProjectIdentity(routine: true));

    if (user == null) return;

    unawaited(_pushTokenCoordinator?.retryForAuthenticatedUser(user!.id, routine: true));
    if (!forceExpiredLicenseValidation) {
      unawaited(_refreshLicenseIfNeeded());
    }
    unawaited(refreshExchangeRate(routine: true));
  }

  Future<WhatsAppSettings> refreshWhatsAppSettings({bool routine = false}) async {
    whatsAppSettings = await _whatsAppSettingsService.refresh(routine: routine);
    notifyListeners();
    return whatsAppSettings;
  }

  void beginReferralView() {
    _referralViewsOpen++;
    if (conductorAgencyAccessAllowed) unawaited(loadReferrals());
  }

  void endReferralView() {
    if (_referralViewsOpen > 0) _referralViewsOpen--;
  }

  Future<void> loadReferrals({bool force = false}) {
    final currentUser = user;
    if (currentUser == null) {
      referralProgram = null;
      referrals = const [];
      referralLoadState = ReferralLoadState.idle;
      referralError = null;
      notifyListeners();
      return Future<void>.value();
    }

    final inFlight = _referralLoadFuture;
    if (inFlight != null && _referralLoadUserId == currentUser.id) {
      return inFlight;
    }
    final lastRead = _referralLastRead;
    if (!force && referralLoadState == ReferralLoadState.loaded &&
        _referralCacheUserId == currentUser.id && lastRead != null &&
        _syncClock.elapsed - lastRead < _referralCacheTtl) {
      return Future<void>.value();
    }

    final future = _loadReferralsForUser(currentUser.id);
    _referralLoadFuture = future;
    _referralLoadUserId = currentUser.id;
    return future.whenComplete(() {
      if (identical(_referralLoadFuture, future)) {
        _referralLoadFuture = null;
        _referralLoadUserId = null;
      }
    });
  }

  Future<void> refreshReferralsAndLicense() async {
    final currentUserId = user?.id;
    if (currentUserId == null) {
      await loadReferrals(force: true);
      return;
    }

    final coordinator = ReferralLicenseRefreshCoordinator(
      refreshReferrals: loadReferrals,
      refreshLicense: ({required bool force}) {
        if (user?.id != currentUserId) return Future.value(license);
        return _refreshLicenseIfNeeded(force: force);
      },
    );
    await coordinator.refresh();
    if (user?.id == currentUserId) notifyListeners();
  }

  Future<void> _loadReferralsForUser(String userId) async {
    referralLoadState = ReferralLoadState.loading;
    referralError = null;
    notifyListeners();
    try {
      final values = await Future.wait<dynamic>([
        _referralRemoteService.loadProgram(),
        _referralRemoteService.loadReferrals(),
      ]);
      if (user?.id != userId) return;
      referralProgram = values[0] as ReferralProgram?;
      referrals = values[1] as List<ReferralEntry>;
      referralLoadState = ReferralLoadState.loaded;
      _referralCacheUserId = userId;
      _referralLastRead = _syncClock.elapsed;
    } catch (_) {
      if (user?.id != userId) return;
      referralLoadState = ReferralLoadState.error;
      referralError = 'No se pudo cargar el programa de referidos.';
    }
    notifyListeners();
  }

  Future<void> retryPendingReferralClaim() async {
    final currentUser = user;
    if (currentUser == null) return;
    await _pendingReferralClaims.allowRetryForUser(currentUser.id);
    referralClaimNeedsRetry = false;
    await _processPendingReferralClaim(currentUser.id);
  }

  Future<void> _processPendingReferralClaim(String userId) async {
    if (_referralsDisposed || user?.id != userId) return;
    final inFlight = _pendingReferralClaimFuture;
    if (inFlight != null) return inFlight;
    final future = _runPendingReferralClaim(userId);
    _pendingReferralClaimFuture = future;
    try {
      await future;
    } finally {
      if (identical(_pendingReferralClaimFuture, future)) {
        _pendingReferralClaimFuture = null;
      }
    }
  }

  Future<void> _runPendingReferralClaim(String userId) async {
    final result = await _pendingReferralClaims.claimForUser(
      userId: userId,
      claim: (code) async {
        if (_supabase.auth.currentUser?.id != userId || user?.id != userId) {
          throw StateError('La cuenta cambió antes del claim');
        }
        await _ensureRemoteProfile();
        if (_supabase.auth.currentUser?.id != userId || user?.id != userId) {
          throw StateError('La cuenta cambió antes del claim');
        }
        await _referralRemoteService.claim(code, userId: userId);
      },
    );
    if (_referralsDisposed || user?.id != userId) return;
    _referralRetryTimer?.cancel();
    referralClaimNeedsRetry =
        result == PendingReferralClaimResult.failed ||
        result == PendingReferralClaimResult.deferred;
    if (referralClaimNeedsRetry) {
      final due = _pendingReferralClaims.nextAttemptAt;
      final delay = due?.difference(DateTime.now()) ?? referralRetryDelay(1);
      _referralRetryTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
        unawaited(_processPendingReferralClaim(userId));
      });
    }
    if (result == PendingReferralClaimResult.success) {
      await refreshReferralsAndLicense();
    } else {
      notifyListeners();
    }
  }

  Future<void> _resumeReferralAttribution() async {
    if (_referralsDisposed) return;
    await _captureInstallReferrer();
    final currentUser = user;
    if (initialized && currentUser != null) {
      await _processPendingReferralClaim(currentUser.id);
    }
  }

  Future<void> _captureReferralUri(Uri uri) async {
    final captured = await _pendingReferralClaims.capture(uri);
    final currentUser = user;
    if (captured && initialized && currentUser != null) {
      await _processPendingReferralClaim(currentUser.id);
    }
  }

  Future<void> _captureInstallReferrer() async {
    if (_referralsDisposed ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        _installReferrerAttemptedThisSession ||
        _installReferrerRetryTimer?.isActive == true ||
        _meta.get(_installReferrerCheckedKey) == true) {
      return;
    }
    _installReferrerAttemptedThisSession = true;
    final result = await const AndroidInstallReferrerService().read();
    if (result.status == InstallReferrerStatus.ok) {
      final code = parseInstallReferrerCode(result.installReferrer);
      final captured = await _pendingReferralClaims.captureCode(code);
      await _meta.put(_installReferrerCheckedKey, true);
      final currentUser = user;
      if (captured && initialized && currentUser != null) {
        await _processPendingReferralClaim(currentUser.id);
      }
      return;
    }
    if (result.isDefinitive) {
      await _meta.put(_installReferrerCheckedKey, true);
    } else {
      _installReferrerAttemptedThisSession = false;
      _installReferrerFailures++;
      if (!_referralsDisposed) {
        _installReferrerRetryTimer = Timer(
          referralRetryDelay(_installReferrerFailures),
          () {
            _installReferrerRetryTimer = null;
            unawaited(_captureInstallReferrer());
          },
        );
      }
    }
  }

  WhatsAppContactAction? supportWhatsAppAction() => buildWhatsAppContactAction(
    settings: whatsAppSettings,
    channel: WhatsAppChannel.support,
    variables: _whatsAppVariables(),
  );

  WhatsAppContactAction? paymentWhatsAppAction({
    String? requestedPlan,
    String? contactReason,
  }) => buildWhatsAppContactAction(
    settings: whatsAppSettings,
    channel: WhatsAppChannel.payment,
    variables: _whatsAppVariables(
      requestedPlan: requestedPlan,
      contactReason: contactReason ?? _defaultPaymentContactReason,
    ),
  );

  String get _defaultPaymentContactReason => switch (license.licenseStatus) {
    LicenseStatus.trial || LicenseStatus.pending => 'pagar y activar',
    LicenseStatus.expiring ||
    LicenseStatus.expired ||
    LicenseStatus.suspended ||
    LicenseStatus.revoked => 'renovar',
    _ => 'pagar o renovar',
  };

  Map<String, String?> _whatsAppVariables({
    String? requestedPlan,
    String? contactReason,
  }) {
    final expiry = license.expiresAt ?? license.trialEndsAt;
    return {
      'customer_name': profileDisplayName,
      'customer_email': user?.email,
      'license_key': license.licenseKey,
      'application_name': whatsAppSettings.applicationName,
      'current_plan': license.planId,
      'requested_plan': requestedPlan,
      'expires_at': expiry == null
          ? null
          : DateFormat('yyyy-MM-dd').format(expiry.toLocal()),
      'contact_reason': contactReason,
    };
  }

  Future<LicenseSnapshot> refreshLicense() async {
    final currentUser = user;
    if (currentUser == null) {
      license = LicenseSnapshot.local;
      notifyListeners();
      return license;
    }

    final refreshed = await _licenseService.refresh(
      userId: currentUser.id,
      deviceFingerprint: deviceId,
    );

    // El usuario pudo cambiar mientras la petición estaba en curso.
    // Una respuesta vieja nunca debe modificar la cuenta nueva.
    if (user?.id != currentUser.id) return license;

    license = refreshed;
    notifyListeners();
    return license;
  }

  bool get _hasFreshLicenseValidation {
    if (!license.validatedFromServer) return false;

    final validatedAt = license.lastServerValidation;
    if (validatedAt == null) return false;

    final age = DateTime.now().toUtc().difference(validatedAt.toUtc());
    return age.compareTo(Duration.zero) >= 0 &&
        age.compareTo(_licenseValidationInterval) < 0;
  }

  Future<LicenseSnapshot> _refreshLicenseIfNeeded({bool force = false}) {
    final currentUserId = user?.id;
    final inFlight = _licenseRefreshFuture;

    if (inFlight != null && _licenseRefreshUserId == currentUserId) {
      return inFlight;
    }

    final now = DateTime.now().toUtc();

    if (!force && _hasFreshLicenseValidation) {
      return Future.value(license);
    }

    final lastAttempt = _lastLicenseRefreshAttemptAt;
    if (!force &&
        lastAttempt != null &&
        now.difference(lastAttempt).compareTo(_licenseRetryInterval) < 0) {
      return Future.value(license);
    }

    _lastLicenseRefreshAttemptAt = now;

    final future = refreshLicense();
    _licenseRefreshFuture = future;
    _licenseRefreshUserId = currentUserId;

    return future.whenComplete(() {
      if (identical(_licenseRefreshFuture, future)) {
        _licenseRefreshFuture = null;
        _licenseRefreshUserId = null;
      }
    });
  }

  Future<void> _requireWriteAccess() async {
    // El control personal es local; una suspensión confirmada sí bloquea.
    if (conductorAppAccessGateVisible) throw StateError('CONDUCTOR_SUSPENDED');
  }

  List<DailyRecord> get records => [..._records]..sort(_compareRecordsDesc);

  List<MaintenanceRecord> get maintenanceRecords =>
      [..._maintenanceRecords]
        ..sort((a, b) => b.dateTime.compareTo(a.dateTime));

  int get pendingSyncCount =>
      _syncQueue.pendingForUser(activeUserId, limit: 100000).length;

  double get maintenanceIntervalKm {
    final value = _meta.get('maintenanceIntervalKm');
    return value == null
        ? _defaultMaintenanceIntervalKm
        : (value as num).toDouble();
  }

  String get deviceId {
    final existing = _meta.get('deviceId');
    if (existing is String && existing.isNotEmpty) return existing;
    final generated =
        'device-${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(999999)}';
    _meta.put('deviceId', generated);
    return generated;
  }

  String get localOwnerId {
    final existing = _meta.get('localOwnerId');
    if (existing is String && existing.isNotEmpty) return existing;
    final generated = 'local-owner-$deviceId';
    _meta.put('localOwnerId', generated);
    return generated;
  }

  String get activeUserId {
    final googleUser = user;
    return googleUser?.id ?? localOwnerId;
  }

  String? get activeVehicleIdOrNull {
    final key = 'activeVehicleId:$activeUserId';
    final existing = _meta.get(key);
    return existing is String && existing.isNotEmpty ? existing : null;
  }

  String get activeVehicleId =>
      activeVehicleIdOrNull ?? (throw StateError('VEHICLE_REQUIRED'));

  VehicleProfile? _vehicleForUser(String userId) {
    final key = 'activeVehicleId:$userId';
    final vehicleId = _meta.get(key);
    if (vehicleId is! String || vehicleId.isEmpty) return null;
    final raw = _meta.get('vehicle:$vehicleId');
    if (raw is! Map) return null;
    final vehicle = VehicleProfile.fromMap(raw);
    return vehicle.userId == userId && !vehicle.isDeleted ? vehicle : null;
  }

  VehicleProfile? get activeVehicle => _vehicleForUser(activeUserId);

  List<VehicleProfile> get vehicles {
    final ownerId = activeUserId;
    final values = <VehicleProfile>[];
    for (final key in _meta.keys) {
      if (key is! String || !key.startsWith('vehicle:')) continue;
      final raw = _meta.get(key);
      if (raw is! Map) continue;
      final vehicle = VehicleProfile.fromMap(raw);
      if (vehicle.userId == ownerId && !vehicle.isDeleted) values.add(vehicle);
    }
    values.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return values;
  }

  bool get needsOnboarding =>
      initialized &&
      _meta.get(_welcomeCompletedKey) != true &&
      user == null &&
      activeVehicle == null &&
      _box.isEmpty &&
      _maintenanceBox.isEmpty;

  Future<void> completeWelcome() async {
    if (_meta.get(_welcomeCompletedKey) == true) return;
    await _meta.put(_welcomeCompletedKey, true);
    notifyListeners();
  }

  /// Bloqueos locales persistentes, aislados por cuenta. Nunca se
  /// descartan automáticamente sin una decisión de resolución.
  Set<String> get _blockedSyncOperationIds {
    final owner = user?.id;
    if (owner == null) return <String>{};
    final prefix = 'syncConflict:$owner:';
    final queueBox = Hive.box(_syncQueueBox);
    return _meta.keys.whereType<String>().where((key) {
      if (!key.startsWith(prefix)) return false;
      // Los conflictos de contenido se resuelven en el servidor por hora de
      // edición. Solo bloquear identidades incompatibles o datos ajenos.
      final snapshot = _meta.get(key);
      if (snapshot is! Map || snapshot['ownershipMismatch'] != true) {
        return false;
      }
      final opId = key.substring(prefix.length);
      final raw = queueBox.get(opId);
      return raw is Map && raw['userId']?.toString() == owner;
    }).map((key) => key.substring(prefix.length)).toSet();
  }

  int get pendingConflictCount => _blockedSyncOperationIds.length;

  DateTime? get lastSyncAt {
    final currentUser = user;
    if (currentUser == null) return null;

    final scoped = _meta.get('lastSyncAt:${currentUser.id}');
    if (scoped != null) return DateTime.tryParse('$scoped');

    // Compatibilidad con instalaciones anteriores al aislamiento por usuario:
    // el valor histórico solo pertenece al usuario que reclamó esos datos.
    final claimed = _meta.get('claimedUserId');
    if (claimed == currentUser.id) {
      final legacy = _meta.get('lastSyncAt');
      return legacy == null ? null : DateTime.tryParse('$legacy');
    }

    return null;
  }

  String get profileDisplayName {
    final custom = _meta.get('profileDisplayName:$activeUserId');
    if (custom is String && custom.trim().isNotEmpty) return custom.trim();
    final googleName =
        user?.userMetadata?['full_name'] ?? user?.userMetadata?['name'];
    if (googleName != null && googleName.trim().isNotEmpty) return googleName;
    final email = user?.email;
    return email == null ? 'Usuario invitado' : email.split('@').first;
  }

  String get preferredCurrency => '${_meta.get('preferredCurrency') ?? 'CUP'}';
  String get preferredLanguage => '${_meta.get('preferredLanguage') ?? 'es'}';
  String get preferredTheme => '${_meta.get('preferredTheme') ?? 'system'}';

  Future<void> setProfileDisplayName(String value) async {
    await _requireWriteAccess();
    final clean = value.trim();
    if (clean.isEmpty) return;
    final previousSettings = _settingsRollbackPayload();
    await _meta.put('profileDisplayName:$activeUserId', clean);
    await _enqueueSettingsSync(previousPayload: previousSettings);
    notifyListeners();
    unawaitedSync();
  }

  Future<void> savePreferences({
    required String currency,
    required String language,
    required String theme,
  }) async {
    await _requireWriteAccess();
    final previousSettings = _settingsRollbackPayload();
    await _meta.putAll({
      'preferredCurrency': currency,
      'preferredLanguage': language,
      'preferredTheme': theme,
    });
    await _enqueueSettingsSync(previousPayload: previousSettings);
    notifyListeners();
    unawaitedSync();
  }

  Map<String, dynamic> _settingsRollbackPayload() => {
    'maintenanceIntervalKm': maintenanceIntervalKm,
    'preferredCurrency': preferredCurrency,
    'preferredLanguage': preferredLanguage,
    'preferredTheme': preferredTheme,
    'profileDisplayName:$activeUserId': profileDisplayName,
    'settingsUpdatedAt':
        '${_meta.get('settingsUpdatedAt') ?? DateTime.now().toIso8601String()}',
  };

  Future<void> _enqueueSettingsSync({
    Map<String, dynamic>? previousPayload,
  }) async {
    await _meta.put('settingsUpdatedAt', DateTime.now().toIso8601String());
    final vehicleId = activeVehicleIdOrNull;
    if (vehicleId == null) return;
    await _syncQueue.enqueue(
      entityType: SyncEntityType.settings,
      entityId: 'app-settings-$vehicleId',
      action: SyncAction.upsert,
      userId: activeUserId,
      vehicleId: vehicleId,
      previousPayload: previousPayload,
      rollbackOnLicenseRejection: previousPayload != null,
    );
  }

  String exportBackupJson() => const JsonEncoder.withIndent('  ').convert({
    'schemaVersion': _databaseSchemaVersion,
    'app': 'TukTuk Control',
    'kind': 'database-backup',
    'backupId': 'backup-$activeUserId-${DateTime.now().microsecondsSinceEpoch}',
    'userId': activeUserId,
    'ownerUserId': activeUserId,
    'vehicleId': activeVehicleId,
    'vehicle': activeVehicle?.toMap(),
    'vehicles': vehicles.map((vehicle) => vehicle.toMap()).toList(),
    'createdAt': DateTime.now().toIso8601String(),
    'updatedAt': DateTime.now().toIso8601String(),
    'settings': {'maintenanceIntervalKm': maintenanceIntervalKm},
    // Copias locales y remotas de conflictos, para recuperación manual.
    // La importación JSON ordinaria NO los resuelve ni los reimporta.
    'syncAutomaticResolutionSnapshots': [
      for (final key in _meta.keys.whereType<String>())
        if (key.startsWith('syncAutoResolve:$activeUserId:') &&
            _meta.get(key) is Map)
          Map<String, dynamic>.from(_meta.get(key) as Map),
    ],
    // Export only this account's recovery evidence, never another owner.
    'syncQueueRecoverySnapshots': [
      for (final key in _meta.keys.whereType<String>())
        if (key.startsWith('syncQueueRecovery:$activeUserId:') &&
            _meta.get(key) is Map)
          Map<String, dynamic>.from(_meta.get(key) as Map),
    ],
    'syncQueueDiagnostics': [
      for (final raw in Hive.box(_syncQueueBox).values)
        if (raw is Map && raw['userId'] == activeUserId)
          {
            'id': raw['id'],
            'entityType': raw['entityType'],
            'vehicleId': raw['vehicleId'],
            'revision': raw['revision'],
            'attempts': raw['attempts'],
            'hasPreviousPayload': raw['previousPayload'] is Map,
          },
    ],
    'syncConflictSnapshots': [
      for (final key in _meta.keys.whereType<String>())
        if (key.startsWith('syncConflict:$activeUserId:') &&
            _meta.get(key) is Map)
          Map<String, dynamic>.from(_meta.get(key) as Map),
    ],
    'records': _allDailyRecords
        .where((record) => record.userId == activeUserId)
        .map((record) => record.toMap())
        .toList(),
    'maintenanceRecords': _allMaintenanceRecords
        .where((record) => record.userId == activeUserId)
        .map((record) => record.toMap())
        .toList(),
  });

  String exportBackupCsv() {
    const header =
        'fecha,ingreso,gasto,categoria_gasto,odometro,batteryVoltage,nota';
    String cell(Object? value) =>
        '"${'$value'.replaceAll('"', '""').replaceAll('\n', ' ')}"';
    final rows = records.map(
      (record) => [
        DateFormat('yyyy-MM-dd').format(record.date),
        record.earnings,
        record.expense,
        record.expenseCategory,
        record.odometer,
        record.batteryVoltage ?? '',
        record.note,
      ].map(cell).join(','),
    );
    return [header, ...rows].join('\r\n');
  }

  Future<void> restoreBackupJson(String source) async {
    await _requireWriteAccess();
    final decoded = jsonDecode(source);
    if (decoded is! Map) throw const FormatException('Respaldo no válido');
    await _replaceWithPortableBackup(Map<String, dynamic>.from(decoded));
    _load();
  }

  Future<void> _initialize() async {
    // Priorizar autorización: las consultas públicas opcionales compiten por
    // la misma conexión móvil y ya tienen respaldo en la caché local.
    if (_supabase.auth.currentUser == null) {
      unawaited(refreshProjectIdentity(routine: true));
      unawaited(refreshWhatsAppSettings(routine: true));
    }
    await _initialReferralCapture;
    unawaited(_captureInstallReferrer());
    try {
      await _migrateLegacyMaintenance();
      await _migrateSyncMetadata();
      await _seedInitialEarningsIfEmpty();
      await _seedInitialMaintenanceIfEmpty();
      await _seedSyncQueueIfNeeded();
      _load();
    } finally {
      initialized = true;
      notifyListeners();
    }
    final hadPendingAuthState = _hasPendingAuthState;
    final pendingAuthUser = _pendingAuthUser;
    _hasPendingAuthState = false;
    _pendingAuthUser = null;
    if (hadPendingAuthState) {
      unawaited(_handleAuthState(pendingAuthUser));
    } else {
      unawaited(restoreGoogleSession());
    }
  }

  Future<void> configureFirstVehicle({
    required String name,
    String registration = '',
    double initialOdometer = 0,
  }) async {
    await _requireWriteAccess();
    if (activeVehicle != null) return;
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'El nombre es obligatorio.');
    }
    final now = DateTime.now();
    final vehicleId = 'vehicle-$activeUserId-primary';
    final vehicle = VehicleProfile(
      id: vehicleId,
      userId: activeUserId,
      name: cleanName,
      registration: registration.trim(),
      initialOdometer: initialOdometer,
      createdAt: now,
      updatedAt: now,
      deviceId: deviceId,
      syncStatus: SyncStatus.pending,
    );
    await _meta.put('activeVehicleId:$activeUserId', vehicleId);
    await _meta.put('vehicle:$vehicleId', vehicle.toMap());
    await _syncQueue.enqueue(
      entityType: SyncEntityType.vehicle,
      entityId: vehicleId,
      action: SyncAction.upsert,
      userId: activeUserId,
      vehicleId: vehicleId,
      rollbackOnLicenseRejection: true,
    );
    await _enqueueSettingsSync();
    if (user != null) {
      await _claimLocalDataForSignedInUser();
    }
    if (initialOdometer > 0 && records.isEmpty) {
      await save(
        DailyRecord(
          id: 'vehicle-setup-${now.microsecondsSinceEpoch}',
          date: DateTime(now.year, now.month, now.day),
          earnings: 0,
          odometer: initialOdometer,
          note: 'Odometro inicial del vehiculo',
        ),
      );
    }
    notifyListeners();
    unawaitedSync();
  }

  /// Prepara soporte multivehículo sin exponer todavía una pantalla de flota.
  Future<bool> _adoptExistingMarketplaceVehicleForGoogleUser() async {
    final currentUser = user;
    if (currentUser == null || activeVehicle != null) {
      return activeVehicle != null;
    }

    final response = await _supabase.rpc('get_my_marketplace_onboarding');
    if (response is! Map) return false;

    final onboarding = MarketplaceOnboarding.fromMap(response);
    if (onboarding.vehicles.isEmpty) return false;

    final canonicalId = 'vehicle-${currentUser.id}-primary';
    var selected = onboarding.vehicles.first;
    for (final vehicle in onboarding.vehicles) {
      if (vehicle.id == canonicalId) {
        selected = vehicle;
        break;
      }
    }

    final selectedName = selected.name?.trim();
    final now = DateTime.now();
    final vehicle = VehicleProfile(
      id: selected.id,
      userId: currentUser.id,
      name: selectedName == null || selectedName.isEmpty
          ? 'Mi Tuk Tuk'
          : selectedName,
      registration: selected.registration?.trim() ?? '',
      createdAt: now,
      updatedAt: now,
      deviceId: deviceId,
      syncStatus: SyncStatus.pending,
    );

    await _meta.put('activeVehicleId:${currentUser.id}', vehicle.id);
    await _meta.put('vehicle:${vehicle.id}', vehicle.toMap());
    await _syncQueue.enqueue(
      entityType: SyncEntityType.vehicle,
      entityId: vehicle.id,
      action: SyncAction.upsert,
      userId: currentUser.id,
      vehicleId: vehicle.id,
      rollbackOnLicenseRejection: true,
    );
    await _enqueueSettingsSync();
    await _claimLocalDataForSignedInUser();
    _load();
    notifyListeners();
    return true;
  }
  Future<VehicleProfile> createVehicle({
    required String name,
    String registration = '',
    double initialOdometer = 0,
  }) async {
    await _requireWriteAccess();
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'El nombre es obligatorio.');
    }
    final now = DateTime.now();
    final vehicleId =
        'vehicle-$activeUserId-${now.microsecondsSinceEpoch}-${Random().nextInt(999999)}';
    final vehicle = VehicleProfile(
      id: vehicleId,
      userId: activeUserId,
      name: cleanName,
      registration: registration.trim(),
      initialOdometer: initialOdometer,
      createdAt: now,
      updatedAt: now,
      deviceId: deviceId,
      syncStatus: SyncStatus.pending,
    );
    await _meta.put('vehicle:$vehicleId', vehicle.toMap());
    await _syncQueue.enqueue(
      entityType: SyncEntityType.vehicle,
      entityId: vehicleId,
      action: SyncAction.upsert,
      userId: activeUserId,
      vehicleId: vehicleId,
      rollbackOnLicenseRejection: true,
    );
    notifyListeners();
    unawaitedSync();
    return vehicle;
  }

  Future<void> selectVehicle(String vehicleId) async {
    VehicleProfile? vehicle;
    for (final item in vehicles) {
      if (item.id == vehicleId) {
        vehicle = item;
        break;
      }
    }
    if (vehicle == null) {
      throw StateError('El vehículo no pertenece al usuario activo.');
    }
    await _meta.put('activeVehicleId:$activeUserId', vehicle.id);
    _load();
    unawaited(refreshFinancialHistory());
  }

  Future<void> updateActiveVehicle({
    required String name,
    String registration = '',
  }) async {
    await _requireWriteAccess();
    final current = activeVehicle;
    final cleanName = name.trim();
    if (current == null || cleanName.isEmpty) return;
    final updated = VehicleProfile(
      id: current.id,
      userId: current.userId,
      name: cleanName,
      registration: registration.trim(),
      initialOdometer: current.initialOdometer,
      createdAt: current.createdAt,
      updatedAt: DateTime.now(),
      deviceId: current.deviceId.isEmpty ? deviceId : current.deviceId,
      syncStatus: SyncStatus.pending,
    );
    await _meta.put('vehicle:${current.id}', updated.toMap());
    await _syncQueue.enqueue(
      entityType: SyncEntityType.vehicle,
      entityId: current.id,
      action: SyncAction.upsert,
      userId: activeUserId,
      vehicleId: current.id,
      previousPayload: current.toMap(),
      rollbackOnLicenseRejection: true,
    );
    notifyListeners();
    unawaitedSync();
  }

  Set<String> _marketplaceSuppressedIncomeIds(String ownerId) {
    final raw = _meta.get('marketplaceIncomeSuppressed:$ownerId');
    return raw is List ? raw.whereType<String>().toSet() : <String>{};
  }

  /// Permite auditar los ingresos automaticos locales aun sin mostrar un error
  /// al conductor. La cuarentena permanece hasta comprobacion del servidor.
  int get marketplaceIncomePendingVerificationCount =>
      _marketplaceSuppressedIncomeIds(activeUserId).length;

  void _load() {
    final ownerId = activeUserId;
    final vehicleId = activeVehicle?.id;
    final suppressed = _marketplaceSuppressedIncomeIds(ownerId);
    _records
      ..clear()
      ..addAll(
        _box.values
            .map((raw) => DailyRecord.fromMap(raw as Map))
            .where(
              (record) =>
                  !record.isDeleted &&
                  record.userId == ownerId &&
                  vehicleId != null &&
                  record.vehicleId == vehicleId &&
                  !suppressed.contains(record.id),
            )
            .toList(),
      );
    _maintenanceRecords
      ..clear()
      ..addAll(
        _maintenanceBox.values
            .map((raw) => MaintenanceRecord.fromMap(raw as Map))
            .where(
              (record) =>
                  !record.isDeleted &&
                  record.userId == ownerId &&
                  vehicleId != null &&
                  record.vehicleId == vehicleId,
            )
            .toList(),
      );
    notifyListeners();
  }

  List<DailyRecord> get _allDailyRecords =>
      _box.values.map((raw) => DailyRecord.fromMap(raw as Map)).toList();

  List<MaintenanceRecord> get _allMaintenanceRecords => _maintenanceBox.values
      .map((raw) => MaintenanceRecord.fromMap(raw as Map))
      .toList();

  Future<void> _seedSyncQueueIfNeeded() async {
    if (_meta.get('syncQueueV1Seeded') == true) return;
    for (final record in _allDailyRecords) {
      await _syncQueue.enqueue(
        entityType: SyncEntityType.dailyRecord,
        entityId: record.id,
        action: record.isDeleted ? SyncAction.delete : SyncAction.upsert,
        userId: record.userId,
        vehicleId: record.vehicleId,
      );
    }
    for (final record in _allMaintenanceRecords) {
      await _syncQueue.enqueue(
        entityType: SyncEntityType.maintenance,
        entityId: record.id,
        action: record.isDeleted ? SyncAction.delete : SyncAction.upsert,
        userId: record.userId,
        vehicleId: record.vehicleId,
      );
    }
    for (final vehicle in vehicles) {
      await _syncQueue.enqueue(
        entityType: SyncEntityType.vehicle,
        entityId: vehicle.id,
        action: SyncAction.upsert,
        userId: vehicle.userId,
        vehicleId: vehicle.id,
      );
    }
    await _meta.put('syncQueueV1Seeded', true);
  }

  Future<void> _migrateLegacyMaintenance() async {
    if (_maintenanceBox.isNotEmpty) return;
    final legacy = (_meta.get('maintenanceRecords') as List?) ?? [];
    if (legacy.isEmpty) return;
    for (final raw in legacy) {
      final record = MaintenanceRecord.fromMap(
        raw as Map,
      ).withSyncInfo(deviceId: deviceId);
      await _maintenanceBox.put(record.id, record.toMap());
    }
    await _meta.delete('maintenanceRecords');
  }

  Future<void> _migrateSyncMetadata() async {
    final fallbackVehicleId = activeVehicleIdOrNull;
    for (final key in _meta.keys.toList()) {
      if (key is! String || !key.startsWith('vehicle:')) continue;
      final raw = _meta.get(key);
      if (raw is! Map) continue;
      final vehicle = VehicleProfile.fromMap(raw);
      if (vehicle.schemaVersion < _databaseSchemaVersion ||
          vehicle.deviceId.isEmpty) {
        await _meta.put(key, vehicle.withSyncInfo(deviceId: deviceId).toMap());
      }
    }
    for (final record in _allDailyRecords) {
      final raw = _box.get(record.id);
      final hasLegacyVoltage =
          raw is Map &&
          (raw.containsKey('batteryPercent') ||
              raw.containsKey('chargeTo80v') ||
              (!raw.containsKey('batteryVoltage') &&
                  RegExp(
                    r'\bVoltaje\s*:',
                    caseSensitive: false,
                  ).hasMatch('${raw['note'] ?? ''}')));
      if (record.schemaVersion < _databaseSchemaVersion ||
          hasLegacyVoltage ||
          record.deviceId.isEmpty ||
          record.userId.isEmpty ||
          record.vehicleId.isEmpty) {
        final migrated = record.withSyncInfo(
          deviceId: deviceId,
          userId: record.userId.isEmpty ? localOwnerId : null,
          vehicleId: record.vehicleId.isEmpty ? fallbackVehicleId : null,
        );
        await _box.put(migrated.id, migrated.toMap());
      }
    }
    for (final record in _allMaintenanceRecords) {
      if (record.schemaVersion < _databaseSchemaVersion ||
          record.deviceId.isEmpty ||
          record.userId.isEmpty ||
          record.vehicleId.isEmpty) {
        final migrated = record.withSyncInfo(
          deviceId: deviceId,
          userId: record.userId.isEmpty ? localOwnerId : null,
          vehicleId: record.vehicleId.isEmpty ? fallbackVehicleId : null,
        );
        await _maintenanceBox.put(migrated.id, migrated.toMap());
      }
    }
    await _meta.put('databaseSchemaVersion', _databaseSchemaVersion);
  }

  Future<void> _seedInitialEarningsIfEmpty() async {
    if (activeVehicleIdOrNull == null) return;
    final currentSeedVersion = _meta.get('seedVersion');
    if (!OwnershipPolicy.shouldLoadHistoricalSeed(currentSeedVersion)) return;
    final canReplaceSeed =
        _box.isEmpty ||
        (_box.values.isNotEmpty &&
            _box.values.every((raw) {
              final map = raw as Map;
              return map['note'] == 'Carga inicial de ganancias' ||
                  map['note'] == 'Carga hasta 80 V';
            }));
    if (currentSeedVersion == _seedVersion || !canReplaceSeed) return;
    await _box.clear();
    for (var i = 0; i < _initialRecords.length; i++) {
      final item = _initialRecords[i];
      final record =
          DailyRecord(
            id: 'seed-${item.date.toIso8601String()}-${item.earnings}-${item.odometer}-$i',
            date: item.date,
            earnings: item.earnings,
            odometer: item.odometer,
            batteryVoltage: item.batteryVoltage,
            note: item.earnings > 0 ? 'Carga inicial de ganancias' : '',
          ).withSyncInfo(
            deviceId: deviceId,
            userId: localOwnerId,
            vehicleId: activeVehicleId,
          );
      await _box.put(record.id, record.toMap());
    }
    await _meta.put('seedVersion', _seedVersion);
    await _seedInitialMaintenanceIfEmpty();
    _load();
  }

  Future<void> _seedInitialMaintenanceIfEmpty() async {
    if (activeVehicleIdOrNull == null) return;
    if (_maintenanceBox.isNotEmpty) return;
    if (!OwnershipPolicy.shouldLoadHistoricalSeed(_meta.get('seedVersion'))) {
      return;
    }
    await _meta.put('maintenanceIntervalKm', _defaultMaintenanceIntervalKm);
    final record =
        MaintenanceRecord(
          id: 'maintenance-seed-2026-03-14',
          dateTime: DateTime(2026, 3, 14, 9),
          odometer: 526,
          type: 'General',
          description: 'Mantenimiento general registrado',
          notes: 'Base para calcular el proximo mantenimiento cada 5,000 km.',
        ).withSyncInfo(
          deviceId: deviceId,
          userId: localOwnerId,
          vehicleId: activeVehicleId,
        );
    await _maintenanceBox.put(record.id, record.toMap());
  }

  Future<void> _marketplaceIncomeWrites = Future<void>.value();

  Future<void>? _marketplaceIncomeRefresh;
  String? marketplaceIncomeReconciliationError;

  /// Audits old local income against the server. Only records explicitly
  /// confirmed as deleted test jobs are tombstoned locally; unverified income
  /// remains preserved, and real settlement restores eligible records.
  Future<void> _auditLegacyMarketplaceIncomes(
      MarketplaceService service, String ownerId) async {
    final validId = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
    final byJobId = <String, String>{};
    for (final record in _allDailyRecords) {
      if (record.userId != ownerId ||
          record.isDeleted ||
          !record.isMarketplaceJobIncome) {
        continue;
      }
      final rawId = record.id.substring('marketplace-job-'.length);
      if (validId.hasMatch(rawId)) {
        byJobId[rawId.toLowerCase()] = record.id;
      }
    }
    if (byJobId.isEmpty) return;
    final jobIds = byJobId.keys.toList()..sort();
    final suppression = _marketplaceSuppressedIncomeIds(ownerId);
    final cursorKey = 'marketplaceIncomeAuditOffset:$ownerId';
    final storedCursor = _meta.get(cursorKey);
    var offset = storedCursor is int &&
            storedCursor >= 0 && storedCursor < jobIds.length
        ? storedCursor : 0;
    // Limit network work to four 50-job batches per refresh.
    for (var batch = 0; batch < 4 && offset < jobIds.length; batch++) {
      final chunk = jobIds.skip(offset).take(50).toList();
      final serverRows = await service.incomeVerification(chunk);
      if (_disposed || activeUserId != ownerId) return;
      final rows = <String, Map<String, dynamic>>{};
      for (final row in serverRows) {
        final uuid = '${row['job_id']}'.toLowerCase();
        if (chunk.contains(uuid)) rows[uuid] = row;
      }
      for (final id in chunk) {
        final row = rows[id];
        final settledRealJob = row != null &&
            row['status'] == 'settled' &&
            row['is_test'] == false &&
            row['is_deleted'] == false;
        final recordId = byJobId[id]!;
        if (row != null &&
            row['is_test'] == true &&
            row['is_deleted'] == true) {
          // Solo limpia pruebas cuya eliminación confirmó el servidor.
          final raw = _box.get(recordId);
          if (raw is Map) {
            final existing = DailyRecord.fromMap(raw);
            if (existing.id != recordId || existing.userId != ownerId) {
              throw StateError('MARKETPLACE_INCOME_OWNER_MISMATCH');
            }
            if (!existing.isDeleted) {
              final now = DateTime.now().toUtc();
              await _box.put(
                recordId,
                existing
                    .withSyncInfo(
                      deviceId: deviceId,
                      syncStatus: SyncStatus.synced,
                      updatedAt: now,
                      deletedAt: now,
                    )
                    .toMap(),
              );
            }
          }
          final operationId = '${SyncEntityType.dailyRecord.name}:$recordId';
          final pendingRaw = Hive.box(_syncQueueBox).get(operationId);
          if (pendingRaw is Map &&
              SyncOperation.fromMap(pendingRaw).userId == ownerId) {
            await _syncQueue.complete([operationId]);
          }
          suppression.remove(recordId);
        } else if (settledRealJob) {
          suppression.remove(recordId);
        } else {
          suppression.add(recordId);
        }
      }
      offset += chunk.length;
    }
    if (_disposed || activeUserId != ownerId) return;
    await _meta.put('marketplaceIncomeSuppressed:$ownerId',
        suppression.toList(growable: false));
    await _meta.put(cursorKey, offset == jobIds.length ? 0 : offset);
    if (_disposed || activeUserId != ownerId) return;
    _load();
    // Los ingresos en revision siguen almacenados y fuera de los totales
    // hasta validarlos. La revision pendiente no es un error de sincronizacion
    // ni requiere una accion en el menu del conductor.
    // Los fallos reales se informan desde _reconcileMarketplaceIncomes.
  }

  Future<void> reconcileMarketplaceIncomes(MarketplaceService service) =>
      _marketplaceIncomeRefresh ??= _reconcileMarketplaceIncomes(service)
          .whenComplete(() => _marketplaceIncomeRefresh = null);

  Future<void> _reconcileMarketplaceIncomes(MarketplaceService service) async {
    final ownerId = activeUserId;
    final cursorKey = 'marketplaceIncomeCursor:$ownerId';
    marketplaceIncomeReconciliationError = null;
    try {
      await _auditLegacyMarketplaceIncomes(service, ownerId);
      final raw = _meta.get(cursorKey);
      MarketplaceJob? cursor = raw is Map ? MarketplaceJob.fromMap(raw) : null;
      var caughtUp = false;
      // Initial recovery and subsequent updates are both bounded. updated_at
      // also captures old bookings settled after their creation-date page.
      for (var pageNumber = 0; pageNumber < 2; pageNumber++) {
        final page = await service.incomePage(after: cursor);
        if (_disposed || activeUserId != ownerId) return;
        if (page.isEmpty) {
          caughtUp = true;
          break;
        }
        await _applyMarketplaceIncomePage(page, cursor, ownerId);
        cursor = page.last;
        await _meta.put(cursorKey, {
          'job_id': cursor.id,
          'updated_at': cursor.updatedAt!.toUtc().toIso8601String(),
        });
        if (page.length < 50) {
          caughtUp = true;
          break;
        }
      }
      if (caughtUp) await _recoverMissingMarketplaceIncomes(service, ownerId);
    } catch (_) {
      if (!_disposed && activeUserId == ownerId) {
        marketplaceIncomeReconciliationError =
            'No se pudieron conciliar algunos ingresos. Se reintentará al actualizar.';
      }
    }
    if (!_disposed && activeUserId == ownerId) notifyListeners();
  }

  Future<void> _applyMarketplaceIncomePage(
      List<MarketplaceJob> page, MarketplaceJob? cursor, String ownerId) async {
    Object? failure;
    for (final job in page) {
      if (_disposed || activeUserId != ownerId) {
        throw StateError('INCOME_OWNER_CHANGED');
      }
      try {
        if (job.updatedAt == null ||
            (cursor != null &&
                (job.updatedAt!.isBefore(cursor.updatedAt!) ||
                    (job.updatedAt == cursor.updatedAt &&
                        job.id.compareTo(cursor.id) <= 0)))) {
          throw StateError('INVALID_MARKETPLACE_INCOME_CURSOR');
        }
        cursor = job;
        await reconcileMarketplaceJob(job);
      } catch (error) {
        failure ??= error;
      }
    }
    // No cursor is committed after a failure; successful rows are idempotent.
    if (failure != null) throw failure;
    if (_disposed || activeUserId != ownerId) {
      throw StateError('INCOME_OWNER_CHANGED');
    }
  }

  Future<void> _recoverMissingMarketplaceIncomes(
      MarketplaceService service, String ownerId) async {
    final completedKey = 'marketplaceIncomeSweepCompleted:$ownerId';
    final cursorKey = 'marketplaceIncomeSweepCursor:$ownerId';
    final now = DateTime.now().toUtc();
    final last = DateTime.tryParse('${_meta.get(completedKey)}');
    if (last == null) {
      // The initial delta recovery just scanned all existing settlements.
      await _meta.put(completedKey, now.toIso8601String());
      return;
    }
    final raw = _meta.get(cursorKey);
    if (raw == null && now.difference(last) < const Duration(days: 1)) return;
    final cursor = raw is Map ? MarketplaceJob.fromMap(raw) : null;
    // One extra page per refresh, only while a periodic recovery is due.
    // Recovers omissions after backup restoration or late transaction commits.
    final page = await service.incomePage(after: cursor);
    await _applyMarketplaceIncomePage(page, cursor, ownerId);
    if (page.length < 50) {
      await _meta.put(completedKey, now.toIso8601String());
      await _meta.delete(cursorKey);
    } else {
      await _meta.put(cursorKey, {
        'job_id': page.last.id,
        'updated_at': page.last.updatedAt!.toUtc().toIso8601String(),
      });
    }
  }

  Future<void> reconcileMarketplaceJob(MarketplaceJob job,
      {double? distanceKm}) async {
    if (job.status != 'settled' || job.isTest == true) return;
    if (job.isTest == null) throw StateError('MARKETPLACE_TEST_FLAG_REQUIRED');
    final vehicleId = job.vehicleId;
    if (vehicleId == null ||
        vehicleId.trim().isEmpty ||
        job.id.isEmpty ||
        !job.finalPrice.isFinite ||
        job.finalPrice <= 0) {
      throw StateError('INVALID_MARKETPLACE_INCOME');
    }
    final ownerId = activeUserId;
    final raw = _meta.get('vehicle:$vehicleId');
    if (raw != null &&
        (raw is! Map ||
            VehicleProfile.fromMap(raw).userId != ownerId ||
            VehicleProfile.fromMap(raw).isDeleted)) {
      throw StateError('MARKETPLACE_VEHICLE_OWNER_MISMATCH');
    }
    if (raw == null) {
      final now = DateTime.now();
      // Marketplace and Control share public.vehicles.id: never remap to the
      // active/primary vehicle and never replace an existing local profile.
      final vehicle = VehicleProfile(
        id: vehicleId,
        userId: ownerId,
        name: job.vehicleName ?? 'Vehículo Marketplace',
        registration: job.vehicleRegistration ?? '',
        createdAt: now,
        updatedAt: now,
        deviceId: deviceId,
        syncStatus: SyncStatus.synced,
      );
      await _meta.put('vehicle:$vehicleId', vehicle.toMap());
    }
    if (activeUserId != ownerId || _disposed) return;
    await ensureMarketplaceJobIncome(
        jobId: job.id,
        amount: job.finalPrice,
        vehicleId: vehicleId,
        distanceKm: distanceKm ?? job.distanceKm,
        completedAt: job.completedAt ?? job.updatedAt);
  }

  Future<void> ensureMarketplaceJobIncome({
    required String jobId,
    required double amount,
    String? vehicleId,
    double? distanceKm,
    DateTime? completedAt,
  }) {
    final ownerId = activeUserId;
    final write =
        _marketplaceIncomeWrites.then((_) => _writeMarketplaceJobIncome(
              jobId: jobId,
              amount: amount,
              vehicleId: vehicleId,
              ownerId: ownerId,
              distanceKm: distanceKm,
              completedAt: completedAt,
            ));
    _marketplaceIncomeWrites = write.catchError((Object _) {});
    return write;
  }

  Future<void> _writeMarketplaceJobIncome({
    required String jobId,
    required double amount,
    required String? vehicleId,
    required String ownerId,
    double? distanceKm,
    DateTime? completedAt,
  }) async {
    if (jobId.trim().isEmpty ||
        !amount.isFinite ||
        amount <= 0 ||
        vehicleId == null ||
        vehicleId.trim().isEmpty ||
        ownerId != activeUserId) {
      return;
    }

    final incomeId = 'marketplace-job-${jobId.trim()}';

    final existingRaw = _box.get(incomeId);
    if (existingRaw != null) {
      final existing = DailyRecord.fromMap(existingRaw as Map);
      if (!existing.isDeleted) {
        if (existing.userId != ownerId) {
          throw StateError('MARKETPLACE_INCOME_OWNER_MISMATCH');
        }
        var fixed = existing;
        if (existing.vehicleId != vehicleId) {
          fixed = fixed.withSyncInfo(deviceId: deviceId, vehicleId: vehicleId);
        }
        // Solo completar distancia fuente antigua ausente: no cambiar precio.
        if (fixed.marketplaceDistanceKm == null &&
            distanceKm != null && distanceKm.isFinite && distanceKm >= 0) {
          fixed = fixed.withMarketplaceValues(sourceDistanceKm: distanceKm);
        }
        if (fixed.vehicleId != existing.vehicleId ||
            fixed.marketplaceDistanceKm != existing.marketplaceDistanceKm) {
          await _saveDailyRecord(fixed, preserveVehicle: true);
        }
        await _rebaseMarketplaceVehicleOdometers(ownerId, vehicleId);
        return;
      }
    }

    final completed = completedAt ?? DateTime.now();

    final odometer = marketplaceIncomeOdometerFromHistory(
      records: _allDailyRecords.where((record) =>
          record.userId == ownerId && record.vehicleId == vehicleId),
      distanceKm: distanceKm,
    );

    final record = DailyRecord(
      id: incomeId,
      date: completed,
      earnings: amount,
      odometer: odometer,
      marketplaceDistanceKm: distanceKm != null &&
              distanceKm.isFinite && distanceKm >= 0
          ? distanceKm
          : null,
      note: 'Trabajo TUKTUK (automático)',
      deviceId: deviceId,
      userId: activeUserId,
      vehicleId: vehicleId,
    );

    await _saveDailyRecord(record, preserveVehicle: true);
    await _rebaseMarketplaceVehicleOdometers(ownerId, vehicleId);
  }

  /// Recalcula únicamente odómetros automáticos de UN vehículo. Se guardan
  /// con su clave estable y pasan por la cola de sincronización ordinaria.
  Future<void> _rebaseMarketplaceVehicleOdometers(
      String ownerId, String vehicleId) async {
    if (_disposed || activeUserId != ownerId) return;
    final timeline = _allDailyRecords.where((r) =>
        r.userId == ownerId && r.vehicleId == vehicleId && !r.isDeleted);
    final rebased = marketplaceRebasedOdometers(timeline);
    var hasChanges = false;
    for (final entry in rebased.entries) {
      if (_disposed || activeUserId != ownerId) return;
      final raw = _box.get(entry.key);
      if (raw is! Map) continue;
      final current = DailyRecord.fromMap(raw);
      if (current.userId != ownerId || current.vehicleId != vehicleId ||
          !marketplaceRebaseNeedsUpdate(current, entry.value)) {
        continue;
      }
      final fixed = current.withMarketplaceValues(derivedOdometer: entry.value)
          .withSyncInfo(
            deviceId: deviceId,
            syncStatus: SyncStatus.pending,
            updatedAt: DateTime.now(),
          );
      await _box.put(fixed.id, fixed.toMap());
      await _syncQueue.enqueue(
        entityType: SyncEntityType.dailyRecord,
        entityId: fixed.id,
        action: SyncAction.upsert,
        userId: ownerId,
        vehicleId: vehicleId,
        previousPayload: Map<String, dynamic>.from(raw),
        rollbackOnLicenseRejection: true,
      );
      hasChanges = true;
    }
    // Evitar peticiones recursivas cuando el recalculo no modifico nada.
    if (hasChanges) {
      _load();
      unawaitedSync();
    }
  }

  Future<void> save(DailyRecord record) async {
    if (record.isMarketplaceJobIncome) {
      throw StateError('MARKETPLACE_JOB_INCOME_READ_ONLY');
    }

    await _saveDailyRecord(record);
  }

  Future<void> _saveDailyRecord(DailyRecord record,
      {bool preserveVehicle = false}) async {
    await _requireWriteAccess();
    if (preserveVehicle && record.userId != activeUserId) {
      throw StateError('MARKETPLACE_INCOME_OWNER_MISMATCH');
    }
    final previousRaw = _box.get(record.id);
    final normalized = record.withSyncInfo(
      deviceId: deviceId,
      userId: activeUserId,
      vehicleId: preserveVehicle ? record.vehicleId : activeVehicleId,
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now(),
    );
    await _box.put(normalized.id, normalized.toMap());
    await _syncQueue.enqueue(
      entityType: SyncEntityType.dailyRecord,
      entityId: normalized.id,
      action: SyncAction.upsert,
      userId: normalized.userId,
      vehicleId: normalized.vehicleId,
      previousPayload:
          previousRaw is Map ? Map<String, dynamic>.from(previousRaw) : null,
      rollbackOnLicenseRejection: true,
    );
    if (!record.isMarketplaceJobIncome) {
      await _rebaseMarketplaceVehicleOdometers(
        normalized.userId, normalized.vehicleId);
    }
    _load();
    unawaitedSync();
  }

  Future<void> delete(String id) async {
    if (id.startsWith('marketplace-job-')) {
      throw StateError('MARKETPLACE_JOB_INCOME_READ_ONLY');
    }

    await _requireWriteAccess();
    final raw = _box.get(id);
    if (raw != null) {
      final record = DailyRecord.fromMap(raw as Map).withSyncInfo(
        deviceId: deviceId,
        userId: activeUserId,
        vehicleId: activeVehicleId,
        syncStatus: SyncStatus.pending,
        updatedAt: DateTime.now(),
        deletedAt: DateTime.now(),
      );
      await _box.put(record.id, record.toMap());
      await _syncQueue.enqueue(
        entityType: SyncEntityType.dailyRecord,
        entityId: record.id,
        action: SyncAction.delete,
        userId: record.userId,
        vehicleId: record.vehicleId,
        previousPayload: Map<String, dynamic>.from(raw),
        rollbackOnLicenseRejection: true,
      );
    }
    if (raw is Map) {
      final previous = DailyRecord.fromMap(raw);
      await _rebaseMarketplaceVehicleOdometers(
        previous.userId, previous.vehicleId);
    }
    _load();
    unawaitedSync();
  }

  Future<void> saveMaintenance(MaintenanceRecord record) async {
    await _requireWriteAccess();
    final previousRaw = _maintenanceBox.get(record.id);
    final normalized = record.withSyncInfo(
      deviceId: deviceId,
      userId: activeUserId,
      vehicleId: activeVehicleId,
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now(),
    );
    await _maintenanceBox.put(normalized.id, normalized.toMap());
    await _syncQueue.enqueue(
      entityType: SyncEntityType.maintenance,
      entityId: normalized.id,
      action: SyncAction.upsert,
      userId: normalized.userId,
      vehicleId: normalized.vehicleId,
      previousPayload: previousRaw is Map
          ? Map<String, dynamic>.from(previousRaw)
          : null,
      rollbackOnLicenseRejection: true,
    );
    _load();
    unawaitedSync();
  }

  Future<void> deleteMaintenance(String id) async {
    await _requireWriteAccess();
    final raw = _maintenanceBox.get(id);
    if (raw != null) {
      final record = MaintenanceRecord.fromMap(raw as Map).withSyncInfo(
        deviceId: deviceId,
        userId: activeUserId,
        vehicleId: activeVehicleId,
        syncStatus: SyncStatus.pending,
        updatedAt: DateTime.now(),
        deletedAt: DateTime.now(),
      );
      await _maintenanceBox.put(record.id, record.toMap());
      await _syncQueue.enqueue(
        entityType: SyncEntityType.maintenance,
        entityId: record.id,
        action: SyncAction.delete,
        userId: record.userId,
        vehicleId: record.vehicleId,
        previousPayload: Map<String, dynamic>.from(raw),
        rollbackOnLicenseRejection: true,
      );
    }
    _load();
    unawaitedSync();
  }

  Future<void> setMaintenanceInterval(double intervalKm) async {
    await _requireWriteAccess();
    final previousSettings = _settingsRollbackPayload();
    await _meta.put('maintenanceIntervalKm', intervalKm);
    await _enqueueSettingsSync(previousPayload: previousSettings);
    _load();
    unawaitedSync();
  }

  static const _jobsLoginIntentKey = 'marketplaceJobsLoginIntentAt';
  int? _jobsLoginIntentAt;

  Future<void> _saveJobsLoginIntent(int? requestedAt) async {
    _jobsLoginIntentAt = requestedAt;
    try {
      if (requestedAt == null) {
        await _meta.delete(_jobsLoginIntentKey);
      } else {
        await _meta.put(_jobsLoginIntentKey, requestedAt);
      }
    } catch (_) {
      // La preferencia de navegación no debe impedir el acceso a la cuenta.
    }
  }

  // OAuth web recarga la aplicación. Guardar solo el destino local, sin
  // credenciales, y consumirlo una vez al recibir una sesión autenticada.
  bool consumeJobsLoginIntent() {
    int? requestedAt = _jobsLoginIntentAt;
    try {
      final saved = _meta.get(_jobsLoginIntentKey);
      if (requestedAt == null && saved is int) requestedAt = saved;
    } catch (_) {
      // Usar la intención en memoria si el almacenamiento no está disponible.
    }
    unawaited(_saveJobsLoginIntent(null));
    if (requestedAt == null) return false;
    final age = DateTime.now().millisecondsSinceEpoch - requestedAt;
    return age >= 0 && age <= const Duration(minutes: 15).inMilliseconds;
  }

  Future<void> signIn({bool returnToJobs = false}) async {
    await _saveJobsLoginIntent(
      returnToJobs ? DateTime.now().millisecondsSinceEpoch : null,
    );
    syncMessage = 'Abriendo acceso seguro con Google...';
    notifyListeners();
    try {
      final launched = await _supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? webOAuthRedirect(Uri.base) : _supabaseMobileRedirect,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
      if (!launched && returnToJobs) {
        throw StateError('No se pudo abrir el acceso con Google.');
      }
    } catch (_) {
      await _saveJobsLoginIntent(null);
      rethrow;
    }
  }

  Future<void> restoreGoogleSession() async {
    await _handleAuthState(_supabase.auth.currentUser);
  }

  Future<void> signOut() async {
    final currentUser = _supabase.auth.currentUser;
    await _saveJobsLoginIntent(null);
    if (_disposed || _supabase.auth.currentUser?.id != currentUser?.id) return;
    _stopAutomaticSync();
    if (currentUser != null) {
      await _pushTokenCoordinator?.unregisterBeforeSignOut(currentUser.id);
    }
    // A delayed push-token cleanup must not sign out a newly opened account.
    if (_disposed || _supabase.auth.currentUser?.id != currentUser?.id) return;
    await marketplaceOwnPhotoCache.purge();
    if (_disposed || _supabase.auth.currentUser?.id != currentUser?.id) return;
    await _supabase.auth.signOut();
    if (currentUser != null) {
      await MarketplacePromoArtworkCache(_meta).clear(currentUser.id);
    }
    if (_disposed || _supabase.auth.currentUser != null) return;
    user = null;
    conductorAppAccessState = _blockedConductorUserId == null
        ? ConductorAppAccessState.allowed
        : ConductorAppAccessState.suspended;
    _load();
    await refreshLicense();
    if (_disposed || _supabase.auth.currentUser != null) return;
    syncMessage = 'Sesion cerrada. La base local sigue en este dispositivo';
    notifyListeners();
  }

  Future<void> restoreThenSync() async {
    _fullRecoveryRequested = true;
    _historyVerifiedUserId = null;
    notifyListeners();
    await syncNow();
  }

  Future<void> syncNow({bool routine = false}) async {
    if (conductorLocalOnly) {
      await refreshConductorAppAccess();
      return;
    }
    if (conductorAppAccessState != ConductorAppAccessState.allowed) return;
    if (!conductorAgencyAccessAllowed ||
        (activeVehicle == null && !_fullRecoveryRequested &&
         _historyVerifiedUserId == user?.id)) {
      return;
    }
    final quiet = routine && pendingSyncCount == 0 && !_syncFailed &&
        !_fullRecoveryRequested && _historyVerifiedUserId == user?.id &&
        lastSyncAt != null && financialHistoryFresh && !financialHistoryMismatch;
    await _withSync(() async {
      if (!conductorAgencyAccessAllowed ||
          conductorAppAccessState != ConductorAppAccessState.allowed) {
        return;
      }
      await _refreshLicenseIfNeeded();
      final recovery = _fullRecoveryRequested ||
          _historyVerifiedUserId != user?.id;
      if (activeVehicle == null && !recovery) {
        syncMessage = 'Configura tu primer vehiculo para comenzar';
        return;
      }
      _fullRecoveryRequested = false;
      try {
        await _synchronizeWithSupabase(fullRefresh: recovery);
      } catch (_) {
        if (recovery) _fullRecoveryRequested = true;
        rethrow;
      }
      final blocked = pendingConflictCount;
      syncMessage = blocked > 0
          ? '$blocked conflicto(s) entre dispositivos. '
              'Las versiones están guardadas; el resto se sincroniza.'
          : pendingSyncCount == 0
              ? 'Datos sincronizados de forma segura'
              : 'Cambios guardados localmente, pendientes de conexion';
    }, quiet: quiet);
  }

  void _showActiveSync() {
    if (!syncing || !_quietSync) return;
    _quietSync = false;
    syncMessage = 'Sincronizando...';
    notifyListeners();
  }

  void unawaitedSync({bool routine = false}) {
    if (!conductorAgencyAccessAllowed ||
        conductorAppAccessState != ConductorAppAccessState.allowed) {
      return;
    }
    if (syncing) {
      _syncRequestedWhileRunning = true;
      if (!routine) _showActiveSync();
      return;
    }
    _syncDebounceTimer?.cancel();
    _syncDebounceTimer = Timer(
      const Duration(milliseconds: 900),
      () => unawaited(syncNow(routine: routine)),
    );
  }

  Future<void> _withSync(Future<void> Function() action, {
    bool propagateFailure = false,
    bool quiet = false,
  }) async {
    if (syncing) {
      _syncRequestedWhileRunning = true;
      if (!quiet) _showActiveSync();
      return;
    }
    _syncDebounceTimer?.cancel();
    _syncDebounceTimer = null;
    final syncingUserId = user?.id;
    syncing = true;
    _quietSync = quiet;
    _syncFailed = false;
    if (!quiet) syncMessage = 'Sincronizando...';
    notifyListeners();
    try {
      await action();
      await refreshFinancialHistory(ifStale: _quietSync);
      _consecutiveSyncFailures = 0;
      _retrySyncTimer?.cancel();
      _retrySyncTimer = null;
      if (syncingUserId != null && conductorAgencyAccessAllowed &&
          user?.id == syncingUserId) {
        _lastSuccessfulSync = _syncClock.elapsed;
        await _meta.put(
          'lastSyncAt:$syncingUserId',
          DateTime.now().toIso8601String(),
        );
      }
    } catch (error) {
      _syncFailed = true;
      syncMessage = error is TemporarySyncException &&
          error.cause == 'history discrepancy preserved locally'
          ? 'Historial por verificar. Tus registros se conservan.'
          : 'No se completó la sincronización. Tus registros se conservan.';
      _scheduleSyncRetry();
      // A failed local push/pull must not prevent independent statistics.
      // Do not amplify an idle network failure with another full history read.
      if (!_quietSync || !financialHistoryFresh) {
        await refreshFinancialHistory();
      }
      if (propagateFailure) rethrow;
    } finally {
      syncing = false;
      _quietSync = false;
      notifyListeners();
      if (_syncRequestedWhileRunning && user != null) {
        _syncRequestedWhileRunning = false;
        unawaitedSync(routine: true);
      }
    }
  }

  /// Comprobación por cuenta y proyecto (no suspende la identidad Google global).
  /// Sin verificación remota no se habilitan las operaciones de agencia.
  Future<bool> _checkConductorAppAccess(User target) {
    if (_disposed || _supabase.auth.currentUser?.id != target.id) {
      return Future.value(false);
    }
    final previous = _conductorAppAccessRequest;
    if (previous != null) {
      if (_conductorAppAccessRequestUserId == target.id) return previous;
      return previous.then((_) => _checkConductorAppAccess(target));
    }
    _conductorAppAccessRequestUserId = target.id;
    final request = _fetchConductorAppAccess(target).whenComplete(() {
      _conductorAppAccessRequest = null;
      _conductorAppAccessRequestUserId = null;
      if (!_disposed) notifyListeners();
    });
    _conductorAppAccessRequest = request;
    if (initialized && !_disposed) notifyListeners();
    return request;
  }

  Future<bool> _fetchConductorAppAccess(User target) async {
    try {
      // Evitar esperas indefinidas en redes móviles inestables.
      // Un timeout no autoriza operaciones de agencia ni bloquea el control local.
      final response = await _supabase
          .rpc('get_my_tuktuk_conductor_app_access')
          .timeout(const Duration(seconds: 10));
      if (response is! Map || response['suspended'] is! bool) {
        throw StateError('ACCESS_RESPONSE_INVALID');
      }
      if (_disposed || _supabase.auth.currentUser?.id != target.id) return false;

      final suspended = response['suspended'] == true;
      _resetConductorAccessRetry();
      if (suspended) {
        _blockedConductorUserId = target.id;
        conductorAppSuspensionReason =
            response['reason']?.toString().trim().isNotEmpty == true
                ? response['reason'].toString().trim()
                : null;
        await _meta.put(_conductorAppBlockedUserKey, target.id);
        // An access decision is valid only for the account that requested it.
        if (_disposed || _supabase.auth.currentUser?.id != target.id) return false;
        conductorAppAccessState = ConductorAppAccessState.suspended;
        unawaited(marketplaceOwnPhotoCache.purge());
        _stopAutomaticSync();
        notifyListeners();
        // El cierre local corta la sesión de esta APK/WebApp sin revocar
        // sesiones de Cliente, Admin u otros dispositivos del usuario.
        try {
          await _supabase.auth.signOut();
        } catch (_) {
          // Sigue bloqueado aunque el cierre remoto no responda.
        }
      } else {
        if (_blockedConductorUserId != null) {
          await _meta.delete(_conductorAppBlockedUserKey);
          _blockedConductorUserId = null;
        }
        conductorAppSuspensionReason = null;
        conductorAppAccessState = ConductorAppAccessState.allowed;
      }
      notifyListeners();
      return !suspended;
    } catch (_) {
      if (_disposed || _supabase.auth.currentUser?.id != target.id) return false;
      conductorAppAccessState = _blockedConductorUserId != null
          ? ConductorAppAccessState.suspended
          : ConductorAppAccessState.unavailable;
      _syncFailed = true;
      _stopAutomaticSync();
      _scheduleConductorAccessRetry(target.id);
      notifyListeners();
      return false;
    }
  }

  Future<void> refreshConductorAppAccess() async {
    final account = _supabase.auth.currentUser;
    if (account == null || conductorAccessChecking || _disposed || !initialized ||
        _startupAccessFuture != null) {
      return;
    }
    final previous = conductorAppAccessState;
    final allowed = await _checkConductorAppAccess(account);
    if (allowed &&
        previous != ConductorAppAccessState.allowed &&
        initialized &&
        !_disposed) {
      // Al reactivar o volver la conexión, restaurar sincronización normal.
      unawaited(_handleAuthState(account, accessAlreadyVerified: true));
    }
  }

  Future<void> _handleAuthState(User? authenticatedUser, {
    bool accessAlreadyVerified = false,
  }) async {
    // Startup and reconnect callbacks can arrive after a newer auth event.
    // Never clear or restore a different account from a stale callback.
    if (_disposed ||
        _supabase.auth.currentUser?.id != authenticatedUser?.id) {
      return;
    }
    marketplaceOwnPhotoCache.retainOwner(authenticatedUser?.id);
    if (authenticatedUser == null) {
      _resetConductorAccessRetry();
      _syncFailed = false;
      user = null;
      conductorAppAccessState = _blockedConductorUserId == null
          ? ConductorAppAccessState.allowed
          : ConductorAppAccessState.suspended;
      referralProgram = null;
      referrals = const [];
      referralLoadState = ReferralLoadState.idle;
      referralError = null;
      referralClaimNeedsRetry = false;
      _stopAutomaticSync();
      _load();
      await refreshLicense();
      if (_disposed || _supabase.auth.currentUser != null) return;
      if (initialized) {
        syncMessage = 'Entra con Google para activar la sincronizacion';
        notifyListeners();
      }
      return;
    }
    _stopAutomaticSync();
    if (user?.id != authenticatedUser.id) {
      _resetConductorAccessRetry();
      // Restore the correct account's local scope immediately; never show the previous account.
      conductorAppAccessState = ConductorAppAccessState.checking;
      user = authenticatedUser;
      license = _licenseService.cachedLicense(authenticatedUser.id);
      referralProgram = null;
      referrals = const [];
      referralLoadState = ReferralLoadState.idle;
      referralError = null;
      referralClaimNeedsRetry = false;
      _load();
    }
    final inFlightStartupCheck = _startupAccessFuture;
    final reuseStartupCheck = inFlightStartupCheck != null &&
        _startupAccessUserId == authenticatedUser.id;
    _startupAccessFuture = null;
    _startupAccessUserId = null;
    if (inFlightStartupCheck != null && !reuseStartupCheck) {
      // No solapar comprobaciones para identidades distintas.
      await inFlightStartupCheck;
    }
    if (!reuseStartupCheck && !accessAlreadyVerified) {
      conductorAppAccessState = ConductorAppAccessState.checking;
      notifyListeners();
    }
    final allowed = accessAlreadyVerified
        ? conductorAppAccessState == ConductorAppAccessState.allowed
        : reuseStartupCheck
            ? await inFlightStartupCheck
            : await _checkConductorAppAccess(authenticatedUser);
    if (!allowed ||
        _disposed ||
        _supabase.auth.currentUser?.id != authenticatedUser.id) {
      if (!_disposed && conductorAppAccessState == ConductorAppAccessState.unavailable) {
        _scheduleConductorAccessRetry(authenticatedUser.id);
      }
      return;
    }
    unawaited(refreshProjectIdentity(routine: true));
    unawaited(refreshWhatsAppSettings(routine: true));
    if (user?.id != authenticatedUser.id) {
      referralProgram = null;
      referrals = const [];
      referralLoadState = ReferralLoadState.idle;
      referralError = null;
      referralClaimNeedsRetry = false;
    }
    user = authenticatedUser;
    await _meta.put(_welcomeCompletedKey, true);
    license = _licenseService.cachedLicense(authenticatedUser.id);
    _load();
    notifyListeners();
    unawaited(refreshExchangeRate(routine: true));
    _startAutomaticSync();
    try {
      await _processPendingReferralClaim(authenticatedUser.id);
      if (_disposed) return;
      await _pushTokenCoordinator?.handleAuthenticatedUser(
        authenticatedUser.id,
      );
      if (_disposed) return;
      await _ensureRemoteProfile();
      if (_disposed) return;
      await _refreshLicenseIfNeeded(force: true);
      if (_disposed) return;

      // Restaurar sesión o sincronizar nunca crea vehículos.
      // Primero recuperamos los vehículos que YA existen en la cuenta.
      final previousActiveVehicleId = activeVehicleIdOrNull;

      // Siempre recuperar primero el estado completo de esta cuenta.
      // The first full recovery and ordinary sync must not write Hive concurrently.
      // Wait for the existing pass before taking the same synchronization lock.
      while (syncing) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (_disposed || !conductorAgencyAccessAllowed ||
            user?.id != authenticatedUser.id) {
          return;
        }
      }
      await _withSync(() => _synchronizeWithSupabase(fullRefresh: true),
        propagateFailure: true);
      if (_disposed) return;

      if (previousActiveVehicleId != null &&
          vehicles.any((vehicle) => vehicle.id == previousActiveVehicleId)) {
        await selectVehicle(previousActiveVehicleId);
      } else if (vehicles.isNotEmpty) {
        final canonicalId = 'vehicle-${authenticatedUser.id}-primary';
        var selectedVehicleId = vehicles.first.id;
        for (final vehicle in vehicles) {
          if (vehicle.id == canonicalId) {
            selectedVehicleId = vehicle.id;
            break;
          }
        }
        await selectVehicle(selectedVehicleId);
      }
      if (_disposed) return;

      if (canWrite) {
        if (activeVehicle == null) {
          final adopted =
              await _adoptExistingMarketplaceVehicleForGoogleUser();
          if (!adopted) {
            await configureFirstVehicle(name: 'Mi Tuk Tuk');
          }
        } else {
          await _claimLocalDataForSignedInUser();
        }
        if (_disposed) return;
      }

      await syncNow();
    } catch (_) {
      if (_disposed) return;
      syncMessage = 'Sin conexion. Trabajando con los datos locales';
      notifyListeners();
      _scheduleSyncRetry();
    }
  }

  void _scheduleSyncRetry() {
    if (user == null || _retrySyncTimer?.isActive == true) return;
    _consecutiveSyncFailures = min(_consecutiveSyncFailures + 1, 6);
    const delays = <Duration>[
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 5),
    ];
    _retrySyncTimer = Timer(delays[_consecutiveSyncFailures - 1], () {
      _retrySyncTimer = null;
      unawaited(syncNow(routine: true));
    });
  }

  void _startAutomaticSync() {
    _stopAutomaticSync();
    final currentUser = user;
    if (currentUser == null || !conductorAgencyAccessAllowed) return;
    final generation = _realtimeGeneration;
    bool isCurrentChannel() => !_disposed && generation == _realtimeGeneration &&
        user?.id == currentUser.id &&
        _supabase.auth.currentUser?.id == currentUser.id &&
        conductorAgencyAccessAllowed;
    var hasSubscribed = false;
    _realtimeChannel = _supabase
        .channel('sync:${currentUser.id}:$generation')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: SupabaseSyncGateway.tableName,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: currentUser.id,
          ),
          callback: (_) {
            if (isCurrentChannel()) unawaitedSync(routine: true);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'licenses',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: currentUser.id,
          ),
          callback: (_) {
            if (isCurrentChannel()) unawaited(refreshReferralsAndLicense());
          },
        )
        .subscribe((status, error) {
          if (!isCurrentChannel()) return;
          _realtimeSubscribed = status == RealtimeSubscribeStatus.subscribed;
          if (!_realtimeSubscribed) return;
          // A rejoin may have missed changes while offline. Use the existing
          // incremental sync, not another subscription or full history pull.
          final needsCatchup = hasSubscribed || syncing ||
              _historyVerifiedUserId == currentUser.id;
          hasSubscribed = true;
          if (needsCatchup) unawaitedSync(routine: true);
        });

    // Desfase por instalación: evita que toda la flota consulte a la vez.
    _automaticSyncTimer = runtimeConfig.periodic('sync_interval_seconds', (_) {
      if (!isCurrentChannel()) return;
      if (_referralViewsOpen > 0) unawaited(loadReferrals());
      unawaited(_resumeReferralAttribution());
      unawaited(_refreshLicenseIfNeeded());
      unawaited(refreshWhatsAppSettings(routine: true));
      unawaited(refreshExchangeRate(routine: true));
      unawaitedSync(routine: true);
    }, jitter: Duration(seconds: Random().nextInt(61)));
  }

  void _stopAutomaticSync() {
    ++_realtimeGeneration;
    _realtimeSubscribed = false;
    _automaticSyncTimer?.cancel();
    _automaticSyncTimer = null;
    _syncDebounceTimer?.cancel();
    _syncDebounceTimer = null;
    _retrySyncTimer?.cancel();
    _retrySyncTimer = null;
    _consecutiveSyncFailures = 0;
    _syncRequestedWhileRunning = false;
    _fullRecoveryRequested = false;
    _historyVerifiedUserId = null;
    ++_financialRefreshGeneration;
    _financialSnapshot = null;
    _financialRefresh = null;
    _financialRefreshIsRoutine = false;
    _financialRefreshScope = null;
    _financialHistoryFresh = false;
    _lastFinancialAudit = null;
    _lastSuccessfulSync = null;
    _ensuredProfileFingerprint = null;
    _lastBackgroundRefreshAt = null;
    _lastLicenseRefreshAttemptAt = null;
    _licenseRefreshUserId = null;
    final channel = _realtimeChannel;
    _realtimeChannel = null;
    if (channel != null) unawaited(_supabase.removeChannel(channel));
  }

  Map<String, dynamic>? _payloadForOperation(SyncOperation operation) {
    switch (operation.entityType) {
      case SyncEntityType.dailyRecord:
        final raw = _box.get(operation.entityId);
        return raw is Map ? Map<String, dynamic>.from(raw) : null;
      case SyncEntityType.maintenance:
        final raw = _maintenanceBox.get(operation.entityId);
        return raw is Map ? Map<String, dynamic>.from(raw) : null;
      case SyncEntityType.vehicle:
        final raw = _meta.get('vehicle:${operation.entityId}');
        return raw is Map ? Map<String, dynamic>.from(raw) : null;
      case SyncEntityType.settings:
        final settingsUpdatedAt =
            DateTime.tryParse('${_meta.get('settingsUpdatedAt')}') ??
            operation.updatedAt;
        return {
          'id': operation.entityId,
          'userId': operation.userId,
          'vehicleId': operation.vehicleId,
          'deviceId': deviceId,
          'maintenanceIntervalKm': maintenanceIntervalKm,
          'preferredCurrency': preferredCurrency,
          'preferredLanguage': preferredLanguage,
          'preferredTheme': preferredTheme,
          'profileDisplayName': profileDisplayName,
          'createdAt': operation.createdAt.toIso8601String(),
          'updatedAt': settingsUpdatedAt.toIso8601String(),
          'deletedAt': null,
        };
    }
  }

  /// Repara la ventana de caída entre persistir un dato y añadirlo a la cola.
  /// No altera registros ya sincronizados, otros usuarios ni archivos remotos.
  Future<void> _recoverMissingLocalSyncQueue(String userId) async {
    if (_disposed || user?.id != userId) return;

    // Considerar todas las claves, también las de otra cuenta en el móvil:
    // nunca reemplazar una operación ajena con el mismo ID.
    final queued = Hive.box(_syncQueueBox).keys.whereType<String>().toSet();

    final local = <SyncQueueRecoveryCandidate>[
      for (final record in _allDailyRecords)
        SyncQueueRecoveryCandidate(
          entityType: SyncEntityType.dailyRecord,
          entityId: record.id,
          userId: record.userId,
          vehicleId: record.vehicleId,
          status: record.syncStatus,
          deleted: record.isDeleted,
        ),
      for (final record in _allMaintenanceRecords)
        SyncQueueRecoveryCandidate(
          entityType: SyncEntityType.maintenance,
          entityId: record.id,
          userId: record.userId,
          vehicleId: record.vehicleId,
          status: record.syncStatus,
          deleted: record.isDeleted,
        ),
    ];

    for (final key in _meta.keys) {
      if (key is! String || !key.startsWith('vehicle:')) continue;
      final raw = _meta.get(key);
      if (raw is! Map) continue;
      final vehicle = VehicleProfile.fromMap(raw);
      if (key != 'vehicle:${vehicle.id}') continue;
      local.add(
        SyncQueueRecoveryCandidate(
          entityType: SyncEntityType.vehicle,
          entityId: vehicle.id,
          userId: vehicle.userId,
          vehicleId: vehicle.id,
          status: vehicle.syncStatus,
          deleted: vehicle.isDeleted,
        ),
      );
    }

    for (final missing in SyncQueueRecoveryPolicy.missing(
      userId: userId,
      local: local,
      queuedIds: queued,
    )) {
      if (_disposed || user?.id != userId) return;
      await _syncQueue.enqueue(
        entityType: missing.entityType,
        entityId: missing.entityId,
        action: missing.action,
        userId: userId,
        vehicleId: missing.vehicleId,
      );
    }
  }

  /// Repair a stale queue pointer only after a complete authorized cloud scan.
  /// Preserve the original queue and record; do not move financial data,
  /// clear an existing conflict, or manufacture an acknowledgement.
  Future<void> _repairConfirmedVehicleQueueRedirects(
    String owner,
    Map<String, String> redirects,
    Map<String, RemoteChange> history,
  ) async {
    if (redirects.isEmpty) return;
    bool current() => !_disposed && user?.id == owner &&
        conductorAgencyAccessAllowed;
    final queueBox = Hive.box(_syncQueueBox);
    for (final key in queueBox.keys.whereType<String>().toList()) {
      if (!current()) return;
      final raw = queueBox.get(key);
      if (raw is! Map || raw['userId'] != owner) continue;
      final operation = SyncOperation.fromMap(raw);
      if (key != operation.id || _blockedSyncOperationIds.contains(key)) continue;
      final payload = _payloadForOperation(operation);
      if (payload == null) continue;
      bool hasBase() => _meta.containsKey('syncVersion:$owner:$key') ||
          _meta.containsKey('syncOverride:$owner:$key') ||
          _meta.containsKey('syncAutoResolve:$owner:$key') ||
          _meta.containsKey('syncConflict:$owner:$key');
      final repaired = SyncQueuePolicy.repairConfirmedVehicleRedirect(
        operation: operation, payload: payload, userId: owner,
        redirects: redirects, remoteRecordExists: history.containsKey(key),
        hasServerBase: hasBase(),
      );
      if (repaired == null) continue;
      final fingerprint = jsonEncode(payload);
      final backupKey = 'syncQueueRecovery:$owner:$key:${operation.revision}';
      if (!_meta.containsKey(backupKey)) {
        await _meta.put(backupKey, {
          'operation': operation.toMap(),
          'payload': payload,
          'canonicalVehicleId': repaired.vehicleId,
          'savedAt': DateTime.now().toUtc().toIso8601String(),
        });
      }
      await _syncQueue.repairConfirmedVehicleRedirect(
        operation: operation, repaired: repaired,
        stillValid: () => current() && !hasBase() &&
            jsonEncode(_payloadForOperation(operation)) == fingerprint,
      );
    }
  }

  Future<void> _synchronizeWithSupabase({bool fullRefresh = false}) async {
    final currentUser = user;
    if (currentUser == null || !conductorAgencyAccessAllowed) return;
    await _ensureRemoteProfile();
    if (!conductorAgencyAccessAllowed || user?.id != currentUser.id) return;
    await _recoverMissingLocalSyncQueue(currentUser.id);
    // Cursor de orden de confirmación del servidor. Separado del cursor
    // histórico por fecha usado en las APK anteriores.
    final cursorKey = 'supabaseSeqCursor:${currentUser.id}';
    var cursor = fullRefresh ? null : _meta.get(cursorKey)?.toString();
    var pageCount = 0;
    var hasMore = true;
    final historySeen = <String>{};
    final historyChanges = <String, RemoteChange>{};
    if (fullRefresh) _historyVerifiedUserId = null;
    while (hasMore && pageCount < 100) {
      if (!conductorAgencyAccessAllowed || user?.id != currentUser.id) return;
      final remote = await _supabaseGateway.pull(
        userId: currentUser.id,
        cursor: cursor,
      );
      if (!conductorAgencyAccessAllowed || user?.id != currentUser.id) return;
      if (remote.changes.isNotEmpty) _showActiveSync();
      if (!fullRefresh) {
        await _applyRemoteChanges(remote.changes);
      } else {
        for (final change in remote.changes) {
          if (change.userId == currentUser.id) {
            historyChanges[HistoryRecoveryPolicy.key(change.entityType, change.entityId)] = change;
          }
          if (change.userId == currentUser.id &&
              (change.entityType == SyncEntityType.dailyRecord ||
               change.entityType == SyncEntityType.maintenance)) {
            historySeen.add(HistoryRecoveryPolicy.key(change.entityType, change.entityId));
          }
        }
      }
      if (remote.hasMore &&
          (remote.changes.isEmpty || remote.nextCursor == null || remote.nextCursor == cursor)) {
        throw const TemporarySyncException('history cursor did not advance');
      }
      if (remote.nextCursor != null) {
        cursor = remote.nextCursor;
        if (!fullRefresh) await _meta.put(cursorKey, cursor);
      }
      hasMore = remote.hasMore && remote.changes.isNotEmpty;
      pageCount++;
    }
    if (hasMore) {
      throw const TemporarySyncException('history recovery incomplete');
    }

    if (fullRefresh) {
      final redirects = HistoryRecoveryPolicy.confirmedVehicleRedirects(
        historyChanges.values, currentUser.id,
      );
      await _repairConfirmedVehicleQueueRedirects(
        currentUser.id, redirects, historyChanges,
      );
      if (_disposed || user?.id != currentUser.id || !conductorAgencyAccessAllowed) return;
      // Resolve the vehicle topology before importing historical rows: a
      // retired vehicle can appear after its daily records in another page.
      await _applyRemoteChanges(historyChanges.values.toList(),
          repairHistory: true, vehicleRedirects: redirects);
      if (_disposed || user?.id != currentUser.id || !conductorAgencyAccessAllowed) return;
      final selected = activeVehicleIdOrNull;
      final canonical = redirects[selected];
      if (canonical != null && vehicles.any((v) => v.id == canonical)) {
        await _meta.put('activeVehicleId:${currentUser.id}', canonical);
      }
      _load();
      if (cursor != null) await _meta.put(cursorKey, cursor);
    }

    // Compare the full cloud scan with acknowledged local records. Missing
    // cloud rows are preserved and surfaced, never silently deleted.
    var historyMismatch = false;
    if (fullRefresh) {
      bool missing(SyncEntityType type, String id, SyncStatus status, bool deleted) {
        final key = HistoryRecoveryPolicy.key(type, id);
        return HistoryRecoveryPolicy.missingAcknowledgedRow(
          deleted: deleted, status: status,
          queued: Hive.box(_syncQueueBox).containsKey(key),
          seenInCloud: historySeen.contains(key),
        );
      }
      historyMismatch = _allDailyRecords.any((record) =>
          record.userId == currentUser.id && missing(SyncEntityType.dailyRecord,
            record.id, record.syncStatus, record.isDeleted)) ||
          _allMaintenanceRecords.any((record) =>
          record.userId == currentUser.id && missing(SyncEntityType.maintenance,
            record.id, record.syncStatus, record.isDeleted));
    }

    // Tras importar lecturas remotas, recalcular antes del siguiente push.
    for (final vehicle in vehicles) {
      if (_disposed || activeUserId != currentUser.id) return;
      await _rebaseMarketplaceVehicleOdometers(currentUser.id, vehicle.id);
    }
    // Multiples lotes permiten vaciar colas grandes al recuperar cobertura.
    // El límite evita una tarea incontrolada; si quedan datos, continúa después.
    if (!conductorAgencyAccessAllowed || user?.id != currentUser.id) return;
    if (pendingSyncCount > 0) _showActiveSync();
    final report = await _syncCoordinator.pushPendingBatches(
      userId: currentUser.id,
      excludedOperationIds: _blockedSyncOperationIds,
      batchSize: 500,
      maxBatches: 4,
      onCompletedBatch: (operations) async {
        // Una sola lectura de la cola por lote; evita una búsqueda completa
        // por cada uno de los cientos de registros enviados.
        final stillQueued = Hive.box(_syncQueueBox)
            .keys.whereType<String>().toSet();
        for (final operation in operations) {
          if (_disposed || user?.id != currentUser.id) return;
          // Si se editó otra vez, seguirá en la cola y no pasa a 'synced'.
          if (stillQueued.contains(operation.id)) continue;
          await _markEntitySynced(operation);
        }
      },
    );
    // Si la nube ganó por fecha de edición, aplicar su copia ahora.
    // No sobreescribir una nueva edición pendiente realizada durante el envío.
    if (report.remoteWins.isNotEmpty) {
      await _applyRemoteChanges(
        report.remoteWins,
        forceRemoteOperationIds: {
          for (final remote in report.remoteWins)
            '${remote.entityType.name}:${remote.entityId}',
        },
      );
    }
    _load();
    if (report.failed > 0 && !report.blockedByLicense) {
      throw const TemporarySyncException('remote push failed');
    }
    if (report.skippedBecauseUnconfigured ||
        (report.sendablePendingRemaining && report.completed == 0)) {
      throw const TemporarySyncException('sync pending without progress');
    }
    if (report.sendablePendingRemaining) {
      _syncRequestedWhileRunning = true;
    }
    if (historyMismatch) {
      throw const TemporarySyncException('history discrepancy preserved locally');
    }
    if (fullRefresh && !_fullRecoveryRequested && conductorAgencyAccessAllowed &&
        user?.id == currentUser.id) {
      _historyVerifiedUserId = currentUser.id;
    }
  }

  Future<void> _ensureRemoteProfile() async {
    final currentUser = user;
    if (currentUser == null) return;

    final metadata = currentUser.userMetadata ?? const <String, dynamic>{};
    final rawGoogleAvatar =
        metadata['avatar_url']?.toString().trim() ??
        metadata['picture']?.toString().trim();
    final googleAvatar =
        rawGoogleAvatar == null || rawGoogleAvatar.isEmpty ? null : rawGoogleAvatar;
    final now = DateTime.now().toUtc().toIso8601String();

    final profile = {
      'id': currentUser.id,
      'email': currentUser.email,
      'display_name':
          metadata['full_name'] ??
          metadata['name'] ??
          currentUser.email?.split('@').first,
      'avatar_url': googleAvatar,
      'updated_at': now,
    };
    final fingerprint = jsonEncode({
      'id': profile['id'],
      'email': profile['email'],
      'avatar_url': profile['avatar_url'],
    });
    if (_ensuredProfileFingerprint == fingerprint) return;

    final existing = await _supabase
        .from('profiles')
        .select('id,email,avatar_url')
        .eq('id', currentUser.id)
        .maybeSingle();

    if (existing == null) {
      await _supabase.from('profiles').insert(profile);
    } else {
      final updates = <String, dynamic>{};
      final existingEmail = existing['email']?.toString().trim();
      final existingAvatar = existing['avatar_url']?.toString().trim();

      if (currentUser.email != null && currentUser.email != existingEmail) {
        updates['email'] = currentUser.email;
      }
      if (googleAvatar != null && googleAvatar != existingAvatar) {
        updates['avatar_url'] = googleAvatar;
      }

      if (updates.isNotEmpty) {
        updates['updated_at'] = now;
        await _supabase
            .from('profiles')
            .update(updates)
            .eq('id', currentUser.id);
      }
    }

    _ensuredProfileFingerprint = fingerprint;
  }

  Future<void> _applyRemoteChanges(
    List<RemoteChange> changes, {
    Set<String> forceRemoteOperationIds = const {},
    bool repairHistory = false,
    Map<String, String> vehicleRedirects = const {},
    bool verifiedReadOnly = false,
  }) async {
    final currentUser = user;
    if (currentUser == null) return;
    for (final change in changes) {
      if (_disposed || user?.id != currentUser.id || !conductorAgencyAccessAllowed) return;
      if (change.userId != currentUser.id) continue;
      final operationId = '${change.entityType.name}:${change.entityId}';
      final forced = forceRemoteOperationIds.contains(operationId);
      var applied = false;

      // Nunca se completa ni se sustituye una edición pendiente por un pull.
      // Sólo el acuse de un push exitoso puede retirarla de la cola.
      final queuedRaw = Hive.box(_syncQueueBox).get(operationId);
      final queued = queuedRaw is Map ? SyncOperation.fromMap(queuedRaw) : null;
      if (verifiedReadOnly && (queuedRaw != null ||
          change.vehicleId != activeVehicleIdOrNull ||
          (change.entityType != SyncEntityType.dailyRecord &&
           change.entityType != SyncEntityType.maintenance))) {
        continue;
      }
      if (queued != null && queued.userId != currentUser.id) {
        throw const TemporarySyncException('history local ownership collision');
      }
      if (queued != null && queued.userId == currentUser.id) {
        Map<String, dynamic>? localPayload;
        switch (change.entityType) {
          case SyncEntityType.dailyRecord:
            final raw = _box.get(change.entityId);
            if (raw is Map) localPayload = Map<String, dynamic>.from(raw);
            break;
          case SyncEntityType.maintenance:
            final raw = _maintenanceBox.get(change.entityId);
            if (raw is Map) localPayload = Map<String, dynamic>.from(raw);
            break;
          case SyncEntityType.vehicle:
            final raw = _meta.get('vehicle:${change.entityId}');
            if (raw is Map) localPayload = Map<String, dynamic>.from(raw);
            break;
          case SyncEntityType.settings:
            localPayload = _payloadForOperation(queued);
            break;
        }

        final sameOwner = localPayload?['userId']?.toString() == currentUser.id;
        final sameVehicle = queued.vehicleId == change.vehicleId &&
            (change.entityType == SyncEntityType.vehicle ||
                localPayload?['vehicleId']?.toString() == change.vehicleId);
        final diverged = !sameOwner ||
            !sameVehicle ||
            localPayload == null ||
            SyncMultiDeviceConflictPolicy.remoteDivergedFromBase(
              entityType: change.entityType,
              previousPayload: queued.previousPayload,
              localPayload: localPayload,
              remotePayload: change.payload,
            );
        final conflictKey = 'syncConflict:${currentUser.id}:$operationId';
        if (diverged && (!sameOwner || !sameVehicle) &&
            !_meta.containsKey(conflictKey)) {
          await _meta.put(conflictKey, <String, dynamic>{
            'operationId': operationId,
            'entityId': change.entityId,
            'entityType': change.entityType.name,
            'userId': currentUser.id,
            'vehicleId': change.vehicleId,
            'savedAt': DateTime.now().toUtc().toIso8601String(),
            // Nunca exportar los datos de una cuenta distinta.
            'localPayload': sameOwner ? localPayload : null,
            'remotePayload': Map<String, dynamic>.from(change.payload),
            'localOperation': queued.toMap(),
            'ownershipMismatch': !sameOwner || !sameVehicle,
          });
        }
        // Una edición pendiente jamás es borrada por pull; solo el acuse
        // del push puede retirarla de la cola.
        continue;
      }
      switch (change.entityType) {
        case SyncEntityType.dailyRecord:
          final remote = DailyRecord.fromMap(change.payload);
          final raw = _box.get(change.entityId);
          final local = raw is Map ? DailyRecord.fromMap(raw) : null;
          final versionKey = 'syncVersion:${change.userId}:$operationId';
          final knownVersion = _meta.get(versionKey);
          if (verifiedReadOnly) {
            if (!HistoryRecoveryPolicy.canImportVerifiedRow(
              remote: change, queued: queuedRaw != null,
              localStatus: local?.syncStatus, localUserId: local?.userId,
              localVehicleId: local?.vehicleId,
              localServerVersion: knownVersion is int ? knownVersion : null,
              vehicleRedirects: vehicleRedirects,
            )) {
              continue;
            }
            if (local != null && local.vehicleId == change.vehicleId &&
                knownVersion == change.serverVersion &&
                !SyncMultiDeviceConflictPolicy.remoteDivergedFromBase(
                  entityType: change.entityType, previousPayload: null,
                  localPayload: local.toMap(), remotePayload: remote.toMap())) {
              continue;
            }
          }
          final repair = local != null && HistoryRecoveryPolicy.canRepair(
            fullRefresh: repairHistory, localStatus: local.syncStatus,
            queued: queued != null, localUserId: local.userId,
            localVehicleId: local.vehicleId, remote: change,
            vehicleRedirects: vehicleRedirects);
          if (remote.id != change.entityId ||
              (local != null && (local.userId != change.userId ||
                  (local.vehicleId != change.vehicleId && !repair)))) {
            throw const TemporarySyncException('history ownership mismatch');
          }
          if (repair &&
              (local.vehicleId != change.vehicleId ||
               SyncMultiDeviceConflictPolicy.remoteDivergedFromBase(
                entityType: change.entityType, previousPayload: null,
                localPayload: local.toMap(), remotePayload: remote.toMap()))) {
            // Preserve the local acknowledged copy before reconciling it.
            await _meta.put('historyRecovery:${change.userId}:$operationId', {
              'localPayload': local.toMap(),
              'remotePayload': remote.toMap(),
              'savedAt': DateTime.now().toUtc().toIso8601String(),
            });
          }
          // A local change may have been saved during the backup write.
          if (_disposed || user?.id != currentUser.id || !conductorAgencyAccessAllowed) {
            return;
          }
          if (Hive.box(_syncQueueBox).containsKey(operationId) ||
              (verifiedReadOnly && (activeVehicleIdOrNull != change.vehicleId ||
               _meta.get(versionKey) != knownVersion)) ||
              (repair && jsonEncode(_box.get(change.entityId)) != jsonEncode(raw))) {
            _syncRequestedWhileRunning = true;
            if (repairHistory) _fullRecoveryRequested = true;
            continue;
          }
          if (repair || _remoteWins(
            local?.updatedAt,
            local?.deviceId,
            local?.deletedAt,
            change,
          ) || forced) {
            applied = true;
            await _box.put(
              remote.id,
              remote
                  .withSyncInfo(
                    deviceId: change.deviceId,
                    userId: change.userId,
                    vehicleId: change.vehicleId,
                    syncStatus: SyncStatus.synced,
                    updatedAt: change.updatedAt,
                    deletedAt: change.deletedAt,
                  )
                  .toMap(),
            );
            // Pull must never remove an edit queued while the local write awaited.
          }
          break;
        case SyncEntityType.maintenance:
          final remote = MaintenanceRecord.fromMap(change.payload);
          final raw = _maintenanceBox.get(change.entityId);
          final local = raw is Map ? MaintenanceRecord.fromMap(raw) : null;
          final versionKey = 'syncVersion:${change.userId}:$operationId';
          final knownVersion = _meta.get(versionKey);
          if (verifiedReadOnly) {
            if (!HistoryRecoveryPolicy.canImportVerifiedRow(
              remote: change, queued: queuedRaw != null,
              localStatus: local?.syncStatus, localUserId: local?.userId,
              localVehicleId: local?.vehicleId,
              localServerVersion: knownVersion is int ? knownVersion : null,
              vehicleRedirects: vehicleRedirects,
            )) {
              continue;
            }
            if (local != null && local.vehicleId == change.vehicleId &&
                knownVersion == change.serverVersion &&
                !SyncMultiDeviceConflictPolicy.remoteDivergedFromBase(
                  entityType: change.entityType, previousPayload: null,
                  localPayload: local.toMap(), remotePayload: remote.toMap())) {
              continue;
            }
          }
          final repair = local != null && HistoryRecoveryPolicy.canRepair(
            fullRefresh: repairHistory, localStatus: local.syncStatus,
            queued: queued != null, localUserId: local.userId,
            localVehicleId: local.vehicleId, remote: change,
            vehicleRedirects: vehicleRedirects);
          if (remote.id != change.entityId ||
              (local != null && (local.userId != change.userId ||
                  (local.vehicleId != change.vehicleId && !repair)))) {
            throw const TemporarySyncException('history ownership mismatch');
          }
          if (repair &&
              (local.vehicleId != change.vehicleId ||
               SyncMultiDeviceConflictPolicy.remoteDivergedFromBase(
                entityType: change.entityType, previousPayload: null,
                localPayload: local.toMap(), remotePayload: remote.toMap()))) {
            // Preserve the local acknowledged copy before reconciling it.
            await _meta.put('historyRecovery:${change.userId}:$operationId', {
              'localPayload': local.toMap(),
              'remotePayload': remote.toMap(),
              'savedAt': DateTime.now().toUtc().toIso8601String(),
            });
          }
          // A local change may have been saved during the backup write.
          if (_disposed || user?.id != currentUser.id || !conductorAgencyAccessAllowed) {
            return;
          }
          if (Hive.box(_syncQueueBox).containsKey(operationId) ||
              (verifiedReadOnly && (activeVehicleIdOrNull != change.vehicleId ||
               _meta.get(versionKey) != knownVersion)) ||
              (repair && jsonEncode(_maintenanceBox.get(change.entityId)) != jsonEncode(raw))) {
            _syncRequestedWhileRunning = true;
            if (repairHistory) _fullRecoveryRequested = true;
            continue;
          }
          if (repair || _remoteWins(
            local?.updatedAt,
            local?.deviceId,
            local?.deletedAt,
            change,
          ) || forced) {
            applied = true;
            await _maintenanceBox.put(
              remote.id,
              remote
                  .withSyncInfo(
                    deviceId: change.deviceId,
                    userId: change.userId,
                    vehicleId: change.vehicleId,
                    syncStatus: SyncStatus.synced,
                    updatedAt: change.updatedAt,
                    deletedAt: change.deletedAt,
                  )
                  .toMap(),
            );
            // Pull must never remove an edit queued while the local write awaited.
          }
          break;
        case SyncEntityType.vehicle:
          final remote = VehicleProfile.fromMap(change.payload);
          final raw = _meta.get('vehicle:${change.entityId}');
          final local = raw is Map ? VehicleProfile.fromMap(raw) : null;
          final confirmedRetirement = repairHistory &&
              vehicleRedirects[change.entityId] == change.vehicleId &&
              local != null && local.userId == currentUser.id &&
              local.syncStatus == SyncStatus.synced;
          if (remote.id != change.entityId ||
              (local != null && local.userId != currentUser.id)) {
            throw const TemporarySyncException('history vehicle ownership mismatch');
          }
          if (confirmedRetirement) {
            await _meta.put('historyRecovery:${change.userId}:$operationId', {
              'localPayload': local.toMap(),
              'remotePayload': remote.toMap(),
              'savedAt': DateTime.now().toUtc().toIso8601String(),
            });
            if (Hive.box(_syncQueueBox).containsKey(operationId) ||
                jsonEncode(_meta.get('vehicle:${change.entityId}')) != jsonEncode(raw)) {
              _syncRequestedWhileRunning = true;
              _fullRecoveryRequested = true;
              continue;
            }
          }
          if (confirmedRetirement || _remoteWins(
            local?.updatedAt,
            local?.deviceId,
            local?.deletedAt,
            change,
          ) || forced) {
            applied = true;
            await _meta.put(
              'vehicle:${remote.id}',
              remote
                  .withSyncInfo(
                    deviceId: change.deviceId,
                    userId: change.userId,
                    syncStatus: SyncStatus.synced,
                    updatedAt: change.updatedAt,
                    deletedAt: change.deletedAt,
                  )
                  .toMap(),
            );
            if (!repairHistory || activeVehicleIdOrNull == null ||
                activeVehicleIdOrNull == change.entityId) {
              await _meta.put(
                'activeVehicleId:${change.userId}',
                change.vehicleId,
              );
            }
            // Pull does not acknowledge newly queued vehicle edits.
          }
          break;
        case SyncEntityType.settings:
          final payload = change.payload;
          final localUpdatedAt = DateTime.tryParse(
            '${_meta.get('settingsUpdatedAt')}',
          );
          if (!forced &&
              !_remoteWins(localUpdatedAt, deviceId, null, change)) {
            break;
          }
          applied = true;
          await _meta.putAll({
            'maintenanceIntervalKm':
                (payload['maintenanceIntervalKm'] as num?)?.toDouble() ??
                maintenanceIntervalKm,
            'preferredCurrency':
                '${payload['preferredCurrency'] ?? preferredCurrency}',
            'preferredLanguage':
                '${payload['preferredLanguage'] ?? preferredLanguage}',
            'preferredTheme': '${payload['preferredTheme'] ?? preferredTheme}',
            'profileDisplayName:${change.userId}':
                '${payload['profileDisplayName'] ?? profileDisplayName}',
            'settingsUpdatedAt': change.updatedAt.toIso8601String(),
          });
          await _syncQueue.complete([operationId]);
          break;
      }
      if (applied && change.serverVersion != null) {
        await _meta.put(
          'syncVersion:${change.userId}:$operationId',
          change.serverVersion,
        );
      }
    }
    _load();
  }

  bool _remoteWins(
    DateTime? localUpdatedAt,
    String? localDeviceId,
    DateTime? localDeletedAt,
    RemoteChange remote,
  ) {
    if (localUpdatedAt == null) return true;
    return ConflictResolver.resolve(
          local: ConflictCandidate(
            updatedAt: localUpdatedAt,
            deviceId: localDeviceId ?? '',
            deletedAt: localDeletedAt,
          ),
          remote: ConflictCandidate(
            updatedAt: remote.updatedAt,
            deviceId: remote.deviceId,
            deletedAt: remote.deletedAt,
          ),
        ) ==
        ConflictWinner.remote;
  }

  Future<void> _markEntitySynced(SyncOperation operation) async {
    // Una nueva edición puede aparecer justo después de recibir el acuse.
    // Comprobar la cola de nuevo antes de marcar el registro como sincronizado.
    if (Hive.box(_syncQueueBox).containsKey(operation.id)) return;
    switch (operation.entityType) {
      case SyncEntityType.dailyRecord:
        final raw = _box.get(operation.entityId);
        if (raw is Map) {
          final record = DailyRecord.fromMap(raw);
          if (!SyncReceiptPolicy.canMarkSynced(
            operation: operation,
            localUserId: record.userId,
            localVehicleId: record.vehicleId,
            localStatus: record.syncStatus,
            stillQueued: Hive.box(_syncQueueBox).containsKey(operation.id),
          )) {
            return;
          }
          await _box.put(
            record.id,
            record
                .withSyncInfo(deviceId: deviceId, syncStatus: SyncStatus.synced)
                .toMap(),
          );
        }
        break;
      case SyncEntityType.maintenance:
        final raw = _maintenanceBox.get(operation.entityId);
        if (raw is Map) {
          final record = MaintenanceRecord.fromMap(raw);
          if (!SyncReceiptPolicy.canMarkSynced(
            operation: operation,
            localUserId: record.userId,
            localVehicleId: record.vehicleId,
            localStatus: record.syncStatus,
            stillQueued: Hive.box(_syncQueueBox).containsKey(operation.id),
          )) {
            return;
          }
          await _maintenanceBox.put(
            record.id,
            record
                .withSyncInfo(deviceId: deviceId, syncStatus: SyncStatus.synced)
                .toMap(),
          );
        }
        break;
      case SyncEntityType.vehicle:
        final raw = _meta.get('vehicle:${operation.entityId}');
        if (raw is Map) {
          final vehicle = VehicleProfile.fromMap(raw);
          if (!SyncReceiptPolicy.canMarkSynced(
            operation: operation,
            localUserId: vehicle.userId,
            localVehicleId: vehicle.id,
            localStatus: vehicle.syncStatus,
            stillQueued: Hive.box(_syncQueueBox).containsKey(operation.id),
          )) {
            return;
          }
          await _meta.put(
            'vehicle:${vehicle.id}',
            vehicle
                .withSyncInfo(deviceId: deviceId, syncStatus: SyncStatus.synced)
                .toMap(),
          );
        }
        break;
      case SyncEntityType.settings:
        break;
    }
  }

  _PortableBackup _preparePortableBackup(Map<String, dynamic> remote) {
    final rawRecords = remote['records'];
    if (rawRecords is! List) {
      throw const FormatException('El respaldo no contiene registros válidos.');
    }
    final ownerId = activeUserId;
    final currentDeviceId = deviceId;
    final targetVehicleId = activeVehicle?.id ?? 'vehicle-$ownerId-primary';
    final now = DateTime.now();
    final rawVehicles = <Map>[
      if (remote['vehicles'] is List)
        ...(remote['vehicles'] as List).map((raw) {
          if (raw is! Map) throw const FormatException('Vehículo no válido.');
          return raw;
        }),
      if (remote['vehicles'] is! List && remote['vehicle'] is Map)
        remote['vehicle'] as Map,
    ];
    final sourceVehicle = rawVehicles.isEmpty
        ? null
        : VehicleProfile.fromMap(rawVehicles.first);
    final vehicle = VehicleProfile(
      id: targetVehicleId,
      userId: ownerId,
      name: sourceVehicle?.name ?? activeVehicle?.name ?? 'Mi Tuk Tuk',
      registration:
          sourceVehicle?.registration ?? activeVehicle?.registration ?? '',
      initialOdometer:
          sourceVehicle?.initialOdometer ?? activeVehicle?.initialOdometer ?? 0,
      createdAt: sourceVehicle?.createdAt ?? activeVehicle?.createdAt ?? now,
      updatedAt: sourceVehicle?.updatedAt ?? now,
      deviceId: currentDeviceId,
      syncStatus: SyncStatus.pending,
      deletedAt: sourceVehicle?.deletedAt,
    );
    final records = rawRecords.map((raw) {
      if (raw is! Map) throw const FormatException('Registro no válido.');
      final record = DailyRecord.fromMap(raw);
      if (record.id.isEmpty || record.id == 'null') {
        throw const FormatException('Registro sin identificador.');
      }
      return _adaptDailyRecord(
        record,
        userId: ownerId,
        vehicleId: targetVehicleId,
        deviceId: currentDeviceId,
      );
    }).toList();
    final rawMaintenance = remote['maintenanceRecords'];
    if (rawMaintenance != null && rawMaintenance is! List) {
      throw const FormatException('Mantenimientos no válidos.');
    }
    final maintenanceRecords = (rawMaintenance as List? ?? []).map((raw) {
      if (raw is! Map) throw const FormatException('Mantenimiento no válido.');
      final record = MaintenanceRecord.fromMap(raw);
      if (record.id.isEmpty || record.id == 'null') {
        throw const FormatException('Mantenimiento sin identificador.');
      }
      return _adaptMaintenanceRecord(
        record,
        userId: ownerId,
        vehicleId: targetVehicleId,
        deviceId: currentDeviceId,
      );
    }).toList();
    final settings = remote['settings'] is Map
        ? remote['settings'] as Map
        : remote;
    final interval = settings['maintenanceIntervalKm'] == null
        ? maintenanceIntervalKm
        : (settings['maintenanceIntervalKm'] as num).toDouble();
    return _PortableBackup(
      vehicle: vehicle,
      records: records,
      maintenanceRecords: maintenanceRecords,
      maintenanceIntervalKm: interval,
    );
  }

  Future<void> _replaceWithPortableBackup(Map<String, dynamic> remote) async {
    final backup = _preparePortableBackup(remote);
    final recordsSnapshot = Map<dynamic, dynamic>.from(_box.toMap());
    final maintenanceSnapshot = Map<dynamic, dynamic>.from(
      _maintenanceBox.toMap(),
    );
    final metaSnapshot = Map<dynamic, dynamic>.from(_meta.toMap());
    final queueBox = Hive.box(_syncQueueBox);
    final queueSnapshot = Map<dynamic, dynamic>.from(queueBox.toMap());
    try {
      await _box.clear();
      await _maintenanceBox.clear();
      await queueBox.clear();
      for (final key in _meta.keys.toList()) {
        if (key is String &&
            (key.startsWith('vehicle:') ||
                key.startsWith('activeVehicleId:'))) {
          await _meta.delete(key);
        }
      }
      await _meta.put('activeVehicleId:$activeUserId', backup.vehicle.id);
      await _meta.put('vehicle:${backup.vehicle.id}', backup.vehicle.toMap());
      await _meta.put('maintenanceIntervalKm', backup.maintenanceIntervalKm);
      await _meta.put('databaseSchemaVersion', _databaseSchemaVersion);
      for (final record in backup.records) {
        await _box.put(record.id, record.toMap());
      }
      for (final record in backup.maintenanceRecords) {
        await _maintenanceBox.put(record.id, record.toMap());
      }
      await _seedSyncQueueIfNeededAfterRestore(backup);
    } catch (_) {
      await _box.clear();
      await _box.putAll(recordsSnapshot);
      await _maintenanceBox.clear();
      await _maintenanceBox.putAll(maintenanceSnapshot);
      await _meta.clear();
      await _meta.putAll(metaSnapshot);
      await queueBox.clear();
      await queueBox.putAll(queueSnapshot);
      _load();
      rethrow;
    }
  }

  Future<void> _seedSyncQueueIfNeededAfterRestore(
    _PortableBackup backup,
  ) async {
    await _syncQueue.enqueue(
      entityType: SyncEntityType.vehicle,
      entityId: backup.vehicle.id,
      action: SyncAction.upsert,
      userId: activeUserId,
      vehicleId: backup.vehicle.id,
    );
    for (final record in backup.records) {
      await _syncQueue.enqueue(
        entityType: SyncEntityType.dailyRecord,
        entityId: record.id,
        action: record.isDeleted ? SyncAction.delete : SyncAction.upsert,
        userId: activeUserId,
        vehicleId: backup.vehicle.id,
      );
    }
    for (final record in backup.maintenanceRecords) {
      await _syncQueue.enqueue(
        entityType: SyncEntityType.maintenance,
        entityId: record.id,
        action: record.isDeleted ? SyncAction.delete : SyncAction.upsert,
        userId: activeUserId,
        vehicleId: backup.vehicle.id,
      );
    }
  }

  DailyRecord _adaptDailyRecord(
    DailyRecord record, {
    required String userId,
    required String vehicleId,
    required String deviceId,
  }) {
    return DailyRecord(
      id: record.id,
      date: record.date,
      earnings: record.earnings,
      odometer: record.odometer,
      expense: record.expense,
      expenseCategory: record.expenseCategory,
      batteryVoltage: record.batteryVoltage,
      note: record.note,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt,
      deletedAt: record.deletedAt,
      deviceId: deviceId,
      userId: userId,
      vehicleId: vehicleId,
      syncStatus: SyncStatus.pending,
    );
  }

  MaintenanceRecord _adaptMaintenanceRecord(
    MaintenanceRecord record, {
    required String userId,
    required String vehicleId,
    required String deviceId,
  }) {
    return MaintenanceRecord(
      id: record.id,
      dateTime: record.dateTime,
      odometer: record.odometer,
      type: record.type,
      description: record.description,
      cost: record.cost,
      notes: record.notes,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt,
      deletedAt: record.deletedAt,
      deviceId: deviceId,
      userId: userId,
      vehicleId: vehicleId,
      syncStatus: SyncStatus.pending,
    );
  }

  Future<void> _claimLocalDataForSignedInUser() async {
    final googleUser = user;
    if (googleUser == null) return;

    final legacyClaimed = _meta.get('claimedUserId');
    final supabaseClaimed = _meta.get('supabaseClaimedUserId');
    final claimedUserId =
        supabaseClaimed is String && supabaseClaimed.isNotEmpty
        ? supabaseClaimed
        : legacyClaimed is String && legacyClaimed.isNotEmpty
        ? legacyClaimed
        : null;

    if (!OwnershipPolicy.canClaimLocalData(claimedUserId, googleUser.id)) {
      _load();
      return;
    }

    final targetUserId = googleUser.id;
    final sourceOwners = <String>{localOwnerId};

    if (legacyClaimed is String &&
        legacyClaimed.isNotEmpty &&
        legacyClaimed != targetUserId) {
      sourceOwners.add(legacyClaimed);
    }

    final existingTargetVehicle = activeVehicle;
    final sourceVehicles = <VehicleProfile>[];

    for (final key in _meta.keys.toList()) {
      if (key is! String || !key.startsWith('vehicle:')) continue;

      final raw = _meta.get(key);
      if (raw is! Map) continue;

      final vehicle = VehicleProfile.fromMap(raw);
      if (vehicle.isDeleted || !sourceOwners.contains(vehicle.userId)) {
        continue;
      }

      sourceVehicles.add(vehicle);
    }

    String? preferredSourceVehicleId;

    for (final sourceOwner in sourceOwners) {
      final rawVehicleId = _meta.get('activeVehicleId:$sourceOwner');
      if (rawVehicleId is String &&
          rawVehicleId.isNotEmpty &&
          sourceVehicles.any((vehicle) => vehicle.id == rawVehicleId)) {
        preferredSourceVehicleId = rawVehicleId;
        break;
      }
    }

    if (preferredSourceVehicleId == null && sourceVehicles.isNotEmpty) {
      preferredSourceVehicleId = sourceVehicles.first.id;
    }

    final fallbackVehicleId =
        existingTargetVehicle?.id ?? preferredSourceVehicleId;

    final remappedLegacyVehicleIds = existingTargetVehicle == null
        ? <String>{}
        : sourceVehicles
              .where((vehicle) => vehicle.id.endsWith('-primary'))
              .map((vehicle) => vehicle.id)
              .toSet();

    final now = DateTime.now();

    for (final vehicle in sourceVehicles) {
      if (remappedLegacyVehicleIds.contains(vehicle.id)) continue;

      await _meta.put(
        'vehicle:${vehicle.id}',
        vehicle
            .withSyncInfo(
              deviceId: deviceId,
              userId: targetUserId,
              syncStatus: SyncStatus.pending,
              updatedAt: now,
            )
            .toMap(),
      );
    }

    if (fallbackVehicleId != null) {
      for (final record in _allDailyRecords) {
        if (record.userId.isEmpty || sourceOwners.contains(record.userId)) {
          final migrated = record.withSyncInfo(
            deviceId: deviceId,
            userId: targetUserId,
            vehicleId:
                record.vehicleId.isEmpty ||
                    remappedLegacyVehicleIds.contains(record.vehicleId)
                ? fallbackVehicleId
                : null,
            syncStatus: SyncStatus.pending,
          );
          await _box.put(migrated.id, migrated.toMap());
        }
      }

      for (final record in _allMaintenanceRecords) {
        if (record.userId.isEmpty || sourceOwners.contains(record.userId)) {
          final migrated = record.withSyncInfo(
            deviceId: deviceId,
            userId: targetUserId,
            vehicleId:
                record.vehicleId.isEmpty ||
                    remappedLegacyVehicleIds.contains(record.vehicleId)
                ? fallbackVehicleId
                : null,
            syncStatus: SyncStatus.pending,
          );
          await _maintenanceBox.put(migrated.id, migrated.toMap());
        }
      }

      for (final sourceOwner in sourceOwners) {
        await _syncQueue.reassignOwnership(
          fromUserId: sourceOwner,
          toUserId: targetUserId,
          fallbackVehicleId: fallbackVehicleId,
          remappedVehicleIds: remappedLegacyVehicleIds,
        );
      }
    }

    await _meta.put('claimedUserId', targetUserId);
    await _meta.put('supabaseClaimedUserId', targetUserId);

    if (existingTargetVehicle == null && preferredSourceVehicleId != null) {
      await _meta.put(
        'activeVehicleId:$targetUserId',
        preferredSourceVehicleId,
      );
    }

    for (final sourceOwner in sourceOwners) {
      await _meta.delete('activeVehicleId:$sourceOwner');
    }

    _load();
  }

  @override
  void dispose() {
    _disposed = true;
    _referralsDisposed = true;
    _referralRetryTimer?.cancel();
    _installReferrerRetryTimer?.cancel();
    _stopAutomaticSync();
    _conductorAppAccessTimer?.cancel();
    _resetConductorAccessRetry();
    unawaited(_authSubscription?.cancel());
    unawaited(_pushTokenCoordinator?.dispose());
    unawaited(_referralLinkListener?.dispose());
    super.dispose();
  }
}

class _PortableBackup {
  const _PortableBackup({
    required this.vehicle,
    required this.records,
    required this.maintenanceRecords,
    required this.maintenanceIntervalKm,
  });

  final VehicleProfile vehicle;
  final List<DailyRecord> records;
  final List<MaintenanceRecord> maintenanceRecords;
  final double maintenanceIntervalKm;
}
