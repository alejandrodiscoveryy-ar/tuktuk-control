part of '../main.dart';

// Lightweight native-version check; no additional Flutter dependencies.
const _appUpdateNativeChannel = MethodChannel('com.alejandrocruz.tuktukcontrol/version');
const _appUpdateCacheKey = 'tuktuk_android_update_release_v1';
const _appUpdateDismissedKey = 'tuktuk_android_update_dismissed_v1';

@visibleForTesting
enum AppUpdateDecision { none, optional, mandatory }

@visibleForTesting
int compareAppVersions(String left, String right) {
  final pattern = RegExp(r'^\d+(?:\.\d+){1,3}$');
  if (!pattern.hasMatch(left) || !pattern.hasMatch(right)) return 0;
  final a = left.split('.').map(int.parse).toList();
  final b = right.split('.').map(int.parse).toList();
  for (var index = 0; index < 4; index++) {
    final x = index < a.length ? a[index] : 0;
    final y = index < b.length ? b[index] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

@visibleForTesting
AppUpdateDecision evaluateAppUpdate({
  required int installedBuild,
  required int latestBuild,
  required String installedVersion,
  required String latestVersion,
  required String minimumVersion,
  required bool forceUpdate,
  required bool hasValidDownloadUrl,
}) {
  if (installedBuild <= 0 || latestBuild <= installedBuild || !hasValidDownloadUrl ||
      !RegExp(r'^\d+(?:\.\d+){1,3}$').hasMatch(latestVersion)) {
    return AppUpdateDecision.none;
  }
  final minimumValid = RegExp(r'^\d+(?:\.\d+){1,3}$').hasMatch(minimumVersion);
  final canEnforce = forceUpdate && minimumValid &&
      compareAppVersions(minimumVersion, installedVersion) > 0 &&
      compareAppVersions(minimumVersion, latestVersion) <= 0;
  return canEnforce ? AppUpdateDecision.mandatory : AppUpdateDecision.optional;
}

class _InstalledAppVersion {
  const _InstalledAppVersion({required this.name, required this.build});
  final String name;
  final int build;
}

Future<_InstalledAppVersion?> _readInstalledAppVersion() async {
  try {
    final raw = await _appUpdateNativeChannel
        .invokeMapMethod<String, dynamic>('getInstalledVersion');
    if (raw == null) return null;
    final version = '${raw['name'] ?? ''}';
    final build = raw['build'];
    if (version.isNotEmpty && build is num && build > 0) {
      return _InstalledAppVersion(name: version, build: build.toInt());
    }
  } catch (_) {
    // Missing platform channel: do not show false update warnings.
  }
  return null;
}

class _AppUpdateRelease {
  const _AppUpdateRelease({
    required this.latestVersion,
    required this.latestBuild,
    required this.notes,
    required this.url,
    required this.minimumVersion,
    required this.forceUpdate,
  });

  final String latestVersion;
  final int latestBuild;
  final String notes;
  final Uri url;
  final String minimumVersion;
  final bool forceUpdate;

  static _AppUpdateRelease? parse(Object? data) {
    if (data is! Map) return null;
    final map = Map<String, dynamic>.from(data);
    if (map['enabled'] != true) return null;
    final url = Uri.tryParse('${map['download_url'] ?? ''}');
    if (url == null || url.scheme != 'https' || url.host.isEmpty ||
        url.userInfo.isNotEmpty) {
      return null;
    }
    final build = map['latest_build'];
    final latestBuild = build is num ? build.toInt() : int.tryParse('$build');
    if (latestBuild == null || latestBuild <= 0) {
      return null;
    }
    return _AppUpdateRelease(
      latestVersion: '${map['latest_version'] ?? ''}'.trim(),
      latestBuild: latestBuild,
      notes: '${map['release_notes'] ?? ''}'.trim(),
      url: url,
      minimumVersion: '${map['minimum_version'] ?? ''}'.trim(),
      forceUpdate: map['force_update'] == true,
    );
  }
}

class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({required this.child, super.key});
  final Widget child;

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  _AppUpdateRelease? _release;
  AppUpdateDecision _decision = AppUpdateDecision.none;
  bool _checking = false;
  DateTime? _lastCheck;
  StreamSubscription<AuthState>? _authSubscription;
  final _reportClock = Stopwatch()..start();
  String? _lastReportUserId;
  Duration? _lastReportAttempt;
  bool _lastReportSucceeded = false;
  bool _reporting = false;

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    if (!_android) return;
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((event) {
      if (mounted && event.session?.user != null &&
          (event.event == AuthChangeEvent.initialSession ||
              event.event == AuthChangeEvent.signedIn)) {
        unawaited(_reportInstalledVersion());
      }
    }, onError: (Object error, StackTrace stackTrace) {
      // A temporary authentication error must not crash this screen.
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_checkForUpdates()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _android) {
      unawaited(_checkForUpdates());
    }
  }

  @override
  void dispose() {
    if (_android) {
      WidgetsBinding.instance.removeObserver(this);
      final subscription = _authSubscription;
      if (subscription != null) unawaited(subscription.cancel());
    }
    super.dispose();
  }

  bool _dismissedRecently(int build) {
    final raw = Hive.box(_metaBox).get(_appUpdateDismissedKey);
    if (raw is! Map || raw['build'] != build) return false;
    final until = DateTime.tryParse('${raw['until'] ?? ''}');
    return until != null && DateTime.now().isBefore(until);
  }

  // Telemetría de la APK instalada, independiente de FCM y del aviso de actualización.
  // Solo registra conductores autenticados; nunca bloquea la aplicación si falla.
  Future<void> _reportInstalledVersion([_InstalledAppVersion? detected]) async {
    if (!_android || !mounted || _reporting) return;
    final actor = Supabase.instance.client.auth.currentUser?.id;
    if (actor == null) return;
    final previous = _lastReportAttempt;
    final interval = _lastReportSucceeded
        ? const Duration(hours: 6)
        : const Duration(minutes: 15);
    if (_lastReportUserId == actor && previous != null &&
        _reportClock.elapsed - previous < interval) {
      return;
    }
    // Reserve before native I/O or RPC, including during token refresh events.
    _reporting = true;
    _lastReportUserId = actor;
    _lastReportAttempt = _reportClock.elapsed;
    _lastReportSucceeded = false;
    try {
      final installed = detected ?? await _readInstalledAppVersion();
      if (!mounted || Supabase.instance.client.auth.currentUser?.id != actor ||
          installed == null || !RegExp(r'^\d+(?:\.\d+){1,3}$').hasMatch(installed.name)) {
        return;
      }
      await Supabase.instance.client.rpc(
        'driver_report_android_install',
        params: {
          'target_project_id': _projectId,
          'target_version': installed.name,
          'target_build': installed.build,
        },
      ).timeout(const Duration(seconds: 6));
      _lastReportSucceeded = true;
    } catch (_) {
      // Red lenta, usuario no conductor o backend anterior: no afectar el trabajo.
    } finally {
      _reporting = false;
    }
  }

  void _applyRelease(_AppUpdateRelease? release, _InstalledAppVersion installed,
      {required bool fresh}) {
    if (!mounted) return;
    if (release == null) {
      setState(() { _release = null; _decision = AppUpdateDecision.none; });
      return;
    }
    final decision = evaluateAppUpdate(
      installedBuild: installed.build,
      latestBuild: release.latestBuild,
      installedVersion: installed.name,
      latestVersion: release.latestVersion,
      minimumVersion: release.minimumVersion,
      forceUpdate: fresh && release.forceUpdate,
      hasValidDownloadUrl: true,
    );
    setState(() {
      _release = release;
      _decision = decision == AppUpdateDecision.optional &&
              _dismissedRecently(release.latestBuild)
          ? AppUpdateDecision.none : decision;
    });
  }

  Future<void> _checkForUpdates() async {
    if (!_android || !mounted || _checking) return;
    final now = DateTime.now();
    if (_lastCheck != null && now.difference(_lastCheck!) < const Duration(minutes: 15)) return;
    _checking = true;
    _lastCheck = now;
    try {
      final installed = await _readInstalledAppVersion();
      if (installed == null || !mounted) return;
      unawaited(_reportInstalledVersion(installed));
      try {
        final remote = await Supabase.instance.client.rpc(
          'get_public_app_release',
          params: {'target_project_id': _projectId, 'target_platform': 'android'},
        ).timeout(const Duration(seconds: 7));
        final release = _AppUpdateRelease.parse(remote);
        if (release == null) {
          await Hive.box(_metaBox).delete(_appUpdateCacheKey);
        } else {
          await Hive.box(_metaBox).put(_appUpdateCacheKey, jsonEncode({
            'saved_at': DateTime.now().toUtc().toIso8601String(),
            'release': remote,
          }));
        }
        _applyRelease(release, installed, fresh: true);
      } catch (_) {
        // Offline or API not yet migrated: cached information is optional only.
        final saved = Hive.box(_metaBox).get(_appUpdateCacheKey);
        if (saved is String) {
          try {
            final map = jsonDecode(saved) as Map<String, dynamic>;
            final when = DateTime.tryParse('${map['saved_at'] ?? ''}');
            if (when != null && DateTime.now().difference(when) < const Duration(hours: 24)) {
              _applyRelease(_AppUpdateRelease.parse(map['release']), installed,
                  fresh: false);
              return;
            }
          } catch (_) { /* Ignore malformed legacy cache. */ }
        }
        _applyRelease(null, installed, fresh: false);
      }
    } finally {
      _checking = false;
    }
  }

  Future<void> _openUpdate() async {
    final release = _release;
    if (release == null) return;
    try {
      await launchUrl(release.url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Android will handle unavailable browser/store without crashing the app.
    }
  }

  Future<void> _postpone() async {
    if (_decision != AppUpdateDecision.optional || _release == null) return;
    await Hive.box(_metaBox).put(_appUpdateDismissedKey, {
      'build': _release!.latestBuild,
      'until': DateTime.now().add(const Duration(hours: 24)).toIso8601String(),
    });
    if (mounted) setState(() => _decision = AppUpdateDecision.none);
  }

  @override
  Widget build(BuildContext context) {
    final isRequired = _decision == AppUpdateDecision.mandatory;
    final visible = _decision != AppUpdateDecision.none && _release != null;
    return PopScope(
      canPop: !isRequired,
      child: Stack(children: [
        widget.child,
        if (visible) ...[
          const Positioned.fill(child: ModalBarrier(dismissible: false, color: Color(0xD9080D14))),
          Positioned.fill(child: SafeArea(child: Center(child: Padding(
            padding: const EdgeInsets.all(20),
            child: Material(
              color: const Color(0xFF111923),
              elevation: 20,
              borderRadius: BorderRadius.circular(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 410),
                child: Padding(padding: const EdgeInsets.all(22), child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.system_update_alt_rounded, color: kPrimary, size: 46),
                    const SizedBox(height: 12),
                    Text(isRequired ? 'Actualización necesaria' : 'Nueva versión disponible',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: kText, fontSize: 21, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text('TukTuk Conductor ${_release!.latestVersion}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: kPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 16),
                    if (_release!.notes.isNotEmpty)
                      Flexible(child: SingleChildScrollView(child: Text(_release!.notes,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: kMuted, fontSize: 14, height: 1.45)))),
                    if (_release!.notes.isEmpty)
                      const Text('Mejoras de estabilidad y experiencia de uso.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: kMuted, fontSize: 14)),
                    if (isRequired) ...[
                      const SizedBox(height: 12),
                      const Text('Para continuar necesitas instalar la versión más reciente.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: kTertiary, fontSize: 12)),
                    ],
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _openUpdate,
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Actualizar ahora'),
                    ),
                    if (!isRequired) ...[
                      const SizedBox(height: 8),
                      TextButton(onPressed: _postpone,
                        child: const Text('Más tarde')),
                    ],
                  ],
                )),
              ),
            ),
          )))),
        ],
      ]),
    );
  }
}

