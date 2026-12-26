part of '../main.dart';

bool _openScheduledUuid(String? value) => value != null &&
    RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
            caseSensitive: false).hasMatch(value);

int? _openScheduledInteger(Object? raw) {
  final n = raw is num ? raw : num.tryParse(raw?.toString() ?? '');
  return n != null && n.isFinite && n == n.toInt() ? n.toInt() : null;
}

DateTime? _openScheduledInstant(Object? raw) {
  final value = raw?.toString();
  if (value == null ||
      !RegExp(r'(Z|[+-][0-9]{2}:[0-9]{2})$', caseSensitive: false)
          .hasMatch(value)) {
    return null;
  }
  return DateTime.tryParse(value)?.toUtc();
}

String? _openScheduledLocalLabel(Object? raw) {
  final value = raw?.toString().trim();
  if (value == null ||
      !RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}[ T][0-9]{2}:[0-9]{2}(:[0-9]{2})?$')
          .hasMatch(value) ||
      DateTime.tryParse(value) == null) {
    return null;
  }
  return value.replaceFirst('T', ' ');
}

/// Only the deliberately coarse public offer fields reach the conductor UI.
/// Never retain address, contact, job or customer fields from an offer payload.
class MarketplaceOpenScheduledOffer {
  const MarketplaceOpenScheduledOffer({
    required this.id,
    required this.pickupAt,
    required this.pickupLocal,
    required this.claimDeadline,
    required this.deadlineLocal,
    required this.originArea,
    required this.destinationArea,
    required this.passengerCount,
    required this.stopCount,
    required this.vehicleCode,
    required this.distanceKm,
    required this.durationMinutes,
    required this.priceCup,
  });

  final String id;
  final DateTime pickupAt;
  final String pickupLocal;
  final DateTime claimDeadline;
  final String deadlineLocal;
  final String originArea;
  final String destinationArea;
  final int passengerCount;
  final int stopCount;
  final String vehicleCode;
  final double distanceKm;
  final int durationMinutes;
  final int priceCup;

  bool currentAt(DateTime now) =>
      claimDeadline.isAfter(now.toUtc()) && pickupAt.isAfter(now.toUtc());

  bool compatibleWith(MarketplaceVehicle? vehicle) =>
      vehicle != null &&
      vehicle.id.isNotEmpty &&
      vehicle.isActive &&
      vehicle.onboardingComplete &&
      vehicle.marketplaceStatus == 'active' &&
      vehicle.categoryCode == vehicleCode &&
      vehicle.services.contains('passenger') &&
      (vehicle.passengerCapacity ?? 0) >= passengerCount;

  static MarketplaceOpenScheduledOffer? fromMap(Map<dynamic, dynamic> map) {
    final id = _marketText(map['id']);
    final pickup = _openScheduledInstant(map['pickup_at']);
    final pickupLocal = _openScheduledLocalLabel(map['pickup_local']);
    final deadline = _openScheduledInstant(map['claim_deadline']);
    final deadlineLocal = _openScheduledLocalLabel(map['deadline_local']);
    final origin = _marketText(map['origin_area']);
    final destination = _marketText(map['destination_area']);
    final vehicle = _marketText(map['vehicle_code']);
    // This flow is certified only for ordinary physical categories. Never
    // reinterpret a commercial-tier offer as an ordinary light car.
    if (_marketText(map['commercial_tier']) != null ||
        vehicle == 'comfort' || vehicle == 'confort') {
      return null;
    }
    final passengers = _openScheduledInteger(map['passenger_count']);
    final stops = _openScheduledInteger(map['stop_count']);
    final km = double.tryParse(map['distance_km']?.toString() ?? '');
    final minutes = _openScheduledInteger(map['duration_minutes']);
    final price = _openScheduledInteger(map['price_cup']);

    if (id == null ||
        !_openScheduledUuid(id) ||
        pickup == null ||
        deadline == null ||
        !deadline.isBefore(pickup) ||
        pickupLocal == null ||
        deadlineLocal == null ||
        origin == null ||
        origin.isEmpty ||
        origin.length > 120 ||
        destination == null ||
        destination.isEmpty ||
        destination.length > 120 ||
        vehicle == null ||
        vehicle.isEmpty ||
        passengers == null ||
        passengers < 1 ||
        passengers > 100 ||
        stops == null ||
        stops < 0 ||
        stops > 20 ||
        km == null ||
        !km.isFinite ||
        km <= 0 ||
        km > 500 ||
        minutes == null ||
        minutes < 1 ||
        minutes > 720 ||
        price == null ||
        price < 1 ||
        price > 100000) {
      return null;
    }
    return MarketplaceOpenScheduledOffer(
      id: id,
      pickupAt: pickup,
      pickupLocal: pickupLocal,
      claimDeadline: deadline,
      deadlineLocal: deadlineLocal,
      originArea: origin,
      destinationArea: destination,
      passengerCount: passengers,
      stopCount: stops,
      vehicleCode: vehicle,
      distanceKm: km,
      durationMinutes: minutes,
      priceCup: price,
    );
  }
}

List<MarketplaceOpenScheduledOffer> marketplaceCurrentOpenScheduledOffers(
  List<MarketplaceOpenScheduledOffer> rows, {
  required DateTime now,
  MarketplaceVehicle? vehicle,
}) {
  final byId = <String, MarketplaceOpenScheduledOffer>{};
  for (final row in rows) {
    if (row.currentAt(now) &&
        (vehicle == null || row.compatibleWith(vehicle))) {
      byId.putIfAbsent(row.id, () => row);
    }
  }
  return byId.values.toList()
    ..sort((a, b) => a.pickupAt.compareTo(b.pickupAt));
}

