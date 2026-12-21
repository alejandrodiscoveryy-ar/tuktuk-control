import 'package:control_tuk_tuk/main.dart';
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

  test('welcome requires a pending registration and its own valid number', () {
    bool show(Object? state, {String? ending = '0123', bool dismissed = false}) =>
        marketplaceDriverCommunityWelcomeCanShow(
          phoneEnding: ending,
          storedState: state,
          dismissedInView: dismissed,
        );
    expect(show('pending'), isTrue);
    expect(show('pending', ending: null), isFalse);
    expect(show('pending', dismissed: true), isFalse);
    expect(show('consumed'), isFalse);
    expect(show(null), isFalse);
  });

  test('web, configured invite and the same eligible account are required', () {
    final invite = Uri.parse(link);
    bool canShow({
      bool web = true,
      bool agencyAllowed = true,
      String? storeUser = 'driver-a',
      String? session = 'driver-a',
      String? profileOwner = 'driver-a',
      bool hasConfig = true,
    }) =>
        marketplaceDriverCommunityCanShow(
          web: web,
          agencyAllowed: agencyAllowed,
          profileOwnerId: profileOwner,
          activeStoreUserId: storeUser,
          sessionUserId: session,
          invite: hasConfig ? invite : null,
        );

    expect(canShow(), isTrue);
    expect(canShow(web: false), isFalse);
    expect(canShow(agencyAllowed: false), isFalse);
    expect(canShow(hasConfig: false), isFalse);
    expect(canShow(storeUser: 'driver-b'), isFalse);
    expect(canShow(session: 'driver-b'), isFalse);
    expect(canShow(session: null), isFalse);
    expect(canShow(profileOwner: null), isFalse);
  });
}
