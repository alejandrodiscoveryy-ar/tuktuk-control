part of '../main.dart';

/// Dormant Web-only company offers. No radar polling, direct table reads or
/// ordinary marketplace acceptance. The server owns eligibility and decisions.
const companyPrivateOffersBuildEnabled = kIsWeb &&
    bool.fromEnvironment('TUKTUK_COMPANY_PRIVATE_OFFERS_ENABLED');

// The contents projection needs a verified server RPC and grant. Until then the
// private itinerary uses v3 without probing an unavailable endpoint.
const companyItineraryContentsV4BuildEnabled = kIsWeb &&
    bool.fromEnvironment('TUKTUK_COMPANY_ITINERARY_CONTENTS_V4', defaultValue:false);
String companyPrivateItineraryRpc({bool contentsV4=companyItineraryContentsV4BuildEnabled}) =>
    contentsV4?'driver_get_tuktuk_company_itinerary_v4':'driver_get_tuktuk_company_itinerary_v3';

class CompanyPrivateOffer {
  const CompanyPrivateOffer({required this.id, required this.departure,
    required this.expires, required this.deliveries, required this.netCents,
    required this.supportIncluded, required this.state, this.helperRequired=false,
    this.executionId});
  final String id;
  final DateTime departure;
  final DateTime expires;
  final int deliveries;
  final int netCents;
  final bool supportIncluded;
  final String state;
  final bool helperRequired;
  final String? executionId;
  bool get hasExecution => executionId != null &&
    const {'assigned_company','in_progress_company'}.contains(state);

  bool actionableAt(DateTime now) => state == 'pending' &&
      expires.isAfter(now.toUtc()) && departure.isAfter(now.toUtc());

  static CompanyPrivateOffer? fromMap(Map<dynamic,dynamic> r) {
    final id = _marketText(r['offer_id']);
    final departure = _openScheduledInstant(r['departure_at']);
    final expires = _openScheduledInstant(r['expires_at']);
    final deliveries = _openScheduledInteger(r['delivery_count']);
    final net = _openScheduledInteger(r['net_cup_cents']);
    final state = _marketText(r['state']);
    final execution = _marketText(r['execution_id']);
    final direct = const {'assigned_company','in_progress_company','completed_company'}.contains(state);
    if ((direct && (execution == null || !_openScheduledUuid(execution) || r['company_assignment'] != true || r['helper_required'] is! bool)) ||
        (!direct && (execution != null || r['company_assignment'] == true)) ||
        (r['helper_required'] != null && r['helper_required'] is! bool)) { return null; }
    if (id == null || !_openScheduledUuid(id) || departure == null ||
        expires == null || expires.isAfter(departure) || deliveries == null ||
        deliveries < 1 || deliveries > 500 || net == null || net <= 0 ||
        net > 100000000000 || r['currency'] != 'CUP' ||
        r['support_included'] is! bool || r['native_assignment'] != false ||
        state == null || !const {'pending','accepted_pending_native','declined','cancelled','expired','assigned_company','in_progress_company','completed_company'}.contains(state)) {
      return null;
    }
    // Deliberately drop all extra fields including contacts, fee, gross and amount of helper support.
    return CompanyPrivateOffer(id:id, departure:departure, expires:expires,
      deliveries:deliveries, netCents:net, supportIncluded:r['support_included'] as bool, state:state,
      helperRequired:r['helper_required']==true, executionId:execution);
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

class CompanyDeliveryStop {
  const CompanyDeliveryStop({required this.id, required this.ordinal,
    required this.recipient, required this.address, required this.phone,
    required this.alternate, required this.reference, required this.delivered,
    this.orderRef, this.packageCount, this.products, this.observations, this.supplier});
  final String id, recipient, address, phone, reference;
  final String? alternate, orderRef, observations, supplier;
  final int? packageCount;
  // Null reports no recorded contents, not an empty manifest or zero packages.
  final List<OwnFleetProduct>? products;
  final int ordinal;
  final bool delivered;
  static CompanyDeliveryStop? fromMap(Map<dynamic,dynamic> x) {
    final id=_marketText(x['parcel_id']), name=_marketText(x['recipient_name']),
      address=_marketText(x['address']),phone=_marketText(x['phone']),
      reference=_marketText(x['reference']), alternate=_marketText(x['alternate_phone']);
    final ordinal=_openScheduledInteger(x['ordinal']);
    if(id==null||!_openScheduledUuid(id)||name==null||address==null||phone==null||
      reference==null||ordinal==null||ordinal<1||ordinal>500||x['delivered'] is! bool) { return null; }
    try {
      final orderRef=_fleetOptionalText(x['order_ref'],100);
      final supplier=_fleetOptionalText(x['supplier'],120);
      if(supplier!=null&&RegExp(r'[\x00-\x1F\x7F]|^[=@]').hasMatch(supplier)) {
        return null;
      }
      final observations=_fleetOptionalText(x['observations'],500);
      final packageCount=x['package_count']==null?null:_fleetInt(x['package_count'],1,500);
      final products=x['products']==null?null:List<OwnFleetProduct>.unmodifiable(
        _fleetList(x['products'],100).map(OwnFleetProduct.parse));
      return CompanyDeliveryStop(id:id,ordinal:ordinal,recipient:name,address:address,
        phone:phone,alternate:alternate,reference:reference,delivered:x['delivered']==true,
        orderRef:orderRef,packageCount:packageCount,products:products,observations:observations,supplier:supplier);
    } on FormatException {
      // Invalid recorded data must not be displayed as a confirmed package.
      return null;
    }
  }
}
class CompanyExecutionItinerary {
  const CompanyExecutionItinerary(this.executionId,this.pickup,this.stops);
  final String executionId,pickup;
  final List<CompanyDeliveryStop> stops;
  static CompanyExecutionItinerary? fromMap(Map<dynamic,dynamic> x, String expected) {
    final id=_marketText(x['execution_id']);
    final raw=x['stops'], pickup=x['pickup'];
    if(id!=expected||!_openScheduledUuid(expected)||raw is! List||raw.isEmpty||
      raw.length>500||pickup is! Map) { return null; }
    final address=_marketText(pickup['address']); if(address==null)return null;
    final stops=<CompanyDeliveryStop>[], seen=<String>{};
    for(final v in raw) {
      if(v is! Map)return null;
      final s=CompanyDeliveryStop.fromMap(v);
      if(s==null||s.ordinal!=stops.length+1||!seen.add(s.id))return null;
      stops.add(s);
    }
    return CompanyExecutionItinerary(expected,address,List.unmodifiable(stops));
  }
}
String companyExecutionKey(String actor,String execution,String event) {
  final digest=sha256.convert(utf8.encode(jsonEncode(['company-execution-v3',actor,execution,event]))).toString();
  return '${digest.substring(0,8)}-${digest.substring(8,12)}-8${digest.substring(13,16)}-8${digest.substring(17,20)}-${digest.substring(20,32)}';
}

// Manual agency tracking is independent of private dispatch, available only in Web.
class CompanyManualTrackingJournal {
  const CompanyManualTrackingJournal(this.id,this.companyName,this.day);
  final String id,companyName,day;
  static CompanyManualTrackingJournal? fromMap(Map<dynamic,dynamic> row){
    final id=_marketText(row['journal_id']), name=_marketText(row['company_name']), day=_marketText(row['service_date']);
    if(id==null||!_openScheduledUuid(id)||name==null||name.isEmpty||name.length>180||day==null||!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day))return null;
    return CompanyManualTrackingJournal(id,name,day);
  }
}
