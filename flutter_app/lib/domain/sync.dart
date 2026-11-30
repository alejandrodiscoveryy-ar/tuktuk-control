part of '../main.dart';

enum SyncEntityType { dailyRecord, maintenance, vehicle, settings }

enum SyncAction { upsert, delete }

/// Dato local ya persistido que puede necesitar reconstruir su cola tras
/// un cierre entre guardar en Hive y encolar la operación remota.
class SyncQueueRecoveryCandidate {
  const SyncQueueRecoveryCandidate({
    required this.entityType,
    required this.entityId,
    required this.userId,
    required this.vehicleId,
    required this.status,
    required this.deleted,
  });

  final SyncEntityType entityType;
  final String entityId;
  final String userId;
  final String vehicleId;
  final SyncStatus status;
  final bool deleted;

  String get operationId => '${entityType.name}:$entityId';
  SyncAction get action => deleted ? SyncAction.delete : SyncAction.upsert;
}

abstract final class SyncQueueRecoveryPolicy {
  static Iterable<SyncQueueRecoveryCandidate> missing({
    required String userId,
    required Iterable<SyncQueueRecoveryCandidate> local,
    required Set<String> queuedIds,
  }) sync* {
    for (final candidate in local) {
      if (candidate.status != SyncStatus.pending ||
          candidate.userId != userId ||
          candidate.entityId.isEmpty ||
          candidate.vehicleId.isEmpty ||
          queuedIds.contains(candidate.operationId)) {
        continue;
      }
      // Evitar que dos versiones del mismo registro creen dos operaciones.
      queuedIds.add(candidate.operationId);
      yield candidate;
    }
  }
}

class SyncOperation {
  const SyncOperation({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.action,
    required this.userId,
    required this.vehicleId,
    required this.createdAt,
    required this.updatedAt,
    this.attempts = 0,
    this.revision = 1,
    this.lastError,
    this.previousPayload,
    this.rollbackOnLicenseRejection = false,
  });

  final String id;
  final SyncEntityType entityType;
  final String entityId;
  final SyncAction action;
  final String userId;
  final String vehicleId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int attempts;
  /// Revision monotona de la operación local. No depende del reloj del móvil.
  final int revision;
  final String? lastError;
  final Map<String, dynamic>? previousPayload;
  final bool rollbackOnLicenseRejection;

  factory SyncOperation.fromMap(Map<dynamic, dynamic> map) => SyncOperation(
        id: '${map['id']}',
        entityType: SyncEntityType.values.firstWhere(
          (value) => value.name == '${map['entityType']}',
        ),
        entityId: '${map['entityId']}',
        action: SyncAction.values.firstWhere(
          (value) => value.name == '${map['action']}',
        ),
        userId: '${map['userId']}',
        vehicleId: '${map['vehicleId']}',
        createdAt: DateTime.parse('${map['createdAt']}'),
        updatedAt: DateTime.parse('${map['updatedAt']}'),
        attempts: (map['attempts'] as num?)?.toInt() ?? 0,
        revision: (map['revision'] as num?)?.toInt() ?? 1,
        lastError: map['lastError'] == null ? null : '${map['lastError']}',
        previousPayload: map['previousPayload'] is Map
            ? Map<String, dynamic>.from(map['previousPayload'] as Map)
            : null,
        rollbackOnLicenseRejection: map['rollbackOnLicenseRejection'] == true,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'entityType': entityType.name,
        'entityId': entityId,
        'action': action.name,
        'userId': userId,
        'vehicleId': vehicleId,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'attempts': attempts,
        'revision': revision,
        'lastError': lastError,
        'previousPayload': previousPayload,
        'rollbackOnLicenseRejection': rollbackOnLicenseRejection,
      };

