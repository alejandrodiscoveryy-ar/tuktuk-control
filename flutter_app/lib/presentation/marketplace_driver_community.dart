part of '../main.dart';

// The URL comes from one authenticated server setting for eligible drivers,
// never from editable profile data, public runtime config, or a build define.
Uri? marketplaceDriverCommunityInviteUri(Object? configuredUrl) {
  if (configuredUrl is! String) return null;
  final uri = Uri.tryParse(configuredUrl.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'chat.whatsapp.com' ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      uri.hasFragment ||
      !RegExp(r'^/[a-zA-Z0-9_-]{16,64}$').hasMatch(uri.path)) {
    return null;
  }
  return Uri.https('chat.whatsapp.com', uri.path);
}

String? marketplaceDriverCommunityPhoneEnding(String? phone) {
  final number = phone?.trim() ?? '';
  return RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(number)
      ? number.substring(number.length - 4)
      : null;
}

bool marketplaceDriverCommunityProfileEligible(MarketplaceOnboarding data) =>
    data.driverProfileExists &&
    !data.driverSuspended &&
    data.driverStatus != 'suspended' &&
    data.driverStatus != 'blocked';

bool marketplaceDriverCommunityPlatformEnabled({
  required bool web,
  required TargetPlatform targetPlatform,
}) =>
    web || targetPlatform == TargetPlatform.android;

bool get _driverCommunityPlatformEnabled =>
    marketplaceDriverCommunityPlatformEnabled(
      web: kIsWeb,
      targetPlatform: defaultTargetPlatform,
    );

bool marketplaceDriverCommunityCanShow({
  required bool platformEnabled,
  required bool accessAllowed,
  required bool welcome,
  required bool driverActive,
  required String? profileOwnerId,
  required String? activeStoreUserId,
  required String? sessionUserId,
  required Uri? invite,
}) =>
    platformEnabled &&
    accessAllowed &&
    (!welcome || (driverActive && invite != null)) &&
    profileOwnerId != null &&
    profileOwnerId == activeStoreUserId &&
    profileOwnerId == sessionUserId;

typedef _DriverCommunityProfile = ({
  String ownerId,
  String? phoneEnding,
  bool driverActive,
  Uri? invite,
});

final _driverCommunityProfile = ValueNotifier<_DriverCommunityProfile?>(null);
const _driverCommunityAccent = Color(0xFF168091);
const _driverCommunityButton = Color(0xFF075B6B);
String? _driverCommunityLookupOwner;
int _driverCommunityLookupRevision = 0;
DateTime? _driverCommunityLookupAfter;
bool _driverCommunityLookupInFlight = false;
Duration _driverCommunityServerOffset = Duration.zero;

DateTime _driverCommunityNow() =>
    DateTime.now().toUtc().add(_driverCommunityServerOffset);

void _resetDriverCommunityLookup(String? ownerId) {
  _driverCommunityLookupOwner = ownerId;
  _driverCommunityLookupRevision++;
  _driverCommunityLookupAfter = null;
  _driverCommunityLookupInFlight = false;
  _driverCommunityServerOffset = Duration.zero;
}

void _syncDriverCommunityProfile(String ownerId, MarketplaceOnboarding data) {
  if (!_driverCommunityPlatformEnabled) return;
  final client = Supabase.instance.client;
  if (client.auth.currentUser?.id != ownerId) return;

  final ending = marketplaceDriverCommunityPhoneEnding(data.phone);
  if (!marketplaceDriverCommunityProfileEligible(data)) {
    _resetDriverCommunityLookup(null);
    _driverCommunityProfile.value = null;
    return;
  }
  if (_driverCommunityLookupOwner != ownerId) {
    _resetDriverCommunityLookup(ownerId);
  }
  final serverTime = data.serverTime;
  if (serverTime != null) {
    _driverCommunityServerOffset = serverTime.difference(DateTime.now());
  }
  final current = _driverCommunityProfile.value;
  _driverCommunityProfile.value = (
    ownerId: ownerId,
    phoneEnding: ending,
    driverActive: data.driverStatus == 'active',
    invite: current?.ownerId == ownerId ? current?.invite : null,
  );
  if (_driverCommunityLookupInFlight ||
      _driverCommunityLookupAfter?.isAfter(DateTime.now()) == true) {
    return;
  }
  _driverCommunityLookupInFlight = true;
  unawaited(_loadDriverCommunityInvite(
    client,
    ownerId,
    _driverCommunityLookupRevision,
  ));
}

