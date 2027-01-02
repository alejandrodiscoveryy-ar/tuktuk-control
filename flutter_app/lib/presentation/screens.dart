part of '../main.dart';

String? _googleProfilePhotoUrl(User? user) {
  final metadata = user?.userMetadata;
  for (final key in const ['avatar_url', 'picture']) {
    final value = metadata?[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

Future<bool> _runLicensedWrite(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } on ReadOnlyLicenseException {
    if (context.mounted) {
      toast(context, tr('Tu licencia no permite realizar cambios.'));
    }
    return false;
  } on StateError catch (error) {
    if (error.toString().contains('VEHICLE_REQUIRED')) {
      if (context.mounted) {
        toast(
          context,
          tr(
            'Inicia sesión con Google para crear o recuperar tu vehículo antes de guardar información.',
          ),
        );
      }
      return false;
    }
    rethrow;
  }
}

@visibleForTesting
bool shouldRevealTuktukWebStartup({
  required bool initialized,
  required bool accessGateVisible,
  required ConductorAppAccessState accessState,
}) =>
    initialized &&
    (!accessGateVisible || accessState != ConductorAppAccessState.checking);

class ConductorAppAccessGate extends StatelessWidget {
  const ConductorAppAccessGate({
    required this.store,
    required this.child,
    super.key,
  });

  final RecordStore store;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final initializing = !store.initialized;
        // La web mantiene una sola pantalla de arranque hasta conocer el
        // estado de acceso; Android conserva su inicio nativo independiente.
        if (kIsWeb &&
            shouldRevealTuktukWebStartup(
              initialized: store.initialized,
              accessGateVisible: store.conductorAppAccessGateVisible,
              accessState: store.conductorAppAccessState,
            )) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            finishTuktukWebStartup();
          });
        }
        if (!initializing && !store.conductorAppAccessGateVisible) {
          return child;
        }
        final status = store.conductorAppAccessState;
        final suspended =
            !initializing && status == ConductorAppAccessState.suspended;
        final checking =
            initializing || status == ConductorAppAccessState.checking;
        final title = initializing
            ? 'Iniciando TukTuk'
            : checking
                ? 'Verificando acceso'
                : suspended
                    ? 'Acceso a TukTuk Conductor suspendido'
                    : 'No se pudo verificar la conexión';
        final explanation = initializing
            ? 'Preparando tus datos guardados en el dispositivo.'
            : checking
                ? 'Comprobando tu autorización con Agencia TukTuk.'
                : suspended
                    ? 'Tu cuenta de conductor está suspendida. No puedes usar la aplicación ni comenzar una nueva sesión de trabajo.'
                    : 'No pudimos comprobar tu acceso por Internet. Tus datos locales se conservan; vuelve a intentarlo cuando mejore la conexión.';
        return Scaffold(
          body: AppBackground(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: GlassCard(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Icon(
                              suspended
                                  ? Icons.block_rounded
                                  : checking
                                      ? Icons.shield_outlined
                                      : Icons.wifi_off_rounded,
                              size: 54,
                              color: suspended
                                  ? kDanger
                                  : checking
                                      ? kTertiary
                                      : kAccentPink,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              title,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(explanation, textAlign: TextAlign.center),
                            if (suspended &&
                                store.conductorAppSuspensionReason != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                'Motivo: ${store.conductorAppSuspensionReason}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: kDanger),
                              ),
                            ],
                            const SizedBox(height: 20),
                            if (checking)
                              const Center(child: CircularProgressIndicator())
                            else
                              FilledButton.icon(
                                onPressed: store.conductorAppAuthenticated
                                    ? () => store.refreshConductorAppAccess()
                                    : () => store.signIn(),
                                icon: const Icon(Icons.refresh_rounded),
                                label: Text(store.conductorAppAuthenticated
                                    ? 'Comprobar acceso nuevamente'
                                    : 'Entrar con Google'),
                              ),
                            if (!checking &&
                                !suspended &&
                                store.conductorAppAuthenticated) ...[
                              const SizedBox(height: 14),
                              Text(
                                'En este dispositivo: ${store.records.length} registros locales y ${store.pendingSyncCount} cambios pendientes de sincronizar.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: kMuted,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Por seguridad, no puedes recibir ni aceptar carreras hasta verificar el acceso.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: kMuted, fontSize: 12),
                              ),
                            ],
                            const SizedBox(height: 10),
                            const Text(
                              'Si necesitas una aclaración, contacta a Agencia TukTuk.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: kMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AgencyAccessUnavailable extends StatelessWidget {
  const _AgencyAccessUnavailable({required this.store});
  final RecordStore store;

  @override
  Widget build(BuildContext context) {
    final checking = store.conductorAppAccessState == ConductorAppAccessState.checking ||
        store.conductorAccessChecking;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: GlassCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(checking ? Icons.shield_outlined : Icons.wifi_off_rounded,
                color: kTertiary, size: 38),
              const SizedBox(height: 12),
              Text(checking ? 'Verificando acceso a la agencia' : 'Conexión con la agencia sin confirmar',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('Tus registros y estadísticas locales siguen disponibles. Reintentaremos la conexión automáticamente. Por seguridad, las operaciones de agencia requieren acceso confirmado.',
                textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: checking ? null : () => unawaited(store.refreshConductorAppAccess()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Comprobar conexión'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({required this.store, super.key});

  final RecordStore store;

  @override
  State<AppShell> createState() => _AppShellState();
}

class AppLogoMark extends StatelessWidget {
  const AppLogoMark({
    required this.identity,
    this.size = 34,
    this.transparent = false,
    super.key,
  });

  final ProjectIdentity identity;
  final double size;
  final bool transparent;

  @override
  Widget build(BuildContext context) {
    if (transparent) {
      return SizedBox.square(
        dimension: size,
        child: Padding(
          padding: EdgeInsets.all(size * .06),
          child: _ProjectIdentityImage(
            remoteUrl: identity.mascotImageUrl,
            fallbackAsset: 'assets/branding/tuktuk_logo_transparent.png',
            semanticLabel: identity.name,
          ),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .24),
        boxShadow: [
          BoxShadow(
            color: kPrimary.withValues(alpha: .28),
            blurRadius: size * .35,
            offset: Offset(0, size * .12),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(size * .08),
        child: _ProjectIdentityImage(
          remoteUrl: identity.mascotImageUrl,
          fallbackAsset: 'assets/branding/tuktuk_logo.png',
          semanticLabel: identity.name,
        ),
      ),
    );
  }
}

class _OnboardingProjectIdentity extends StatelessWidget {
  const _OnboardingProjectIdentity({required this.identity});

  final ProjectIdentity identity;

  @override
  Widget build(BuildContext context) {
    final remoteLogo = identity.completeLogoUrl;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = MediaQuery.sizeOf(context).width >= 700;
        final logoWidth = (constraints.maxWidth * .65).clamp(
          220.0,
          isDesktop ? 340.0 : 270.0,
        );
        return Center(
          child: remoteLogo == null
              ? _onboardingProjectIdentityPlaceholder(logoWidth)
              : Image.network(
                  remoteLogo,
                  width: logoWidth,
                  fit: BoxFit.contain,
                  semanticLabel: identity.name,
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : Opacity(opacity: 0, child: child),
                  errorBuilder: (_, __, ___) =>
                      _onboardingProjectIdentityPlaceholder(logoWidth),
                ),
        );
      },
    );
  }
}

Widget _onboardingProjectIdentityPlaceholder(double logoWidth) =>
    SizedBox(width: logoWidth, height: logoWidth / 2.5);

@visibleForTesting
Widget onboardingProjectIdentityForTesting(ProjectIdentity identity) =>
    _OnboardingProjectIdentity(identity: identity);

class _ProjectIdentityImage extends StatelessWidget {
  const _ProjectIdentityImage({
    required this.remoteUrl,
    required this.fallbackAsset,
    required this.semanticLabel,
  });

  final String? remoteUrl;
  final String fallbackAsset;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    Widget fallback() => Image.asset(
          fallbackAsset,
          fit: BoxFit.contain,
          semanticLabel: semanticLabel,
        );
    final url = remoteUrl;
    if (url == null) return fallback();
    return Image.network(
      url,
      fit: BoxFit.contain,
      semanticLabel: semanticLabel,
      errorBuilder: (_, __, ___) => fallback(),
    );
  }
}

class _ExchangeRateHeader extends StatelessWidget {
  const _ExchangeRateHeader({required this.store});

  final RecordStore store;

  String? _updatedLabel() {
    final updatedAt = store.exchangeRateUpdatedAt;
    if (updatedAt == null) return null;

    final local = updatedAt.toLocal();
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);
    final updatedDay = DateTime(local.year, local.month, local.day);
    final difference = today.difference(updatedDay).inDays;
    final time = DateFormat('HH:mm').format(local);

    if (difference == 0) {
      return 'Actualizado $time';
    }

    if (difference == 1) {
      return 'Ayer · $time';
    }

    return '${DateFormat('d MMM', activeLanguage).format(local)} · $time';
  }

  Color _freshnessColor(BuildContext context) {
    final updatedAt = store.exchangeRateUpdatedAt;

    if (updatedAt == null) {
      return appMutedColor(context);
    }

    final age = DateTime.now().difference(updatedAt.toLocal());

    if (age <= const Duration(hours: 2)) {
      return appPrimaryColor(context);
    }

    if (age <= const Duration(hours: 6)) {
      return kTertiary;
    }

    return kDanger;
  }

  @override
  Widget build(BuildContext context) {
    final rate = store.exchangeRate;
    final updatedLabel = _updatedLabel();
    final freshnessColor = _freshnessColor(context);
    final (
      directionSymbol,
      directionColor,
    ) = switch (store.exchangeRateDirection) {
      ExchangeRateDirection.up => ('↑', kDanger),
      ExchangeRateDirection.down => ('↓', appPrimaryColor(context)),
      ExchangeRateDirection.same => ('→', kAccentPink),
    };

    final text = rate == null
        ? '${store.exchangeRateBaseCurrency}/${store.exchangeRateChargeCurrency} · ${store.exchangeRateSource}'
        : '1 ${store.exchangeRateBaseCurrency} = ${numFmt(rate)} ${store.exchangeRateChargeCurrency}';

    return Tooltip(
      message: tr('Tasa de cambio'),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: store.user == null
            ? null
            : () => unawaited(store.refreshExchangeRate()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Row(
            children: [
              Icon(
                Icons.currency_exchange_rounded,
                color: freshnessColor,
                size: 19,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: text),
                          if (rate != null)
                            TextSpan(
                              text: ' $directionSymbol',
                              style: TextStyle(
                                color: directionColor,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          if (rate != null)
                            TextSpan(text: ' · ${store.exchangeRateSource}'),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (updatedLabel != null)
                      Text(
                        updatedLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: freshnessColor,
                          fontSize: 9.5,
                          height: 1.05,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppBackground extends StatelessWidget {
  const AppBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final blueAccent = isBlueAccentTheme(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: blueAccent
              ? const [Color(0xFF0A1422), Color(0xFF080D14), Color(0xFF101827)]
              : dark
                  ? const [
                      Color(0xFF0B1718),
                      Color(0xFF080D14),
                      Color(0xFF101827)
                    ]
                  : const [
                      Color(0xFFE8F0F8),
                      Color(0xFFF3F7FB),
                      Color(0xFFDDE8F4)
                    ],
        ),
      ),
      child: child,
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    required this.store,
    this.previewOnly = false,
    super.key,
  });

  final RecordStore store;
  final bool previewOnly;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool saving = false;
  String? error;

  Future<void> enterControl() async {
    if (widget.previewOnly) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.store.completeWelcome();
    } catch (_) {
      if (mounted) {
        setState(() => error = tr('No se pudo iniciar la aplicación.'));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> continueWithGoogle() async {
    if (widget.previewOnly) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      // El callback OAuth completa la sesion de forma asincrona.
      // RecordStore restaura vehículos existentes; iniciar sesión nunca crea uno.
      await widget.store.signIn();
    } catch (_) {
      if (mounted) {
        setState(() => error = tr('No se pudo iniciar con Google.'));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) {
              final isDesktop = MediaQuery.sizeOf(context).width >= 700;
              final verticalPadding = isDesktop ? 36.0 : 28.0;
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: viewport.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: verticalPadding,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _OnboardingProjectIdentity(
                              identity: widget.store.projectIdentity,
                            ),
                            const SizedBox(height: 26),
                            Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 460,
                                ),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: GlassCard(
                                    child: Column(
                                      children: [
                                        if (error != null) ...[
                                          const SizedBox(height: 12),
                                          Text(
                                            error!,
                                            style: const TextStyle(
                                              color: kDanger,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 18),
                                        SizedBox(
                                          width: double.infinity,
                                          child: FilledButton.icon(
                                            onPressed: saving
                                                ? null
                                                : continueWithGoogle,
                                            icon: saving
                                                ? const SizedBox(
                                                    width: 18,
                                                    height: 18,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                                  )
                                                : const Icon(
                                                    Icons.login_rounded,
                                                  ),
                                            label: Text(
                                              tr('Continuar con Google'),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        SizedBox(
                                          width: double.infinity,
                                          child: OutlinedButton.icon(
                                            onPressed:
                                                saving ? null : enterControl,
                                            icon: const Icon(
                                              Icons.arrow_forward_rounded,
                                            ),
                                            label: Text(
                                              tr('Entrar a TukTuk Conductor'),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: isDesktop ? 64 : 56),
                            Center(
                              child: Opacity(
                                opacity: .96,
                                child: Semantics(
                                  label: 'Vrixora Solutions',
                                  image: true,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: isDesktop ? 190 : 170,
                                    ),
                                    child: Image.asset(
                                      'assets/branding/vrixora_solutions.png',
                                      fit: BoxFit.contain,
                                      alignment: Alignment.center,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: 'Soluciones '),
                                  TextSpan(
                                    text: 'inteligentes',
                                    style: TextStyle(color: Color(0xFF00D7E8)),
                                  ),
                                  TextSpan(text: ' para negocios '),
                                  TextSpan(
                                    text: 'inteligentes',
                                    style: TextStyle(color: Color(0xFF00D7E8)),
                                  ),
                                ],
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFFE1E8ED),
                                fontSize: 14,
                                height: 1.3,
                                fontWeight: FontWeight.w600,
                                letterSpacing: .15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AppShellState extends State<AppShell> {
  int index = _marketplacePushJobId.value == null ? 0 : 2;
  String? _lastAuthenticatedUserId;
  bool _routingOpenScheduledPush = false;
  MarketplaceRegistrationReceipt? _registrationReceipt;

  Future<void> _showSyncStatus(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            final state = store.syncIndicator;
            final lastSync = store.lastSyncAt;
            final historyNotice = store.financialHistoryNotice;
            final busy = store.syncing || store.conductorAccessChecking;
            final status = switch (state) {
              ConductorSyncIndicator.synchronized => 'Datos sincronizados',
              ConductorSyncIndicator.pending => 'Verificación o cambios pendientes',
              ConductorSyncIndicator.syncing => 'Sincronizando',
              ConductorSyncIndicator.checking => 'Verificando conexión',
              ConductorSyncIndicator.offline => 'Sin conexión confirmada',
              ConductorSyncIndicator.signedOut => 'Sin sesión de sincronización',
            };
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Estado de sincronización',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  Text(status, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (historyNotice != null) ...[
                    const SizedBox(height: 8),
                    Text(historyNotice),
                  ],
                  const SizedBox(height: 8),
                  Text(lastSync == null
                      ? 'Última sincronización: sin confirmar'
                      : 'Última sincronización: ${DateFormat('d MMM, HH:mm', activeLanguage).format(lastSync.toLocal())}'),
                  const SizedBox(height: 6),
                  Text('Cambios locales pendientes: ${store.pendingSyncCount}'),
                  if (store.pendingConflictCount > 0) ...[
                    const SizedBox(height: 8),
                    Text('${store.pendingConflictCount} registro(s) con versiones distintas. '
                        'Se conservan hasta resolver el conflicto.',
                        style: const TextStyle(color: kDanger)),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: busy || store.user == null ? null : store.syncNow,
                      icon: const Icon(Icons.sync_rounded),
                      label: Text(store.conductorLocalOnly
                          ? 'Comprobar conexión' : 'Sincronizar ahora'),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _registrationFinished(MarketplaceRegistrationReceipt receipt) {
    if (!mounted || store.user?.id != receipt.userId) return;
    _setMarketplaceJobsVisible(false);
    _queueDriverCommunityWelcome(receipt);
    setState(() { _registrationReceipt = receipt; index = 0; });
  }

  RecordStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _setMarketplaceJobsVisible(index == 2);
    _marketplacePushJobId.addListener(_openMarketplacePush);
    _scheduledAssignmentPushId.addListener(_openScheduledAssignmentPush);
    _openScheduledOfferPushId.addListener(_openOpenScheduledOfferPush);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openScheduledAssignmentPush();
      _openOpenScheduledOfferPush();
    });
    _marketplaceDriverWorking.addListener(_refreshFloatingShortcut);
    _marketplaceAvailableJobCount.addListener(_refreshFloatingShortcut);
    _marketplaceJobsNeedAttention.addListener(_refreshFloatingShortcut);
    marketplaceJobPushPending.addListener(_refreshFloatingShortcut);
    store.addListener(_stopFloatingOnLogout);

    AndroidFloatingButtonBridge.setOpenJobsHandler(_openFloatingJobs);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_checkInitialFloatingIntent());
    });
  }

  void _refreshFloatingShortcut() {
    unawaited(_syncMarketplaceFloatingShortcut());
  }

  void _stopFloatingOnLogout() {
    if (!store.conductorAgencyAccessAllowed && _marketplaceDriverWorking.value) {
      _marketplaceDriverWorking.value = false;
    }
    if (store.conductorAgencyAccessAllowed) _openOpenScheduledOfferPush();
  }

  void _openFloatingJobs() {
    if (!mounted) return;

    _setMarketplaceJobsVisible(true);
    setState(() => index = 2);
  }

  Future<void> _checkInitialFloatingIntent() async {
    if (await AndroidFloatingButtonBridge.consumeOpenJobs()) {
      _openFloatingJobs();
    }
  }

  void _openScheduledAssignmentPush() {
    if (_marketplacePrivateReservationsEnabled &&
        mounted &&
        _scheduledAssignmentPushId.value != null) {
      unawaited(_routeAuthenticatedScheduledAssignmentPush());
    }
  }

  Future<void> _routeAuthenticatedScheduledAssignmentPush() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser?.id;
    final pending = _scheduledAssignmentPushId.value;
    if (user == null || pending == null) return;
    if (!await MarketplaceService(client).scheduledAssignmentsReady()) return;
    if (mounted &&
        client.auth.currentUser?.id == user &&
        _scheduledAssignmentPushId.value == pending) {
      _openFloatingJobs();
    }
  }

  void _openOpenScheduledOfferPush() {
    if (!marketplaceOpenScheduledOffersBuildEnabled || !mounted ||
        !store.conductorAgencyAccessAllowed || _routingOpenScheduledPush ||
        _openScheduledOfferPushId.value == null) {
      return;
    }
    unawaited(_routeAuthenticatedOpenScheduledPush());
  }

  Future<void> _routeAuthenticatedOpenScheduledPush() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser?.id;
    final pending = _openScheduledOfferPushId.value;
    if (user == null || pending == null || _routingOpenScheduledPush) return;
    _routingOpenScheduledPush = true;
    try {
      if (!await MarketplaceService(client).openScheduledOffersReady()) {
        if (mounted && _openScheduledOfferPushId.value == pending) {
          _openScheduledOfferPushId.value = null;
        }
        return;
      }
      if (mounted && store.conductorAgencyAccessAllowed &&
          client.auth.currentUser?.id == user &&
          store.user?.id == user &&
          _openScheduledOfferPushId.value == pending) {
        _openFloatingJobs();
      }
    } finally {
      _routingOpenScheduledPush = false;
    }
  }

  void _openMarketplacePush() {
    if (_marketplacePushJobId.value == null || !mounted) return;

    _setMarketplaceJobsVisible(true);
    setState(() => index = 2);
    _marketplacePushJobId.value = null;
  }

  @override
  void dispose() {
    _marketplacePushJobId.removeListener(_openMarketplacePush);
    _scheduledAssignmentPushId.removeListener(_openScheduledAssignmentPush);
    _openScheduledOfferPushId.removeListener(_openOpenScheduledOfferPush);
    _marketplaceDriverWorking.removeListener(_refreshFloatingShortcut);
    _marketplaceAvailableJobCount.removeListener(_refreshFloatingShortcut);
    _marketplaceJobsNeedAttention.removeListener(_refreshFloatingShortcut);
    marketplaceJobPushPending.removeListener(_refreshFloatingShortcut);
    store.removeListener(_stopFloatingOnLogout);
    AndroidFloatingButtonBridge.setOpenJobsHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        if (!store.initialized) {
          return const Scaffold(
            body: AppBackground(
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        final previewWelcome = Uri.base.queryParameters['preview'] == 'welcome';
        if (store.needsOnboarding || previewWelcome) {
          return OnboardingScreen(
            store: store,
            previewOnly: previewWelcome && !store.needsOnboarding,
          );
        }
        final authenticatedUserId = store.user?.id;
        if (_lastAuthenticatedUserId == null && authenticatedUserId != null) {
          index = appShellIndexAfterAuthentication(
            currentIndex: index,
            marketplaceJobId: _marketplacePushJobId.value,
            returnToJobs: store.consumeJobsLoginIntent(),
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _setMarketplaceJobsVisible(index == 2);
              _openScheduledAssignmentPush();
              _openOpenScheduledOfferPush();
            }
          });
        }
        if (_registrationReceipt?.userId != authenticatedUserId) _registrationReceipt = null;
        _lastAuthenticatedUserId = authenticatedUserId;

        final localOnly = store.conductorLocalOnly;
        final syncState = store.syncIndicator;
        final syncColor = switch (syncState) {
          ConductorSyncIndicator.synchronized => const Color(0xFF2DD4A3),
          ConductorSyncIndicator.pending => const Color(0xFFFFB547),
          ConductorSyncIndicator.syncing || ConductorSyncIndicator.checking => const Color(0xFF55A7FF),
          ConductorSyncIndicator.offline => kDanger,
          ConductorSyncIndicator.signedOut => appMutedColor(context),
        };
        final syncIcon = switch (syncState) {
          ConductorSyncIndicator.synchronized => Icons.cloud_done_outlined,
          ConductorSyncIndicator.pending => Icons.cloud_upload_outlined,
          ConductorSyncIndicator.offline => Icons.cloud_off_outlined,
          _ => Icons.cloud_sync_outlined,
        };
        final syncTooltip = switch (syncState) {
          ConductorSyncIndicator.synchronized => 'Datos sincronizados · Ver estado',
          ConductorSyncIndicator.pending => store.financialHistoryMismatch
              ? 'Historial local por conciliar · Ver estado'
              : 'Verificación o cambios pendientes · Ver estado',
          ConductorSyncIndicator.offline => 'Sin conexión · Ver estado',
          ConductorSyncIndicator.checking => 'Verificando conexión',
          ConductorSyncIndicator.syncing => 'Sincronizando',
          ConductorSyncIndicator.signedOut => 'Sin sesión de sincronización',
        };
        final useDesktopNavigation = MediaQuery.sizeOf(context).width >= 1100;
        final screens = [
          DashboardScreen(
            store: store,
            registrationReceipt: store.conductorAgencyAccessAllowed ? _registrationReceipt : null,
            onDismissRegistration: () => setState(() => _registrationReceipt = null),
            onResumeRegistration: () => _openMarketplaceRegistration(context, store, _registrationFinished),
          ),
          MarketplaceRecordsScreen(store: store),
          if (localOnly)
            ownFleetDriverBuildEnabled
                ? OwnFleetWorkEntry(store: store, visible: index == 2,
                    fallback: _AgencyAccessUnavailable(store: store))
                : _AgencyAccessUnavailable(store: store)
          else
            MarketplaceJobsScreen(
              store: store,
              key: ValueKey(authenticatedUserId),
              isVisible: index == 2,
            ),
          StatsScreen(store: store),
          const StoreScreen(),
          MarketplaceMoreScreen(store: store, onRegistrationFinished: _registrationFinished),
        ];
        return Scaffold(
          extendBody: true,
          appBar: AppBar(
            toolbarHeight: 44,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            flexibleSpace: ClipRRect(
              borderRadius: BorderRadius.zero,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.zero,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        appPrimaryColor(context).withValues(alpha: .13),
                        appSurfaceHighColor(context).withValues(alpha: .72),
                        appSecondaryColor(context).withValues(alpha: .08),
                      ],
                    ),
                    border: Border(
                      bottom: BorderSide(
                        color: appPrimaryColor(context).withValues(alpha: .22),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            titleSpacing: 12,
            title: _ExchangeRateHeader(store: store),
            actions: [
              IconButton(
                tooltip: syncTooltip,
                color: syncColor,
                disabledColor: syncColor,
                onPressed: () => _showSyncStatus(context),
                icon: syncState == ConductorSyncIndicator.syncing ||
                        syncState == ConductorSyncIndicator.checking
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: syncColor,
                        ),
                      )
                    : Icon(syncIcon),
              ),
            ],
          ),
          body: AppBackground(
            child: SafeArea(
              bottom: index != 2 || useDesktopNavigation,
              child: Row(
                children: [
                  if (useDesktopNavigation)
                    _DesktopNavigationRail(
                      selectedIndex: index,
                      onDestinationSelected: (value) {
                        _setMarketplaceJobsVisible(value == 2);
                        setState(() => index = value);
                        if (value == 0 || value == 3) {
                          unawaited(store.refreshFinancialHistory(ifStale: true));
                        }
                      },
                      profilePhotoUrl: _googleProfilePhotoUrl(store.user),
                    ),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: useDesktopNavigation ? 1120 : 980,
                        ),
                        child: Column(
                          children: [
                            if (store.isReadOnly)
                              _ReadOnlyLicenseBanner(store: store),
                            if (localOnly)
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                                child: Row(
                                  children: [
                                    const Icon(Icons.wifi_off_rounded, size: 15, color: kTertiary),
                                    const SizedBox(width: 6),
                                    Expanded(child: Text(
                                      store.conductorAppAccessState == ConductorAppAccessState.checking
                                        ? 'Verificando conexión · Control local disponible'
                                        : 'Modo sin conexión · ${store.pendingSyncCount} ${store.pendingSyncCount == 1 ? 'cambio pendiente' : 'cambios pendientes'}',
                                      style: TextStyle(fontSize: 11, color: appMutedColor(context)),
                                    )),
                                  ],
                                ),
                              ),
                            Expanded(
                              child: Stack(
                                children: [
                                  Offstage(
                                    offstage: index != 2,
                                    child: TickerMode(
                                      enabled: index == 2,
                                      child: screens[2],
                                    ),
                                  ),
                                  if (index != 2) screens[index],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          floatingActionButton: index == 0 && store.canWrite
              ? Semantics(
                  button: true,
                  label: tr('Agregar nuevo registro'),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          appPrimaryColor(context),
                          appSecondaryColor(context),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: appPrimaryColor(context).withValues(alpha: .3),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: FloatingActionButton(
                      tooltip: tr('Agregar nuevo'),
                      heroTag: 'home-new-record',
                      elevation: 0,
                      backgroundColor: Colors.transparent,
                      foregroundColor: kBg,
                      onPressed: () => setState(() => index = 1),
                      child: const Icon(Icons.add_rounded, size: 32),
                    ),
                  ),
                )
              : null,
          floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
          bottomNavigationBar: useDesktopNavigation
              ? null
              : _LiquidGlassNavigation(
                  selectedIndex: index,
                  onDestinationSelected: (value) {
                    _setMarketplaceJobsVisible(value == 2);
                    setState(() => index = value);
                    if (value == 0 || value == 3) {
                      unawaited(store.refreshFinancialHistory(ifStale: true));
                    }
                  },
                  profilePhotoUrl: _googleProfilePhotoUrl(store.user),
                ),
        );
      },
    );
  }
}

class _DesktopNavigationRail extends StatelessWidget {
  const _DesktopNavigationRail({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.profilePhotoUrl,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final String? profilePhotoUrl;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: NavigationRail(
          selectedIndex: selectedIndex,
          onDestinationSelected: onDestinationSelected,
          extended: MediaQuery.sizeOf(context).width >= 1380,
          groupAlignment: 0,
          backgroundColor: Theme.of(
            context,
          ).colorScheme.surface.withValues(alpha: .82),
          indicatorColor: appPrimaryColor(context).withValues(alpha: .18),
          selectedIconTheme: IconThemeData(color: appPrimaryColor(context)),
          selectedLabelTextStyle: TextStyle(
            color: appPrimaryColor(context),
            fontWeight: FontWeight.w800,
          ),
          destinations: [
            NavigationRailDestination(
              icon: const Icon(Icons.dashboard_outlined),
              selectedIcon: const Icon(Icons.dashboard),
              label: Text(tr('Inicio')),
            ),
            NavigationRailDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long_rounded),
              label: Text(tr('Registros')),
            ),
            NavigationRailDestination(
              icon: const Icon(Icons.work_outline_rounded),
              selectedIcon: const Icon(Icons.work_rounded),
              label: Text(tr('Trabajos')),
            ),
            NavigationRailDestination(
              icon: const Icon(Icons.insights_outlined),
              selectedIcon: const Icon(Icons.insights),
              label: Text(tr('Estads.')),
            ),
            NavigationRailDestination(
              icon: const Icon(Icons.storefront_outlined),
              selectedIcon: const Icon(Icons.storefront),
              label: Text(tr('Tienda')),
            ),
            NavigationRailDestination(
              icon: profilePhotoUrl == null
                  ? const Icon(Icons.account_circle_outlined)
                  : _UserNavigationAvatar(
                      photoUrl: profilePhotoUrl!,
                      selected: false,
                    ),
              selectedIcon: profilePhotoUrl == null
                  ? const Icon(Icons.account_circle)
                  : _UserNavigationAvatar(
                      photoUrl: profilePhotoUrl!,
                      selected: true,
                    ),
              label: Text(tr('Más')),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadOnlyLicenseBanner extends StatelessWidget {
  const _ReadOnlyLicenseBanner({required this.store});

  final RecordStore store;

  @override
  Widget build(BuildContext context) {
    final license = store.license;
    final expiry = license.expiresAt ?? license.trialEndsAt;
    final paymentAction = store.paymentWhatsAppAction();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kDanger.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kDanger.withValues(alpha: .55)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_outline_rounded, color: kDanger),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(
                    'Tu licencia no permite realizar cambios. Puedes consultar tus datos en modo solo lectura.',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${tr('Estado')}: ${license.statusLabel}'
                  '${expiry == null ? '' : ' · ${tr('Vencimiento')}: ${DateFormat('d MMM yyyy', activeLanguage).format(expiry.toLocal())}'}',
                  style: TextStyle(color: appMutedColor(context), fontSize: 12),
                ),
                if (license.requiresAdministrator && paymentAction != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      'Para renovar tu licencia o resolver cualquier problema, contáctanos por WhatsApp.',
                    ),
                    style: const TextStyle(
                      color: kDanger,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (paymentAction != null) ...[
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    onPressed: () => _launchWhatsApp(context, paymentAction),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: Text(paymentAction.buttonText),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JobsNavigationIcon extends StatefulWidget {
  const _JobsNavigationIcon({required this.selected});

  final bool selected;

  @override
  State<_JobsNavigationIcon> createState() => _JobsNavigationIconState();
}

class _JobsNavigationIconState extends State<_JobsNavigationIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _shouldAnimate =>
      _marketplaceDriverProfileNeedsSetup.value ||
      (!widget.selected &&
          (_marketplaceAvailableJobCount.value > 0 ||
              marketplaceJobPushPending.value) &&
          _marketplaceJobsNeedAttention.value &&
          !_marketplaceJobsVisible.value);

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );

    marketplaceJobPushPending.addListener(_handleAttentionChanged);
    _marketplaceAvailableJobCount.addListener(_handleAttentionChanged);
    _marketplaceJobsNeedAttention.addListener(_handleAttentionChanged);
    _marketplaceJobsVisible.addListener(_handleAttentionChanged);
    _marketplaceDriverProfileNeedsSetup.addListener(_handleAttentionChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncAnimation();
    });
  }

  @override
  void didUpdateWidget(covariant _JobsNavigationIcon oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncAnimation();
      });
    }
  }

  void _handleAttentionChanged() {
    if (!mounted) return;
    _syncAnimation();
    setState(() {});
  }

  void _syncAnimation() {
    if (_shouldAnimate) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
      }
      return;
    }

    if (_controller.isAnimating) {
      _controller.stop();
    }

    if (_controller.value != 0) {
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    marketplaceJobPushPending.removeListener(_handleAttentionChanged);
    _marketplaceAvailableJobCount.removeListener(_handleAttentionChanged);
    _marketplaceJobsNeedAttention.removeListener(_handleAttentionChanged);
    _marketplaceJobsVisible.removeListener(_handleAttentionChanged);
    _marketplaceDriverProfileNeedsSetup.removeListener(_handleAttentionChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final needsSetup = _marketplaceDriverProfileNeedsSetup.value;
    final hasAvailable = !needsSetup && _marketplaceAvailableJobCount.value > 0;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final pulse = _shouldAnimate ? _controller.value : 0.0;

        final baseColor = widget.selected
            ? appPrimaryColor(context)
            : IconTheme.of(context).color ?? appMutedColor(context);

        const attentionColor = Color(0xFFFFB547);

        return Transform.scale(
          scale: 1 + (pulse * .12),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _shouldAnimate
                      ? Color.lerp(
                          Colors.transparent,
                          attentionColor.withValues(alpha: .20),
                          pulse,
                        )
                      : Colors.transparent,
                  boxShadow: pulse == 0
                      ? const []
                      : [
                          BoxShadow(
                            color: attentionColor.withValues(
                              alpha: .38 * pulse,
                            ),
                            blurRadius: 16,
                            spreadRadius: 2.5,
                          ),
                        ],
                ),
                child: Icon(
                  widget.selected
                      ? Icons.work_rounded
                      : Icons.work_outline_rounded,
                  size: 30,
                  color: needsSetup
                      ? attentionColor
                      : Color.lerp(baseColor, attentionColor, pulse),
                ),
              ),
              if (hasAvailable ||
                  (!needsSetup && marketplaceJobPushPending.value))
                Positioned(
                  right: -4,
                  top: -5,
                  child: Container(
                    width: 19,
                    height: 19,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: attentionColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF081019),
                        width: 1.5,
                      ),
                      boxShadow: const [
                        BoxShadow(color: Color(0x66FFB547), blurRadius: 8),
                      ],
                    ),
                    child: Icon(
                      hasAvailable
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_none_rounded,
                      size: 11,
                      color: const Color(0xFF201500),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _LiquidGlassNavigation extends StatelessWidget {
  const _LiquidGlassNavigation({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.profilePhotoUrl,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final String? profilePhotoUrl;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 34,
              offset: Offset(0, 16),
            ),
            BoxShadow(
              color: Color(0x182DD4A3),
              blurRadius: 24,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: dark
                      ? Colors.white.withValues(alpha: .13)
                      : appOutlineColor(context),
                ),
                color: selectedIndex == 2 ? const Color(0xE6081019) : null,
                gradient: selectedIndex == 2
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: dark
                            ? [
                                Colors.white.withValues(alpha: .13),
                                const Color(0xD9142230),
                                const Color(0xE6081019),
                              ]
                            : [
                                Colors.white,
                                const Color(0xFFE8F0F8),
                                const Color(0xFFDDE8F4),
                              ],
                        stops: const [0, .42, 1],
                      ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 26,
                    right: 26,
                    child: Container(
                      height: 1,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            dark
                                ? Colors.white.withValues(alpha: .5)
                                : appOutlineColor(context),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  NavigationBar(
                    selectedIndex: selectedIndex,
                    onDestinationSelected: onDestinationSelected,
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.dashboard_outlined),
                        selectedIcon: const Icon(Icons.dashboard),
                        label: tr('Inicio'),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.receipt_long_outlined),
                        selectedIcon: const Icon(Icons.receipt_long_rounded),
                        label: tr('Registros'),
                      ),
                      NavigationDestination(
                        icon: const _JobsNavigationIcon(selected: false),
                        selectedIcon: const _JobsNavigationIcon(selected: true),
                        label: tr('Trabajos'),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.insights_outlined),
                        selectedIcon: const Icon(Icons.insights),
                        label: tr('Estads.'),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.storefront_outlined),
                        selectedIcon: const Icon(Icons.storefront),
                        label: tr('Tienda'),
                      ),
                      NavigationDestination(
                        icon: profilePhotoUrl == null
                            ? const Icon(Icons.account_circle_outlined)
                            : _UserNavigationAvatar(
                                photoUrl: profilePhotoUrl!,
                                selected: false,
                              ),
                        selectedIcon: profilePhotoUrl == null
                            ? const Icon(Icons.account_circle)
                            : _UserNavigationAvatar(
                                photoUrl: profilePhotoUrl!,
                                selected: true,
                              ),
                        label: tr('Más'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UserNavigationAvatar extends StatelessWidget {
  const _UserNavigationAvatar({required this.photoUrl, required this.selected, this.size = 27});

  final String photoUrl;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(selected ? 2 : 1),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? appPrimaryColor(context) : appMutedColor(context),
          width: selected ? 2 : 1,
        ),
      ),
      child: ClipOval(
        child: Image.network(
          photoUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              Icon(Icons.account_circle_outlined, size: size * .81),
        ),
      ),
    );
  }
}

class MarketplaceRegistrationStatusCard extends StatelessWidget {
  const MarketplaceRegistrationStatusCard({required this.receipt, this.onDismiss,
    this.onResume, super.key});

  final MarketplaceRegistrationReceipt receipt;
  final VoidCallback? onDismiss;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    final approved = receipt.outcome == MarketplaceRegistrationOutcome.approved;
    final pending = receipt.outcome == MarketplaceRegistrationOutcome.incomplete;
    final accent = approved ? const Color(0xFF58CFA1) : kTertiary;
    return _RegistrationBlock(
      accent: accent,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(approved ? Icons.verified_rounded : Icons.info_outline, color: accent),
          const SizedBox(width: 8),
          Expanded(child: Text(
            approved ? 'Inscripción aprobada' : pending
              ? 'Inscripción pendiente de completar' : 'Inscripción guardada · estado por confirmar',
            style: const TextStyle(fontWeight: FontWeight.w800),
          )),
          if (onDismiss != null)
            IconButton(tooltip: 'Cerrar aviso', onPressed: onDismiss, icon: const Icon(Icons.close, size: 18)),
        ]),
        Text(approved
          ? 'Tu perfil cumple los requisitos. Consulta Trabajos para comenzar.'
          : pending
            ? 'Revisa los requisitos pendientes para completar tu inscripción.'
            : 'Tus datos fueron guardados. Consulta el estado al recuperar la conexión.',
          style: const TextStyle(fontSize: 12)),
        for (final issue in receipt.issues)
          Padding(padding: const EdgeInsets.only(top: 4),
            child: Text('• $issue', style: const TextStyle(fontSize: 12))),
        if (!approved && onResume != null)
          TextButton.icon(onPressed: onResume, icon: const Icon(Icons.edit_outlined),
            label: const Text('Revisar inscripción')),
      ]),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({required this.store, this.registrationReceipt,
    this.onDismissRegistration, this.onResumeRegistration, super.key});

  final RecordStore store;
  final MarketplaceRegistrationReceipt? registrationReceipt;
  final VoidCallback? onDismissRegistration;
  final VoidCallback? onResumeRegistration;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  DateTime selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  MarketplaceWallet? _wallet;
  MarketplaceWelcomeCredit? _welcomeCredit;
  int _walletRequestRevision = 0;
  bool _walletLoading = true;
  String? _walletUserId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadWallet());
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if ((widget.store.conductorAgencyAccessAllowed ? widget.store.user?.id : null) != _walletUserId ||
        widget.registrationReceipt != oldWidget.registrationReceipt) {
      unawaited(_loadWallet());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_loadWallet());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadWallet() async {
    final revision = ++_walletRequestRevision;
    final userId = widget.store.conductorAgencyAccessAllowed ? widget.store.user?.id : null;
    _walletUserId = userId;

    if (userId == null) {
      if (!mounted) return;

      setState(() {
        _wallet = null;
        _welcomeCredit = null;
        _walletLoading = false;
      });
      return;
    }

    if (mounted) {
      setState(() {
        _walletLoading = true;
        _welcomeCredit = null;
      });
    }

    try {
      final service = MarketplaceService(Supabase.instance.client);
      final wallet = await service.wallet().timeout(const Duration(seconds: 10));

      if (!mounted || revision != _walletRequestRevision ||
          !widget.store.conductorAgencyAccessAllowed || widget.store.user?.id != userId) {
        return;
      }

      setState(() {
        _wallet = wallet;
        _walletLoading = false;
      });
      if (wallet.initialDepositConfirmed) return;
      // This is a one-shot read on entering/resuming Home, never a timer.
      // Failure is isolated from the regular wallet and hides the offer.
      try {
        final credit = await service.welcomeCredit().timeout(const Duration(seconds: 10));
        if (!mounted || revision != _walletRequestRevision ||
            !widget.store.conductorAgencyAccessAllowed || widget.store.user?.id != userId) {
        return;
      }
        setState(() => _welcomeCredit = credit);
      } catch (_) {
        // An unavailable eligibility response is not permission to advertise credit.
      }
    } catch (_) {
      if (!mounted || revision != _walletRequestRevision || !widget.store.conductorAgencyAccessAllowed || widget.store.user?.id != userId) {
        return;
      }

      setState(() {
        _wallet = null;
        _welcomeCredit = null;
        _walletLoading = false;
      });
    }
  }

  MetricCard _dashboardWalletCard(BuildContext context) {
    final wallet = widget.store.conductorAgencyAccessAllowed ? _wallet : null;

    final reliableBreakdown = wallet != null &&
        wallet.realAvailableBalance != null &&
        wallet.promotionalAvailableBalance != null &&
        ((wallet.realAvailableBalance! + wallet.promotionalAvailableBalance!) -
                    wallet.availableBalance)
                .abs() <=
            0.01;

    String walletAmount(double value, String currency) {
      final formatted = _marketplaceMoneyLabel(value, currency);
      return formatted.substring(0, formatted.length - currency.length - 1);
    }

    final mainValue = wallet == null
        ? (widget.store.conductorLocalOnly ? 'Sin conexión' : _walletLoading ? 'Cargando...' : '—')
        : walletAmount(wallet.availableBalance, wallet.currency);

    String breakdownValue(double? value) {
      if (_walletLoading) return '—';

      if (!reliableBreakdown || value == null) {
        return '—';
      }

      return walletAmount(value, wallet.currency);
    }

    Widget detailRow(String label, String value) {
      return Row(
        children: [
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: appMutedColor(context), fontSize: 10,
                fontWeight: FontWeight.w700, height: 1.2)),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Tooltip(
              message: value == '—' ? 'Desglose no disponible' : value,
              child: FittedBox(
                alignment: Alignment.centerRight,
                fit: BoxFit.scaleDown,
                child: Text(value, maxLines: 1,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
                    height: 1.2)),
              ),
            ),
          ),
        ],
      );
    }

    return MetricCard(
      label: wallet != null && wallet.currency != activeCurrency
          ? 'Saldo disponible (${wallet.currency})'
          : 'Saldo disponible',
      value: mainValue,
      currency: wallet?.currency,
      icon: Icons.account_balance_wallet_outlined,
      color: kTertiary,
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          detailRow('Recargado', breakdownValue(wallet?.realAvailableBalance)),
          const SizedBox(height: 1),
          detailRow('Referido', breakdownValue(wallet?.promotionalAvailableBalance)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.store.financialMetrics;
    final maintenance = MaintenanceSnapshot.from(
      records: metrics.maintenanceRecords,
      intervalKm: widget.store.maintenanceIntervalKm,
      currentOdometer: metrics.latestOdometer,
    );
    final comparison = metrics.comparisonFor(selectedMonth);

    return RefreshIndicator(
      onRefresh: _loadWallet,
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 16, 16,
          100 + MediaQuery.paddingOf(context).bottom),
      children: [
        // Routine sync details live in the cloud status sheet. Keep actual
        // financial discrepancies visible in the dashboard.
        if (widget.store.financialHistoryMismatch)
          const _FinancialHistoryNotice(message: 'Historial local por conciliar'),
        StreamBuilder<AuthState>(
          stream: Supabase.instance.client.auth.onAuthStateChange,
          builder: (context, _) => ValueListenableBuilder<_MarketplaceDriverReminderState?>(
            valueListenable: _marketplaceDriverProfileReminder,
            builder: (context, state, _) {
              final currentUser = Supabase.instance.client.auth.currentUser;
              if (state == null || state.ownerId != widget.store.user?.id ||
                  !marketplaceDriverProfileReminderEnabled(
                    reminderOwnerId: state.ownerId,
                    sessionUserId: currentUser?.id,
                  ) ||
                  !widget.store.conductorAgencyAccessAllowed ||
                  widget.onResumeRegistration == null) {
                return const SizedBox.shrink();
              }
              return MarketplaceDriverProfileReminderCard(
                reminder: state.reminder,
                onPressed: widget.onResumeRegistration!,
              );
            },
          ),
        ),
        if (_driverCommunityPlatformEnabled)
          _MarketplaceDriverCommunity(store: widget.store, welcome: true),
        if (widget.registrationReceipt != null) ...[
          MarketplaceRegistrationStatusCard(
            receipt: widget.registrationReceipt!,
            onDismiss: widget.onDismissRegistration,
            onResume: widget.onResumeRegistration,
          ),
          const SizedBox(height: 10),
        ],
        MetricHero(
          label: tr('Ingreso de hoy'),
          value: numFmt(metrics.todayEarnings),
                  currency: activeCurrency,
          sublabel:
              '${tr('Mes actual')}: ${numFmt(metrics.currentCycleEarnings)} $activeCurrency',
          icon: Icons.payments_outlined,
          trailing: AppLogoMark(
            identity: widget.store.projectIdentity,
            size: 90,
            transparent: true,
          ),
        ),
        if (widget.store.conductorAgencyAccessAllowed &&
            _walletUserId == widget.store.user?.id &&
            _welcomeCredit != null) ...[
          const SizedBox(height: 10),
          DashboardWelcomeCreditCard(credit: _welcomeCredit!,
            onRegister: widget.onResumeRegistration),
        ],
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, constraints) => StatisticsMetricGrid(
          columns: constraints.maxWidth >= 700 ? 3 : 2,
          keyPrefix: 'home-card',
          cards: [
            _dashboardWalletCard(context),
            MetricCard(
              label: tr('Distancia del mes'),
              value: numFmt(metrics.currentCycleDistance),
              currency: 'km',
              icon: Icons.route_outlined,
              color: const Color(0xFF72A7FF),
            ),
            MetricCard(
              label: tr('Ingresos históricos'),
              value: numFmt(metrics.totalEarnings),
              currency: activeCurrency,
              icon: Icons.payments_outlined,
              color: const Color(0xFF56D2A1),
            ),
            MetricCard(
              label: tr('Eficiencia'),
              value: numFmt(metrics.efficiency),
              note: '$activeCurrency/km',
              icon: Icons.bolt_outlined,
              color: const Color(0xFF55C9EF),
            ),
            MetricCard(
              label: tr('Gastos del mes'),
              value: numFmt(metrics.currentCycleExpenses),
              currency: activeCurrency,
              icon: Icons.receipt_long_outlined,
              color: kDanger,
            ),
            MetricCard(
              label: tr('Ganancia neta del mes'),
              value: numFmt(metrics.currentCycleNet),
              currency: activeCurrency,
              icon: Icons.account_balance_outlined,
              color: metrics.currentCycleNet >= 0
                  ? appPrimaryColor(context)
                  : kDanger,
            ),
          ],
        )),
        const SizedBox(height: 14),
        MonthlyComparisonGauge(
          visualStyle: true,
          comparison: comparison,
          onPreviousMonth: () => setState(
            () => selectedMonth = DateTime(
              selectedMonth.year,
              selectedMonth.month - 1,
            ),
          ),
          onNextMonth: () => setState(
            () => selectedMonth = DateTime(
              selectedMonth.year,
              selectedMonth.month + 1,
            ),
          ),
          canGoNext: selectedMonth.isBefore(
            DateTime(DateTime.now().year, DateTime.now().month),
          ),
        ),
        const SizedBox(height: 14),
        MaintenanceDashboardCard(snapshot: maintenance, visualStyle: true),
        const SizedBox(height: 20),
        SectionTitle(title: tr('Hitos y mensajes')),
        DriverSystemMessages(
          metrics: metrics,
          maintenance: maintenance,
          comparison: comparison,
        ),
      ],
    ));
  }
}

/// Informational offer, separate from actual earnings and withdrawable funds.
class MarketplaceDriverProfileReminderCard extends StatelessWidget {
  const MarketplaceDriverProfileReminderCard({
    super.key,
    required this.reminder,
    required this.onPressed,
  });

  final MarketplaceDriverProfileReminder reminder;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? Colors.amber.shade300 : Colors.amber.shade800;
    final iconColor = dark ? Colors.amber.shade200 : Colors.amber.shade900;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        accent: accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: dark ? .20 : .18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: reminder == MarketplaceDriverProfileReminder.whatsApp
                        ? FaIcon(FontAwesomeIcons.whatsapp, size: 20, color: iconColor)
                        : Icon(reminder.icon, size: 20, color: iconColor),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    reminder.title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(reminder.body),
            TextButton.icon(
              key: const ValueKey('home-driver-profile-reminder'),
              onPressed: onPressed,
              icon: Icon(reminder.icon),
              label: Text(reminder.action),
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardWelcomeCreditCard extends StatelessWidget {
  const DashboardWelcomeCreditCard({required this.credit, this.onRegister, super.key});
  final MarketplaceWelcomeCredit credit;
  final VoidCallback? onRegister;

  void _openDetails(BuildContext context) {
    if (!credit.isAvailable && onRegister != null) {
      onRegister!();
      return;
    }
    showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: const Text('Crédito de bienvenida'),
      content: Text(credit.isAvailable
        ? 'Crédito para cubrir la comisión de tu primera carrera. No es saldo retirable.'
        : 'Oferta sujeta a aprobación de la inscripción y elegibilidad. El crédito todavía no está activo.'),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(),
        child: const Text('Entendido'))],
    ));
  }

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF19E3AC);
    const ink = Color(0xFFF0FFF8);
    const subtle = Color(0xFFB9E4D3);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        key: const ValueKey('dashboard-welcome-credit'),
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF054F3D), Color(0xFF062A26)],
          ),
          border: Border.all(color: accent, width: 1.3),
          boxShadow: [BoxShadow(color: accent.withValues(alpha: .26),
            blurRadius: 13, spreadRadius: 1)],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            const SizedBox(width: 70, height: 64,
              child: CustomPaint(painter: _WelcomeGiftPainter())),
            const SizedBox(width: 5),
            Container(width: 1, height: 57, color: accent.withValues(alpha: .65)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Crédito de bienvenida', style: TextStyle(
                color: ink, fontSize: 16, fontWeight: FontWeight.w800, height: 1.1)),
              const Text('Tu primera carrera a crédito', style: TextStyle(
                color: subtle, fontSize: 12, height: 1.2)),
              const SizedBox(height: 3),
              LayoutBuilder(builder: (context, constraints) {
                final compact = constraints.maxWidth < 240 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.2;
                final amount = Text(_marketplaceMoneyLabel(credit.limitCup, 'CUP'),
                  style: const TextStyle(color: accent, fontSize: 28, height: 1.05,
                    fontWeight: FontWeight.w900));
                final badge = Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [
                      Color(0xFF087C5B), Color(0xFF0A624C)]),
                    border: Border.all(color: accent, width: 1),
                    borderRadius: BorderRadius.circular(20)),
                  child: const Text('✓ Disponible', style: TextStyle(
                    color: ink, fontSize: 11, fontWeight: FontWeight.w800)));
                if (compact) {
                  return Wrap(crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8, runSpacing: 4, children: [amount, badge]);
                }
                return Row(children: [Expanded(child: amount), badge]);
              }),
            ])),
          ]),
          const SizedBox(height: 7),
          Material(
            color: const Color(0xFF0A624C),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              key: const ValueKey('welcome-credit-register'),
              borderRadius: BorderRadius.circular(18),
              onTap: () => _openDetails(context),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: subtle),
                  SizedBox(width: 7),
                  Expanded(child: Text('¡Comienza a trabajar sin recargar!',
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 13))),
                  SizedBox(width: 4),
                  Icon(Icons.arrow_forward_rounded, size: 18, color: ink),
                ]),
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// Vector artwork: green gift with golden ribbon, matching the approved card.
class _WelcomeGiftPainter extends CustomPainter {
  const _WelcomeGiftPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 70, size.height / 64);
    final paint = Paint()..isAntiAlias = true;
    void poly(List<Offset> points, List<Color> colors) {
      final path = ui.Path()..addPolygon(points, true);
      paint.shader = LinearGradient(colors: colors).createShader(path.getBounds());
      canvas.drawPath(path, paint);
      paint.shader = null;
    }
    const gold = Color(0xFFFFCF21);
    const lightGold = Color(0xFFFFED60);
    const deepGold = Color(0xFFE1A600);
    // A single shared perspective for the body, lid and continuous ribbons.
    // Front face is nearly horizontal; the right face recedes to the back.
    poly(const [Offset(12, 29), Offset(43, 33), Offset(43, 59), Offset(12, 55)],
      const [Color(0xFF25CA83), Color(0xFF079C60)]);
    poly(const [Offset(43, 33), Offset(59, 27), Offset(59, 52), Offset(43, 59)],
      const [Color(0xFF079B61), Color(0xFF08633F)]);
    // Front and side ribbons follow the corresponding face all the way down.
    poly(const [Offset(22, 30.3), Offset(30, 31.3), Offset(30, 57.3), Offset(22, 56.3)],
      const [lightGold, gold]);
    poly(const [Offset(48, 31.1), Offset(54, 28.9), Offset(54, 54.2), Offset(48, 56.8)],
      const [gold, deepGold]);
    // Lid overlaps the body by a consistent amount on both faces.
    poly(const [Offset(9, 23), Offset(42, 27), Offset(62, 19), Offset(29, 15)],
      const [Color(0xFF9AEAA5), Color(0xFF36CE80)]);
    poly(const [Offset(9, 23), Offset(42, 27), Offset(42, 35), Offset(9, 31)],
      const [Color(0xFF85E9A2), Color(0xFF20C779)]);
    poly(const [Offset(42, 27), Offset(62, 19), Offset(62, 27), Offset(42, 35)],
      const [Color(0xFF21C67B), Color(0xFF07945C)]);
    // Cross on the top uses the exact endpoints of the face ribbons.
    poly(const [Offset(22, 24.6), Offset(30, 25.5), Offset(50, 17.5), Offset(42, 16.6)],
      const [lightGold, gold]);
    poly(const [Offset(16, 20.2), Offset(22, 17.8), Offset(54, 21.4), Offset(48, 23.8)],
      const [lightGold, gold]);
    poly(const [Offset(22, 24.6), Offset(30, 25.5), Offset(30, 33.5), Offset(22, 32.6)],
      const [lightGold, gold]);
    poly(const [Offset(48, 24.6), Offset(54, 22.2), Offset(54, 30.2), Offset(48, 32.6)],
      const [gold, deepGold]);
    paint..color = gold..style = PaintingStyle.stroke..strokeWidth = 4.3
      ..strokeCap = StrokeCap.round;
    final bow = ui.Path()..moveTo(35, 20)
      ..cubicTo(18, 23, 12, 13, 20, 10)
      ..cubicTo(26, 5, 32, 13, 35, 20)
      ..cubicTo(39, 7, 47, 1, 53, 7)
      ..cubicTo(60, 15, 47, 21, 35, 20);
    canvas.drawPath(bow, paint);
    paint..style = PaintingStyle.fill..color = lightGold;
    canvas.drawOval(const Rect.fromLTWH(31, 17, 8, 6), paint);
    paint..style = PaintingStyle.stroke..color = gold..strokeWidth = 2.1;
    for (final pair in const [
      [Offset(7, 12), Offset(11, 16)],
      [Offset(3, 19), Offset(9, 20)],
      [Offset(2, 26), Offset(7, 26)],
      [Offset(59, 5), Offset(61, 0)],
      [Offset(62, 10), Offset(67, 6)],
      [Offset(63, 16), Offset(69, 15)],
    ]) {
      canvas.drawLine(pair[0], pair[1], paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WelcomeGiftPainter oldDelegate) => false;
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    required this.store,
    super.key,
    this.record,
    this.onSaved,
  });

  final RecordStore store;
  final DailyRecord? record;
  final VoidCallback? onSaved;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

