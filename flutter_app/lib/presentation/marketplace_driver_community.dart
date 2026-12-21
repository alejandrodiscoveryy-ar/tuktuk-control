part of '../main.dart';

const _driverCommunityInviteMetadataKey = 'tuktuk_conductor_group_invite_url';

// The pilot URL is supplied by trusted account configuration, never by a
// user's editable profile, a query parameter, or a compiled default.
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

typedef _DriverCommunityProfile = ({String ownerId, String phoneEnding});

final _driverCommunityProfile = ValueNotifier<_DriverCommunityProfile?>(null);
const _driverCommunityAccent = Color(0xFF2DD4A3);

void _syncDriverCommunityProfile(String ownerId, MarketplaceOnboarding data) {
  if (!kIsWeb) return;
  final ending = marketplaceDriverCommunityPhoneEnding(data.phone);
  _driverCommunityProfile.value = ending != null &&
          data.driverStatus == 'active' &&
          !marketplaceDriverOnboardingNeedsSetup(data)
      ? (ownerId: ownerId, phoneEnding: ending)
      : null;
}

String _driverCommunityWelcomeKey(String userId) =>
    'driver-community-welcome-v1:$userId';

const _driverCommunityPending = 'pending';
const _driverCommunityConsumed = 'consumed';

void _queueDriverCommunityWelcome(MarketplaceRegistrationReceipt receipt) {
  if (!kIsWeb || receipt.outcome != MarketplaceRegistrationOutcome.approved) {
    return;
  }
  final account = Supabase.instance.client.auth.currentUser;
  if (account?.id != receipt.userId ||
      marketplaceDriverCommunityInviteUri(
        account?.appMetadata[_driverCommunityInviteMetadataKey],
      ) == null) {
    return;
  }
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
    final current = marketplaceDriverCommunityInviteUri(
      session?.appMetadata[_driverCommunityInviteMetadataKey],
    );
    if (!widget.store.conductorAgencyAccessAllowed ||
        widget.store.user?.id != state.ownerId ||
        session?.id != state.ownerId ||
        _driverCommunityProfile.value != state ||
        current != expected) {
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
          final invite = marketplaceDriverCommunityInviteUri(
            session?.appMetadata[_driverCommunityInviteMetadataKey],
          );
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
              (_consumedInThisView == state.ownerId ||
                  Hive.box(_metaBox).get(
                        _driverCommunityWelcomeKey(state.ownerId),
                      ) !=
                      _driverCommunityPending)) {
            return const SizedBox.shrink();
          }
          final body = _DriverCommunityInvitationContent(
            phoneEnding: state.phoneEnding,
            onJoin: () => unawaited(_openInvite(state, invite)),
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

  final String phoneEnding;
  final VoidCallback onJoin;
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
            'Solicita unirte desde el WhatsApp que registraste en TukTuk '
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
