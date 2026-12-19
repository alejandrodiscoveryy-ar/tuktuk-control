part of '../main.dart';

class MarketplaceRecordsScreen extends StatelessWidget {
  const MarketplaceRecordsScreen({required this.store, super.key});

  final RecordStore store;

  static int initialTabIndexFor({required bool isReadOnly}) =>
      isReadOnly ? 1 : 0;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final active = dark
        ? (isBlueAccentTheme(context) ? const Color(0xFFA8D0FF) : const Color(0xFF80E5C3))
        : const Color(0xFF174C75);
    final inactive = dark ? const Color(0xFFD0DCE9) : const Color(0xFF40566B);
    return DefaultTabController(
      length: 2,
      initialIndex: initialTabIndexFor(isReadOnly: store.isReadOnly),
      child: Builder(
        builder: (tabContext) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: GlassCard(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Container(
                          width: 34, height: 34,
                          decoration: BoxDecoration(
                            color: active.withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.receipt_long_rounded, size: 22, color: active),
                        ),
                        const SizedBox(width: 9),
                        Expanded(child: Text(tr('Registros'), style: TextStyle(
                          color: appTextColor(context), fontSize: 21,
                          fontWeight: FontWeight.w800, letterSpacing: -.35))),
                      ]),
                      const SizedBox(height: 6),
                      TabBar(
                        dividerColor: Colors.transparent,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: BoxDecoration(
                          color: active.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: active.withValues(alpha: .6)),
                        ),
                        labelColor: active,
                        unselectedLabelColor: inactive,
                        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                        tabs: [
                          Tab(
                            height: 48,
                            icon: const Icon(Icons.add_circle_rounded, size: 23),
                            text: tr('Nuevo'),
                          ),
                          Tab(
                            height: 48,
                            icon: const Icon(Icons.history_rounded, size: 23),
                            text: tr('Historial'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: TabBarView(
                children: [
                  RegisterScreen(
                    store: store,
                    onSaved: () =>
                        DefaultTabController.of(tabContext).animateTo(1),
                  ),
                  HistoryScreen(store: store),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreSectionIcon extends StatelessWidget {
  const _MoreSectionIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: color.withValues(alpha: .34)),
      ),
      child: Icon(icon, size: 34, color: color),
    );
  }
}

// The home receipt and More menu share the same guarded registration route.
void _openMarketplaceRegistration(BuildContext context, RecordStore store,
    ValueChanged<MarketplaceRegistrationReceipt>? finished) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (routeContext) => Scaffold(
      appBar: AppBar(title: const Text('Conviértete en conductor')),
      body: AppBackground(child: SafeArea(child: AnimatedBuilder(
        animation: store,
        builder: (context, _) => store.conductorAppAccessGateVisible
          ? ConductorAppAccessGate(store: store, child: const SizedBox.shrink())
          : store.conductorLocalOnly
            ? _AgencyAccessUnavailable(store: store)
            : MarketplaceOnboardingScreen(store: store,
                onRegistrationFinished: finished == null ? null : (receipt) {
                  if (!routeContext.mounted || store.user?.id != receipt.userId) return;
                  Navigator.of(routeContext).pop();
                  finished(receipt);
                }),
      ))),
    ),
  ));
}

class MarketplaceMoreScreen extends StatelessWidget {
  const MarketplaceMoreScreen({required this.store, this.onRegistrationFinished, super.key});

  final RecordStore store;
  final ValueChanged<MarketplaceRegistrationReceipt>? onRegistrationFinished;