enum _NewRecordType { earnings, expense, maintenance }

class _RegisterScreenState extends State<RegisterScreen> {
  late DateTime date;
  late final TextEditingController earnings;
  late final TextEditingController expense;
  late final TextEditingController expenseCategory;
  late final TextEditingController odometer;
  late final TextEditingController battery;
  late final TextEditingController note;
  _NewRecordType recordType = _NewRecordType.earnings;

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    date = record?.date ?? DateTime.now();
    earnings = TextEditingController(
      text: record == null ? '' : trimNum(record.earnings),
    );
    expense = TextEditingController(
      text: record == null ? '' : trimNum(record.expense),
    );
    expenseCategory = TextEditingController(
      text: record?.expenseCategory ?? '',
    );
    odometer = TextEditingController(
      text: record == null ? '' : trimNum(record.odometer),
    );
    battery = TextEditingController(
      text: record?.batteryVoltage == null
          ? ''
          : trimNum(record!.batteryVoltage!),
    );
    note = TextEditingController(text: record?.note ?? '');
    if ((record?.expense ?? 0) > 0) recordType = _NewRecordType.expense;
  }

  @override
  void dispose() {
    earnings.dispose();
    expense.dispose();
    expenseCategory.dispose();
    odometer.dispose();
    battery.dispose();
    note.dispose();
    super.dispose();
  }

  Color _recordAccent(BuildContext context, _NewRecordType type) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (type) {
      _NewRecordType.earnings =>
        dark ? const Color(0xFF56D2A1) : const Color(0xFF187653),
      _NewRecordType.expense =>
        dark ? kDanger : const Color(0xFFAC3152),
      _NewRecordType.maintenance =>
        dark ? const Color(0xFF55C9EF) : const Color(0xFF176C91),
    };
  }

  TextStyle _entryTextStyle(BuildContext context) => TextStyle(
    color: Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFF7FAFF) : const Color(0xFF152638),
    fontSize: 17,
    fontWeight: FontWeight.w600,
  );

  InputDecoration _fieldDecoration(BuildContext context, String label,
      IconData icon, Color color, {String? suffix}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final labelColor = dark ? const Color(0xFFDCE8F4) : const Color(0xFF31475E);
    final edge = dark ? const Color(0xFF8296AA) : const Color(0xFF657B91);
    return InputDecoration(
      labelText: tr(label),
      labelStyle: TextStyle(color: labelColor, fontSize: 16,
        fontWeight: FontWeight.w600),
      floatingLabelStyle: TextStyle(color: labelColor,
        fontSize: 16, fontWeight: FontWeight.w700),
      suffixText: suffix,
      suffixStyle: TextStyle(color: labelColor, fontSize: 15,
        fontWeight: FontWeight.w700),
      prefixIcon: Padding(
        padding: const EdgeInsets.all(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: SizedBox(width: 34, height: 34,
            child: Icon(icon, size: 21, color: color)),
        ),
      ),
      filled: true,
      fillColor: dark ? const Color(0xFF26394D) : const Color(0xFFFFFFFF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: edge, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: 2),
      ),
    );
  }

  Widget _typeSelector(BuildContext context) {
    final choices = [
      (_NewRecordType.earnings, Icons.payments_outlined, tr('Ingreso')),
      (_NewRecordType.expense, Icons.receipt_long_outlined, tr('Gasto')),
      (_NewRecordType.maintenance, Icons.build_outlined, tr('Mant.')),
    ];
    return GlassCard(
      padding: const EdgeInsets.all(7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final choice in choices)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Semantics(
                  selected: recordType == choice.$1,
                  child: TextButton(
                    key: ValueKey('record-type-${choice.$1.name}'),
                    style: TextButton.styleFrom(
                      foregroundColor: recordType == choice.$1
                          ? _recordAccent(context, choice.$1)
                          : appTextColor(context),
                      backgroundColor: _recordAccent(context, choice.$1)
                          .withValues(alpha: recordType == choice.$1 ? .17 : .035),
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
                      minimumSize: const Size(0, 64),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: _recordAccent(context, choice.$1)
                              .withValues(alpha: recordType == choice.$1 ? .65 : .14),
                        ),
                      ),
                    ),
                    onPressed: () => setState(() => recordType = choice.$1),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(choice.$2, color: _recordAccent(context, choice.$1), size: 25),
                        const SizedBox(height: 5),
                        Text(choice.$3, textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.record != null;
    final editingExpense = editing && widget.record!.expense > 0;
    final accent = _recordAccent(context, recordType);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = dark ? const Color(0xFF10251F) : Colors.white;
    final blue = _recordAccent(context, _NewRecordType.maintenance);
    final maintenanceSelected = !editing && recordType == _NewRecordType.maintenance;
    final buttonStyle = FilledButton.styleFrom(
      backgroundColor: accent,
      foregroundColor: foreground,
      minimumSize: const Size.fromHeight(52),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      elevation: 2,
      shadowColor: accent.withValues(alpha: .35),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    );
    return LayoutBuilder(builder: (context, constraints) {
      final horizontal = constraints.maxWidth > 600
          ? (constraints.maxWidth - 560) / 2
          : 14.0;
      return ListView(
        padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal,
          24 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (editing) SectionTitle(title: tr('Editar registro')),
          if (!editing) ...[
            _typeSelector(context),
            const SizedBox(height: 12),
          ],
          if (maintenanceSelected)
            GlassCard(
              accent: accent,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(Icons.build_circle_outlined, size: 34, color: accent),
                    const SizedBox(width: 10),
                    Expanded(child: Text(tr('Registrar mantenimiento'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                  ]),
                  const SizedBox(height: 10),
                  Text(tr('Guarda kilometraje, trabajo realizado, fecha, hora y costo.'),
                    style: TextStyle(color: appMutedColor(context))),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: buttonStyle,
                    onPressed: widget.store.canWrite
                        ? () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(
                                    title: Text(tr('Nuevo mantenimiento')),
                                  ),
                                  body: MaintenanceFormScreen(
                                    store: widget.store,
                                    onSaved: widget.onSaved,
                                  ),
                                ),
                              ),
                            )
                        : null,
                    icon: const Icon(Icons.add_task_outlined),
                    label: Text(tr('Completar mantenimiento')),
                  ),
                ],
              ),
            )
          else ...[
            GlassCard(
              padding: EdgeInsets.zero,
              child: TextButton(
                onPressed: pickDate,
                style: TextButton.styleFrom(
                  foregroundColor: appTextColor(context),
                  padding: const EdgeInsets.all(12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                ),
                child: Row(children: [
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.calendar_month_outlined, color: accent, size: 23),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Label(tr('Fecha')),
                      const SizedBox(height: 3),
                      Text(DateFormat('EEEE d MMMM yyyy', activeLanguage).format(date),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    ],
                  )),
                  Icon(Icons.chevron_right_rounded, color: appMutedColor(context)),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              accent: accent,
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if ((editing && !editingExpense) ||
                      recordType == _NewRecordType.earnings) ...[
                    TextField(
                      controller: earnings,
                      style: _entryTextStyle(context),
                      cursorColor: dark ? const Color(0xFFF7FAFF) : const Color(0xFF152638),
                      keyboardType: TextInputType.number,
                      decoration: _fieldDecoration(context, 'Ingreso del día',
                        Icons.payments_outlined, accent, suffix: activeCurrency),
                    ),
                    const SizedBox(height: 11),
                    TextField(
                      controller: odometer,
                      style: _entryTextStyle(context),
                      cursorColor: dark ? const Color(0xFFF7FAFF) : const Color(0xFF152638),
                      keyboardType: TextInputType.number,
                      decoration: _fieldDecoration(context, 'Odómetro final (km, opcional)',
                        Icons.speed, blue),
                    ),
                  ],
                  if (editingExpense ||
                      (!editing && recordType == _NewRecordType.expense)) ...[
                    TextField(
                      controller: expense,
                      style: _entryTextStyle(context),
                      cursorColor: dark ? const Color(0xFFF7FAFF) : const Color(0xFF152638),
                      keyboardType: TextInputType.number,
                      decoration: _fieldDecoration(context, 'Importe del gasto',
                        Icons.receipt_long_outlined, accent, suffix: activeCurrency),
                    ),
                    const SizedBox(height: 11),
                    TextField(
                      controller: expenseCategory,
                      style: _entryTextStyle(context),
                      cursorColor: dark ? const Color(0xFFF7FAFF) : const Color(0xFF152638),
                      decoration: _fieldDecoration(context, 'Categoría del gasto',
                        Icons.sell_outlined, accent),
                    ),
                  ],
                  if ((editing && !editingExpense) ||
                      recordType == _NewRecordType.earnings) ...[
                    const SizedBox(height: 11),
                    TextField(
                      controller: battery,
                      style: _entryTextStyle(context),
                      cursorColor: dark ? const Color(0xFFF7FAFF) : const Color(0xFF152638),
                      keyboardType: TextInputType.number,
                      decoration: _fieldDecoration(context, 'Voltaje de batería',
                        Icons.battery_charging_full_outlined, blue, suffix: 'V'),
                    ),
                  ],
                  const SizedBox(height: 11),
                  TextField(
                    controller: note,
                      style: _entryTextStyle(context),
                      cursorColor: dark ? const Color(0xFFF7FAFF) : const Color(0xFF152638),
                    minLines: 2,
                    maxLines: 4,
                    decoration: _fieldDecoration(context, 'Nota opcional',
                      Icons.notes_outlined, appMutedColor(context)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: buttonStyle,
              onPressed: widget.store.canWrite ? save : null,
              key: const ValueKey('register-save'),
              icon: const Icon(Icons.check_circle_outline_rounded, size: 25),
              label: Text(editing
                  ? tr('Guardar cambios')
                  : recordType == _NewRecordType.expense
                      ? tr('Guardar gasto')
                      : tr('Guardar ingreso'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ],
        ],
      );
    });
  }

  Future<void> pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (!mounted) return;
    if (picked != null) setState(() => date = picked);
  }

  Future<void> save() async {
    final isExpense = (editingRecord && widget.record!.expense > 0) ||
        (!editingRecord && recordType == _NewRecordType.expense);
    final earned = isExpense ? 0.0 : _parseOptionalNumber(earnings.text) ?? 0.0;
    final spent = isExpense ? _parseOptionalNumber(expense.text) ?? 0.0 : 0.0;
    final odo = isExpense ? 0.0 : _parseOptionalNumber(odometer.text) ?? 0.0;
    final batteryVoltage = _parseOptionalNumber(battery.text);
    if (earned < 0 || spent < 0 || odo < 0) {
      toast(context, tr('Ingreso, gasto y odometro no pueden ser negativos'));
      return;
    }
    if (earned == 0 &&
        spent == 0 &&
        odo == 0 &&
        batteryVoltage == null &&
        note.text.trim().isEmpty) {
      toast(context, tr('Agrega ingreso, gasto, odometro, carga o una nota'));
      return;
    }
    if (batteryVoltage != null && batteryVoltage < 0) {
      toast(context, tr('El voltaje no puede ser negativo'));
      return;
    }
    final base = widget.record;
    final saved = await _runLicensedWrite(
      context,
      () => widget.store.save(
        base == null
            ? DailyRecord(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                date: date,
                earnings: earned,
                odometer: odo,
                expense: spent,
                expenseCategory: expenseCategory.text.trim(),
                batteryVoltage: batteryVoltage,
                note: note.text.trim(),
              )
            : DailyRecord(
                id: base.id,
                date: date,
                earnings: earned,
                odometer: odo,
                expense: spent,
                expenseCategory: expenseCategory.text.trim(),
                batteryVoltage: batteryVoltage,
                note: note.text.trim(),
                createdAt: base.createdAt,
                deviceId: base.deviceId,
                schemaVersion: base.schemaVersion,
              ),
      ),
    );
    if (!saved) return;
    if (!mounted) return;
    toast(context, tr('Registro guardado'));
    if (base != null) {
      Navigator.pop(context);
    } else {
      widget.onSaved?.call();
    }
  }

  bool get editingRecord => widget.record != null;
}