// Reuse the onboarding lifecycle, with no new periodic work or offline URL.
// A stale completion must never populate a different account's invitation.
Future<void> _loadDriverCommunityInvite(
  SupabaseClient client,
  String ownerId,
  int revision,
) async {
  Uri? invite;
  var retryAfter = const Duration(minutes: 5);
  try {
    final response = await client
        .rpc('get_my_tuktuk_conductor_group_invite_v1')
        .timeout(const Duration(seconds: 8));
    invite = marketplaceDriverCommunityInviteUri(response);
  } catch (_) {
    retryAfter = const Duration(minutes: 1);
  }
  if (revision != _driverCommunityLookupRevision) return;
  _driverCommunityLookupInFlight = false;
  _driverCommunityLookupAfter = DateTime.now().add(retryAfter);
  final profile = _driverCommunityProfile.value;
  if (profile == null ||
      profile.ownerId != ownerId ||
      client.auth.currentUser?.id != ownerId) {
    return;
  }
  _driverCommunityProfile.value = (
    ownerId: ownerId,
    phoneEnding: profile.phoneEnding,
    driverActive: profile.driverActive,
    invite: invite,
  );
}

String _driverCommunityWelcomeKey(String userId) =>
    'driver-community-welcome-v1:$userId';

const _driverCommunityConsumed = 'consumed';

bool marketplaceDriverCommunityShouldDismissAfterLaunch({
  required bool welcome,
  required bool opened,
}) => welcome && opened;

int? marketplaceDriverCommunityNewWelcomeDeadline({
  required DateTime? firstApprovalObservedAt,
  required Object? existingState,
}) =>
    existingState == null && firstApprovalObservedAt != null
        ? firstApprovalObservedAt
            .add(const Duration(hours: 72))
            .millisecondsSinceEpoch
        : null;

bool marketplaceDriverCommunityWelcomeCanShow({
  required String? phoneEnding,
  required Object? storedState,
  required bool dismissedInView,
  required DateTime now,
}) =>
    phoneEnding != null &&
    storedState is int &&
    now.millisecondsSinceEpoch < storedState &&
    !dismissedInView;

void _queueDriverCommunityWelcome(MarketplaceRegistrationReceipt receipt) {
  if (!_driverCommunityPlatformEnabled ||
      receipt.outcome != MarketplaceRegistrationOutcome.approved) {
    return;
  }
  if (Supabase.instance.client.auth.currentUser?.id != receipt.userId) return;
  final box = Hive.box(_metaBox);
  final key = _driverCommunityWelcomeKey(receipt.userId);
  final deadline = marketplaceDriverCommunityNewWelcomeDeadline(
    firstApprovalObservedAt: receipt.firstApprovalObservedAt,
    existingState: box.get(key),
  );
  if (deadline == null) return;
  unawaited(box.put(key, deadline).catchError((Object _) {}));
}

const _driverCommunityPreviewClaim = 'tuktuk_driver_community_preview_until';

DateTime? marketplaceDriverCommunityPreviewDeadline({
  required bool web,
  required bool accountBlocked,
  required String? storeOwner,
  required String? sessionOwner,
  required Object? trustedClaim,
  required DateTime now,
}) {
  if (!web ||
      accountBlocked ||
      storeOwner == null ||
      storeOwner != sessionOwner ||
      trustedClaim is! String ||
      !trustedClaim.endsWith('Z')) {
    return null;
  }
  final expires = DateTime.tryParse(trustedClaim);
  if (expires == null ||
      !expires.isAfter(now) ||
      expires.difference(now) > const Duration(hours: 2)) {
    return null;
  }
  return expires;
}

Widget marketplaceDriverCommunityDemoCardForTesting({
  required VoidCallback onJoin,
}) =>
    _DriverCommunityWelcomeCard(onJoin: onJoin, demo: true);

Widget marketplaceDriverCommunityWelcomeForTesting({
  required VoidCallback onJoin,
}) =>
    _DriverCommunityWelcomeCard(onJoin: onJoin);

Widget marketplaceDriverCommunityMoreForTesting({
  required VoidCallback? onJoin,
  bool hasWhatsApp = true,
}) =>
    _DriverCommunityMoreCard(
      onJoin: hasWhatsApp ? onJoin : null,
      needsWhatsApp: !hasWhatsApp,
      inviteUnavailable: hasWhatsApp && onJoin == null,
    );

const _driverCommunityJoinLabel = 'Unirme al grupo';
const _driverCommunityJoinStyle = TextStyle(
  fontFamily: 'Roboto',
  fontSize: 13,
  fontWeight: FontWeight.w700,
);