  void _openPage(
    BuildContext context, {
    required String title,
    required Widget child,
    bool agency = false,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: AppBackground(
            child: SafeArea(
              child: AnimatedBuilder(
                animation: store,
                builder: (context, _) => store.conductorAppAccessGateVisible
                    ? ConductorAppAccessGate(store: store, child: child)
                    : agency && store.conductorLocalOnly
                        ? _AgencyAccessUnavailable(store: store)
                        : child,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profilePhoto = _googleProfilePhotoUrl(store.user);

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 20, 16, 110 + MediaQuery.paddingOf(context).bottom),
      children: [
        GlassCard(
          accent: const Color(0xFF2DD4A3),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: ListTile(
            titleTextStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 16, fontWeight: FontWeight.w700, height: 1.25,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 9),
            horizontalTitleGap: 18,
            minVerticalPadding: 8,
            minTileHeight: 82,
            leading: const _MoreSectionIcon(
              icon: Icons.work_outline_rounded,
              color: Color(0xFF2DD4A3),
            ),
            title: const Text('Conviértete en conductor'),

            trailing: Icon(Icons.chevron_right_rounded, size: 28,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .8)),
            onTap: () => _openMarketplaceRegistration(context, store, onRegistrationFinished),
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          accent: const Color(0xFF55A7FF),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: ListTile(
            titleTextStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 16, fontWeight: FontWeight.w700, height: 1.25,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 9),
            horizontalTitleGap: 18,
            minVerticalPadding: 8,
            minTileHeight: 82,
            leading: profilePhoto == null
                ? const _MoreSectionIcon(
                    icon: Icons.account_circle_outlined,
                    color: Color(0xFF55A7FF),
                  )
                : Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF55A7FF).withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(
                        color: const Color(0xFF55A7FF).withValues(alpha: .34),
                      ),
                    ),
                    child: _UserNavigationAvatar(
                      photoUrl: profilePhoto,
                      selected: false,
                      size: 44,
                    ),
                  ),
            title: Text(tr('Cuenta y sincronización')),

            trailing: Icon(Icons.chevron_right_rounded, size: 28,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .8)),
            onTap: () {
              _openPage(
                context,
                title: tr('Cuenta y sincronización'),
                child: LoginScreen(store: store),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          accent: const Color(0xFFFB923C),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: ListTile(
            titleTextStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 16, fontWeight: FontWeight.w700, height: 1.25,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 9),
            horizontalTitleGap: 18,
            minVerticalPadding: 8,
            minTileHeight: 82,
            leading: const _MoreSectionIcon(
              icon: Icons.campaign_outlined,
              color: Color(0xFFFB923C),
            ),
            title: const Text('Impulsa'),
            trailing: Icon(Icons.chevron_right_rounded, size: 28,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .8)),
            onTap: () => _openPage(
              context,
              title: 'Impulsa',
              agency: true,
              child: MarketplaceDriverPromotionScreen(store: store),
            ),
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          accent: const Color(0xFF9A7BFF),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: ListTile(
            titleTextStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 16, fontWeight: FontWeight.w700, height: 1.25,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 9),
            horizontalTitleGap: 18,
            minVerticalPadding: 8,
            minTileHeight: 82,
            leading: const _MoreSectionIcon(
              icon: Icons.redeem_outlined,
              color: Color(0xFF9A7BFF),
            ),
            title: Text(tr('Referidos')),

            trailing: Icon(Icons.chevron_right_rounded, size: 28,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .8)),
            onTap: () {
              if (store.conductorAgencyAccessAllowed) {
                unawaited(store.loadReferrals());
              }
              _openPage(
                context,
                title: tr('Referidos'),
                agency: true,
                // A pushed MaterialPageRoute does not rebuild when the shell
                // behind it receives a ChangeNotifier notification. Listen on
                // this route as well, otherwise loading never leaves the
                // spinner and newly credited rewards are not displayed.
                child: AnimatedBuilder(
                  animation: store,
                  builder: (context, _) => ListView(
                    padding: const EdgeInsets.all(16),
                    children: [_ReferralCard(store: store)],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          accent: const Color(0xFFFFB547),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: ListTile(
            titleTextStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 16, fontWeight: FontWeight.w700, height: 1.25,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 9),
            horizontalTitleGap: 18,
            minVerticalPadding: 8,
            minTileHeight: 82,
            key: const ValueKey('more-direct-support'),
            leading: const _MoreSectionIcon(
              icon: Icons.support_agent_rounded,
              color: Color(0xFFFFB547),
            ),
            title: Text(tr('Soporte')),
            trailing: Icon(Icons.open_in_new_rounded, size: 26,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .8)),
            onTap: () {
              final action = store.supportWhatsAppAction();
              if (action == null) {
                toast(context, tr('El contacto de soporte no está disponible en este momento.'));
                return;
              }
              unawaited(_launchWhatsApp(context, action));
            },
          ),
        ),
        if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) ...[
          const SizedBox(height: 12),
          const ConductorPlayUpdateCard(),
        ],
      ],
    );
  }
}

enum _PlayUpdateState { checking, available, current, unavailable }

/// Uses Google Play's availability for this install, not a public version number.
class ConductorPlayUpdateCard extends StatefulWidget {
  const ConductorPlayUpdateCard({
    super.key,
    this.isWeb = kIsWeb,
    this.platform,
    this.launch = launchUrl,
  });

  final bool isWeb;
  final TargetPlatform? platform;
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
    final statusText = !_android
        ? installAndroid ? 'Versión web' : 'Versión web · Google Play solo en Android'
        : switch (_status) {
            _PlayUpdateState.checking => 'Comprobando en Google Play…',
            _PlayUpdateState.available => 'Actualización disponible',
            _PlayUpdateState.current => 'Estás al día',
            _PlayUpdateState.unavailable => 'No se pudo comprobar en Google Play',
          };
    return GlassCard(
      accent: _accent,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: ListTile(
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
        leading: const _MoreSectionIcon(
          icon: Icons.system_update_rounded,
          color: _accent,
        ),
        title: const Text('Actualización'),
        subtitle: !_android
            ? Text(statusText)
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
        onTap: canOpenPlay ? _openPlayStore : null,
        trailing: canOpenPlay
            ? TextButton(
                onPressed: _openPlayStore,
                child: Text(installAndroid ? 'Instalar en Android' : 'Actualizar'),
              )
            : _android && _status == _PlayUpdateState.unavailable
                ? IconButton(
                    onPressed: _check,
                    tooltip: 'Volver a comprobar',
                    icon: const Icon(Icons.refresh_rounded),
                  )
                : null,
      ),
    );
  }
}
