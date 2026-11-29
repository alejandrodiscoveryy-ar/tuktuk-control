import 'dart:io';

import 'package:control_tuk_tuk/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('routine check keeps a verified cloud green, not an active transfer', () {
    ConductorSyncIndicator status({
      bool quiet = true,
      bool failed = false,
      bool verified = true,
      int pending = 0,
      ConductorAppAccessState access = ConductorAppAccessState.allowed,
    }) => conductorSyncIndicator(
      authenticated: true, access: access, syncing: true, quiet: quiet,
      failed: failed, pending: pending, hasLastSync: verified,
    );

    expect(status(), ConductorSyncIndicator.synchronized);
    expect(status(quiet: false), ConductorSyncIndicator.syncing);
    expect(status(pending: 1), ConductorSyncIndicator.pending);
    expect(status(verified: false), ConductorSyncIndicator.pending);
    expect(status(failed: true), ConductorSyncIndicator.offline);
    expect(status(access: ConductorAppAccessState.suspended),
        ConductorSyncIndicator.offline);
  });

  test('resume only needs a routine sync for work, recovery or an overdue check', () {
    bool due({
      bool pending = false,
      bool recovery = false,
      bool failed = false,
      bool verified = true,
      Duration? since = const Duration(minutes: 1),
    }) => conductorRoutineSyncDue(
      hasPending: pending, requiresRecovery: recovery, failed: failed,
      historyVerified: verified, sinceLastSync: since,
      interval: const Duration(minutes: 30),
    );

    expect(due(), isFalse);
    expect(due(since: const Duration(minutes: 29, seconds: 59)), isFalse);
    expect(due(since: const Duration(minutes: 30)), isTrue);
    expect(due(pending: true), isTrue);
    expect(due(recovery: true), isTrue);
    expect(due(failed: true), isTrue);
    expect(due(verified: false), isTrue);
    expect(due(since: null), isTrue);
  });

  test('routine, event, retry and manual sync paths retain their contracts', () {
    final source = File('lib/data/record_store.dart').readAsStringSync();
    final ui = File('lib/presentation/screens.dart').readAsStringSync();
    expect(source, contains('runtimeConfig.duration(\'sync_interval_seconds\')'));
    expect(source, contains('runtimeConfig.duration(\'financial_audit_seconds\')'));
    expect(source, contains('if (isCurrentChannel()) unawaitedSync(routine: true)'));
    expect(source, contains('remote.changes.isNotEmpty) _showActiveSync()'));
    expect(source, contains('pendingSyncCount > 0) _showActiveSync()'));
    expect(source, contains('refreshFinancialHistory(ifStale: _quietSync)'));
    expect(source, contains('needsNewRead = !ifStale && _financialRefreshIsRoutine'));
    expect(source, contains('await _synchronizeWithSupabase(fullRefresh: recovery)'));
    expect(source, contains('await syncNow();'));
    expect(source, contains('Duration(seconds: Random().nextInt(61))'));
    expect(ui, contains('store.refreshFinancialHistory(ifStale: true)'));
    expect(ui, contains('busy || store.user == null ? null : store.syncNow'));
  });
  test('Realtime reconnection preserves incremental recovery and isolates accounts', () {
    final source = File('lib/data/record_store.dart').readAsStringSync();
    expect(source, contains('generation == _realtimeGeneration'));
    expect(source, contains('_supabase.auth.currentUser?.id == currentUser.id'));
    expect(source, contains('++_realtimeGeneration;'));
    expect(source, contains("channel('sync:\${currentUser.id}:\$generation')"));
    expect(source, contains('status == RealtimeSubscribeStatus.subscribed'));
    expect(source, contains('if (needsCatchup) unawaitedSync(routine: true)'));
    expect(source, contains('!_realtimeSubscribed,'));
    expect(source, contains('if (!isCurrentChannel()) return;'));
    expect(source, contains('if (channel != null) unawaited(_supabase.removeChannel(channel))'));
  });

}