Color _driverCommunityIconColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF65CAD6)
        : const Color(0xFF0A6374);

class _DriverCommunityWelcomeCard extends StatelessWidget {
  const _DriverCommunityWelcomeCard({required this.onJoin, this.demo = false});

  final VoidCallback onJoin;
  final bool demo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final iconColor = _driverCommunityIconColor(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 11),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF111F29) : const Color(0xFFEFF7F8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: iconColor.withValues(alpha: .30)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context);
          final labelPainter = TextPainter(
            text: const TextSpan(
              text: _driverCommunityJoinLabel,
              style: _driverCommunityJoinStyle,
            ),
            textDirection: Directionality.of(context),
            textScaler: scale,
            maxLines: 1,
          )..layout();
          final buttonWidth = max(132.0, labelPainter.width.ceilToDouble() + 50);
          labelPainter.dispose();
          // Do not put the CTA beside the title unless there is independently
          // enough space for both, including the icon and their gutters.
          final inline = scale.scale(16) <= 17.6 &&
              constraints.maxWidth - buttonWidth - 8 - 24 - 6 >= 155;
          final title = Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  height: inline ? 24 : 34,
                  width: inline ? 24 : 34,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.forum_outlined,
                    color: iconColor,
                    size: inline ? 15 : 19,
                  ),
                ),
              ),
              SizedBox(width: inline ? 6 : 10),
              const Expanded(child: _DriverCommunityTitle()),
            ],
          );
          final button = _DriverCommunityJoinButton(onJoin: onJoin);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (inline)
                Row(
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 8),
                    SizedBox(width: buttonWidth, child: button),
                  ],
                )
              else
                title,
              if (demo) ...[
                const SizedBox(height: 5),
                Text(
                  'Vista de prueba · datos ficticios',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (!inline) ...[
                const SizedBox(height: 8),
                Align(alignment: AlignmentDirectional.centerEnd, child: button),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _DriverCommunityMoreCard extends StatelessWidget {
  const _DriverCommunityMoreCard({
    required this.onJoin,
    required this.needsWhatsApp,
    required this.inviteUnavailable,
    super.key,
  });

  final VoidCallback? onJoin;
  final bool needsWhatsApp;
  final bool inviteUnavailable;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassCard(
        accent: _driverCommunityAccent,
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                const title = _DriverCommunityTitle();
                final icon = SizedBox.square(
                  dimension: 44,
                  child: FittedBox(
                    child: _MoreSectionIcon(
                      icon: Icons.forum_outlined,
                      color: _driverCommunityIconColor(context),
                    ),
                  ),
                );
                final button = Semantics(
                  hint: needsWhatsApp
                      ? 'Registra tu WhatsApp en el perfil para solicitar ingreso.'
                      : null,
                  child: _DriverCommunityJoinButton(
                    onJoin: onJoin,
                    label: 'Únete al grupo',
                    compact: true,
                  ),
                );
                // At high text scale, give the heading the full row.
                final titleNeedsFullWidth = constraints.maxWidth < 282 &&
                    MediaQuery.textScalerOf(context).scale(16) > 18;
                if (titleNeedsFullWidth) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      title,
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          icon,
                          const SizedBox(width: 10),
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: button,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    icon,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          title,
                          const SizedBox(height: 4),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: button,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            if (!needsWhatsApp && inviteUnavailable) ...[
              const SizedBox(height: 5),
              Text(
                'El enlace del grupo no está disponible en este momento.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontFamily: 'Roboto',
                      fontSize: 14,
                      height: 1.3,
                    ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DriverCommunityTitle extends StatelessWidget {
  const _DriverCommunityTitle();

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(
          'Únete al grupo TukTuk Conductores',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 16,
                fontFamily: 'Roboto',
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
        ),
      );
}

class _DriverCommunityJoinButton extends StatelessWidget {
  const _DriverCommunityJoinButton({
    required this.onJoin,
    this.label = _driverCommunityJoinLabel,
    this.compact = false,
  });

  final VoidCallback? onJoin;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return FilledButton.icon(
      onPressed: onJoin,
      style: FilledButton.styleFrom(
        backgroundColor: _driverCommunityButton,
        foregroundColor: Colors.white,
        disabledBackgroundColor:
            dark ? const Color(0xFF153842) : const Color(0xFFE0EDF0),
        disabledForegroundColor:
            dark ? const Color(0xFFA8C1C8) : const Color(0xFF49616A),
        minimumSize: compact ? const Size(48, 38) : const Size(48, 48),
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 9, vertical: 5)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        visualDensity: compact ? VisualDensity.standard : null,
        tapTargetSize: compact ? MaterialTapTargetSize.padded : null,
        textStyle: _driverCommunityJoinStyle,
      ),
      icon: FaIcon(FontAwesomeIcons.whatsapp, size: compact ? 15 : 17),
      label: Text(label),
    );
  }
}

class _MarketplaceDriverCommunity extends StatefulWidget {
  const _MarketplaceDriverCommunity({
    required this.store,
    required this.welcome,
  });

  final RecordStore store;
  final bool welcome;

  @override
  State<_MarketplaceDriverCommunity> createState() =>
      _MarketplaceDriverCommunityState();
}

class _MarketplaceDriverCommunityState
    extends State<_MarketplaceDriverCommunity> {
  String? _consumedInThisView;
  int? _scheduledDeadline;
  Timer? _welcomeExpiry;
  String? _profileReadOwner;
  String? _dismissedDemoKey;

  bool get _accessAllowed => widget.welcome
      ? widget.store.conductorAgencyAccessAllowed
      : !widget.store.conductorAppAccessGateVisible;

  void _readMissingProfile() {
    final client = Supabase.instance.client;
    final ownerId = client.auth.currentUser?.id;
    if (ownerId == null) {
      _profileReadOwner = null;
      return;
    }
    if (widget.welcome) {
      // Android restarts on Inicio. Rehydrate an outstanding welcome without
      // waiting for the driver to open Más or Trabajos. Keep Web's existing
      // refresh path and do not fetch for historical/dismissed welcomes.
      if (kIsWeb) return;
      final saved = Hive.box(_metaBox).get(_driverCommunityWelcomeKey(ownerId));
      if (saved is! int || saved <= _driverCommunityNow().millisecondsSinceEpoch) {
        return;
      }
    }
    if (!_accessAllowed ||
        widget.store.user?.id != ownerId ||
        _driverCommunityProfile.value?.ownerId == ownerId ||
        _profileReadOwner == ownerId) {
      return;
    }
    _profileReadOwner = ownerId;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted ||
          widget.store.user?.id != ownerId ||
          client.auth.currentUser?.id != ownerId ||
          _driverCommunityProfile.value?.ownerId == ownerId) {
        return;
      }
      try {
        final data = await MarketplaceService(client)
            .onboarding()
            .timeout(const Duration(seconds: 8));
        if (!mounted ||
            !_accessAllowed ||
            widget.store.user?.id != ownerId ||
            client.auth.currentUser?.id != ownerId ||
            _driverCommunityProfile.value?.ownerId == ownerId) {
          return;
        }
        _syncDriverCommunityProfile(ownerId, data);
      } catch (_) {
        // Keep the unverified profile hidden; reopening the view can retry.
      }
    });
  }

  @override
  void dispose() {
    _welcomeExpiry?.cancel();
    super.dispose();
  }

  void _watchExpiry(int deadline, DateTime now) {
    if (_scheduledDeadline == deadline && _welcomeExpiry?.isActive == true) {
      return;
    }
    _welcomeExpiry?.cancel();
    _scheduledDeadline = deadline;
    final remaining = Duration(
      milliseconds: deadline - now.millisecondsSinceEpoch,
    );
    _welcomeExpiry = Timer(remaining, () {
      _scheduledDeadline = null;
      if (mounted) setState(() {});
    });
  }

  Widget? _welcomeDemo() {
    if (!kIsWeb || !widget.welcome) return null;
    final session = Supabase.instance.client.auth.currentUser;
    final owner = widget.store.user?.id;
    final now = DateTime.now().toUtc();
    final expiry = marketplaceDriverCommunityPreviewDeadline(
      web: kIsWeb,
      accountBlocked: widget.store.conductorAppAccessGateVisible,
      storeOwner: owner,
      sessionOwner: session?.id,
      trustedClaim: session?.appMetadata[_driverCommunityPreviewClaim],
      now: now,
    );
    if (expiry == null || owner == null) return null;
    final key = 'driver-community-demo-v1:$owner';
    final expiryMs = expiry.millisecondsSinceEpoch;
    if (_dismissedDemoKey == '$key:$expiryMs' ||
        Hive.box(_metaBox).get(key) == expiryMs) {
      return null;
    }
    _watchExpiry(expiryMs, now);
    void dismissDemo() {
      if (widget.store.user?.id != owner ||
          Supabase.instance.client.auth.currentUser?.id != owner) {
        return;
      }
      setState(() => _dismissedDemoKey = '$key:$expiryMs');
      unawaited(Hive.box(_metaBox).put(key, expiryMs).catchError((Object _) {}));
    }

    return _DriverCommunityWelcomeCard(
      demo: true,
      onJoin: () {
        toast(context, 'Esta es una vista de prueba. No se abrió WhatsApp.');
        dismissDemo();
      },
    );
  }

  bool _welcomeStillVisible(String ownerId, Object? value, String? phone) =>
      marketplaceDriverCommunityWelcomeCanShow(
        phoneEnding: phone,
        storedState: value,
        dismissedInView: _consumedInThisView == ownerId,
        now: _driverCommunityNow(),
      );

  void _consume(String ownerId) {
    if (!mounted || widget.store.user?.id != ownerId) return;
    setState(() => _consumedInThisView = ownerId);
    unawaited(Hive.box(_metaBox)
        .put(_driverCommunityWelcomeKey(ownerId), _driverCommunityConsumed)
        .catchError((Object _) {}));
  }

  Future<void> _openInvite(_DriverCommunityProfile state, Uri expected) async {
    final session = Supabase.instance.client.auth.currentUser;
    if (!_accessAllowed ||
        (widget.welcome && !state.driverActive) ||
        widget.store.user?.id != state.ownerId ||
        session?.id != state.ownerId ||
        _driverCommunityProfile.value != state ||
        state.phoneEnding == null ||
        state.invite != expected) {
      return;
    }
    if (widget.welcome &&
        !_welcomeStillVisible(
          state.ownerId,
          Hive.box(_metaBox).get(_driverCommunityWelcomeKey(state.ownerId)),
          state.phoneEnding,
        )) {
      return;
    }
    try {
      final opened = await launchUrl(
        expected,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: kIsWeb ? '_blank' : null,
      );
      if (!mounted ||
          widget.store.user?.id != state.ownerId ||
          Supabase.instance.client.auth.currentUser?.id != state.ownerId) {
        return;
      }
      if (opened) {
        // Record only visual dismissal, never a request or group membership.
        if (marketplaceDriverCommunityShouldDismissAfterLaunch(
          welcome: widget.welcome,
          opened: opened,
        )) {
          _consume(state.ownerId);
        }
        return;
      }
    } catch (_) {
      if (!mounted || widget.store.user?.id != state.ownerId) return;
    }
    toast(context, 'No pudimos abrir WhatsApp. Inténtalo de nuevo.');
  }

  @override
  Widget build(BuildContext context) {
    if (!_driverCommunityPlatformEnabled || widget.store.user == null) {
      return const SizedBox.shrink();
    }
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, _) => ValueListenableBuilder<_DriverCommunityProfile?>(
        valueListenable: _driverCommunityProfile,
        builder: (context, state, _) {
          final demo = _welcomeDemo();
          if (demo != null) return demo;
          _readMissingProfile();
          final session = Supabase.instance.client.auth.currentUser;
          final invite = state?.invite;
          if (state == null ||
              !marketplaceDriverCommunityCanShow(
                platformEnabled: _driverCommunityPlatformEnabled,
                accessAllowed: _accessAllowed,
                welcome: widget.welcome,
                driverActive: state.driverActive,
                profileOwnerId: state.ownerId,
                activeStoreUserId: widget.store.user?.id,
                sessionUserId: session?.id,
                invite: invite,
              )) {
            return const SizedBox.shrink();
          }
          if (widget.welcome) {
            final deadline = Hive.box(_metaBox).get(
              _driverCommunityWelcomeKey(state.ownerId),
            );
            final now = _driverCommunityNow();
            if (deadline is! int ||
                !marketplaceDriverCommunityWelcomeCanShow(
                  phoneEnding: state.phoneEnding,
                  storedState: deadline,
                  dismissedInView: _consumedInThisView == state.ownerId,
                  now: now,
                )) {
              return const SizedBox.shrink();
            }
            _watchExpiry(deadline, now);
          }
          final onJoin = state.phoneEnding == null || invite == null
              ? null
              : () => unawaited(_openInvite(state, invite));
          if (widget.welcome) {
            if (onJoin == null) return const SizedBox.shrink();
            return _DriverCommunityWelcomeCard(onJoin: onJoin);
          }
          return _DriverCommunityMoreCard(
            key: ValueKey('driver-community-${state.ownerId}'),
            onJoin: onJoin,
            needsWhatsApp: state.phoneEnding == null,
            inviteUnavailable: invite == null,
          );
        },
      ),
    );
  }
}
