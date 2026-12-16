import 'package:geolocator/geolocator.dart' show LocationAccuracy, Position;
import 'runtime_config.dart';

// Contrato GPS independiente de widgets, servicios y datos del conductor.
// Mantiene los umbrales existentes; no cambia frecuencia, permisos o llamadas.
enum MarketplaceGpsIssue { locationDisabled, permissionDenied, permissionDeniedForever, deliveryFailed, invalidTime, shiftRejected, staleFix }

MarketplaceGpsIssue marketplaceGpsDeliveryIssue(Object error) {
  final detail = error.toString();
  if (detail.contains('DRIVER_LOCATION_TIMESTAMP_INVALID')) {
    return MarketplaceGpsIssue.invalidTime;
  }
  if (detail.contains('DRIVER_LOCATION_NOT_ALLOWED')) {
    return MarketplaceGpsIssue.shiftRejected;
  }
  if (detail.contains('DRIVER_LOCATION_STALE_FIX_REJECTED')) {
    return MarketplaceGpsIssue.staleFix;
  }
  return MarketplaceGpsIssue.deliveryFailed;
}

/// Only repeated server rejections require a cooldown. Normal network
/// failures keep the existing GPS sampling policy.
Duration marketplaceGpsRejectionDelay(MarketplaceGpsIssue issue, int failures) {
  if (issue == MarketplaceGpsIssue.deliveryFailed) return Duration.zero;
  if (issue == MarketplaceGpsIssue.staleFix) return const Duration(seconds: 5);
  final first = issue == MarketplaceGpsIssue.shiftRejected ? 60 : 15;
  return Duration(seconds: (first << failures.clamp(0, 3).toInt()).clamp(0, 180).toInt());
}

bool marketplaceGpsNeedsAttention({
  required bool locationExpected,
  required DateTime? lastConfirmedAt,
  required DateTime nowUtc,
  required bool hasFailure,
  bool activeService = false,
}) {
  if (!locationExpected) return false;
  if (hasFailure || lastConfirmedAt == null) return true;
  final age = nowUtc.toUtc().difference(lastConfirmedAt.toUtc());
  // En una carrera, el pasajero deja de tener posicion GPS en vivo al
  // minuto. Avisar al conductor antes de los 5 minutos de la jornada idle.
  final maxAge = activeService
      ? const Duration(seconds: 75)
      : const Duration(minutes: 5);
  return age.isNegative || age > maxAge;
}

/// Reiniciar solamente un flujo GPS bloqueado, sin bucles ni reinicios
/// repetidos. Esta funcion NO autoriza servicios desde segundo plano.
bool marketplaceGpsForegroundRecoveryDue({
  required bool foreground,
  required bool locationExpected,
  required bool activeService,
  required bool permissionOrSensorBlocked,
  required DateTime? lastConfirmedAt,
  required DateTime? lastAttemptAt,
  required DateTime nowUtc,
}) {
  if (!foreground || !locationExpected || permissionOrSensorBlocked) {
    return false;
  }
  final now = nowUtc.toUtc();
  final maxAge = activeService
      ? const Duration(seconds: 90)
      : const Duration(minutes: 5);
  if (lastConfirmedAt != null) {
    final age = now.difference(lastConfirmedAt.toUtc());
    if (age < maxAge) return false;
  }
  if (lastAttemptAt != null) {
    final elapsed = now.difference(lastAttemptAt.toUtc());
    if (elapsed < (activeService
        ? const Duration(minutes: 2)
        : const Duration(minutes: 5))) {
      return false;
    }
  }
  return true;
}

/// A rejected shift is authoritative. A timeout or an old fix is not.
bool marketplaceStopIdleGpsAfterRejection({
  required MarketplaceGpsIssue issue,
  required bool idleServiceRunning,
  required bool background,
  required bool activeRide,
  required bool changingAvailability,
}) => issue == MarketplaceGpsIssue.shiftRejected &&
    idleServiceRunning && background && !activeRide && !changingAvailability;

/// A one-shot read may use an existing foreground service. It must never
/// create a service, request permissions or turn on a stopped shift.
bool marketplaceBackgroundReadDue({
  required bool serviceRunning,
  required bool blocked,
  required DateTime? confirmedOrStarted,
  required DateTime? attempted,
  required DateTime now,
  required bool activeRide,
}) {
  if (!serviceRunning || blocked || confirmedOrStarted == null) return false;
  final gap = activeRide ? const Duration(seconds: 90) : const Duration(minutes: 5);
  final retry = activeRide ? const Duration(minutes: 2) : const Duration(minutes: 5);
  return now.difference(confirmedOrStarted) >= gap &&
      (attempted == null || now.difference(attempted) >= retry);
}