enum _HistoryFilter { earnings, expense, marketplace, maintenance }

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({required this.store, super.key});

  final RecordStore store;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final search = TextEditingController();
  final Set<String> _maintenanceBusy = <String>{};
  _HistoryFilter filter = _HistoryFilter.earnings;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final term = search.text.trim().toLowerCase();
    final records = widget.store.records.where((record) {
      final matchesType = (filter == _HistoryFilter.earnings &&
              record.expense <= 0 &&
              !record.isMarketplaceJobIncome) ||
          (filter == _HistoryFilter.expense && record.expense > 0) ||
          (filter == _HistoryFilter.marketplace &&
              record.isMarketplaceJobIncome);
      final haystack = '${record.note} ${numFmt(record.odometer)} '
              '${DateFormat('d MMM yyyy', activeLanguage).format(record.date)}'
          .toLowerCase();
      return matchesType && (term.isEmpty || haystack.contains(term));
    }).toList();
    final showMaintenance = filter == _HistoryFilter.expense ||
        filter == _HistoryFilter.maintenance;
    final maintenances = showMaintenance
        ? widget.store.maintenanceRecords.where((record) {
            final haystack = '${record.type} ${record.description} '
                    '${record.notes} ${numFmt(record.odometer)}'
                .toLowerCase();
            return term.isEmpty || haystack.contains(term);
          }).toList()
        : <MaintenanceRecord>[];
    final filterOptions = [
      (_HistoryFilter.earnings, Icons.payments_outlined, tr('Ingreso'), 'income'),
      (_HistoryFilter.expense, Icons.receipt_long_outlined, tr('Gasto'), 'expense'),
      (_HistoryFilter.marketplace, Icons.route_outlined, tr('Trabajo'), 'work'),
      (_HistoryFilter.maintenance, Icons.build_outlined, tr('Mant.'), 'maintenance'),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final horizontal = constraints.maxWidth > 600
          ? (constraints.maxWidth - 560) / 2
          : 14.0;
      return ListView(
      padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal,
        24 + MediaQuery.paddingOf(context).bottom),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(7),
          child: LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth < 280 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 2 : 4;
            const spacing = 6.0;
            final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final option in filterOptions)
                  SizedBox(
                    width: width,
                    child: Semantics(
                      selected: filter == option.$1,
                      child: TextButton(
                        key: ValueKey('history-filter-${option.$1.name}'),
                        onPressed: () => setState(() => filter = option.$1),
                        style: TextButton.styleFrom(
                          foregroundColor: filter == option.$1
                              ? _historyAccent(context, option.$4) : appTextColor(context),
                          backgroundColor: _historyAccent(context, option.$4)
                              .withValues(alpha: filter == option.$1 ? .18 : .035),
                          minimumSize: const Size(0, 60),
                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: _historyAccent(context, option.$4)
                                .withValues(alpha: filter == option.$1 ? .6 : .15)),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(option.$2, size: 24, color: _historyAccent(context, option.$4)),
                            const SizedBox(height: 4),
                            Text(option.$3, textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: tr('Buscar por fecha, nota o km'),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: search.text.isEmpty ? null : IconButton(
              tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
              onPressed: () => setState(search.clear),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (records.isEmpty && maintenances.isEmpty)
          EmptyState(tr('Cuando guardes registros, apareceran aqui.'))
        else ...[
          ...records.map(
            (record) => Dismissible(
              key: ValueKey(record.id),
              direction: widget.store.canWrite && !record.isMarketplaceJobIncome
                  ? DismissDirection.endToStart
                  : DismissDirection.none,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                color: kDanger.withValues(alpha: .25),
                child: const Icon(Icons.delete_outline, color: kDanger),
              ),
              confirmDismiss: (_) => confirmDelete(context),
              onDismissed: (_) => unawaited(
                _runLicensedWrite(
                  context,
                  () => widget.store.delete(record.id),
                ),
              ),
              child: RecordTile(
                record: record,
                onTap: widget.store.canWrite && !record.isMarketplaceJobIncome
                    ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              appBar:
                                  AppBar(title: Text(tr('Editar registro'))),
                              body: RegisterScreen(
                                store: widget.store,
                                record: record,
                              ),
                            ),
                          ),
                        )
                    : null,
              ),
            ),
          ),
          ...maintenances.map(
            (record) => GlassCard(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              accent: _historyAccent(context, 'maintenance'),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(
                  Icons.build_outlined,
                  color: _historyAccent(context, 'maintenance'),
                ),
                title: Text(record.type),
                subtitle: Text(
                  '${DateFormat('d MMM yyyy, HH:mm', activeLanguage).format(record.dateTime)} · ${numFmt(record.odometer)} km · ${money(record.cost ?? 0)}\n${record.description}',
                ),
                isThreeLine: true,
                trailing: widget.store.canWrite
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Eliminar mantenimiento',
                            icon: const Icon(
                              Icons.delete_outline,
                              color: kDanger,
                            ),
                            onPressed: _maintenanceBusy.contains(record.id)
                                ? null
                                : () => _deleteMaintenance(record),
                          ),
                          const Icon(Icons.edit_outlined),
                        ],
                      )
                    : Icon(Icons.lock_outline, color: appMutedColor(context)),
                onTap: widget.store.canWrite
                    ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              appBar: AppBar(
                                title: Text(tr('Editar mantenimiento')),
                              ),
                              body: MaintenanceFormScreen(
                                store: widget.store,
                                record: record,
                              ),
                            ),
                          ),
                        )
                    : null,
              ),
            ),
          ),
        ],
      ],
      );
    });
  }

  Future<void> _deleteMaintenance(MaintenanceRecord record) async {
    if (!widget.store.canWrite || _maintenanceBusy.contains(record.id)) {
      return;
    }

    setState(() {
      _maintenanceBusy.add(record.id);
    });

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Eliminar mantenimiento'),
          content: Text(
            '¿Eliminar "${record.type}" del '
            '${DateFormat('dd/MM/yyyy HH:mm').format(record.dateTime)}? '
            'Se actualizarán los cálculos relacionados.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Eliminar'),
            ),
          ],
        ),
      );

      if (!mounted || confirmed != true) return;

      final deleted = await _runLicensedWrite(
        context,
        () => widget.store.deleteMaintenance(record.id),
      );

      if (mounted && deleted) {
        toast(context, 'Mantenimiento eliminado');
      }
    } catch (_) {
      if (mounted) {
        toast(context, 'No se pudo eliminar el mantenimiento.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _maintenanceBusy.remove(record.id);
        });
      }
    }
  }

  Future<bool> confirmDelete(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(tr('Eliminar registro')),
            content: Text(tr('Esto cambiara todos los calculos derivados.')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr('Cancelar')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(tr('Eliminar')),
              ),
            ],
          ),
        ) ??
        false;
  }
}