  SyncOperation reassign({
    required String userId,
    required String vehicleId,
  }) {
    return SyncOperation(
      id: id,
      entityType: entityType,
      entityId: entityId,
      action: action,
      userId: userId,
      vehicleId: vehicleId,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      attempts: attempts,
      revision: revision + 1,
      lastError: lastError,
      previousPayload: previousPayload,
      rollbackOnLicenseRejection: rollbackOnLicenseRejection,
    );
  }
}

abstract final class SyncQueuePolicy {
  /// Repair only stale queue metadata for a new, owned financial record.
  /// A complete cloud scan must prove the retired-to-active vehicle redirect
  /// and absence of this record. Never infer ownership or rewrite the payload.
  static SyncOperation? repairConfirmedVehicleRedirect({
    required SyncOperation operation,
    required Map<String, dynamic> payload,
    required String userId,
    required Map<String, String> redirects,
    required bool remoteRecordExists,
    required bool hasServerBase,
  }) {
    if (operation.userId != userId || userId.isEmpty ||
        (operation.entityType != SyncEntityType.dailyRecord &&
         operation.entityType != SyncEntityType.maintenance) ||
        operation.id != '${operation.entityType.name}:${operation.entityId}' ||
        operation.entityId.isEmpty ||
        operation.action != SyncAction.upsert ||
        operation.previousPayload != null ||
        remoteRecordExists || hasServerBase ||
        payload['deletedAt'] != null ||
        payload['syncStatus'] != SyncStatus.pending.name) {
      return null;
    }
    final canonical = redirects[operation.vehicleId];
    if (canonical == null || canonical.isEmpty ||
        canonical == operation.vehicleId ||
        redirects.containsKey(canonical)) {
      return null;
    }
    final repaired = operation.reassign(userId: userId, vehicleId: canonical);
    return SyncPayloadOwnership.matches(repaired, payload) ? repaired : null;
  }

  static bool canComplete(SyncOperation sent, SyncOperation current) =>
      sent.id == current.id &&
      sent.revision == current.revision &&
      sent.userId == current.userId &&
      sent.vehicleId == current.vehicleId &&
      sent.action == current.action &&
      !current.updatedAt.isAfter(sent.updatedAt);

  static SyncOperation consolidate(
    SyncOperation? existing,
    SyncOperation incoming,
  ) {
    if (existing == null) return incoming;
    return SyncOperation(
      id: existing.id,
      entityType: incoming.entityType,
      entityId: incoming.entityId,
      action: incoming.action,
      userId: incoming.userId,
      vehicleId: incoming.vehicleId,
      createdAt: existing.createdAt,
      updatedAt: incoming.updatedAt,
      revision: existing.revision + 1,
      previousPayload: existing.previousPayload ?? incoming.previousPayload,
      rollbackOnLicenseRejection: existing.rollbackOnLicenseRejection ||
          incoming.rollbackOnLicenseRejection,
    );
  }
}



abstract final class SyncMultiDeviceConflictPolicy {
  /// Compara datos de negocio contra la última versión conocida antes
  /// de editar. Una versión remota igual a esa base no es un conflicto.
  /// Sin base previa, un identificador ya existente en remoto exige revisión.
  static bool remoteDivergedFromBase({
    required SyncEntityType entityType,
    required Map<String, dynamic>? previousPayload,
    required Map<String, dynamic> localPayload,
    required Map<String, dynamic> remotePayload,
  }) {
    final remoteFingerprint = jsonEncode(_canonical(remotePayload, entityType));
    // Una fila idéntica que ya esté en nube es un reenvío, no un conflicto.
    if (jsonEncode(_canonical(localPayload, entityType)) == remoteFingerprint) {
      return false;
    }
    if (previousPayload == null) return true;
    return jsonEncode(_canonical(previousPayload, entityType)) !=
        remoteFingerprint;
  }