String marketplaceGpsStatusText({
  required MarketplaceGpsIssue? issue,
  required DateTime? confirmedOrStarted,
  required DateTime now,
  required bool activeRide,
  required bool powerSaving,
}) {
  final age = confirmedOrStarted == null
      ? Duration.zero : now.difference(confirmedOrStarted);
  final prefix = !activeRide && age >= const Duration(minutes: 15)
      ? 'Disponibilidad sin confirmar. ' : '';
  final hint = powerSaving && age >= const Duration(minutes: 5)
      ? ' Ahorro de batería activo. Revisa las restricciones de TukTuk.' : '';
  return prefix + marketplaceGpsWarningMessage(issue) + hint;
}

class MarketplaceOperationalLocationPolicy {
  static const availableSampleInterval = Duration(minutes: 2);
  static const availableHeartbeatInterval = Duration(seconds: 120);
  static const activeSampleInterval = Duration(seconds: 15);
  static const availableStreamInterval = Duration(seconds: 60);
  static const activeHeartbeatInterval = Duration(seconds: 30);

  static const availableDistanceMeters = 75.0;
  static const activeDistanceMeters = 15.0;

  static bool isActiveServiceStatus(String status) {
    return status == 'accepted' ||
        status == 'en_route' ||
        status == 'pickup' ||
        status == 'in_progress' ||
        status == 'incident';
  }

  static Duration sampleInterval({required bool activeService, Map<String, int>? motion}) =>
      Duration(seconds: _motionValue(activeService ? 'active_sample_seconds' : 'available_sample_seconds', motion));

  static Duration streamInterval({required bool activeService, Map<String, int>? motion}) =>
      Duration(seconds: _motionValue(activeService ? 'active_sample_seconds' : 'available_stream_seconds', motion));

  // El navegador solo se actualiza mientras esta vivo; Android usa servicio GPS.
  static bool usesContinuousStream({
    required bool isAndroid,
    required bool activeService,
  }) => isAndroid || activeService;

  static Duration heartbeatInterval({required bool activeService, Map<String, int>? motion}) =>
      Duration(seconds: _motionValue(activeService ? 'active_heartbeat_seconds' : 'available_heartbeat_seconds', motion));

  static Duration failureRetryDelay({required bool activeService}) =>
      activeService ? const Duration(seconds: 30) : const Duration(minutes: 1);

  static double distanceThresholdMeters({required bool activeService, Map<String, int>? motion}) =>
      _motionValue(activeService ? 'active_distance_meters' : 'available_distance_meters', motion).toDouble();

  static int _motionValue(String key, Map<String, int>? motion) =>
      motion?[key] ?? motionConfig.value(key);

  static bool shouldReadLastKnownPosition({
    required bool activeService,
    required bool isWeb,
  }) =>
      !activeService && !isWeb;

  static LocationAccuracy accuracy({required bool activeService}) =>
      activeService ? LocationAccuracy.high : LocationAccuracy.medium;

  // No enviar coordenadas atrasadas por cortes de red, cache o sensores.
  // El margen de 5 s tolera pequeñas diferencias de reloj entre capas.
  static bool isFreshStreamFix({
    required DateTime capturedAt,
    required DateTime nowUtc,
    required bool activeService,
  }) {
    final age = nowUtc.toUtc().difference(capturedAt.toUtc());
    final maxAge = activeService
        ? const Duration(seconds: 45)
        : const Duration(minutes: 2);
    return age >= const Duration(seconds: -5) && age <= maxAge;
  }

  // Validaciones puras reutilizables por el muestreo web y Android.
  static double? safeMetric(
    double value, {
    required double min,
    required double max,
  }) {
    if (!value.isFinite || value < min || value > max) return null;
    return value;
  }

  static bool cachedPositionUsable(Position position, DateTime nowUtc) {
    final timestamp = position.timestamp.toUtc();
    final age = nowUtc.difference(timestamp);
    return !age.isNegative &&
        age <= const Duration(seconds: 90) &&
        position.accuracy.isFinite &&
        position.accuracy >= 0 &&
        position.accuracy <= 500;
  }
}

// El texto permanece fuera de la pantalla; no modifica el estado GPS.
String marketplaceGpsWarningMessage(MarketplaceGpsIssue? issue) => switch (issue) {
  MarketplaceGpsIssue.locationDisabled =>
    'GPS desactivado. Activa la ubicación y toca para comprobar.',
  MarketplaceGpsIssue.permissionDenied =>
    'TUKTUK no tiene permiso GPS. Autorízalo para compartir tu ubicación.',
  MarketplaceGpsIssue.permissionDeniedForever =>
    'Permiso GPS bloqueado. Toca para abrir los ajustes del teléfono.',
  MarketplaceGpsIssue.invalidTime =>
    'Hora GPS inválida. Activa la fecha y hora automáticas y toca para reintentar.',
  MarketplaceGpsIssue.shiftRejected =>
    'Ubicación no autorizada. Toca para comprobar tu jornada y vehículo.',
  MarketplaceGpsIssue.staleFix =>
    'Ubicación atrasada. Esperando una lectura nueva del GPS.',
  MarketplaceGpsIssue.deliveryFailed =>
    'Ubicación sin confirmar. Comprueba tu conexión y toca para reintentar.',
  null => 'GPS sin confirmar. Toca para comprobar la ubicación.',
};