class _FinancialHistoryNotice extends StatelessWidget {
  const _FinancialHistoryNotice({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        const Icon(Icons.info_outline, size: 15),
        const SizedBox(width: 6),
        Expanded(child: Text(message, style: TextStyle(
          fontSize: 11, color: appMutedColor(context),
        ))),
      ],
    ),
  );
}

class StatsScreen extends StatelessWidget {
  const StatsScreen({required this.store, super.key});

  final RecordStore store;

  @override
  Widget build(BuildContext context) {
    final metrics = store.financialMetrics;
    final earningRecords = metrics.records
        .where((record) => record.earnings > 0)
        .toList()
      ..sort((a, b) => b.earnings.compareTo(a.earnings));
    final bestDay = metrics.bestEarningDay;
    final cycles = metrics.cycleSummaries;
    final bestCycle = cycles.isEmpty
        ? null
        : cycles.reduce((a, b) => a.earnings >= b.earnings ? a : b);
    final maintenance = MaintenanceSnapshot.from(
      records: metrics.maintenanceRecords,
      intervalKm: store.maintenanceIntervalKm,
      currentOdometer: metrics.latestOdometer,
    );
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 16, 16,
          100 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (store.financialHistoryMismatch)
          const _FinancialHistoryNotice(message: 'Historial local por conciliar'),
        LayoutBuilder(
          builder: (context, constraints) {
            return StatisticsMetricGrid(
              columns: constraints.maxWidth >= 700 ? 3 : 2,
              cards: [
                MetricCard(
                  tintedValue: true,
                  label: tr('Ingresos totales'),
                  value: numFmt(metrics.totalEarnings),
                  currency: activeCurrency,
                  color: const Color(0xFF56D2A1),
                  icon: Icons.account_balance_wallet_outlined,
                ),
                MetricCard(
                  tintedValue: true,
                  label: tr('Gastos totales'),
                  value: numFmt(metrics.totalExpenses),
                  currency: activeCurrency,
                  color: kDanger,
                  icon: Icons.receipt_long_outlined,
                ),
                MetricCard(
                  tintedValue: true,
                  label: tr('Ganancia neta'),
                  value: numFmt(metrics.netEarnings),
                  currency: activeCurrency,
                  color: metrics.netEarnings >= 0
                      ? appPrimaryColor(context)
                      : kDanger,
                  icon: Icons.trending_up_rounded,
                ),
                MetricCard(
                  tintedValue: true,
                  label: tr('Promedio por día'),
                  value: numFmt(metrics.averageDailyEarnings),
                  currency: activeCurrency,
                  color: const Color(0xFF72A7FF),
                  icon: Icons.calendar_today_outlined,
                ),
                MetricCard(
                  tintedValue: true,
                  label: tr('Eficiencia'),
                  value: numFmt(metrics.efficiency),
                  note: '$activeCurrency/km',
                  color: const Color(0xFF55C9EF),
                  icon: Icons.speed_outlined,
                ),
                MetricCard(
                  tintedValue: true,
                  label: tr('Mejor día'),
                  color: const Color(0xFFF4D677),
                  icon: Icons.emoji_events_outlined,
                  value: bestDay == null ? '-' : numFmt(bestDay.value),
                  currency: bestDay == null ? null : activeCurrency,
                  note: bestDay == null
                      ? tr('Sin datos')
                      : DateFormat(
                          'd MMM yyyy',
                          activeLanguage,
                        ).format(bestDay.key),
                ),
                MetricCard(
                  tintedValue: true,
                  label: tr('Mejor mes'),
                  color: const Color(0xFFB59AF5),
                  icon: Icons.calendar_month_outlined,
                  value: bestCycle == null ? '-' : numFmt(bestCycle.earnings),
                  currency: bestCycle == null ? null : activeCurrency,
                  note: bestCycle?.label ?? tr('Sin datos mensuales'),
                ),
                MetricCard(
                  tintedValue: true,
                  label: tr('Mantenimiento'),
                  icon: Icons.build_outlined,
                  value: maintenance.status == 'Estado normal'
                      ? tr('Normal') : tr(maintenance.status),
                  note: maintenance.remainingKm < 0
                      ? '${tr('Vencido por')} ${numFmt(maintenance.remainingKm.abs())} km'
                      : '${tr('Próximo en')} ${numFmt(maintenance.remainingKm)} km',
                  color: maintenance.color,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        SectionTitle(title: tr('Ingresos y gastos por mes')),
        MonthlyEarningsBars(cycles: cycles, statisticsStyle: true),
        const SizedBox(height: 18),
        SectionTitle(title: tr('Tendencia de días trabajados')),
        EarningsTrendCard(records: earningRecords.take(10).toList().reversed,
            statisticsStyle: true),
        const SizedBox(height: 18),
        SectionTitle(title: tr('Información relevante')),
        DataHealthCard(metrics: metrics, statisticsStyle: true),
      ],
    );
  }
}

/// Shared visual metrics for Home and Statistics, with independent row heights.
class StatisticsMetricGrid extends StatelessWidget {
  const StatisticsMetricGrid({required this.cards, this.columns = 2,
    this.keyPrefix = 'statistics-card', super.key});

  final List<MetricCard> cards;
  final int columns;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context);
      final count = constraints.maxWidth < 260 || scale.scale(13) > 24
          ? 1 : columns;
      const gap = 10.0;
      final width = (constraints.maxWidth - (count - 1) * gap) / count;
      const padding = 10.0;
      const iconSize = 38.0;
      const iconGap = 6.0;
      // At large accessibility scales, give the amount the full card width.
      final inlineHeader = width >= 130 && (scale.scale(13) <= 18 || width >= 220);
      final textWidth = max(1.0, width - padding * 2);
      final valueWidth = max(1.0, textWidth - (inlineHeader ? iconSize + iconGap : 0));
      const labelStyle = TextStyle(
        fontSize: 13, fontWeight: FontWeight.w700, height: 1.2);
      const noteStyle = TextStyle(fontSize: 11, height: 1.2);
      const amountStyle = TextStyle(
        fontSize: 26, fontWeight: FontWeight.w900, height: 1.15);
      const currencyStyle = TextStyle(
        fontSize: 11, fontWeight: FontWeight.w500, height: 1.2);
      Size measure(String text, TextStyle style, [double availableWidth = double.infinity]) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
          textDirection: Directionality.of(context),
          textScaler: scale,
        )..layout(maxWidth: availableWidth);
        final size = painter.size;
        painter.dispose();
        return size;
      }
      bool stackCurrency(MetricCard card) => card.currency != null &&
          (card.currency == 'km' ||
              measure(card.value, amountStyle).width + 5 +
              measure(card.currency!, currencyStyle).width > valueWidth);
      final valueHeight = (scale.scale(26) * 1.25).ceilToDouble();
      double dataHeight(MetricCard card) => valueHeight +
          (stackCurrency(card) ? 2 + measure(card.currency!, currencyStyle, valueWidth).height.ceilToDouble() : 0) +
          (card.note != null ? 3 + measure(card.note!, noteStyle, valueWidth).height.ceilToDouble() : 0);
      Widget buildRow(List<MetricCard> row) {
        final labelHeight = row.fold<double>(0, (height, card) =>
          max(height, measure(card.label, labelStyle, textWidth).height.ceilToDouble()));
        final dataRowHeight = row.fold<double>(0, (height, card) =>
          max(height, dataHeight(card)));
        double headerFor(MetricCard card) {
          // Wallet details already add height. Do not reserve the adjacent
          // distance card's stacked unit space above the wallet title.
          final h = card.details != null ? dataHeight(card) : dataRowHeight;
          return inlineHeader ? max(iconSize, h) : iconSize + 4 + h;
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < row.length; index++) ...[
                if (index > 0) const SizedBox(width: gap),
                SizedBox(
                  key: ValueKey('$keyPrefix-${row[index].icon.codePoint}'),
                  width: width,
                  child: _StatisticsVisualCard(
                    card: row[index],
                    labelHeight: labelHeight,
                    headerHeight: headerFor(row[index]),
                    inlineHeader: inlineHeader,
                    stackCurrency: stackCurrency(row[index]),
                    alignRight: count > 1 && index == count - 1,
                    valueHeight: valueHeight,
                    labelStyle: labelStyle,
                    noteStyle: noteStyle,
                    currencyStyle: currencyStyle,
                    amountStyle: amountStyle,
                    padding: padding,
                    iconSize: iconSize,
                    iconGap: iconGap,
                  ),
                ),
              ],
            ],
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var offset = 0; offset < cards.length; offset += count)
            Padding(
              padding: EdgeInsets.only(top: offset == 0 ? 0 : gap),
              child: buildRow(cards.sublist(offset, min(offset + count, cards.length))),
            ),
        ],
      );
    },
  );
}