  static Object? _canonical(Object? value, SyncEntityType entityType) {
    if (value is Map && entityType == SyncEntityType.settings) {
      dynamic displayName = value['profileDisplayName'];
      if (displayName == null) {
        for (final entry in value.entries) {
          if (entry.key.toString().startsWith('profileDisplayName:')) {
            displayName = entry.value;
            break;
          }
        }
      }
      return <String, Object?>{
        'maintenanceIntervalKm':
            (value['maintenanceIntervalKm'] as num?)?.toDouble(),
        'preferredCurrency': value['preferredCurrency']?.toString(),
        'preferredLanguage': value['preferredLanguage']?.toString(),
        'preferredTheme': value['preferredTheme']?.toString(),
        'profileDisplayName': displayName?.toString(),
      };
    }
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).where((key) =>
          key != 'syncStatus' &&
          key != 'updatedAt' &&
          key != 'deviceId' &&
          (entityType != SyncEntityType.vehicle || key != 'vehicleId')).toList()
        ..sort();
      return <String, Object?>{
        for (final key in keys) key: _canonical(value[key], entityType),
      };
    }
    if (value is List) {
      return value.map((item) => _canonical(item, entityType)).toList();
    }
    return value;
  }
}

abstract final class SyncPayloadOwnership {
  /// No subir a la cuenta activa datos locales que pertenecen a otra cuenta
  /// o que ya fueron reasignados a otro vehículo o identificador.
  static bool matches(
    SyncOperation operation,
    Map<String, dynamic> payload,
  ) =>
      payload['id']?.toString() == operation.entityId &&
      payload['userId']?.toString() == operation.userId &&
      // VehicleProfile.toMap no incluye vehicleId: su id es el vehículo.
      (operation.entityType == SyncEntityType.vehicle
          ? operation.vehicleId == operation.entityId
          : payload['vehicleId']?.toString() == operation.vehicleId) &&
      operation.userId.isNotEmpty &&
      operation.vehicleId.isNotEmpty;
}

/// Converts an owned local entity to the CAS wire format without changing Hive.
Map<String, dynamic> syncCasWirePayload(
  SyncOperation operation,
  Map<String, dynamic> payload,
) {
  if (!SyncPayloadOwnership.matches(operation, payload)) {
    throw StateError('SYNC_PAYLOAD_OWNERSHIP_MISMATCH');
  }
  return operation.entityType == SyncEntityType.vehicle
      ? {...payload, 'vehicleId': operation.vehicleId}
      : Map<String, dynamic>.from(payload);
}

/// Recovery may replace an acknowledged cache entry, never an unsent edit.
abstract final class HistoryRecoveryPolicy {
  static bool canRepair({
    required bool fullRefresh,
    required SyncStatus localStatus,
    required bool queued,
    required String localUserId,
    required String localVehicleId,
    required RemoteChange remote,
    Map<String, String> vehicleRedirects = const {},
  }) => fullRefresh &&
      localStatus == SyncStatus.synced &&
      !queued &&
      localUserId == remote.userId &&
      (localVehicleId == remote.vehicleId ||
          vehicleRedirects[localVehicleId] == remote.vehicleId);

  /// Independent cloud read may repair only an acknowledged local copy or
  /// import a missing one. A newer acknowledged server version or a local
  /// operation always takes precedence over this possibly stale read.
  static bool canImportVerifiedRow({
    required RemoteChange remote,
    required bool queued,
    required SyncStatus? localStatus,
    required String? localUserId,
    required String? localVehicleId,
    required int? localServerVersion,
    Map<String, String> vehicleRedirects = const {},
  }) {
    if (queued || (localServerVersion != null &&
        (remote.serverVersion == null || localServerVersion > remote.serverVersion!))) {
      return false;
    }
    if (localStatus == null) return true;
    return canRepair(fullRefresh: true, localStatus: localStatus,
      queued: queued, localUserId: localUserId ?? '',
      localVehicleId: localVehicleId ?? '', remote: remote,
      vehicleRedirects: vehicleRedirects);
  }

