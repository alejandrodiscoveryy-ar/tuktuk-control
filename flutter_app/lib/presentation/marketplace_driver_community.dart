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

bool marketplaceDriverCommunityCanShow({
  required bool web,
  required bool agencyAllowed,
  required String? profileOwnerId,
  required String? activeStoreUserId,
  required String? sessionUserId,
  required Uri? invite,
}) =>
    web &&
    agencyAllowed &&
    invite != null &&
    profileOwnerId != null &&
    profileOwnerId == activeStoreUserId &&
    profileOwnerId == sessionUserId;

typedef _DriverCommunityProfile = ({
  String ownerId,
  String? phoneEnding,
  Uri? invite,
});

final _driverCommunityProfile = ValueNotifier<_DriverCommunityProfile?>(null);
const _driverCommunityAccent = Color(0xFF2DD4A3);
String? _driverCommunityLookupOwner;
int _driverCommunityLookupRevision = 0;
DateTime? _driverCommunityLookupAfter;
bool _driverCommunityLookupInFlight = false;

void _resetDriverCommunityLookup(String? ownerId) {
  _driverCommunityLookupOwner = ownerId;
  _driverCommunityLookupRevision++;
  _driverCommunityLookupAfter = null;
  _driverCommunityLookupInFlight = false;
}

void _syncDriverCommunityProfile(String ownerId, MarketplaceOnboarding data) {
  if (!kIsWeb) return;
  final client = Supabase.instance.client;
  if (client.auth.currentUser?.id != ownerId) return;

  final ending = marketplaceDriverCommunityPhoneEnding(data.phone);
  if (!data.driverProfileExists ||
      data.driverStatus != 'active' ||
      data.driverSuspended) {
    _resetDriverCommunityLookup(null);
    _driverCommunityProfile.value = null;
    return;
  }
  if (_driverCommunityLookupOwner != ownerId) {
    _resetDriverCommunityLookup(ownerId);
  }
  final current = _driverCommunityProfile.value;
  _driverCommunityProfile.value = (
    ownerId: ownerId,
    phoneEnding: ending,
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
    invite: invite,
  );
}

String _driverCommunityWelcomeKey(String userId) =>
    'driver-community-welcome-v1:$userId';

const _driverCommunityPending = 'pending';
const _driverCommunityConsumed = 'consumed';

bool marketplaceDriverCommunityWelcomeCanShow({
  required String? phoneEnding,
  required Object? storedState,
  required bool dismissedInView,
}) =>
    phoneEnding != null &&
    storedState == _driverCommunityPending &&
    !dismissedInView;

void _queueDriverCommunityWelcome(MarketplaceRegistrationReceipt receipt) {
  if (!kIsWeb || receipt.outcome != MarketplaceRegistrationOutcome.approved) {
    return;
  }
  if (Supabase.instance.client.auth.currentUser?.id != receipt.userId) return;
  final box = Hive.box(_metaBox);
  final key = _driverCommunityWelcomeKey(receipt.userId);
  if (box.get(key) == _driverCommunityConsumed) return;
  unawaited(box.put(key, _driverCommunityPending).catchError((Object _) {}));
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

  void _consume(String ownerId) {
    if (!mounted || widget.store.user?.id != ownerId) return;
    setState(() => _consumedInThisView = ownerId);
    unawaited(Hive.box(_metaBox)
        .put(_driverCommunityWelcomeKey(ownerId), _driverCommunityConsumed)
        .catchError((Object _) {}));
  }

  Future<void> _openInvite(_DriverCommunityProfile state, Uri expected) async {
    final session = Supabase.instance.client.auth.currentUser;
    if (!widget.store.conductorAgencyAccessAllowed ||
        widget.store.user?.id != state.ownerId ||
        session?.id != state.ownerId ||
        _driverCommunityProfile.value != state ||
        state.phoneEnding == null ||
        state.invite != expected) {
      return;
    }
    try {
      final opened = await launchUrl(
        expected,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
      if (!mounted || widget.store.user?.id != state.ownerId) return;
      if (opened) {
        if (widget.welcome) _consume(state.ownerId);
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
          final session = Supabase.instance.client.auth.currentUser;
          final invite = state?.invite;
          if (state == null ||
              invite == null ||
              !marketplaceDriverCommunityCanShow(
                web: kIsWeb,
                agencyAllowed: widget.store.conductorAgencyAccessAllowed,
                profileOwnerId: state.ownerId,
                activeStoreUserId: widget.store.user?.id,
                sessionUserId: session?.id,
                invite: invite,
              )) {
            return const SizedBox.shrink();
          }
          if (widget.welcome &&
              !marketplaceDriverCommunityWelcomeCanShow(
                phoneEnding: state.phoneEnding,
                storedState: Hive.box(_metaBox).get(
                  _driverCommunityWelcomeKey(state.ownerId),
                ),
                dismissedInView: _consumedInThisView == state.ownerId,
              )) {
            return const SizedBox.shrink();
          }
          final body = _DriverCommunityInvitationContent(
            phoneEnding: state.phoneEnding,
            onJoin: state.phoneEnding == null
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
    this.onDismiss,
  });

  final String? phoneEnding;
  final VoidCallback? onJoin;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Únete al grupo oficial de conductores',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            phoneEnding == null
                ? 'Registra tu número de WhatsApp en tu perfil para solicitar '
                    'el ingreso al grupo. Unirte es opcional.'
                : 'Solicita unirte desde el WhatsApp que registraste en TukTuk '
                    '(terminado en $phoneEnding). Un administrador revisará que '
                    'coincida. Unirte es opcional.',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onJoin,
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