class _StatisticsVisualCard extends StatelessWidget {
  const _StatisticsVisualCard({
    required this.card,
    required this.labelHeight,
    required this.headerHeight,
    required this.inlineHeader,
    required this.stackCurrency,
    required this.alignRight,
    required this.valueHeight,
    required this.labelStyle,
    required this.noteStyle,
    required this.currencyStyle,
    required this.amountStyle,
    required this.padding,
    required this.iconSize,
    required this.iconGap,
  });

  final MetricCard card;
  final double labelHeight;
  final double headerHeight;
  final bool inlineHeader;
  final bool stackCurrency;
  final bool alignRight;
  final double valueHeight;
  final TextStyle labelStyle;
  final TextStyle noteStyle;
  final TextStyle currencyStyle;
  final TextStyle amountStyle;
  final double padding;
  final double iconSize;
  final double iconGap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final rawAccent = card.color ?? appPrimaryColor(context);
    final accent = dark ? rawAccent :
        Color.lerp(rawAccent, const Color(0xFF172B40), .55)!;
    final surface = dark ? const Color(0xFF142233) : const Color(0xFFF7FAFE);
    final iconTile = Container(
              width: iconSize,
              height: iconSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: dark ? .15 : .12),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: accent.withValues(alpha: .30)),
              ),
              child: Icon(card.icon, size: 31, color: accent),
            );
    final unitColor = dark ? const Color(0xFFA8BACD) : const Color(0xFF52677B);
    final unitStyle = currencyStyle.copyWith(color: unitColor);
    final textAlign = alignRight ? TextAlign.right : TextAlign.left;
    final valueAlignment = alignRight ? Alignment.centerRight : Alignment.centerLeft;
    final label = Text(card.label, textAlign: textAlign,
      style: labelStyle.copyWith(color: appMutedColor(context)));
    final crossAlignment = alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final data = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAlignment,
      children: [
        SizedBox(
          height: valueHeight,
          child: Align(
            alignment: valueAlignment,
            child: _OverviewMetricValue(
              card.value,
              currency: stackCurrency ? null : card.currency,
              currencyStyle: unitStyle,
              alignment: valueAlignment,
              style: amountStyle.copyWith(color: accent),
            ),
          ),
        ),
        if (stackCurrency) ...[
          const SizedBox(height: 2),
          Text(card.currency!, textAlign: textAlign,
            style: unitStyle),
        ],
        if (card.note != null) ...[
          const SizedBox(height: 3),
          Text(card.note!, textAlign: textAlign,
            style: card.note!.endsWith('/km') ? unitStyle :
                noteStyle.copyWith(color: appMutedColor(context))),
        ],
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(accent.withValues(alpha: dark ? .13 : .09), surface),
            Color.alphaBlend(accent.withValues(alpha: dark ? .035 : .025), surface),
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: dark ? .38 : .42)),
      ),
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: Column(
          crossAxisAlignment: crossAlignment,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: headerHeight),
              child: inlineHeader
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!alignRight) ...[iconTile, SizedBox(width: iconGap)],
                      Expanded(child: data),
                      if (alignRight) ...[SizedBox(width: iconGap), iconTile],
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: crossAlignment,
                    children: [iconTile, const SizedBox(height: 4), data],
                  ),
            ),
            const SizedBox(height: 5),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: labelHeight),
              child: label,
            ),
            if (card.details != null) ...[
              const SizedBox(height: 2),
              card.details!,
            ],
          ],
        ),
      ),
    );
  }
}

