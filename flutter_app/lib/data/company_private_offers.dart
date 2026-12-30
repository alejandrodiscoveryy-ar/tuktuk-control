part of '../main.dart';

/// Dormant Web-only company offers. No radar polling, direct table reads or
/// ordinary marketplace acceptance. The server owns eligibility and decisions.
const companyPrivateOffersBuildEnabled = kIsWeb &&
    bool.fromEnvironment('TUKTUK_COMPANY_PRIVATE_OFFERS_ENABLED');

class CompanyPrivateOffer {
  const CompanyPrivateOffer({required this.id, required this.departure,
    required this.expires, required this.deliveries, required this.netCents,
    required this.supportIncluded, required this.state});
  final String id;
  final DateTime departure;
  final DateTime expires;
  final int deliveries;
  final int netCents;
  final bool supportIncluded;
  final String state;

  bool actionableAt(DateTime now) => state == 'pending' &&
      expires.isAfter(now.toUtc()) && departure.isAfter(now.toUtc());

  static CompanyPrivateOffer? fromMap(Map<dynamic,dynamic> r) {
    final id = _marketText(r['offer_id']);
    final departure = _openScheduledInstant(r['departure_at']);
    final expires = _openScheduledInstant(r['expires_at']);
    final deliveries = _openScheduledInteger(r['delivery_count']);
    final net = _openScheduledInteger(r['net_cup_cents']);
    final state = _marketText(r['state']);
    if (id == null || !_openScheduledUuid(id) || departure == null ||
        expires == null || expires.isAfter(departure) || deliveries == null ||
        deliveries < 1 || deliveries > 500 || net == null || net <= 0 ||
        net > 100000000000 || r['currency'] != 'CUP' ||
        r['support_included'] is! bool || r['native_assignment'] != false ||
        state == null || !const {'pending','accepted_pending_native','declined','cancelled','expired'}.contains(state)) {
      return null;
    }
    // Deliberately drop all extra fields including contacts, fee, gross and amount of helper support.
    return CompanyPrivateOffer(id:id, departure:departure, expires:expires,
      deliveries:deliveries, netCents:net, supportIncluded:r['support_included'] as bool, state:state);
  }
}

String companyPrivateOfferResponseKey(String actor,String offer,bool accept) {
  final digest = sha256.convert(utf8.encode(jsonEncode([
    'company-private-offer-response-v2',actor,offer,accept,
  ]))).toString();
  return '${digest.substring(0,8)}-${digest.substring(8,12)}-'
      '8${digest.substring(13,16)}-8${digest.substring(17,20)}-'
      '${digest.substring(20,32)}';
}
