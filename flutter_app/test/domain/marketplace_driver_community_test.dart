import 'package:control_tuk_tuk/main.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Synthetic token only. Tests never open the link.
  const token = 'testOnlyNoRealInvite2026';
  const link = 'https://chat.whatsapp.com/$token';

  test('validates and canonicalizes only actual WhatsApp invite URLs', () {
    expect(
      marketplaceDriverCommunityInviteUri(' $link?s=cl&p=a '),
      Uri.parse(link),
    );
    for (final invalid in <Object?>[
      null,
      false,
      '',
      'http://chat.whatsapp.com/$token',
      'https://chat.whatsapp.com.example.org/$token',
      'https://other@chat.whatsapp.com/$token',
      'https://chat.whatsapp.com:8443/$token',
      '$link#fragment',
      '$link/other',
      'https://chat.whatsapp.com/',
      'https://chat.whatsapp.com/bad',
      'javascript:alert(1)',
    ]) {
      expect(marketplaceDriverCommunityInviteUri(invalid), isNull,
          reason: '$invalid');
    }
  });

  test('only the last four digits of confirmed-form profile numbers surface', () {
    expect(marketplaceDriverCommunityPhoneEnding(' +5350000123 '), '0123');
    expect(marketplaceDriverCommunityPhoneEnding('50000123'), isNull);
    expect(marketplaceDriverCommunityPhoneEnding('+535000x123'), isNull);
    expect(marketplaceDriverCommunityPhoneEnding(null), isNull);
  });

  test('welcome requires its own number and expires at exactly 72 hours', () {
    final approved = DateTime.utc(2026, 12, 21, 15);
    final expiry = approved.add(const Duration(hours: 72));
    final deadline = marketplaceDriverCommunityNewWelcomeDeadline(
      firstApprovalObservedAt: approved,
      existingState: null,
    );
    expect(deadline, expiry.millisecondsSinceEpoch);
    bool show(Object? state, {
      DateTime? now,
      String? ending = '0123',
      bool dismissed = false,
    }) =>
        marketplaceDriverCommunityWelcomeCanShow(
          phoneEnding: ending,
          storedState: state,
          dismissedInView: dismissed,
          now: now ?? approved,
        );
    expect(show(deadline), isTrue);
    expect(show(deadline, now: expiry.subtract(const Duration(milliseconds: 1))),
        isTrue);
    expect(show(deadline, now: expiry), isFalse);
    expect(show(deadline, now: expiry.add(const Duration(milliseconds: 1))),
        isFalse);
    expect(show(deadline, ending: null), isFalse);
    expect(show(deadline, dismissed: true), isFalse);
    expect(show('consumed'), isFalse);
    expect(show(null), isFalse);

    expect(marketplaceDriverCommunityNewWelcomeDeadline(
      firstApprovalObservedAt: expiry,
      existingState: deadline,
    ), isNull, reason: 'A later registration cannot reset the first deadline.');
    expect(marketplaceDriverCommunityNewWelcomeDeadline(
      firstApprovalObservedAt: null,
      existingState: null,
    ), isNull, reason: 'A draft or an existing driver cannot create a deadline.');
    expect(marketplaceDriverCommunityNewWelcomeDeadline(
      firstApprovalObservedAt: expiry,
      existingState: 'consumed',
    ), isNull, reason: 'An explicit dismissal is permanent for this browser.');
  });

  test('only real, nonsuspended Conductor records qualify', () {
    bool eligible({bool exists = true, bool suspended = false, String status = 'active'}) =>
        marketplaceDriverCommunityProfileEligible(
          MarketplaceOnboarding.fromMap({
            'driver_profile_exists': exists,
            'driver_suspended': suspended,
            'driver_status': status,
          }),
        );

    expect(eligible(), isTrue);
    expect(eligible(status: 'incomplete'), isTrue);
    expect(eligible(status: 'suspended'), isFalse);
    expect(eligible(status: 'blocked'), isFalse);
    expect(eligible(suspended: true), isFalse);
    expect(eligible(exists: false), isFalse);
  });

  test('production community stays restricted to web and native Android', () {
    for (final platform in TargetPlatform.values) {
      expect(
        marketplaceDriverCommunityPlatformEnabled(
          web: false,
          targetPlatform: platform,
        ),
        platform == TargetPlatform.android,
      );
      expect(
        marketplaceDriverCommunityPlatformEnabled(
          web: true,
          targetPlatform: platform,
        ),
        isTrue,
      );
    }
  });

  test('Más accepts incomplete records but Inicio requires active and a valid URL', () {
    final invite = Uri.parse(link);
    bool canShow({
      bool web = true,
      TargetPlatform platform = TargetPlatform.iOS,
      bool accessAllowed = true,
      bool welcome = false,
      bool active = true,
      String? storeUser = 'driver-a',
      String? session = 'driver-a',
      String? profileOwner = 'driver-a',
      bool hasConfig = true,
    }) =>
        marketplaceDriverCommunityCanShow(
          platformEnabled: marketplaceDriverCommunityPlatformEnabled(
            web: web,
            targetPlatform: platform,
          ),
          accessAllowed: accessAllowed,
          welcome: welcome,
          driverActive: active,
          profileOwnerId: profileOwner,
          activeStoreUserId: storeUser,
          sessionUserId: session,
          invite: hasConfig ? invite : null,
        );

    expect(canShow(), isTrue);
    expect(canShow(active: false), isTrue);
    expect(canShow(active: false, hasConfig: false), isTrue);
    expect(canShow(welcome: true), isTrue);
    expect(canShow(welcome: true, active: false), isFalse);
    expect(canShow(welcome: true, hasConfig: false), isFalse);
    expect(canShow(web: false), isFalse);
    expect(canShow(web: false, platform: TargetPlatform.android), isTrue);
    expect(canShow(web: false, platform: TargetPlatform.android, active: false), isTrue);
    expect(canShow(web: false, platform: TargetPlatform.android, session: null), isFalse);
    expect(canShow(web: false, platform: TargetPlatform.android, session: 'other'), isFalse);
    expect(canShow(web: false, platform: TargetPlatform.android, accessAllowed: false), isFalse);
    expect(canShow(web: false, platform: TargetPlatform.android, welcome: true), isTrue);
    expect(canShow(web: false, platform: TargetPlatform.android, welcome: true, active: false), isFalse);
    expect(canShow(web: false, platform: TargetPlatform.android, welcome: true, hasConfig: false), isFalse);
    expect(canShow(accessAllowed: false), isFalse);
    expect(canShow(storeUser: 'driver-b'), isFalse);
    expect(canShow(session: 'driver-b'), isFalse);
    expect(canShow(session: null), isFalse);
    expect(canShow(profileOwner: null), isFalse);
  });
}
