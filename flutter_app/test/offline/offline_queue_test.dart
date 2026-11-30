import 'dart:io';

import 'package:control_tuk_tuk/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory hiveDirectory;

  setUpAll(() async {
    hiveDirectory = await Directory.systemTemp.createTemp('tuktuk-offline-');
    Hive.init(hiveDirectory.path);
    await Hive.openBox('sync_queue');
  });

  tearDown(() async {
    await Hive.box('sync_queue').clear();
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  test(
    'la cola offline sobrevive al reinicio y no duplica la entidad',
    () async {
      final firstStore = SyncQueueStore();
      await firstStore.enqueue(
        entityType: SyncEntityType.dailyRecord,
        entityId: 'record-offline-1',
        action: SyncAction.upsert,
        userId: 'user-1',
        vehicleId: 'vehicle-1',
      );
      await firstStore.enqueue(
        entityType: SyncEntityType.dailyRecord,
        entityId: 'record-offline-1',
        action: SyncAction.upsert,
        userId: 'user-1',
        vehicleId: 'vehicle-1',
      );

      final storeAfterRestart = SyncQueueStore();
      final pending = storeAfterRestart.pendingForUser('user-1');

      expect(pending, hasLength(1));
      expect(pending.single.entityId, 'record-offline-1');
    },
  );

  test('una edición durante el envío permanece pendiente', () async {
    final store = SyncQueueStore();
    await store.enqueue(
      entityType: SyncEntityType.dailyRecord,
      entityId: 'record-offline-2',
      action: SyncAction.upsert,
      userId: 'user-1',
      vehicleId: 'vehicle-1',
    );
    final sent = store.pendingForUser('user-1').single;
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await store.enqueue(
      entityType: SyncEntityType.dailyRecord,
      entityId: 'record-offline-2',
      action: SyncAction.upsert,
      userId: 'user-1',
      vehicleId: 'vehicle-1',
    );

    final completed = await store.completeIfUnchanged([sent]);

    expect(completed, isEmpty);
    expect(store.pendingForUser('user-1'), hasLength(1));
  });

  test('repara puntero antiguo sin cambiar importe, cuenta ni registro', () async {
    final store = SyncQueueStore();
    await store.enqueue(
      entityType: SyncEntityType.dailyRecord, entityId: 'income',
      action: SyncAction.upsert, userId: 'user-1', vehicleId: 'retired',
    );
    final op = store.pendingForUser('user-1').single;
    final payload = <String, dynamic>{
      'id': 'income', 'userId': 'user-1', 'vehicleId': 'canonical',
      'earnings': 500, 'syncStatus': 'pending', 'deletedAt': null,
    };
    SyncOperation? repair({
      Map<String, dynamic>? data,
      Map<String, String> redirects = const {'retired': 'canonical'},
      bool remote = false, bool base = false, String user = 'user-1',
    }) => SyncQueuePolicy.repairConfirmedVehicleRedirect(
      operation: op, payload: data ?? payload, userId: user,
      redirects: redirects, remoteRecordExists: remote, hasServerBase: base,
    );
    expect(repair(redirects: {}), isNull);
    expect(repair(remote: true), isNull);
    expect(repair(base: true), isNull);
    expect(repair(user: 'other'), isNull);
    expect(repair(data: {...payload, 'userId': 'other'}), isNull);
    expect(repair(data: {...payload, 'vehicleId': 'unrelated'}), isNull);
    expect(repair(data: {...payload, 'id': 'other'}), isNull);
    expect(repair(data: {...payload, 'syncStatus': 'synced'}), isNull);
    expect(repair(data: {...payload, 'deletedAt': '2026-11-29'}), isNull);
    final repaired = repair()!;
    expect(repaired.id, op.id);
    expect(repaired.vehicleId, 'canonical');
    expect(repaired.revision, op.revision + 1);
    expect(await store.repairConfirmedVehicleRedirect(
      operation: op, repaired: repaired, stillValid: () => false,
    ), isFalse);
    expect(store.pendingForUser('user-1').single.vehicleId, 'retired');
    expect(await store.repairConfirmedVehicleRedirect(
      operation: op, repaired: repaired, stillValid: () => true,
    ), isTrue);
    final stored = store.pendingForUser('user-1').single;
    expect(SyncPayloadOwnership.matches(stored, payload), isTrue);
    expect(payload['earnings'], 500);
    expect(await store.repairConfirmedVehicleRedirect(
      operation: op, repaired: repaired, stillValid: () => true,
    ), isFalse);
    final coordinator = SyncCoordinator(queue: store, gateway: _ReconnectGateway()..calls = 1);
    final report = await coordinator.pushPending(userId: 'user-1');
    expect(report.completed, 1);
    expect(store.pendingForUser('user-1'), isEmpty);
  });

  test('al recuperar conexión sincroniza una vez y vacía la cola', () async {
    final store = SyncQueueStore();
    await store.enqueue(
      entityType: SyncEntityType.dailyRecord,
      entityId: 'record-offline-3',
      action: SyncAction.upsert,
      userId: 'user-1',
      vehicleId: 'vehicle-1',
    );
    final gateway = _ReconnectGateway();
    final coordinator = SyncCoordinator(queue: store, gateway: gateway);

    final offline = await coordinator.pushPending(userId: 'user-1');
    final online = await coordinator.pushPending(userId: 'user-1');

    expect(offline.failed, 1);
    expect(online.completed, 1);
    expect(gateway.successfulEntityIds, {'record-offline-3'});
    expect(store.pendingForUser('user-1'), isEmpty);
  });
}

class _ReconnectGateway implements RemoteSyncGateway {
  var calls = 0;
  final Set<String> successfulEntityIds = {};

  @override
  bool get isConfigured => true;

  @override
  Future<RemotePushResult> push(List<SyncOperation> operations) async {
    calls++;
    if (calls == 1) throw const TemporarySyncException('offline');
    successfulEntityIds.addAll(
      operations.map((operation) => operation.entityId),
    );
    return RemotePushResult(
      acceptedOperationIds: operations.map((operation) => operation.id).toSet(),
    );
  }

  @override
  Future<RemotePullResult> pull({
    required String userId,
    String? cursor,
    int limit = 250,
  }) async =>
      const RemotePullResult(changes: [], nextCursor: null);
}