Uri buildRevolicoSearchUri(String term) => Uri.https(
      'www.revolico.com',
      '/search',
      {'q': term.trim(), 'order': 'relevance'},
    );

const _storeCategoryLabelStyle = TextStyle(fontWeight: FontWeight.w800, fontSize: 13, height: 1.18);
const _storeCategoryPadding = 8.0;
const _storeCategoryIconWidth = 40.0;
const _storeCategoryIconGap = 6.0;

class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key});

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  final search = TextEditingController();

  static const categories = <_StoreCategory>[
    _StoreCategory('Baterías', 'batería 72V', Icons.battery_charging_full,
      Color(0xFF55C9EF)),
    _StoreCategory('Cargadores', 'cargador 72V', Icons.electrical_services,
      Color(0xFF42D8BC)),
    _StoreCategory('Neumáticos', 'neumático triciclo', Icons.tire_repair,
      Color(0xFF83A9DA)),
    _StoreCategory('Motores', 'motor eléctrico', Icons.electric_bolt,
      Color(0xFF72A7FF)),
    _StoreCategory('Controladores', 'controlador moto eléctrica', Icons.memory,
      Color(0xFFB59AF5)),
    _StoreCategory(
      'Piezas eléctricas',
      'piezas eléctricas triciclo',
      Icons.cable,
      Color(0xFF59D9DD),
    ),
    _StoreCategory('Repuestos mecánicos', 'repuestos triciclo', Icons.settings,
      Color(0xFFF2B86C)),
    _StoreCategory(
      'Luces y accesorios',
      'luces accesorios triciclo',
      Icons.lightbulb_outline,
      Color(0xFFF4D677),
    ),
    _StoreCategory('Herramientas', 'herramientas taller moto', Icons.handyman,
      Color(0xFFF5A477)),
    _StoreCategory(
      'Triciclos eléctricos',
      'triciclo eléctrico',
      Icons.electric_rickshaw,
      Color(0xFF56D2A1),
    ),
    _StoreCategory(
      'Talleres y reparación',
      'taller moto eléctrica',
      Icons.home_repair_service,
      Color(0xFFE6B189),
    ),
  ];

  static const quickSearches = <String>[
    'batería 72V',
    'batería litio triciclo',
    'batería gel',
    'cargador 72V',
    'neumático triciclo',
    'motor eléctrico',
    'controlador moto eléctrica',
    'repuestos triciclo',
    'taller moto eléctrica',
  ];

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shopAccent = dark ? const Color(0xFF70C8F3) : const Color(0xFF15689D);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionTitle(title: tr('Buscar en Revolico')),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: search,
                textInputAction: TextInputAction.search,
                onSubmitted: openSearch,
                decoration: InputDecoration(
                  hintText: tr('Buscar repuestos'),
                  prefixIcon: Icon(Icons.search_rounded, color: shopAccent, size: 28),
                  filled: true,
                  fillColor: Color.alphaBlend(shopAccent.withValues(alpha: .06),
                    appSurfaceHighColor(context)),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(17),
                    borderSide: BorderSide(color: shopAccent.withValues(alpha: .32)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(17),
                    borderSide: BorderSide(color: shopAccent, width: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () => openSearch(search.text),
              style: FilledButton.styleFrom(
                minimumSize: const Size(54, 54),
                backgroundColor: const Color(0xFF287BC2),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: const Icon(Icons.open_in_new_rounded, size: 27),
            ),
          ],
        ),
        const SizedBox(height: 18),
        SectionTitle(title: tr('Categorías')),
        LayoutBuilder(
          builder: (context, constraints) {
            var columns = constraints.maxWidth >= 720 ? 3 : 2;
            double columnWidth() =>
                (constraints.maxWidth - (columns - 1) * 10) / columns;
            final scaler = MediaQuery.textScalerOf(context);
            final scale = scaler.scale(13) / 13;
            final labelStyle = DefaultTextStyle.of(context).style.merge(_storeCategoryLabelStyle);
            // Measure translated words, not character counts. Keep the text and
            // icon sizes intact; move icons above labels if horizontal space is tight.
            var longestWord = 0.0;
            for (final category in categories) {
              for (final word in tr(category.label).split(RegExp(r'\s+'))) {
                final painter = TextPainter(
                  text: TextSpan(text: word, style: labelStyle),
                  textDirection: Directionality.of(context),
                  textScaler: scaler,
                  maxLines: 1,
                )..layout();
                if (painter.width > longestWord) longestWord = painter.width;
                painter.dispose();
              }
            }
            if (columnWidth() - 2 * _storeCategoryPadding < longestWord) {
              columns = 1;
            }
            final width = columnWidth();
            final stacked = width < 150 || scale > 1.35 ||
                width - 2 * _storeCategoryPadding - _storeCategoryIconWidth -
                    _storeCategoryIconGap < longestWord + 1;
            final cardHeight = (stacked ? 118.0 : 82.0) +
                (stacked ? 68 : 40) * (scale - 1).clamp(0.0, 3.0).toDouble();
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final category in categories)
                  SizedBox(
                    width: width,
                    child: _StoreCategoryCard(
                      category: category,
                      height: cardHeight,
                      stacked: stacked,
                      onTap: () => openSearch(category.query),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        SectionTitle(title: tr('Búsquedas rápidas')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final term in quickSearches)
              ActionChip(
                avatar: const Icon(Icons.north_east_rounded, size: 16),
                label: Text(term),
                onPressed: () => openSearch(term),
              ),
          ],
        ),
        const SizedBox(height: 110),
      ],
    );
  }

  Future<void> openSearch(String value) async {
    final term = value.trim();
    if (term.isEmpty) {
      toast(context, tr('Escribe lo que deseas buscar'));
      return;
    }
    final opened = await launchUrl(
      buildRevolicoSearchUri(term),
      mode:
          kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
    if (!opened && mounted) {
      toast(context, tr('No se pudo abrir el navegador'));
    }
  }
}