/// Stable across retries, reloads and sessions of the same driver. Different
/// drivers, offers and vehicles cannot share an operation key.
String marketplaceOpenScheduledClaimKey({
  required String driverId,
  required String offerId,
  required String vehicleId,
}) {
  final digest = sha256
      .convert(utf8.encode(jsonEncode([
        'open-scheduled-claim-v1',
        driverId,
        offerId,
        vehicleId,
      ])))
      .toString();
  return '${digest.substring(0, 8)}-${digest.substring(8, 12)}-'
      '8${digest.substring(13, 16)}-8${digest.substring(17, 20)}-'
      '${digest.substring(20, 32)}';
}

class MarketplaceOpenScheduledOfferClaim {
  const MarketplaceOpenScheduledOfferClaim({
    required this.offerId,
    required this.assignmentId,
    required this.jobId,
    required this.repeated,
  });

  final String offerId;
  final String assignmentId;
  final String jobId;
  final bool repeated;

  static MarketplaceOpenScheduledOfferClaim? fromMap(
    Map<dynamic, dynamic> map, String expectedOfferId,
  ) {
    final offerId = _marketText(map['offer_id']);
    final assignmentId = _marketText(map['assignment_id']);
    final jobId = _marketText(map['job_id']);
    if (offerId == null ||
        offerId != expectedOfferId ||
        !_openScheduledUuid(offerId) ||
        assignmentId == null ||
        !_openScheduledUuid(assignmentId) ||
        jobId == null ||
        !_openScheduledUuid(jobId) ||
        map['status'] != 'accepted' ||
        map['repeated'] is! bool) {
      return null;
    }
    return MarketplaceOpenScheduledOfferClaim(
      offerId: offerId,
      assignmentId: assignmentId,
      jobId: jobId,
      repeated: map['repeated'] as bool,
    );
  }
}

/// Markers are separate from the shared jobs API and from the availability
/// of new offers. Invalid/missing markers preserve the former blocking rule.
class MarketplaceOpenScheduledClaimMarker {
  const MarketplaceOpenScheduledClaimMarker({
    required this.assignmentId,
    required this.pickupAt,
    this.pickupLocal,
    this.waypoints,
  });

  final String assignmentId;
  final DateTime pickupAt;
  final String? pickupLocal;
  final List<MarketplaceMapPoint>? waypoints;
}

List<MarketplaceMapPoint>? _openScheduledWaypoints(Object? raw) {
  if (raw is! List || raw.length > 20) return null;
  final result = <MarketplaceMapPoint>[];
  for (final value in raw) {
    if (value is! Map) return null;
    final label = _marketText(value['label']);
    final lat = double.tryParse(value['lat']?.toString() ?? '');
    final lon = double.tryParse(value['lon']?.toString() ?? '');
    if (label == null || label.isEmpty || label.length > 240 ||
        lat == null || !lat.isFinite || lat.abs() > 90 ||
        lon == null || !lon.isFinite || lon.abs() > 180) {
      return null;
    }
    result.add(MarketplaceMapPoint(label: label, lat: lat, lon: lon));
  }
  return List.unmodifiable(result);
}

Map<String, MarketplaceOpenScheduledClaimMarker> marketplaceOpenScheduledClaimMarkers(
  List<Map<String, dynamic>> rows, DateTime now,
) {
  final result = <String, MarketplaceOpenScheduledClaimMarker>{};
  final inconsistent = <String>{};
  for (final row in rows) {
    final id = _marketText(row['job_id']);
    final reservationId = _marketText(row['assignment_id']);
    final pickup = _openScheduledInstant(row['pickup_at']);
    if (id == null ||
        !_openScheduledUuid(id) ||
        reservationId == null ||
        !_openScheduledUuid(reservationId) ||
        pickup == null ||
        !pickup.isAfter(now.toUtc())) {
      continue;
    }
    final previous = result[id];
    if (previous != null) {
      inconsistent.add(id);
    } else {
      result[id] = MarketplaceOpenScheduledClaimMarker(
        assignmentId: reservationId,
        pickupAt: pickup,
        pickupLocal: _openScheduledLocalLabel(row['pickup_local']),
        waypoints: _openScheduledWaypoints(row['waypoints']),
      );
    }
  }
  for (final id in inconsistent) {
    result.remove(id);
  }
  return result;
}

bool marketplaceHasBlockingScheduledJobs({
  required List<MarketplaceJob> jobs,
  required Map<String, MarketplaceOpenScheduledClaimMarker> verifiedOpenClaims,
  required DateTime now,
}) =>
    jobs.any((job) {
      final pickup = job.scheduledFor;
      final marker = verifiedOpenClaims[job.id];
      return job.status != 'accepted' ||
          pickup == null ||
          marker == null ||
          !marker.pickupAt.isAtSameMomentAs(pickup) ||
          !pickup.isAfter(now.toUtc());
    });

String marketplaceOpenScheduledAcceptError(Object error) {
  final code = error.toString().toUpperCase();
  if (code.contains('OVERLAP') || code.contains('CONFLICT')) {
    return 'El horario coincide con otro servicio. Revisa tu agenda.';
  }
  if (code.contains('ALREADY') || code.contains('NOT_OPEN') ||
      code.contains('EXPIRED') || code.contains('CLAIMED') ||
      code.contains('UNAVAILABLE')) {
    return 'Esta reserva ya no está disponible. Actualiza o revisa Programados.';
  }
  return '${marketplaceAcceptErrorMessage(error)} Revisa Programados antes de reintentar.';
}