enum _PlayUpdateState { checking, available, current, unavailable }

Future<String?> _readConductorWebBuildNumber() async {
  const embedded = String.fromEnvironment('TUKTUK_WEB_BUILD_NUMBER');
  final digits = RegExp(r'^[1-9][0-9]*$');
  if (digits.hasMatch(embedded)) return embedded;

  // Flutter generates this fallback for manual/preview builds as well.
  try {
    final response = await http
        .get(Uri.base.resolve('version.json'),
            headers: const {'Cache-Control': 'no-cache'})
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return null;
    final metadata = jsonDecode(response.body);
    if (metadata is! Map) return null;
    final number = metadata['build_number']?.toString() ?? '';
    return digits.hasMatch(number) ? number : null;
  } catch (_) {
    return null;
  }
}

/// Uses Google Play's availability for this install, not a public version number.
class ConductorPlayUpdateCard extends StatefulWidget {
  const ConductorPlayUpdateCard({
    super.key,
    this.isWeb = kIsWeb,
    this.platform,
    this.launch = launchUrl,
    this.readWebBuild = _readConductorWebBuildNumber,
  });

  final bool isWeb;
  final TargetPlatform? platform;
  final Future<String?> Function() readWebBuild;
  final Future<bool> Function(
    Uri, {
    LaunchMode mode,
    String? webOnlyWindowName,
  }) launch;