  /// A retired vehicle row is an explicit redirect only when its server
  /// vehicle_id points to a distinct, live vehicle of this same account.
  /// Never infer a redirect from names, registrations, or a single live vehicle.
  static Map<String, String> confirmedVehicleRedirects(
    Iterable<RemoteChange> changes, String userId,
  ) {
    final vehicles = <String, RemoteChange>{};
    for (final change in changes) {
      if (change.userId == userId &&
          change.entityType == SyncEntityType.vehicle) {
        vehicles[change.entityId] = change;
      }
    }
    return {
      for (final old in vehicles.values)
        if (old.deletedAt != null &&
            old.entityId != old.vehicleId &&
            vehicles[old.vehicleId]?.deletedAt == null &&
            vehicles.containsKey(old.vehicleId) &&
            vehicles[old.vehicleId]!.vehicleId == old.vehicleId)
          old.entityId: old.vehicleId,
    };
  }

  static String key(SyncEntityType type, String id) => '${type.name}:$id';

  /// A previously acknowledged live row absent from the full server scan
  /// is an unresolved discrepancy, not permission to delete local data.
  static bool missingAcknowledgedRow({
    required bool deleted,
    required SyncStatus status,
    required bool queued,
    required bool seenInCloud,
  }) => !deleted && status == SyncStatus.synced && !queued && !seenInCloud;
}

abstract final class SyncReceiptPolicy {
  /// Un acuse antiguo no debe cambiar el estado de una edición nueva.
  static bool canMarkSynced({
    required SyncOperation operation,
    required String localUserId,
    required String localVehicleId,
    required SyncStatus localStatus,
    required bool stillQueued,
  }) =>
      !stillQueued &&
      (localStatus == SyncStatus.pending ||
          localStatus == SyncStatus.localOnly) &&
      localUserId == operation.userId &&
      localVehicleId == operation.vehicleId;
}

abstract interface class SyncQueueRepository {
  List<SyncOperation> pendingForUser(
    String userId, {
    int limit = 50,
    Set<String> excludedOperationIds = const <String>{},
  });

  Future<void> complete(Iterable<String> operationIds);

  Future<Set<String>> completeIfUnchanged(
    Iterable<SyncOperation> operations,
  );

  Future<void> markFailed(
    Iterable<String> operationIds,
    String error,
  );
}

class RemotePushResult {
  const RemotePushResult({
    required this.acceptedOperationIds,
    this.rejectedOperations = const {},
    this.remoteWins = const [],
  });

  final Set<String> acceptedOperationIds;
  final Map<String, String> rejectedOperations;
  final List<RemoteChange> remoteWins;
}

class RemotePullResult {
  const RemotePullResult({
    required this.changes,
    required this.nextCursor,
    this.hasMore = false,
  });

  final List<RemoteChange> changes;
  final String? nextCursor;
  final bool hasMore;
}

class RemoteSyncCursor {
  const RemoteSyncCursor({
    required this.updatedAt,
    required this.entityType,
    required this.entityId,
    this.isLegacy = false,
    this.serverSeq,
  });

  final DateTime updatedAt;
  final String entityType;
  final String entityId;
  final bool isLegacy;
  final int? serverSeq;

  factory RemoteSyncCursor.fromChange(RemoteChange change) => RemoteSyncCursor(
        updatedAt: change.updatedAt.toUtc(),
        entityType: change.entityType.name,
        entityId: change.entityId,
        serverSeq: change.serverSeq,
      );

