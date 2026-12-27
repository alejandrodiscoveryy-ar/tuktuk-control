import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('periodic referral reads only occur while the referral view is open', () {
    final store = File('lib/data/record_store.dart').readAsStringSync();
    final shell = File('lib/presentation/marketplace_shell.dart').readAsStringSync();
    final jobs = File('lib/presentation/marketplace_jobs.dart').readAsStringSync();
    expect(store, contains('if (_referralViewsOpen > 0) unawaited(loadReferrals())'));
    expect(store, contains('user != null && _referralViewsOpen > 0'));
    expect(store, contains('_referralCacheUserId == currentUser.id'));
    expect(store, contains('_syncClock.elapsed - lastRead < _referralCacheTtl'));
    expect(store, contains('await refreshReferralsAndLicense()'));
    for (final navigation in [shell, jobs]) {
      expect(navigation, contains('beginReferralView()'));
      expect(navigation, contains('whenComplete(store.endReferralView)'));
    }
  });
}