class _StoreCategory {
  const _StoreCategory(this.label, this.query, this.icon, this.accent);

  final String label;
  final String query;
  final IconData icon;
  final Color accent;
}

class _StoreCategoryCard extends StatelessWidget {
  const _StoreCategoryCard({required this.category, required this.height,
    required this.stacked, required this.onTap});

  final _StoreCategory category;
  final double height;
  final bool stacked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? category.accent : Color.lerp(category.accent, const Color(0xFF172B40), .55)!;
    final surface = dark ? const Color(0xFF142233) : const Color(0xFFF7FAFE);
    final iconTile = Container(
      width: _storeCategoryIconWidth,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: dark ? .15 : .12),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: accent.withValues(alpha: .30)),
      ),
      child: Icon(category.icon, color: accent, size: 31),
    );
    final label = Text(
      tr(category.label),
      textAlign: stacked ? TextAlign.center : TextAlign.start,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: _storeCategoryLabelStyle,
    );
    return SizedBox(
      key: ValueKey('store-category-${category.label}'),
      height: height,
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(accent.withValues(alpha: dark ? .13 : .09), surface),
                Color.alphaBlend(accent.withValues(alpha: dark ? .035 : .025), surface),
              ],
            ),
            border: Border.all(color: accent.withValues(alpha: dark ? .38 : .42)),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _storeCategoryPadding, vertical: 9),
              child: stacked
                  ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      iconTile,
                      const SizedBox(height: 7),
                      Flexible(child: label),
                    ])
                  : Row(children: [
                      iconTile,
                      const SizedBox(width: _storeCategoryIconGap),
                      Expanded(child: label),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

class LoginScreen extends StatelessWidget {
  const LoginScreen({required this.store, super.key});

  final RecordStore store;

  @override
  Widget build(BuildContext context) {
    final user = store.user;
    final photoUrl = _googleProfilePhotoUrl(user);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: appPrimaryColor(
                      context,
                    ).withValues(alpha: .16),
                    child: photoUrl == null
                        ? Icon(
                            user == null ? Icons.person_outline : Icons.person,
                            color: appPrimaryColor(context),
                            size: 34,
                          )
                        : ClipOval(
                            child: SizedBox.square(
                              dimension: 68,
                              child: Image.network(
                                photoUrl,
                                fit: BoxFit.cover,
                                webHtmlElementStrategy:
                                    WebHtmlElementStrategy.fallback,
                                errorBuilder: (context, error, stackTrace) =>
                                    Icon(
                                  Icons.person,
                                  color: appPrimaryColor(context),
                                  size: 34,
                                ),
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Label(tr('Cuenta de usuario')),
                        const SizedBox(height: 5),
                        Text(
                          store.profileDisplayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user == null
                              ? tr(
                                  'Sin cuenta Google vinculada · Guardado local',
                                )
                              : user.email ?? '',
                          style: TextStyle(
                            color: user == null
                                ? appMutedColor(context)
                                : appPrimaryColor(context),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Personalizar perfil'),
                    onPressed:
                        store.canWrite ? () => _editProfileName(context) : null,
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Label(tr('Cuenta y sincronización')),
              const SizedBox(height: 12),
              ..._googleBackupChildren(context),
            ],
          ),
        ),
        const SizedBox(height: 18),
        VehicleSettingsPanel(store: store),
        const SizedBox(height: 18),
        AppPreferencesPanel(store: store),
      ],
    );
  }

  List<Widget> _googleBackupChildren(BuildContext context) {
    final user = store.user;
    return [
      Row(
        children: [
          Icon(
            user == null ? Icons.cloud_off_outlined : Icons.cloud_done_outlined,
            color: user == null
                ? appMutedColor(context)
                : appPrimaryColor(context),
            size: 28,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              user == null ? tr('No conectado') : user.email ?? '',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        user == null
            ? tr(
                'Conecta Google para sincronizar tus datos de forma segura y recuperarlos al reinstalar.',
              )
            : tr(store.syncMessage),
        style: TextStyle(color: appMutedColor(context)),
      ),
      const SizedBox(height: 8),
      Text(
        '${store.pendingSyncCount} ${tr('cambios locales pendientes de sincronizacion')}',
        style: TextStyle(color: appMutedColor(context), fontSize: 12),
      ),
      if (store.pendingConflictCount > 0) ...[
        const SizedBox(height: 8),
        Text(
          '${store.pendingConflictCount} registro(s) con versiones distintas. '
          'No se enviarán hasta resolver el conflicto. '
          'Los demás registros pueden sincronizarse.',
          style: const TextStyle(color: kDanger, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Text(
          'Usa Exportar JSON para conservar una copia de ambas versiones. '
          'La importación normal no resuelve estos conflictos.',
          style: TextStyle(color: appMutedColor(context), fontSize: 12),
        ),
      ],
      if (store.lastSyncAt != null) ...[
        const SizedBox(height: 8),
        Text(
          '${tr('Ultima sincronizacion')}: ${DateFormat('d MMM, HH:mm', activeLanguage).format(store.lastSyncAt!)}',
          style: TextStyle(color: appMutedColor(context), fontSize: 12),
        ),
      ],
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: store.syncing
            ? null
            : user == null
                ? store.signIn
                : store.syncNow,
        icon: Icon(user == null ? Icons.login : Icons.cloud_sync_outlined),
        label: Text(
          user == null ? tr('Entrar con Google') : tr('Sincronizar ahora'),
        ),
      ),
      if (user != null) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: store.syncing ? null : store.restoreThenSync,
          icon: const Icon(Icons.restore_outlined),
          label: Text(tr('Recuperar y sincronizar')),
        ),
        TextButton.icon(
          onPressed: store.signOut,
          icon: const Icon(Icons.logout),
          label: Text(tr('Cerrar sesion')),
        ),
      ],
      const SizedBox(height: 12),
      Divider(color: appOutlineColor(context)),
      const SizedBox(height: 8),
      Label(tr('Respaldo local')),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: () => _copyBackup(context, csv: false),
            icon: const Icon(Icons.data_object_outlined),
            label: Text(tr('Exportar JSON')),
          ),
          OutlinedButton.icon(
            onPressed: () => _copyBackup(context, csv: true),
            icon: const Icon(Icons.table_view_outlined),
            label: Text(tr('Exportar CSV')),
          ),
          OutlinedButton.icon(
            onPressed: store.canWrite ? () => _restoreBackup(context) : null,
            icon: const Icon(Icons.upload_file_outlined),
            label: Text(tr('Restaurar JSON')),
          ),
        ],
      ),
    ];
  }

  Future<void> _editProfileName(BuildContext context) async {
    final controller = TextEditingController(text: store.profileDisplayName);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Personalizar perfil')),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: InputDecoration(
            labelText: tr('Nombre de usuario'),
            prefixIcon: const Icon(Icons.person_outline),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(tr('Guardar')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null && context.mounted) {
      await _runLicensedWrite(
        context,
        () => store.setProfileDisplayName(value),
      );
    }
  }

  Future<void> _copyBackup(BuildContext context, {required bool csv}) async {
    if (store.activeVehicle == null) {
      toast(
        context,
        tr(
          'Inicia sesión con Google para crear o recuperar tu vehículo antes de exportar datos.',
        ),
      );
      return;
    }
    final value = csv ? store.exportBackupCsv() : store.exportBackupJson();
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) {
      toast(context, tr(csv ? 'CSV copiado al portapapeles' : 'JSON copiado'));
    }
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Restaurar respaldo JSON')),
        content: TextField(
          controller: controller,
          minLines: 6,
          maxLines: 12,
          decoration: InputDecoration(
            hintText: tr('Pega aquí el contenido del respaldo JSON'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(tr('Restaurar')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.trim().isEmpty) return;
    if (!context.mounted) return;
    try {
      final restored = await _runLicensedWrite(
        context,
        () => store.restoreBackupJson(value),
      );
      if (!restored) return;
      if (context.mounted) toast(context, tr('Respaldo restaurado'));
    } catch (_) {
      if (context.mounted) toast(context, tr('El respaldo JSON no es válido'));
    }
  }
}

Future<void> _launchWhatsApp(
  BuildContext context,
  WhatsAppContactAction action,
) async {
  final opened = await launchUrl(
    action.uri,
    mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  );
  if (!opened && context.mounted) {
    toast(context, tr('No se pudo abrir WhatsApp'));
  }
}

const _referralAccent = Color(0xFF9A7BFF);

class _ReferralCard extends StatelessWidget {
  const _ReferralCard({required this.store});

  final RecordStore store;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF211A33), Color(0xFF171223)]
              : const [Color(0xFFF1EDFF), Color(0xFFFAF8FF)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: dark ? const Color(0xFF57458C) : const Color(0xFFB6A6EA),
        ),
        boxShadow: dark
            ? const [
                BoxShadow(
                  color: Color(0x269A7BFF),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x189A7BFF),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _referralAccent.withValues(
                    alpha: dark ? .20 : .14,
                  ),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: _referralAccent.withValues(alpha: .42),
                  ),
                ),
                child: const Icon(
                  Icons.card_giftcard_rounded,
                  color: _referralAccent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Invita amigos y paga menos',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: dark ? kText : const Color(0xFF123D37),
                        fontSize: 17,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Comparte tu código o enlace con otros conductores.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: dark
                            ? const Color(0xFFC3B5FF)
                            : const Color(0xFF6D55C8),
                        fontSize: 13,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (store.user == null) ...[
            Text(
              'Inicia sesión con Google para obtener tu enlace personal, invitar conductores y consultar tus recompensas.',
              style: TextStyle(color: appMutedColor(context), height: 1.4),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: store.signIn,
              icon: const Icon(Icons.login),
              label: const Text('Entrar con Google'),
            ),
          ] else
            ..._authenticatedContent(context),
        ],
      ),
    );
  }

  List<Widget> _authenticatedContent(BuildContext context) {
    if (store.referralLoadState == ReferralLoadState.loading ||
        store.referralLoadState == ReferralLoadState.idle) {
      return const [
        Center(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: CircularProgressIndicator(),
          ),
        ),
      ];
    }
    if (store.referralLoadState == ReferralLoadState.error) {
      return [
        Text(
          store.referralError ?? 'No se pudo cargar el programa de referidos.',
          style: TextStyle(color: appMutedColor(context)),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: store.refreshReferralsAndLicense,
          icon: const Icon(Icons.refresh),
          label: const Text('Reintentar'),
        ),
      ];
    }

    final program = store.referralProgram;
    if (program == null || !program.enabled) {
      return [
        Text(
          'No hay una campaña de referidos activa en este momento.',
          style: TextStyle(color: appMutedColor(context)),
        ),
      ];
    }

    // El RPC de programa puede omitir premios históricos; los totales V11
    // deben coincidir con las recompensas que se muestran en "Mis referidos".
    final totals = ReferralSummaryTotals.fromEntries(store.referrals);
    final link = program.shareLink;
    return [
      if (program.campaignName != null) ...[
        Text(
          program.campaignName!,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 5),
      ],
      Text(
        program.isRegistrationWalletLicense
            ? 'Cuando tu invitado complete su perfil de conductor y active Trabajos'
            : referralQualificationLabel(program.qualificationMode),
        style: TextStyle(color: appMutedColor(context)),
      ),
      const SizedBox(height: 4),
      Text(
        program.isRegistrationWalletLicense
            ? 'Gana ${program.rewardAmount.toStringAsFixed(0)} ${program.rewardCurrency} promocionales por cada conductor referido válido'
            : program.isWalletReward
                ? 'Recibes ${program.rewardAmount.toStringAsFixed(0)} ${program.rewardCurrency} de saldo promocional por cada referido que cumpla la condición'
                : 'Gana ${program.rewardDays} días por cada referido',
        style: const TextStyle(
          color: _referralAccent,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 14),
      _ReferralValue(label: 'Tu código', value: program.code ?? '—'),
      const SizedBox(height: 8),
      _ReferralValue(label: 'Tu enlace', value: link ?? '—'),
      if (link != null) ...[
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _copyLink(context, link),
              style: OutlinedButton.styleFrom(
                foregroundColor: _referralAccent,
                side: BorderSide(
                  color: _referralAccent.withValues(alpha: .45),
                ),
              ),
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copiar enlace'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _shareLink(context, link),
              style: FilledButton.styleFrom(
                backgroundColor: _referralAccent,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.share_outlined, size: 18),
              label: const Text('Compartir'),
            ),
          ],
        ),
      ],
      if (store.referralClaimNeedsRetry) ...[
        const SizedBox(height: 12),
        const Text(
          'No se pudo verificar el código recibido. Puedes reintentarlo.',
          style: TextStyle(color: kTertiary, fontSize: 12),
        ),
        TextButton.icon(
          onPressed: () async {
            await store.retryPendingReferralClaim();
            if (!context.mounted) return;
            if (store.referralClaimMessage ==
                'No puedes usar tu propio código de invitación.') {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('No puedes usar tu propio código de invitación.'),
                ),
              );
            }
          },
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Reintentar código'),
        ),
      ],
      if (store.referralClaimMessage != null &&
          store.referralClaimMessage !=
              'No puedes usar tu propio código de invitación.')
        Text(
          store.referralClaimMessage!,
          style: const TextStyle(color: kTertiary),
        ),
      const SizedBox(height: 16),
      Container(
        decoration: BoxDecoration(
          border: Border.all(color: appOutlineColor(context)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            _ReferralMetric(
              label: 'Invitados',
              value: '${program.referredCount}',
            ),
            const _ReferralDivider(),
            _ReferralMetric(
              label: program.isRegistrationWalletLicense
                  ? 'Acreditado'
                  : program.isWalletReward
                      ? 'Cualificados'
                      : 'Cumplieron',
              value: program.isRegistrationWalletLicense
                  ? '${totals.creditedCup.toStringAsFixed(0)} CUP'
                  : program.isWalletReward
                      ? '${program.qualifiedCount}'
                      : '${program.qualifiedCount}',
            ),
            const _ReferralDivider(),
            _ReferralMetric(
              label: program.isRegistrationWalletLicense
                  ? 'Premiados'
                  : program.isWalletReward
                      ? 'Premiados'
                      : 'Días obtenidos',
              value: program.isRegistrationWalletLicense
                  ? '${totals.creditedReferrals}'
                  : program.isWalletReward
                      ? '${program.rewardedCount}'
                      : '${program.earnedDays}',
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Text(
        program.isRegistrationWalletLicense
            ? 'Referidos acreditados: ${totals.creditedReferrals} · Saldo promocional otorgado: ${totals.creditedCup.toStringAsFixed(0)} ${program.rewardCurrency}'
            : program.isWalletReward
                ? 'Referidos premiados: ${program.rewardedCount} · Recompensa vigente: ${program.rewardAmount.toStringAsFixed(0)} ${program.rewardCurrency} por primer trabajo válido'
                : 'Recompensas obtenidas: ${program.earnedRewards} · Aplicadas: ${program.appliedRewards} · Días aplicados: ${program.appliedDays}',
        style: TextStyle(color: appMutedColor(context), fontSize: 12),
      ),
      const SizedBox(height: 18),
      Row(
        children: [
          const Expanded(
            child: Text(
              'Mis referidos',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: store.refreshReferralsAndLicense,
            color: _referralAccent,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      if (store.referrals.isEmpty)
        Text(
          'Todavía no tienes referidos.',
          style: TextStyle(color: appMutedColor(context)),
        )
      else
        ...store.referrals.map(
          (entry) => _ReferralEntryTile(entry: entry, program: program),
        ),
    ];
  }

  Future<void> _copyLink(BuildContext context, String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) toast(context, 'Enlace copiado');
  }

  Future<void> _shareLink(BuildContext context, String link) async {
    final shared = await shareReferralLink(
      title: 'TukTuk Conductor',
      text: 'Únete a TukTuk Conductor con mi invitación.',
      url: link,
    );
    if (!shared && context.mounted) await _copyLink(context, link);
  }
}

class _ReferralValue extends StatelessWidget {
  const _ReferralValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(
              alpha:
                  Theme.of(context).brightness == Brightness.dark ? .42 : .92,
            ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: appOutlineColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: appMutedColor(context),
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          SelectableText(
            value,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _ReferralEntryTile extends StatelessWidget {
  const _ReferralEntryTile({required this.entry, required this.program});

  final ReferralEntry entry;
  final ReferralProgram program;

  @override
  Widget build(BuildContext context) {
    final createdAt = entry.createdAt;
    final registered = createdAt == null
        ? ''
        : DateFormat('d MMM yyyy', activeLanguage).format(createdAt.toLocal());
    final rewarded = entry.status == ReferralEntryStatus.rewarded;
    final entryRewardAmount = entry.rewardAmount;
    final rewardAmount = entryRewardAmount != null && entryRewardAmount > 0
        ? entryRewardAmount
        : program.rewardAmount;
    final rewardCurrency = entry.rewardCurrency ?? program.rewardCurrency;
    final rewardLabel = rewardAmount > 0
        ? '${rewardAmount.toStringAsFixed(0)} $rewardCurrency'
        : 'Recompensa';
    final rewardState = rewarded
        ? '$rewardLabel acreditados'
        : 'Pendiente del primer trabajo válido';

    final imageUrl = entry.avatarUrl;
    const fallbackIcon = Icon(
      Icons.person_outline,
      color: _referralAccent,
    );

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(
              alpha:
                  Theme.of(context).brightness == Brightness.dark ? .35 : .88,
            ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: appOutlineColor(context)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: _referralAccent.withValues(alpha: .14),
            child: imageUrl == null
                ? fallbackIcon
                : ClipOval(
                    child: Image.network(
                      imageUrl,
                      width: 36,
                      height: 36,
                      fit: BoxFit.cover,
                      webHtmlElementStrategy:
                          WebHtmlElementStrategy.fallback,
                      errorBuilder: (_, __, ___) => fallbackIcon,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  entry.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (registered.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    registered,
                    style: TextStyle(color: appMutedColor(context), fontSize: 11),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  rewardState,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: rewarded ? _referralAccent : appMutedColor(context),
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                if (entry.rewardMonths > 0) ...[
                  const SizedBox(height: 3),
                  Text(
                    '+${entry.rewardMonths} meses · histórico',
                    style: const TextStyle(
                      color: _referralAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReferralMetric extends StatelessWidget {
  const _ReferralMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        child: Column(
          children: [
            Text(
              label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: appMutedColor(context),
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _referralAccent,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReferralDivider extends StatelessWidget {
  const _ReferralDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 54, color: appOutlineColor(context));
  }
}

class AppPreferencesPanel extends StatefulWidget {
  const AppPreferencesPanel({required this.store, super.key});

  final RecordStore store;

  @override
  State<AppPreferencesPanel> createState() => _AppPreferencesPanelState();
}

class _AppPreferencesPanelState extends State<AppPreferencesPanel> {
  late String currency = widget.store.preferredCurrency;
  late String language = widget.store.preferredLanguage;
  late String theme = widget.store.preferredTheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title: tr('Ajustes')),
        GlassCard(
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                initialValue: currency,
                decoration: InputDecoration(
                  labelText: tr('Moneda de trabajo'),
                  prefixIcon: const Icon(Icons.currency_exchange),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'CUP',
                    child: Text('CUP · ${tr('Peso cubano')}'),
                  ),
                  DropdownMenuItem(
                    value: 'USD',
                    child: Text('USD · ${tr('Dólar estadounidense')}'),
                  ),
                  DropdownMenuItem(
                    value: 'EUR',
                    child: Text('EUR · ${tr('Euro')}'),
                  ),
                  DropdownMenuItem(
                    value: 'MXN',
                    child: Text('MXN · ${tr('Peso mexicano')}'),
                  ),
                ],
                onChanged: (value) => setState(() => currency = value ?? 'CUP'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: language,
                decoration: InputDecoration(
                  labelText: tr('Idioma'),
                  prefixIcon: const Icon(Icons.language_outlined),
                ),
                items: const [
                  DropdownMenuItem(value: 'es', child: Text('Español')),
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'pt', child: Text('Português')),
                  DropdownMenuItem(value: 'fr', child: Text('Français')),
                ],
                onChanged: (value) => setState(() => language = value ?? 'es'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: theme,
                decoration: InputDecoration(
                  labelText: tr('Modo visual'),
                  prefixIcon: const Icon(Icons.contrast_outlined),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'system',
                    child: Text(tr('Predeterminado')),
                  ),
                  DropdownMenuItem(value: 'dark', child: Text(tr('Oscuro'))),
                  DropdownMenuItem(value: 'light', child: Text(tr('Claro'))),
                ],
                onChanged: (value) => setState(() => theme = value ?? 'system'),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: widget.store.canWrite
                      ? () async {
                          final saved = await _runLicensedWrite(
                            context,
                            () => widget.store.savePreferences(
                              currency: currency,
                              language: language,
                              theme: theme,
                            ),
                          );
                          if (saved && context.mounted) {
                            toast(context, tr('Ajustes guardados'));
                          }
                        }
                      : null,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(tr('Guardar ajustes')),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class VehicleSettingsPanel extends StatefulWidget {
  const VehicleSettingsPanel({required this.store, super.key});

  final RecordStore store;

  @override
  State<VehicleSettingsPanel> createState() => _VehicleSettingsPanelState();
}

class _VehicleSettingsPanelState extends State<VehicleSettingsPanel> {
  late final TextEditingController name;
  late final TextEditingController interval;
  late final TextEditingController registration;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final vehicle = widget.store.activeVehicle;
    name = TextEditingController(text: vehicle?.name ?? '');
    interval = TextEditingController(
      text: trimNum(widget.store.maintenanceIntervalKm),
    );
    registration = TextEditingController(text: vehicle?.registration ?? '');
  }

  @override
  void didUpdateWidget(covariant VehicleSettingsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final vehicle = widget.store.activeVehicle;
    if (vehicle != null && name.text.isEmpty) name.text = vehicle.name;
    final currentInterval = trimNum(widget.store.maintenanceIntervalKm);
    if (interval.text != currentInterval) interval.text = currentInterval;
  }

  @override
  void dispose() {
    name.dispose();
    interval.dispose();
    registration.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty) return;
    final intervalKm = _parseOptionalNumber(interval.text);
    if (intervalKm == null || intervalKm <= 0) {
      toast(context, tr('El intervalo debe ser mayor que 0'));
      return;
    }
    setState(() => saving = true);
    final saved = await _runLicensedWrite(context, () async {
      await widget.store.updateActiveVehicle(
        name: name.text,
        registration: registration.text,
      );
      await widget.store.setMaintenanceInterval(intervalKm);
    });
    if (!saved) {
      if (mounted) setState(() => saving = false);
      return;
    }
    if (mounted) {
      setState(() => saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr('Vehiculo actualizado'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = widget.store.activeVehicle;
    if (vehicle == null) return const SizedBox.shrink();
    final shortId = vehicle.id.length <= 18
        ? vehicle.id
        : '${vehicle.id.substring(0, 8)}…${vehicle.id.substring(vehicle.id.length - 6)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title: tr('Vehiculo activo')),
        GlassCard(
          child: Column(
            children: [
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: tr('Nombre del vehiculo'),
                  prefixIcon: const Icon(Icons.electric_rickshaw),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: interval,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: tr('Intervalo de mantenimiento (km)'),
                  prefixIcon: const Icon(Icons.settings_suggest_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: registration,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: tr('Matricula o identificador'),
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('ID interno'),
                      style: TextStyle(
                        color: appMutedColor(context),
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: vehicle.id,
                    child: Text(
                      shortId,
                      style: TextStyle(
                        color: appMutedColor(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [ui.FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: saving || !widget.store.canWrite ? null : save,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(tr('Guardar vehiculo')),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class MaintenanceFormScreen extends StatefulWidget {
  const MaintenanceFormScreen({
    required this.store,
    super.key,
    this.record,
    this.onSaved,
  });

  final RecordStore store;
  final MaintenanceRecord? record;
  final VoidCallback? onSaved;

  @override
  State<MaintenanceFormScreen> createState() => _MaintenanceFormScreenState();
}

class _MaintenanceFormScreenState extends State<MaintenanceFormScreen> {
  bool _saving = false;
  late final String _recordId;
  DateTime date = DateTime.now();
  TimeOfDay time = TimeOfDay.now();
  late final TextEditingController odometer;
  late final TextEditingController type;
  late final TextEditingController description;
  late final TextEditingController cost;
  late final TextEditingController notes;

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    _recordId = record?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    if (record != null) {
      date = record.dateTime;
      time = TimeOfDay.fromDateTime(record.dateTime);
    }
    odometer = TextEditingController(
      text: record == null ? '' : trimNum(record.odometer),
    );
    type = TextEditingController(text: record?.type ?? 'General');
    description = TextEditingController(text: record?.description ?? '');
    final initialCost = record?.cost;
    cost = TextEditingController(
      text: initialCost == null ? '' : trimNum(initialCost),
    );
    notes = TextEditingController(text: record?.notes ?? '');
  }

  @override
  void dispose() {
    odometer.dispose();
    type.dispose();
    description.dispose();
    cost.dispose();
    notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionTitle(
          title: tr(
            widget.record == null
                ? 'Registrar mantenimiento'
                : 'Editar mantenimiento',
          ),
        ),
        FilledButton.tonalIcon(
          onPressed: pickDate,
          icon: const Icon(Icons.calendar_month_outlined),
          label: Text(
            DateFormat('EEEE d MMMM yyyy', activeLanguage).format(date),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          onPressed: pickTime,
          icon: const Icon(Icons.schedule_outlined),
          label: Text(time.format(context)),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: odometer,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: tr('Kilometraje del mantenimiento'),
            prefixIcon: const Icon(Icons.speed),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: type,
          decoration: InputDecoration(
            labelText: tr('Tipo de mantenimiento'),
            prefixIcon: const Icon(Icons.category_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: description,
          minLines: 2,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: tr('Descripcion'),
            prefixIcon: const Icon(Icons.description_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: cost,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: tr('Costo opcional'),
            prefixIcon: const Icon(Icons.payments_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: notes,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: tr('Observaciones'),
            prefixIcon: const Icon(Icons.notes_outlined),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: widget.store.canWrite && !_saving ? save : null,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Guardando...' : tr('Guardar mantenimiento')),
        ),
      ],
    );
  }

  Future<void> pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (!mounted) return;
    if (picked != null) setState(() => date = picked);
  }

  Future<void> pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: time);
    if (!mounted) return;
    if (picked != null) setState(() => time = picked);
  }

  Future<void> save() async {
    if (_saving) return;
    final odo = double.tryParse(odometer.text.replaceAll(',', '.'));
    final parsedCost = _parseOptionalNumber(cost.text);
    if (odo == null || odo <= 0) {
      toast(context, tr('El kilometraje debe ser valido'));
      return;
    }
    if (type.text.trim().isEmpty || description.text.trim().isEmpty) {
      toast(context, tr('Faltan tipo o descripcion'));
      return;
    }
    if (cost.text.trim().isNotEmpty && parsedCost == null) {
      toast(context, tr('El costo no es valido'));
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await _runLicensedWrite(
        context,
        () => widget.store.saveMaintenance(
          MaintenanceRecord(
            id: _recordId,
            dateTime: DateTime(
              date.year,
              date.month,
              date.day,
              time.hour,
              time.minute,
            ),
            odometer: odo,
            type: type.text.trim(),
            description: description.text.trim(),
            cost: parsedCost,
            notes: notes.text.trim(),
            createdAt: widget.record?.createdAt,
            deviceId: widget.record?.deviceId ?? '',
            schemaVersion:
                widget.record?.schemaVersion ?? _databaseSchemaVersion,
          ),
        ),
      );
      if (!saved || !mounted) return;
      toast(context, tr('Mantenimiento guardado'));
      Navigator.pop(context);
      if (widget.record == null) widget.onSaved?.call();
    } catch (_) {
      if (mounted) {
        toast(context, 'No se pudo guardar el mantenimiento.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
