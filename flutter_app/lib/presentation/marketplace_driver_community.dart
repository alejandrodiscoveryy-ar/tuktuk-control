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

bool marketplaceDriverCommunityCanShow({
  required bool web,
  required bool accessAllowed,
  required bool welcome,
  required bool driverActive,
  required String? profileOwnerId,
  required String? activeStoreUserId,
  required String? sessionUserId,
  required Uri? invite,
}) =>
    web &&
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
  if (!kIsWeb) return;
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
  if (!kIsWeb || receipt.outcome != MarketplaceRegistrationOutcome.approved) {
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
  required VoidCallback onDismiss,
}) =>
    _DriverCommunityDemoCard(onJoin: onJoin, onDismiss: onDismiss);

class _DriverCommunityDemoCard extends StatelessWidget {
  const _DriverCommunityDemoCard({
    required this.onJoin,
    required this.onDismiss,
  });

  final VoidCallback onJoin;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GlassCard(
          accent: _driverCommunityAccent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Vista de prueba · datos ficticios',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              _DriverCommunityInvitationContent(
                phoneEnding: '0000',
                inviteUnavailable: false,
                onJoin: onJoin,
                onDismiss: onDismiss,
              ),
            ],
          ),
        ),
      );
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
  String? _moreProfileReadOwner;
  String? _dismissedDemoKey;

  bool get _accessAllowed => widget.welcome
      ? widget.store.conductorAgencyAccessAllowed
      : !widget.store.conductorAppAccessGateVisible;

  void _readMissingMoreProfile() {
    final client = Supabase.instance.client;
    final ownerId = client.auth.currentUser?.id;
    if (ownerId == null) {
      _moreProfileReadOwner = null;
      return;
    }
    if (widget.welcome ||
        !_accessAllowed ||
        widget.store.user?.id != ownerId ||
        _driverCommunityProfile.value?.ownerId == ownerId ||
        _moreProfileReadOwner == ownerId) {
      return;
    }
    _moreProfileReadOwner = ownerId;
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
        // Keep the unverified profile hidden. Reopening Más can retry.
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
    if (!widget.welcome) return null;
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

    return _DriverCommunityDemoCard(
      onJoin: () {
        toast(context, 'Esta es una vista de prueba. No se abrió WhatsApp.');
        dismissDemo();
      },
      onDismiss: dismissDemo,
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
        webOnlyWindowName: '_blank',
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
    if (!kIsWeb) return const SizedBox.shrink();
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, _) => ValueListenableBuilder<_DriverCommunityProfile?>(
        valueListenable: _driverCommunityProfile,
        builder: (context, state, _) {
          final demo = _welcomeDemo();
          if (demo != null) return demo;
          _readMissingMoreProfile();
          final session = Supabase.instance.client.auth.currentUser;
          final invite = state?.invite;
          if (state == null ||
              !marketplaceDriverCommunityCanShow(
                web: kIsWeb,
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
          final body = _DriverCommunityInvitationContent(
            phoneEnding: state.phoneEnding,
            inviteUnavailable: invite == null,
            onJoin: state.phoneEnding == null || invite == null
                ? null
                : () => unawaited(_openInvite(state, invite)),
            onDismiss: widget.welcome ? () => _consume(state.ownerId) : null,
          );
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GlassCard(
              key: ValueKey('driver-community-${state.ownerId}'),
              accent: _driverCommunityAccent,
              child: widget.welcome
                  ? body
                  : ExpansionTile(
                      leading: const Icon(Icons.groups_outlined),
                      title: const Text('Comunidad'),
                      children: [body],
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _DriverCommunityInvitationContent extends StatelessWidget {
  const _DriverCommunityInvitationContent({
    required this.phoneEnding,
    required this.onJoin,
    required this.inviteUnavailable,
    this.onDismiss,
  });

  final String? phoneEnding;
  final VoidCallback? onJoin;
  final bool inviteUnavailable;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Únete al grupo oficial de conductores',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 8),
          if (phoneEnding == null)
            const Text('Registra tu WhatsApp en el perfil para solicitar ingreso.')
          else
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Solicita unirte desde el WhatsApp que registraste '
                        'en TukTuk, terminado en ',
                  ),
                  TextSpan(
                    text: phoneEnding,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const TextSpan(
                    text: '. Si coincide, un administrador te dará acceso.',
                  ),
                ],
              ),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35),
            ),
          if (phoneEnding != null && inviteUnavailable) ...[
            const SizedBox(height: 6),
            const Text('El enlace del grupo no está disponible en este momento.'),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onJoin,
                style: FilledButton.styleFrom(
                  backgroundColor: _driverCommunityButton,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 48),
                ),
                icon: const FaIcon(FontAwesomeIcons.whatsapp),
                label: const Text('Unirme al grupo'),
              ),
              if (onDismiss != null)
                TextButton(onPressed: onDismiss, child: const Text('Ahora no')),
            ],
          ),
        ],
      );
}