  @override
  State<ConductorPlayUpdateCard> createState() => _ConductorPlayUpdateCardState();
}

class _ConductorPlayUpdateCardState extends State<ConductorPlayUpdateCard>
    with WidgetsBindingObserver {
  static const _package = 'com.alejandrocruz.tuktukcontrol';
  static const _accent = Color(0xFF2DD4A3);
  late final Future<_InstalledAppVersion?> _version;
  late final Future<String?> _webBuild;
  _PlayUpdateState _status = _PlayUpdateState.checking;
  int _checkGeneration = 0;
  bool get _androidDevice =>
      (widget.platform ?? defaultTargetPlatform) == TargetPlatform.android;
  bool get _android => !widget.isWeb && _androidDevice;

  @override
  void initState() {
    super.initState();
    if (_android) {
      WidgetsBinding.instance.addObserver(this);
      _version = _readInstalledAppVersion();
      unawaited(_check());
    } else {
      _webBuild = widget.readWebBuild();
    }
  }

  @override
  void dispose() {
    if (_android) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  Future<void> _check() async {
    final generation = ++_checkGeneration;
    if (_status != _PlayUpdateState.checking) {
      setState(() => _status = _PlayUpdateState.checking);
    }
    var next = _PlayUpdateState.unavailable;
    try {
      final value = await _appUpdateNativeChannel
          .invokeMethod<String>('getPlayUpdateAvailability')
          .timeout(const Duration(seconds: 6));
      next = switch (value) {
        'available' => _PlayUpdateState.available,
        'current' => _PlayUpdateState.current,
        _ => _PlayUpdateState.unavailable,
      };
    } catch (_) {
      // No Play Store or no response: do not report the app as up to date.
    }
    if (mounted && generation == _checkGeneration) {
      setState(() => _status = next);
    }
  }

  Future<void> _openPlayStore() async {
    final listing = Uri.https(
      'play.google.com',
      '/store/apps/details',
      {'id': _package},
    );
    var opened = false;
    if (!widget.isWeb) {
      try {
        opened = await widget.launch(
          Uri(scheme: 'market', host: 'details', queryParameters: {'id': _package}),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        // Fall back to the same listing in the browser.
      }
    }
    if (!opened) {
      try {
        // On web, use HTTPS directly from the tap instead of a market:// try.
        opened = await widget.launch(
          listing,
          mode: LaunchMode.externalApplication,
          webOnlyWindowName: widget.isWeb ? '_self' : null,
        );
      } catch (_) {
        // Show the error without changing the known availability.
      }
    }
    if (!opened && mounted) {
      toast(context, 'No se pudo abrir Google Play.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = _android && _status == _PlayUpdateState.available;
    final installAndroid = widget.isWeb && _androidDevice;
    final canOpenPlay = available || installAndroid;
    final statusText = switch (_status) {
      _PlayUpdateState.checking => 'Comprobando en Google Play…',
      _PlayUpdateState.available => 'Actualización disponible',
      _PlayUpdateState.current => 'Al día',
      _PlayUpdateState.unavailable => 'No se pudo comprobar en Google Play',
    };
    final actionColor = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF63E6BE)
        : const Color(0xFF0A6149);
    final action = canOpenPlay
        ? Tooltip(
            message: installAndroid ? 'Instalar en Android' : 'Actualizar en Google Play',
            child: TextButton(
              onPressed: _openPlayStore,
              style: TextButton.styleFrom(
                foregroundColor: actionColor,
                backgroundColor: actionColor.withValues(alpha: 0.14),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                minimumSize: const Size(64, 40),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              child: Text(installAndroid ? 'Instalar' : 'Actualizar'),
            ),
          )
        : _android && _status == _PlayUpdateState.unavailable
            ? IconButton(
                onPressed: _check,
                tooltip: 'Volver a comprobar',
                icon: const Icon(Icons.refresh_rounded),
              )
            : null;
    return GlassCard(
      accent: _accent,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaledTitleSize = MediaQuery.textScalerOf(context).scale(16);
          final narrow = constraints.maxWidth < 360;
          final hideIcon = narrow && scaledTitleSize >= 28;
          final smallerIcon = constraints.maxWidth < 285 && scaledTitleSize >= 22;
          final iconWidth = hideIcon ? 0 : smallerIcon ? 52 : 64;
          final titleArea = constraints.maxWidth - 18 -
              (hideIcon ? 0 : iconWidth + 18);
          final actionFont = MediaQuery.textScalerOf(context).scale(14);
          // Budget for the standard Roboto labels, button padding and row gap.
          final actionBudget = canOpenPlay
              ? max(64.0, actionFont * (installAndroid ? 3.5 : 4.5) + 28)
              : 48.0;
          final stackAction =
              action != null && titleArea < scaledTitleSize * 6.375 + actionBudget + 8;
          const icon = _MoreSectionIcon(
            icon: Icons.system_update_rounded,
            color: _accent,
          );
          const heading = FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text('Actualización', maxLines: 1, softWrap: false),
          );
          final tile = ListTile(
            key: const ValueKey('more-play-update'),
            titleTextStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 9),
            horizontalTitleGap: 18,
            minVerticalPadding: 8,
            minTileHeight: 82,
            leading: hideIcon
                ? null
                : smallerIcon
                    ? const SizedBox.square(dimension: 52, child: FittedBox(child: icon))
                    : icon,
            title: action != null && !stackAction
                ? Row(
                    children: [
                      const Expanded(child: heading),
                      const SizedBox(width: 8),
                      action,
                    ],
                  )
                : heading,
            subtitle: !_android
                ? FutureBuilder<String?>(
                    future: _webBuild,
                    builder: (context, snapshot) {
                      final build = snapshot.data;
                      if (build != null && action != null && !stackAction) {
                        return FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            'Compilación web $build',
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(fontSize: 13),
                          ),
                        );
                      }
                      return Text(
                        build != null
                            ? 'Compilación web $build'
                            : snapshot.connectionState == ConnectionState.done
                                ? 'Compilación web no disponible'
                                : 'Consultando compilación web…',
                        style: const TextStyle(fontSize: 13),
                      );
                    },
                  )
                : FutureBuilder<_InstalledAppVersion?>(
                    future: _version,
                    builder: (context, snapshot) {
                      final installed = snapshot.data;
                      return Text(
                        installed == null
                            ? statusText
                            : 'Versión ${installed.name} · Compilación ${installed.build}\n$statusText',
                      );
                    },
                  ),
            // The button has its own target. The subtitle uses all text width
            // because neither title nor subtitle has a ListTile trailing widget.
          );
          if (!stackAction) return tile;

          // Leave the entire line beside the icon for readable title/status.
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tile,
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 9, bottom: 2),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: action,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