  static RemoteSyncCursor? tryParse(String? value) {
    if (value == null || value.isEmpty) return null;
    try {
      final decoded = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(value))),
      );
      if (decoded is! Map) return null;
      final seq = (decoded['serverSeq'] as num?)?.toInt();
      if (decoded['version'] == 2 && seq != null && seq >= 0) {
        return RemoteSyncCursor(
          updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          entityType: '${decoded['entityType'] ?? ''}',
          entityId: '${decoded['entityId'] ?? ''}',
          serverSeq: seq,
        );
      }
      final updatedAt = DateTime.tryParse('${decoded['updatedAt']}');
      if (updatedAt == null) return null;
      return RemoteSyncCursor(
        updatedAt: updatedAt.toUtc(),
        entityType: '${decoded['entityType'] ?? ''}',
        entityId: '${decoded['entityId'] ?? ''}',
      );
    } catch (_) {
      final legacyTimestamp = DateTime.tryParse(value);
      return legacyTimestamp == null
          ? null
          : RemoteSyncCursor(
              updatedAt: legacyTimestamp.toUtc(),
              entityType: '',
              entityId: '',
              isLegacy: true,
            );
    }
  }

  String encode() => base64Url.encode(
        utf8.encode(
          jsonEncode(serverSeq == null
              ? {
                  'version': 1,
                  'updatedAt': updatedAt.toUtc().toIso8601String(),
                  'entityType': entityType,
                  'entityId': entityId,
                }
              : {
                  'version': 2,
                  'serverSeq': serverSeq,
                  'entityType': entityType,
                  'entityId': entityId,
                }),
        ),
      );
}

class RemoteChange {
  const RemoteChange({
    required this.entityType,
    required this.entityId,
    required this.userId,
    required this.vehicleId,
    required this.updatedAt,
    required this.deviceId,
    required this.payload,
    this.deletedAt,
    this.serverVersion,
    this.serverSeq,
  });

  final SyncEntityType entityType;
  final String entityId;
  final String userId;
  final String vehicleId;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String deviceId;
  final Map<String, dynamic> payload;
  final int? serverVersion;
  final int? serverSeq;
}

abstract interface class RemoteSyncGateway {
  bool get isConfigured;

  Future<RemotePushResult> push(List<SyncOperation> operations);

  Future<RemotePullResult> pull({
    required String userId,
    String? cursor,
    int limit = 250,
  });
}

enum ConflictWinner { local, remote }

class ConflictCandidate {
  const ConflictCandidate({
    required this.updatedAt,
    required this.deviceId,
    this.deletedAt,
  });

  final DateTime updatedAt;
  final DateTime? deletedAt;
  final String deviceId;
}

abstract final class ConflictResolver {
  static ConflictWinner resolve({
    required ConflictCandidate local,
    required ConflictCandidate remote,
  }) {
    if (local.updatedAt.isAfter(remote.updatedAt)) return ConflictWinner.local;
    if (remote.updatedAt.isAfter(local.updatedAt)) {
      return ConflictWinner.remote;
    }
    if (local.deletedAt != null && remote.deletedAt == null) {
      return ConflictWinner.local;
    }
    if (remote.deletedAt != null && local.deletedAt == null) {
      return ConflictWinner.remote;
    }
    return local.deviceId.compareTo(remote.deviceId) >= 0
        ? ConflictWinner.local
        : ConflictWinner.remote;
  }
}

class SyncRunReport {
  const SyncRunReport({
    required this.attempted,
    required this.completed,
    required this.failed,
    this.skippedBecauseUnconfigured = false,
    this.pendingRemaining = false,
    this.sendablePendingRemaining = false,
    this.completedOperationIds = const {},
    this.blockedByLicense = false,
    this.blockedOperationIds = const {},
    this.remoteWins = const [],
  });

  final int attempted;
  final int completed;
  final int failed;
  final bool skippedBecauseUnconfigured;
  final bool pendingRemaining;
  final bool sendablePendingRemaining;
  final Set<String> completedOperationIds;
  final bool blockedByLicense;
  final Set<String> blockedOperationIds;
  final List<RemoteChange> remoteWins;
}

class TemporarySyncException implements Exception {
  const TemporarySyncException(this.cause);

  final Object cause;

  @override
  String toString() => 'TemporarySyncException($cause)';
}
