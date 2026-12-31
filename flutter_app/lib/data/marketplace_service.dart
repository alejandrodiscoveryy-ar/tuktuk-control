part of '../main.dart';

double _marketNumber(Object? value) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

int _marketInt(Object? value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;

bool _marketBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = '$value'.trim().toLowerCase();
  return text == 'true' || text == '1';
}

DateTime? _marketDate(Object? value) =>
    value == null ? null : DateTime.tryParse('$value')?.toUtc();

String? _marketText(Object? value) {
  if (value == null) return null;
  final text = '$value'.trim();
  return text.isEmpty || text == 'null' ? null : text;
}

List<Map<String, dynamic>> _marketMaps(Object? value) => value is List
    ? value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList()
    : const [];

List<String> _marketStrings(Object? value) => value is List
    ? value
        .map(_marketText)
        .whereType<String>()
        .where((value) => value.isNotEmpty)
        .toList()
    : const [];


class CompanyPreviewStopContact {
 const CompanyPreviewStopContact({required this.ordinal,required this.recipient,required this.phone,required this.alternate,required this.address,required this.note,required this.products});
 final int ordinal;
 final String recipient,phone,address;
 final String? alternate,note;
 final List<String> products;
 static CompanyPreviewStopContact? fromMap(Object? value,int expected){
  if(value is! Map||expected<1||expected>15||value.length!=7||value.keys.any((key)=>!const {'ordinal','recipient','phone','alternate','address','note','products'}.contains(key))||value['ordinal']!=expected)return null;
  bool text(Object? v,int max)=>v is String&&v.trim().isNotEmpty&&v.length<=max;
  bool phone(Object? v)=>v is String&&RegExp(r'^\+53[0-9]{8} { trialFree, platformFree, walletCommission, unknown }

MarketplaceBillingMode marketplaceBillingMode(Object? value) =>
    switch ('$value') {
      'trial_free' => MarketplaceBillingMode.trialFree,
      'platform_free' => MarketplaceBillingMode.platformFree,
      'wallet_commission' => MarketplaceBillingMode.walletCommission,
      _ => MarketplaceBillingMode.unknown,
    };

class MarketplaceCatalogItem {
  const MarketplaceCatalogItem({
    required this.code,
    required this.name,
    required this.sortOrder,
  });

  final String code;
  final String name;
  final int sortOrder;

  factory MarketplaceCatalogItem.fromMap(Map map) => MarketplaceCatalogItem(
        code: _marketText(map['code']) ?? '',
        name: _marketText(map['name']) ?? '',
        sortOrder: _marketInt(map['sort_order']),
      );
}

class MarketplaceMediaAsset {
  const MarketplaceMediaAsset({
    required this.id,
    required this.status,
    this.assetKind,
    this.storageBucket,
    this.storagePath,
  });

  final String id;
  final String status;
  final String? assetKind;
  final String? storageBucket;
  final String? storagePath;

  bool get isAvailable => status == 'available';

  factory MarketplaceMediaAsset.fromMap(Map map) => MarketplaceMediaAsset(
        id: _marketText(map['asset_id'] ?? map['id']) ?? '',
        status: _marketText(map['status']) ?? 'unknown',
        assetKind: _marketText(map['asset_kind']),
        storageBucket: _marketText(map['storage_bucket']),
        storagePath: _marketText(map['storage_path']),
      );
}

class MarketplacePhotoException implements Exception {
  const MarketplacePhotoException(this.message);

  final String message;

  @override
  String toString() => message;
}

String _marketplaceGoogleAvatarErrorMessage(Object? value) {
  final code = value?.toString().trim();
  return switch (code) {
    'AUTHENTICATION_REQUIRED' =>
      'Tu sesión de Google venció. Inicia sesión nuevamente e inténtalo otra vez.',
    'GOOGLE_AVATAR_NOT_AVAILABLE' =>
      'Tu cuenta de Google no tiene una foto disponible. Puedes añadir una manualmente.',
    'GOOGLE_AVATAR_FETCH_FAILED' =>
      'No pudimos descargar tu foto de Google. Puedes reintentar o elegir otra foto.',
    'GOOGLE_AVATAR_TOO_LARGE' =>
      'La foto de Google supera el tamaño permitido. Elige otra imagen.',
    'GOOGLE_AVATAR_INVALID_FORMAT' =>
      'La foto de Google tiene un formato no compatible. Elige otra imagen.',
    _ =>
      'No pudimos usar tu foto de Google. Puedes reintentar o elegir otra foto.',
  };
}

class MarketplaceVehicle {
  const MarketplaceVehicle({
    required this.id,
    required this.services,
    required this.onboardingComplete,
    required this.isActive,
    required this.isAvailable,
    this.acceptingJobs = true,
    this.name,
    this.registration,
    this.categoryCode,
    this.propulsionCode,
    this.categoryOtherDescription,
    this.brand,
    this.model,
    this.year,
    this.passengerCapacity,
    this.cargoCapacityKg,
    this.cargoVolumeM3,
    this.cargoLengthCm,
    this.cargoWidthCm,
    this.cargoHeightCm,
    this.bodyType,
    this.color,
    this.mainPhotoAssetId,
    this.marketplaceStatus,
  });

  final String id;
  final String? name;
  final String? registration;
  final String? categoryCode;
  final String? propulsionCode;
  final String? categoryOtherDescription;
  final String? brand;
  final String? model;
  final int? year;
  final int? passengerCapacity;
  final double? cargoCapacityKg;
  final double? cargoVolumeM3;
  final double? cargoLengthCm;
  final double? cargoWidthCm;
  final double? cargoHeightCm;
  final String? bodyType;
  final String? color;
  final String? mainPhotoAssetId;
  final String? marketplaceStatus;
  final List<String> services;
  final bool onboardingComplete;
  final bool isActive;
  final bool isAvailable;
  final bool acceptingJobs;

  factory MarketplaceVehicle.fromMap(Map map) => MarketplaceVehicle(
        id: _marketText(map['vehicle_id'] ?? map['id']) ?? '',
        name: _marketText(map['name']),
        registration: _marketText(map['registration']),
        categoryCode: _marketText(map['category_code']),
        propulsionCode: _marketText(map['propulsion_code']),
        categoryOtherDescription:
            _marketText(map['category_other_description']),
        brand: _marketText(map['brand']),
        model: _marketText(map['model']),
        year: map['year'] == null ? null : _marketInt(map['year']),
        passengerCapacity: map['passenger_capacity'] == null
            ? null
            : _marketInt(map['passenger_capacity']),
        cargoCapacityKg: map['cargo_capacity_kg'] == null
            ? null
            : _marketNumber(map['cargo_capacity_kg']),
        cargoVolumeM3: map['cargo_volume_m3'] == null
            ? null
            : _marketNumber(map['cargo_volume_m3']),
        cargoLengthCm: map['cargo_length_cm'] == null
            ? null
            : _marketNumber(map['cargo_length_cm']),
        cargoWidthCm: map['cargo_width_cm'] == null
            ? null
            : _marketNumber(map['cargo_width_cm']),
        cargoHeightCm: map['cargo_height_cm'] == null
            ? null
            : _marketNumber(map['cargo_height_cm']),
        bodyType: _marketText(map['body_type']),
        color: _marketText(map['color']),
        mainPhotoAssetId: _marketText(map['main_photo_asset_id']),
        marketplaceStatus: _marketText(map['marketplace_status']),
        services: _marketStrings(map['services']),
        onboardingComplete: _marketBool(map['onboarding_complete']),
        isActive: _marketBool(map['is_active']),
        isAvailable: _marketBool(map['is_available']),
        acceptingJobs: map.containsKey('accepting_jobs')
            ? _marketBool(map['accepting_jobs'])
            : true,
      );
}

// Un unico vehiculo operativo en Trabajos. Conserva historicos sin ofrecerlos
// como nuevas opciones de activacion durante el onboarding.
MarketplaceVehicle? marketplaceSingleOperationalVehicle(
  List<MarketplaceVehicle> vehicles, {
  String? preferredId,
}) {
  MarketplaceVehicle? active;
  MarketplaceVehicle? preferred;
  for (final vehicle in vehicles) {
    if (vehicle.id == preferredId) preferred = vehicle;
    if (active == null &&
        vehicle.isActive &&
        vehicle.onboardingComplete &&
        vehicle.marketplaceStatus == 'active') {
      active = vehicle;
    }
  }
  return active ?? preferred ?? (vehicles.isEmpty ? null : vehicles.first);
}

class MarketplaceOnboarding {
  const MarketplaceOnboarding({
    required this.driverProfileExists,
    required this.driverSuspended,
    required this.vehicles,
    required this.vehicleCategories,
    required this.propulsionTypes,
    required this.serviceTypes,
    required this.assets,
    this.serverTime,
    this.displayName,
    this.phone,
    this.driverStatus,
    this.driverPhotoAssetId,
  });

  final DateTime? serverTime;
  final String? displayName;
  final String? phone;
  final bool driverProfileExists;
  final String? driverStatus;
  final String? driverPhotoAssetId;
  final bool driverSuspended;
  final List<MarketplaceVehicle> vehicles;
  final List<MarketplaceCatalogItem> vehicleCategories;
  final List<MarketplaceCatalogItem> propulsionTypes;
  final List<MarketplaceCatalogItem> serviceTypes;
  final List<MarketplaceMediaAsset> assets;

  factory MarketplaceOnboarding.fromMap(Map map) => MarketplaceOnboarding(
        serverTime: _marketDate(map['server_time']),
        displayName: _marketText(map['display_name']),
        phone: _marketText(map['phone']),
        driverProfileExists: _marketBool(map['driver_profile_exists']),
        driverStatus: _marketText(map['driver_status']),
        driverPhotoAssetId: _marketText(map['driver_photo_asset_id']),
        driverSuspended: _marketBool(map['driver_suspended']),
        vehicles: _marketMaps(
          map['vehicles'],
        ).map(MarketplaceVehicle.fromMap).toList(),
        vehicleCategories: _marketMaps(
          map['vehicle_categories'],
        ).map(MarketplaceCatalogItem.fromMap).toList(),
        propulsionTypes: _marketMaps(
          map['propulsion_types'],
        ).map(MarketplaceCatalogItem.fromMap).toList(),
        serviceTypes: _marketMaps(
          map['service_types'],
        ).map(MarketplaceCatalogItem.fromMap).toList(),
        assets: _marketMaps(
          map['assets'],
        ).map(MarketplaceMediaAsset.fromMap).toList(),
      );
}

class MarketplaceWorkAccess {
  const MarketplaceWorkAccess({
    required this.onboardingComplete,
    required this.driverActive,
    required this.vehicleAvailable,
    required this.trialActive,
    required this.initialDepositConfirmed,
    required this.suiteActive,
    required this.canStartTrial,
    required this.canAcceptNewJob,
    required this.nextBillingMode,
    this.serverTime,
    this.trialStartedAt,
    this.trialEndsAt,
  });

  final DateTime? serverTime;
  final bool onboardingComplete;
  final bool driverActive;
  final bool vehicleAvailable;
  final bool trialActive;
  final DateTime? trialStartedAt;
  final DateTime? trialEndsAt;
  final bool initialDepositConfirmed;
  final bool suiteActive;
  final bool canStartTrial;
  final bool canAcceptNewJob;
  final MarketplaceBillingMode nextBillingMode;

  factory MarketplaceWorkAccess.fromMap(Map map) => MarketplaceWorkAccess(
        serverTime: _marketDate(map['server_time']),
        onboardingComplete: _marketBool(map['onboarding_complete']),
        driverActive: _marketBool(map['driver_active']),
        vehicleAvailable: _marketBool(map['vehicle_available']),
        trialActive: _marketBool(map['trial_active']),
        trialStartedAt: _marketDate(map['trial_started_at']),
        trialEndsAt: _marketDate(map['trial_ends_at']),
        initialDepositConfirmed: _marketBool(map['initial_deposit_confirmed']),
        suiteActive: _marketBool(map['suite_active']),
        canStartTrial: _marketBool(map['can_start_trial']),
        canAcceptNewJob: _marketBool(map['can_accept_new_job']),
        nextBillingMode: marketplaceBillingMode(map['next_billing_mode']),
      );
}

class MarketplaceTrial {
  const MarketplaceTrial({
    this.startedVehicleId,
    this.startedAt,
    this.endsAt,
    this.createdAt,
  });

  final String? startedVehicleId;
  final DateTime? startedAt;
  final DateTime? endsAt;
  final DateTime? createdAt;

  factory MarketplaceTrial.fromMap(Map map) => MarketplaceTrial(
        startedVehicleId: _marketText(map['started_vehicle_id']),
        startedAt: _marketDate(map['started_at']),
        endsAt: _marketDate(map['ends_at']),
        createdAt: _marketDate(map['created_at']),
      );
}

class MarketplacePaymentMethod {
  const MarketplacePaymentMethod({
    required this.code,
    required this.name,
    required this.confirmationMode,
    required this.requiresReference,
    required this.sortOrder,
  });

  final String code;
  final String name;
  final String confirmationMode;
  final bool requiresReference;
  final int sortOrder;

  factory MarketplacePaymentMethod.fromMap(Map map) => MarketplacePaymentMethod(
        code: _marketText(map['code']) ?? '',
        name: _marketText(map['name']) ?? '',
        confirmationMode: _marketText(map['confirmation_mode']) ?? '',
        requiresReference: _marketBool(map['requires_reference']),
        sortOrder: _marketInt(map['sort_order']),
      );
}

class MarketplaceTopup {
  const MarketplaceTopup({
    required this.id,
    required this.amount,
    required this.currency,
    required this.status,
    required this.method,
    this.methodName,
    this.reference,
    this.requestedAt,
    this.confirmedAt,
    this.rejectedAt,
    this.rejectionReason,
  });

  final String id;
  final double amount;
  final String currency;
  final String status;
  final String method;
  final String? methodName;
  final String? reference;
  final DateTime? requestedAt;
  final DateTime? confirmedAt;
  final DateTime? rejectedAt;
  final String? rejectionReason;

  factory MarketplaceTopup.fromMap(Map map) => MarketplaceTopup(
        id: _marketText(map['topup_id'] ?? map['id']) ?? '',
        amount: _marketNumber(map['amount']),
        currency: _marketText(map['currency']) ?? 'CUP',
        status: _marketText(map['status']) ?? 'unknown',
        method: _marketText(map['method']) ?? '',
        methodName: _marketText(map['method_name']),
        reference: _marketText(map['reference']),
        requestedAt: _marketDate(map['requested_at']),
        confirmedAt: _marketDate(map['confirmed_at']),
        rejectedAt: _marketDate(map['rejected_at']),
        rejectionReason: _marketText(map['rejection_reason']),
      );
}

/// Server-authorized welcome credit; never part of the wallet balance.
enum MarketplaceWelcomeCreditState { register, completeRegistration, available }

class MarketplaceWelcomeCredit {
  const MarketplaceWelcomeCredit._(this.limitCup,
    [this.state = MarketplaceWelcomeCreditState.available]);
  final double limitCup;
  final MarketplaceWelcomeCreditState state;

  bool get isAvailable => state == MarketplaceWelcomeCreditState.available;

  static MarketplaceWelcomeCredit? fromOffer(Map map) {
    final state = switch (map['offer_state']) {
      'register' => MarketplaceWelcomeCreditState.register,
      'complete_registration' => MarketplaceWelcomeCreditState.completeRegistration,
      'available' => MarketplaceWelcomeCreditState.available,
      _ => null,
    };
    final limit = _marketNumber(map['credit_limit_cup']);
    if (state == null || !limit.isFinite || limit <= 0) return null;
    return MarketplaceWelcomeCredit._(limit, state);
  }

  static MarketplaceWelcomeCredit? fromMap(Map map) {
    if (map['welcome_credit_available'] != true ||
        map['credit_available'] != true ||
        map['active'] != true) {
      return null;
    }
    final limit = _marketNumber(map['credit_limit_cup']);
    if (!limit.isFinite || limit <= 0) return null;
    return MarketplaceWelcomeCredit._(limit);
  }
}

class MarketplaceWallet {
  const MarketplaceWallet({
    required this.currency,
    required this.totalBalance,
    required this.reservedBalance,
    required this.availableBalance,
    required this.initialDepositConfirmed,
    required this.currentInitialMinimumDeposit,
    required this.commissionRate,
    this.initialDepositConfirmedAt,
    this.initialDepositAmount,
    this.initialMinimumSnapshot,
    this.realBalance,
    this.promotionalBalance,
    this.realAvailableBalance,
    this.promotionalAvailableBalance,
  });

  final String currency;
  final double totalBalance;
  final double reservedBalance;
  final double availableBalance;
  final double? realBalance;
  final double? promotionalBalance;
  final double? realAvailableBalance;
  final double? promotionalAvailableBalance;
  final bool initialDepositConfirmed;
  final DateTime? initialDepositConfirmedAt;
  final double? initialDepositAmount;
  final double? initialMinimumSnapshot;
  final double currentInitialMinimumDeposit;
  final double commissionRate;

  factory MarketplaceWallet.fromMap(Map map) => MarketplaceWallet(
        currency: _marketText(map['currency']) ?? 'CUP',
        totalBalance: _marketNumber(map['total_balance']),
        reservedBalance: _marketNumber(map['reserved_balance']),
        availableBalance: _marketNumber(map['available_balance']),
        realBalance: map['real_balance'] == null
            ? null
            : _marketNumber(map['real_balance']),
        promotionalBalance: map['promotional_balance'] == null
            ? null
            : _marketNumber(map['promotional_balance']),
        realAvailableBalance: map['real_available_balance'] == null
            ? null
            : _marketNumber(map['real_available_balance']),
        promotionalAvailableBalance:
            map['promotional_available_balance'] == null
                ? null
                : _marketNumber(map['promotional_available_balance']),
        initialDepositConfirmed: _marketBool(map['initial_deposit_confirmed']),
        initialDepositConfirmedAt:
            _marketDate(map['initial_deposit_confirmed_at']),
        initialDepositAmount: map['initial_deposit_amount'] == null
            ? null
            : _marketNumber(map['initial_deposit_amount']),
        initialMinimumSnapshot: map['initial_minimum_snapshot'] == null
            ? null
            : _marketNumber(map['initial_minimum_snapshot']),
        currentInitialMinimumDeposit: _marketNumber(
          map['current_initial_minimum_deposit'],
        ),
        commissionRate: _marketNumber(map['commission_rate']),
      );
}

// Ride settlement is informational, separate from wallet billing and top-ups.
String? marketplaceRidePaymentMethod(Object? value) => switch (value) {
      'cash' => 'cash',
      'transfer' => 'transfer',
      _ => null,
    };

String marketplaceRidePaymentLabel(String? value) => switch (value) {
      'cash' => 'Efectivo',
      'transfer' => 'Transferencia',
      _ => 'No especificado',
    };

class MarketplaceAvailableJob {
  const MarketplaceAvailableJob({
    required this.id,
    required this.serviceCode,
    required this.finalPrice,
    required this.currency,
    this.ridePaymentMethod,
    this.commercialTier,
    this.hasCommercialVehicleAlias = false,
    this.commissionRate,
    this.commissionAmount,
    this.missingBalance,
    this.canAccept,
    this.status,
    this.originText,
    this.destinationText,
    this.originLat,
    this.originLon,
    this.destinationLat,
    this.destinationLon,
    this.scheduledFor,
    this.passengerCount,
    this.cargoWeightKg,
    this.cargoVolumeM3,
    this.cargoLengthCm,
    this.cargoWidthCm,
    this.cargoHeightCm,
    this.requiredBodyType,
    this.customerNotes,
    this.loadHelp = false,
    this.unloadHelp = false,
    this.urgent = false,
    this.stopCount,
    this.publishedAt,
    this.expiresAt,
    this.createdAt,
  });

  final String id;
  final String? status;
  final String serviceCode;
  final String? originText;
  final String? destinationText;
  final double? originLat;
  final double? originLon;
  final double? destinationLat;
  final double? destinationLon;
  final DateTime? scheduledFor;
  final int? passengerCount;
  final double? cargoWeightKg;
  final double? cargoVolumeM3;
  final double? cargoLengthCm;
  final double? cargoWidthCm;
  final double? cargoHeightCm;
  final String? requiredBodyType;
  final String? customerNotes;
  final bool loadHelp;
  final bool unloadHelp;
  final bool urgent;
  final int? stopCount;
  final double finalPrice;
  final String currency;
  final String? ridePaymentMethod;
  /// Descriptive server metadata, not a grant to receive or accept work.
  final String? commercialTier;
  final bool hasCommercialVehicleAlias;
  bool get hasCommercialTier =>
      commercialTier != null || hasCommercialVehicleAlias;
  bool get isComfort => serviceCode == 'passenger' && commercialTier == 'comfort';
  final double? commissionRate;
  final double? commissionAmount;
  final double? missingBalance;
  final bool? canAccept;

  /// Solo ofrece el consentimiento si el servidor permite aceptar a crédito.
  bool get usesInitialCredit =>
      canAccept == true &&
      (commissionAmount ?? 0) > 0 &&
      (missingBalance ?? 0) > 0;

  final DateTime? publishedAt;
  final DateTime? expiresAt;
  final DateTime? createdAt;

  factory MarketplaceAvailableJob.fromMap(Map map) => MarketplaceAvailableJob(
        id: _marketText(map['job_id'] ?? map['id']) ?? '',
        status: _marketText(map['status']),
        serviceCode: _marketText(map['service_code']) ?? '',
        commercialTier: _marketText(map['commercial_tier']),
        hasCommercialVehicleAlias: const {'comfort', 'confort'}.contains(
          _marketText(map['vehicle_category_code']),
        ) || const {'comfort', 'confort'}.contains(
          _marketText(map['pricing_vehicle_category_code']),
        ),
        originText: _marketText(map['origin_text']),
        destinationText: _marketText(map['destination_text']),
        originLat:
            map['origin_lat'] == null ? null : _marketNumber(map['origin_lat']),
        originLon:
            map['origin_lon'] == null ? null : _marketNumber(map['origin_lon']),
        destinationLat: map['destination_lat'] == null
            ? null
            : _marketNumber(map['destination_lat']),
        destinationLon: map['destination_lon'] == null
            ? null
            : _marketNumber(map['destination_lon']),
        scheduledFor: _marketDate(map['scheduled_for']),
        passengerCount: map['passenger_count'] == null
            ? null
            : _marketInt(map['passenger_count']),
        cargoWeightKg: map['cargo_weight_kg'] == null
            ? null
            : _marketNumber(map['cargo_weight_kg']),
        cargoVolumeM3: map['cargo_volume_m3'] == null
            ? null
            : _marketNumber(map['cargo_volume_m3']),
        cargoLengthCm: map['cargo_length_cm'] == null
            ? null
            : _marketNumber(map['cargo_length_cm']),
        cargoWidthCm: map['cargo_width_cm'] == null
            ? null
            : _marketNumber(map['cargo_width_cm']),
        cargoHeightCm: map['cargo_height_cm'] == null
            ? null
            : _marketNumber(map['cargo_height_cm']),
        requiredBodyType: _marketText(map['required_body_type']),
        customerNotes: _marketText(map['customer_notes']),
        loadHelp: map['load_help'] == true,
        unloadHelp: map['unload_help'] == true,
        urgent: map['urgent'] == true,
        stopCount: map['stop_count'] == null ? null : _marketInt(map['stop_count']),
        finalPrice: _marketNumber(map['final_price']),
        currency: _marketText(map['currency']) ?? 'CUP',
        ridePaymentMethod: marketplaceRidePaymentMethod(map['ride_payment_method']),
        commissionRate: map['commission_rate'] == null
            ? null : _marketNumber(map['commission_rate']),
        commissionAmount: map['commission_amount'] == null
            ? null : _marketNumber(map['commission_amount']),
        missingBalance: map['missing_balance'] == null
            ? null : _marketNumber(map['missing_balance']),
        canAccept: map['can_accept'] == null
            ? null : _marketBool(map['can_accept']),
        publishedAt: _marketDate(map['published_at']),
        expiresAt: _marketDate(map['expires_at']),
        createdAt: _marketDate(map['created_at']),
      );
}

class MarketplaceJob {
  const MarketplaceJob({
    required this.id,
    required this.status,
    required this.billingMode,
    required this.finalPrice,
    required this.currency,
    this.ridePaymentMethod,
    this.commercialTier,
    this.isTest,
    this.vehicleName,
    this.vehicleRegistration,
    this.serviceCode,
    this.originText,
    this.destinationText,
    this.originLat,
    this.originLon,
    this.destinationLat,
    this.destinationLon,
    this.distanceKm,
    this.scheduledFor,
    this.passengerCount,
    this.cargoWeightKg,
    this.cargoVolumeM3,
    this.cargoLengthCm,
    this.cargoWidthCm,
    this.cargoHeightCm,
    this.requiredBodyType,
    this.customerNotes,
    this.loadHelp = false,
    this.unloadHelp = false,
    this.urgent = false,
    this.stopCount,
    this.vehicleId,
    this.commissionAmountSnapshot,
    this.trialStartedAtSnapshot,
    this.trialEndsAtSnapshot,
    this.acceptedAt,
    this.completedAt,
    this.cancelledAt,
    this.publishedAt,
    this.expiresAt,
    this.createdAt,
    this.updatedAt,
    this.incidentFromStatus,
    this.incidentOpenedAt,
    this.incidentReason,
    this.incidentResolution,
    this.incidentResolvedAt,
    this.nextAction,
  });

  final String id;
  final String status;
  // Unknown flags fail closed for income; trial_free is a separate billing rule.
  final bool? isTest;
  final String? vehicleName;
  final String? vehicleRegistration;
  final String? serviceCode;
  final String? originText;
  final String? destinationText;
  final double? originLat;
  final double? originLon;
  final double? destinationLat;
  final double? destinationLon;
  final double? distanceKm;
  final DateTime? scheduledFor;
  final int? passengerCount;
  final double? cargoWeightKg;
  final double? cargoVolumeM3;
  final double? cargoLengthCm;
  final double? cargoWidthCm;
  final double? cargoHeightCm;
  final String? requiredBodyType;
  final String? customerNotes;
  final bool loadHelp;
  final bool unloadHelp;
  final bool urgent;
  final int? stopCount;
  final double finalPrice;
  final String currency;
  final String? ridePaymentMethod;
  /// Descriptive server metadata, not a grant to receive or accept work.
  final String? commercialTier;
  bool get isComfort => serviceCode == 'passenger' && commercialTier == 'comfort';
  final String? vehicleId;
  final MarketplaceBillingMode billingMode;
  final double? commissionAmountSnapshot;
  final DateTime? trialStartedAtSnapshot;
  final DateTime? trialEndsAtSnapshot;
  final DateTime? acceptedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final DateTime? publishedAt;
  final DateTime? expiresAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? incidentFromStatus;
  final DateTime? incidentOpenedAt;
  final String? incidentReason;
  final String? incidentResolution;
  final DateTime? incidentResolvedAt;
  final String? nextAction;

  MarketplaceMapPoint? get originPoint => originLat == null || originLon == null
      ? null
      : MarketplaceMapPoint(
          label: originText ?? 'Recogida',
          lat: originLat!,
          lon: originLon!,
        );

  MarketplaceMapPoint? get destinationPoint =>
      destinationLat == null || destinationLon == null
          ? null
          : MarketplaceMapPoint(
              label: destinationText ?? 'Destino',
              lat: destinationLat!,
              lon: destinationLon!,
            );

  factory MarketplaceJob.fromMap(Map map) => MarketplaceJob(
        id: _marketText(map['job_id'] ?? map['id']) ?? '',
        status: _marketText(map['status']) ?? 'unknown',
        isTest: map['is_test'] is bool ? map['is_test'] as bool : null,
        vehicleName: _marketText(map['vehicle_name']),
        vehicleRegistration: _marketText(map['vehicle_registration']),
        serviceCode: _marketText(map['service_code']),
        commercialTier: _marketText(map['commercial_tier']),
        originText: _marketText(map['origin_text']),
        destinationText: _marketText(map['destination_text']),
        originLat:
            map['origin_lat'] == null ? null : _marketNumber(map['origin_lat']),
        originLon:
            map['origin_lon'] == null ? null : _marketNumber(map['origin_lon']),
        destinationLat: map['destination_lat'] == null
            ? null
            : _marketNumber(map['destination_lat']),
        destinationLon: map['destination_lon'] == null
            ? null
            : _marketNumber(map['destination_lon']),
        distanceKm: map['distance_km'] == null
            ? null
            : _marketNumber(map['distance_km']),
        scheduledFor: _marketDate(map['scheduled_for']),
        passengerCount: map['passenger_count'] == null
            ? null
            : _marketInt(map['passenger_count']),
        cargoWeightKg: map['cargo_weight_kg'] == null
            ? null
            : _marketNumber(map['cargo_weight_kg']),
        cargoVolumeM3: map['cargo_volume_m3'] == null
            ? null
            : _marketNumber(map['cargo_volume_m3']),
        cargoLengthCm: map['cargo_length_cm'] == null
            ? null
            : _marketNumber(map['cargo_length_cm']),
        cargoWidthCm: map['cargo_width_cm'] == null
            ? null
            : _marketNumber(map['cargo_width_cm']),
        cargoHeightCm: map['cargo_height_cm'] == null
            ? null
            : _marketNumber(map['cargo_height_cm']),
        requiredBodyType: _marketText(map['required_body_type']),
        customerNotes: _marketText(map['customer_notes']),
        loadHelp: map['load_help'] == true,
        unloadHelp: map['unload_help'] == true,
        urgent: map['urgent'] == true,
        stopCount: map['stop_count'] == null ? null : _marketInt(map['stop_count']),
        finalPrice: _marketNumber(map['final_price']),
        currency: _marketText(map['currency']) ?? 'CUP',
        ridePaymentMethod: marketplaceRidePaymentMethod(map['ride_payment_method']),
        vehicleId: _marketText(map['vehicle_id'] ?? map['assigned_vehicle_id']),
        billingMode: marketplaceBillingMode(map['billing_mode']),
        commissionAmountSnapshot: map['commission_amount_snapshot'] == null
            ? null
            : _marketNumber(map['commission_amount_snapshot']),
        trialStartedAtSnapshot: _marketDate(map['trial_started_at_snapshot']),
        trialEndsAtSnapshot: _marketDate(map['trial_ends_at_snapshot']),
        acceptedAt: _marketDate(map['accepted_at']),
        completedAt: _marketDate(map['completed_at']),
        cancelledAt: _marketDate(map['cancelled_at']),
        publishedAt: _marketDate(map['published_at']),
        expiresAt: _marketDate(map['expires_at']),
        createdAt: _marketDate(map['created_at']),
        updatedAt: _marketDate(map['updated_at']),
        incidentFromStatus: _marketText(map['incident_from_status']),
        incidentOpenedAt: _marketDate(map['incident_opened_at']),
        incidentReason: _marketText(map['incident_reason']),
        incidentResolution: _marketText(map['incident_resolution']),
        incidentResolvedAt: _marketDate(map['incident_resolved_at']),
        nextAction: _marketText(map['next_driver_action']),
      );
}

class MarketplaceJobCancellationDetail {
  const MarketplaceJobCancellationDetail({
    required this.jobId,
    this.cancelledBy,
    this.cancellationReason,
    this.cancelledAt,
  });

  final String jobId;
  final String? cancelledBy;
  final String? cancellationReason;
  final DateTime? cancelledAt;

  factory MarketplaceJobCancellationDetail.fromMap(Map map) =>
      MarketplaceJobCancellationDetail(
        jobId: _marketText(map['job_id']) ?? '',
        cancelledBy: _marketText(map['cancelled_by']),
        cancellationReason: _marketText(map['cancellation_reason']),
        cancelledAt: _marketDate(map['cancelled_at']),
      );
}

class MarketplaceCustomerContact {
  const MarketplaceCustomerContact({this.name, this.phone});

  final String? name;
  final String? phone;

  factory MarketplaceCustomerContact.fromMap(Map map) =>
      MarketplaceCustomerContact(
        name: _marketText(map['customer_display_name']),
        phone: _marketText(map['customer_whatsapp_phone']),
      );
}

class MarketplaceReferralProgram {
  const MarketplaceReferralProgram({
    required this.enabled,
    required this.rewardMode,
    required this.rewardEnabled,
    required this.rewardAmount,
    required this.rewardRuleVersion,
    required this.qualificationMode,
    required this.referredCount,
    required this.qualifiedCount,
    required this.rewardedCount,
    this.rewardCurrency,
    this.code,
    this.link,
    this.rewardDays,
  });

  final bool enabled;
  final String rewardMode;
  final bool rewardEnabled;
  final double rewardAmount;
  final String? rewardCurrency;
  final int rewardRuleVersion;
  final String qualificationMode;
  final String? code;
  final String? link;
  final int referredCount;
  final int qualifiedCount;
  final int rewardedCount;
  final int? rewardDays;

  bool get isWalletMode => rewardMode == 'marketplace_wallet_credit';

  factory MarketplaceReferralProgram.fromMap(Map map) =>
      MarketplaceReferralProgram(
        enabled: _marketBool(map['enabled']),
        rewardMode: _marketText(map['reward_mode']) ?? 'legacy_days',
        rewardEnabled: map.containsKey('reward_enabled')
            ? _marketBool(map['reward_enabled'])
            : _marketBool(map['enabled']),
        rewardAmount: _marketNumber(map['reward_amount']),
        rewardCurrency: _marketText(map['reward_currency']),
        rewardRuleVersion: _marketInt(map['reward_rule_version']),
        qualificationMode: _marketText(map['qualification_mode']) ?? 'unknown',
        code: _marketText(map['code']),
        link: _marketText(map['link']),
        referredCount: _marketInt(map['referred_count']),
        qualifiedCount: _marketInt(map['qualified_count']),
        rewardedCount: _marketInt(
          map['rewarded_count'] ??
              map['earned_rewards'] ??
              map['applied_rewards'],
        ),
        rewardDays:
            map['reward_days'] == null ? null : _marketInt(map['reward_days']),
      );
}

class MarketplaceReferralEntry {
  const MarketplaceReferralEntry({
    required this.status,
    required this.rewardAmount,
    this.relationshipId,
    this.name,
    this.rewardCurrency,
    this.rewardSource,
    this.qualificationJobId,
    this.rewardedAt,
    this.createdAt,
    this.qualifiedAt,
    this.rewardDays,
  });

  final String? relationshipId;
  final String? name;
  final String status;
  final double rewardAmount;
  final String? rewardCurrency;
  final String? rewardSource;
  final String? qualificationJobId;
  final DateTime? rewardedAt;
  final DateTime? createdAt;
  final DateTime? qualifiedAt;
  final int? rewardDays;

  factory MarketplaceReferralEntry.fromMap(Map map) => MarketplaceReferralEntry(
        relationshipId: _marketText(map['relationship_id']),
        name: _marketText(map['name']),
        status: _marketText(map['status']) ?? 'unknown',
        rewardAmount: _marketNumber(map['reward_amount']),
        rewardCurrency: _marketText(map['reward_currency']),
        rewardSource: _marketText(map['reward_source']),
        qualificationJobId: _marketText(map['qualification_job_id']),
        rewardedAt: _marketDate(map['rewarded_at']),
        createdAt: _marketDate(map['created_at']),
        qualifiedAt: _marketDate(map['qualified_at']),
        rewardDays:
            map['reward_days'] == null ? null : _marketInt(map['reward_days']),
      );
}

class MarketplaceDriverCustomerRating {
  const MarketplaceDriverCustomerRating({
    required this.jobId,
    required this.stars,
    this.createdAt,
  });

  final String jobId;
  final int stars;
  final DateTime? createdAt;

  factory MarketplaceDriverCustomerRating.fromMap(Map map) =>
      MarketplaceDriverCustomerRating(
        jobId: _marketText(map['job_id']) ?? '',
        stars: _marketInt(map['stars']),
        createdAt: _marketDate(map['created_at']),
      );
}

class MarketplaceDriverRatingEntry {
  const MarketplaceDriverRatingEntry({
    required this.jobId,
    required this.isTest,
    this.serviceCode,
    this.serviceDate,
    this.receivedStars,
    this.givenStars,
    this.receivedAt,
    this.givenAt,
  });

  final String jobId;
  final String? serviceCode;
  final DateTime? serviceDate;
  final int? receivedStars;
  final int? givenStars;
  final DateTime? receivedAt;
  final DateTime? givenAt;
  final bool isTest;

  factory MarketplaceDriverRatingEntry.fromMap(Map map) =>
      MarketplaceDriverRatingEntry(
        jobId: _marketText(map['job_id']) ?? '',
        serviceCode: _marketText(map['service_code']),
        serviceDate: _marketDate(map['service_date']),
        receivedStars: map['received_stars'] == null
            ? null
            : _marketInt(map['received_stars']),
        givenStars:
            map['given_stars'] == null ? null : _marketInt(map['given_stars']),
        receivedAt: _marketDate(map['received_at']),
        givenAt: _marketDate(map['given_at']),
        isTest: _marketBool(map['is_test']),
      );
}

class MarketplaceDriverRatingSummary {
  const MarketplaceDriverRatingSummary({
    required this.ratingCount,
    required this.rankedDriverCount,
    required this.rankingEligible,
    required this.minimumRatings,
    this.averageStars,
    this.rankPosition,
  });

  final double? averageStars;
  final int ratingCount;
  final int? rankPosition;
  final int rankedDriverCount;
  final bool rankingEligible;
  final int minimumRatings;

  factory MarketplaceDriverRatingSummary.fromMap(Map map) =>
      MarketplaceDriverRatingSummary(
        averageStars: map['average_stars'] == null
            ? null
            : _marketNumber(map['average_stars']),
        ratingCount: _marketInt(map['rating_count']),
        rankPosition: map['rank_position'] == null
            ? null
            : _marketInt(map['rank_position']),
        rankedDriverCount: _marketInt(map['ranked_driver_count']),
        rankingEligible: _marketBool(map['ranking_eligible']),
        minimumRatings: _marketInt(map['minimum_ratings']),
      );
}

/// Server-first Marketplace gateway. Jobs, wallet and trials never enter Hive/sync.
class MarketplaceService {
  MarketplaceService(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>> _one(
    String rpc, [
    Map<String, dynamic>? params,
  ]) async {
    final value = await _client.rpc(rpc, params: params);
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    if (value is List && value.isNotEmpty && value.first is Map) {
      return Map<String, dynamic>.from(value.first as Map);
    }
    return <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> _list(
    String rpc, [
    Map<String, dynamic>? params,
  ]) async {
    final value = await _client.rpc(rpc, params: params);
    return value is List
        ? value
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : const [];
  }

  // Read-only, server-authorized preview for the actual verified paid owner.
  // Web only; no actual company dispatch is enabled by this boolean.
  Future<bool> companyOwnerPreviewReady() async {
    final actor = _client.auth.currentUser?.id;
    if (!kIsWeb || actor == null) return false;
    try {
      final value = await _client.rpc('driver_tuktuk_company_owner_preview_ready_v1')
          .timeout(const Duration(seconds: 8));
      return value == true && _client.auth.currentUser?.id == actor;
    } catch (_) {
      return false;
    }
  }

  // The source is private, ordinal-scoped and never cached. Failure returns no data.
  Future<CompanyPreviewStopContact?> companyOwnerPreviewStop(int ordinal) async {
    final actor=_client.auth.currentUser?.id;
    if(!kIsWeb||actor==null||ordinal<1||ordinal>15||!await companyOwnerPreviewReady()||_client.auth.currentUser?.id!=actor)return null;
    try{
      final raw=await _client.rpc('driver_tuktuk_company_owner_preview_stop_v1',params:{'p_ordinal':ordinal}).timeout(const Duration(seconds:10));
      if(_client.auth.currentUser?.id!=actor||!await companyOwnerPreviewReady()||_client.auth.currentUser?.id!=actor)return null;
      return CompanyPreviewStopContact.fromMap(raw,ordinal);
    }catch(_){return null;}
  }

  Future<bool> companyPrivateOffersReady() async {
    final actor = _client.auth.currentUser?.id;
    if(!companyPrivateOffersBuildEnabled || actor == null) return false;
    try {
      final v=await _client.rpc('driver_tuktuk_company_private_offers_ready_v2')
          .timeout(const Duration(seconds:8));
      return v==true && _client.auth.currentUser?.id==actor;
    }catch(_){return false;}
  }

  Future<List<CompanyPrivateOffer>> companyPrivateOffers() async {
    final actor=_client.auth.currentUser?.id;
    if(actor==null || !await companyPrivateOffersReady() || actor!=_client.auth.currentUser?.id) {
      throw StateError('Acceso no confirmado');
    }
    final rows=await _list('driver_list_tuktuk_company_private_offers_v2', {'p_limit':25}).timeout(const Duration(seconds:12));
    if(_client.auth.currentUser?.id!=actor)throw StateError('Sesión de conductor cambió');
    return rows.map(CompanyPrivateOffer.fromMap).whereType<CompanyPrivateOffer>().toList(growable:false);
  }

  Future<String> respondCompanyPrivateOffer(String id,bool accept,bool helperConfirmed) async {
    final actor=_client.auth.currentUser?.id;
    if(actor==null || !_openScheduledUuid(id) || !await companyPrivateOffersReady() || actor!=_client.auth.currentUser?.id) {
      throw StateError('Acceso no confirmado');
    }
    final value=await _client.rpc('driver_respond_tuktuk_company_private_offer_v3',params:{
      'p_offer':id,'p_accept':accept,'p_helper_confirmed':helperConfirmed,
      'p_key':companyPrivateOfferResponseKey(actor,id,accept),
    }).timeout(const Duration(seconds:20));
    if(_client.auth.currentUser?.id!=actor || value is! String ||
       !(accept?const {'accepted_pending_native','assigned_company','expired'}:const {'declined','expired'}).contains(value)) {
      throw StateError('Respuesta no confirmada');
    }
    return value;
  }


  Future<CompanyExecutionItinerary> companyExecutionItinerary(String id) async {
    final actor=_client.auth.currentUser?.id;
    if(actor==null||!companyPrivateOffersBuildEnabled||!_openScheduledUuid(id))throw StateError('Acceso no confirmado');
    final x=await _client.rpc('driver_get_tuktuk_company_itinerary_v3',params:{'p_execution':id}).timeout(const Duration(seconds:12));
    if(actor!=_client.auth.currentUser?.id||x is! Map)throw StateError('Sesión o recorrido no confirmado');
    final parsed=CompanyExecutionItinerary.fromMap(x,id);
    if(parsed==null)throw StateError('Recorrido incompleto');
    return parsed;
  }
  Future<void> companyExecutionTransition(String id,String event,bool helperPresent) async {
    final actor=_client.auth.currentUser?.id;
    if(actor==null||!companyPrivateOffersBuildEnabled||!_openScheduledUuid(id)||
       !const {'start','finish'}.contains(event)) { throw StateError('Acceso no confirmado'); }
    final x=await _client.rpc(event=='start'?'driver_start_tuktuk_company_execution_v4':'driver_finish_tuktuk_company_execution_v3',params:{
      'p_execution':id,'p_key':companyExecutionKey(actor,id,event),
      if(event=='start')'p_helper_present':helperPresent,
    }).timeout(const Duration(seconds:20));
    if(actor!=_client.auth.currentUser?.id||x!=id)throw StateError('Operación no confirmada');
  }


  Future<void> companyConfirmDelivery(String execution,String parcel,String request,
      String name,Uint8List signature,Uint8List photo) async {
    final actor=_client.auth.currentUser?.id;
    bool current()=>companyPrivateOffersBuildEnabled&&actor!=null&&_client.auth.currentUser?.id==actor;
    if(!current()||!_openScheduledUuid(execution)||!_openScheduledUuid(parcel)||!_openScheduledUuid(request)||
       name.trim().isEmpty||name.trim().length>120||signature.isEmpty||signature.length>1048576||photo.isEmpty||photo.length>5242880) {
      throw StateError('Comprobante inválido');
    }
    final api=_client.functions;
    final p=await api.invoke('company-delivery-media',headers:{'X-Entrega-Operacion':'prepare','Content-Type':'application/json'},
      body:{'execution':execution,'parcel':parcel,'request':request}).timeout(const Duration(seconds:20));
    final data=p.data;
    if(!current()||p.status!=200||data is! Map)throw StateError('Comprobante no preparado');
    final intent=_marketText(data['intent_id']);
    if(intent==null||!_openScheduledUuid(intent))throw StateError('Comprobante no preparado');
    Future<void> upload(String kind,String mime,Uint8List bytes) async {
      if(!current())throw StateError('Sesión cambió');
      final r=await api.invoke('company-delivery-media',headers:{
        'X-Entrega-Operacion':'upload','Content-Type':mime,'X-Entrega-Ejecucion':execution,
        'X-Entrega-Paquete':parcel,'X-Entrega-Solicitud':request,'X-Entrega-Intento':intent,
        'X-Entrega-Evidencia':kind,
      },body:bytes).timeout(const Duration(seconds:45));
      final x=r.data;
      if(!current()||r.status!=200||x is! Map||x['intent_id']!=intent||x['evidence']!=kind||x['verified']!=true) {
        throw StateError('Evidencia no confirmada');
      }
    }
    await upload('signature','image/png',signature);
    await upload('photo','image/jpeg',photo);
    if(!current())throw StateError('Sesión cambió');
    final receipt=await _client.rpc('tuktuk_company_confirm_delivery',params:{
      'p_execution':execution,'p_parcel':parcel,'p_intent':intent,'p_name':name.trim(),'p_request':request,
    }).timeout(const Duration(seconds:20));
    if(!current()||receipt is! Map||!_openScheduledUuid(_marketText(receipt['receipt_id'])??'')||
      _openScheduledInstant(receipt['delivered_at'])==null) {
      throw StateError('Entrega no confirmada');
    }
  }

  Future<bool> openScheduledOffersReady() async {
    final user = _client.auth.currentUser?.id;
    if (!marketplaceOpenScheduledOffersBuildEnabled || user == null) return false;
    try {
      final ready = await _client
          .rpc('driver_marketplace_open_scheduled_ready')
          .timeout(const Duration(seconds: 8));
      return ready == true && _client.auth.currentUser?.id == user;
    } catch (_) {
      return false;
    }
  }

  Future<List<MarketplaceOpenScheduledOffer>> openScheduledOffers() async {
    final user = _client.auth.currentUser?.id;
    if (!marketplaceOpenScheduledOffersBuildEnabled || user == null) {
      throw StateError('Acceso a reservas disponibles no confirmado.');
    }
    final rows = await _list('driver_list_marketplace_open_scheduled_offers')
        .timeout(const Duration(seconds: 12));
    if (_client.auth.currentUser?.id != user) {
      throw StateError('La sesión de conductor cambió.');
    }
    return rows.map(MarketplaceOpenScheduledOffer.fromMap)
        .whereType<MarketplaceOpenScheduledOffer>()
        .toList();
  }

  Future<Map<String, MarketplaceOpenScheduledClaimMarker>> myOpenScheduledClaimMarkers() async {
    final user = _client.auth.currentUser?.id;
    if (!marketplaceOpenScheduledOffersBuildEnabled || user == null) {
      return const {};
    }
    // This read is intentionally independent from the new-offer readiness
    // flag: existing accepted bookings must still obey their departure time.
    final rows = await _list('driver_list_my_open_scheduled_reservations')
        .timeout(const Duration(seconds: 8));
    if (_client.auth.currentUser?.id != user) return const {};
    return marketplaceOpenScheduledClaimMarkers(rows, DateTime.now());
  }

  Future<MarketplaceOpenScheduledOfferClaim> claimOpenScheduledOffer(
    String offerId,
    String vehicleId,
  ) async {
    final user = _client.auth.currentUser?.id;
    if (!marketplaceOpenScheduledOffersBuildEnabled ||
        user == null ||
        vehicleId.isEmpty ||
        !_openScheduledUuid(offerId) ||
        !await openScheduledOffersReady() ||
        _client.auth.currentUser?.id != user) {
      throw StateError('La sesión o el vehículo ya no están autorizados.');
    }
    final operationKey = marketplaceOpenScheduledClaimKey(
      driverId: user, offerId: offerId, vehicleId: vehicleId,
    );
    final value = await _one('driver_claim_marketplace_open_scheduled_offer', {
      'p_offer_id': offerId,
      'p_vehicle_id': vehicleId,
      'p_idempotency_key': operationKey,
    }).timeout(const Duration(seconds: 20));
    if (_client.auth.currentUser?.id != user) {
      throw StateError('La sesión de conductor cambió.');
    }
    final result = MarketplaceOpenScheduledOfferClaim.fromMap(value, offerId);
    if (result == null) {
      throw StateError('No se confirmó la reserva programada.');
    }
    return result;
  }

  Future<bool> scheduledAssignmentsReady() async {
    final user = _client.auth.currentUser?.id;
    if (user == null) return false;
    try {
      final ready = await _client
          .rpc('driver_marketplace_scheduled_assignments_ready')
          .timeout(const Duration(seconds: 8));
      return ready == true && _client.auth.currentUser?.id == user;
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> scheduledAssignments() async {
    final user = _client.auth.currentUser?.id;
    if (user == null) return const [];
    final rows = await _list('driver_list_marketplace_scheduled_assignments');
    return _client.auth.currentUser?.id == user ? rows : const [];
  }

  Future<void> confirmCommercialScheduledAssignment(
    String id,
    String vehicleId,
  ) async {
    // The key is stable across attempts and restarts for the same reservation.
    final digest = sha256.convert(utf8.encode('scheduled-accept-v1:$id')).toString();
    final operationKey = '${digest.substring(0, 8)}-${digest.substring(8, 12)}-'
        '8${digest.substring(13, 16)}-8${digest.substring(17, 20)}-'
        '${digest.substring(20, 32)}';
    final value = await _one('driver_confirm_marketplace_scheduled_commercial', {
      'p_assignment_id': id,
      'p_vehicle_id': vehicleId,
      'p_idempotency_key': operationKey,
    });
    if (value['status'] != 'accepted' || _marketText(value['job_id']) == null) {
      throw StateError('No se confirmó la carrera programada.');
    }
  }

  Future<void> respondToScheduledAssignment(String id, bool accept) async {
    final value = await _one(
      'driver_respond_marketplace_scheduled_assignment',
      {'p_assignment_id': id, 'p_accept': accept},
    );
    final expected = accept ? 'accepted' : 'rejected';
    if (value['id'] != id || value['status'] != expected) {
      throw StateError('No se confirmó la respuesta de la reserva.');
    }
  }

  Future<MarketplaceOnboarding> onboarding() => _one(
        'get_my_marketplace_onboarding_v2',
      ).then(MarketplaceOnboarding.fromMap);

  /// Borrador remoto privado. La activación sigue en los RPC definitivos.
  Future<Map<String, dynamic>> registrationDrafts() =>
      _one('get_my_marketplace_registration_drafts');

  Future<void> saveRegistrationDraftField({
    required String field,
    required Object value,
    String? vehicleId,
  }) async {
    if (field == 'identity_document_type') {
      await _one('save_my_marketplace_identity_document_type_draft', {
        'target_document_type': value,
      });
      return;
    }
    await _one('save_my_marketplace_registration_draft_field', {
      'target_vehicle_id': vehicleId,
      'target_field': field,
      'target_value': value,
    });
  }

  Future<void> clearRegistrationDrafts({String? vehicleId}) async {
    await _client.rpc('clear_my_marketplace_registration_drafts', params: {
      'target_vehicle_id': vehicleId,
    });
  }

  Future<MarketplaceOnboarding> saveDriver(Map<String, dynamic> params) => _one(
        'save_my_marketplace_driver_onboarding',
        params,
      ).then(MarketplaceOnboarding.fromMap);

  Future<MarketplaceOnboarding> replaceDriverPhoto({
    required String? expectedAssetId,
    required String assetId,
  }) async {
    final updated = MarketplaceOnboarding.fromMap(
      await _one('replace_my_marketplace_driver_photo', {
        'expected_photo_asset_id': expectedAssetId,
        'target_photo_asset_id': assetId,
      }),
    );
    confirmDriverPhoto(updated, assetId);
    return updated;
  }

  void confirmDriverPhoto(MarketplaceOnboarding profile, String assetId) {
    if (profile.driverPhotoAssetId != assetId ||
        !profile.assets.any((asset) => asset.id == assetId && asset.isAvailable)) {
      throw const MarketplacePhotoException(
        'El servidor no confirmó el cambio de foto. Reintenta el guardado.',
      );
    }
  }

  Future<void> retryDriverPhotoCleanup() async {
    try {
      final result = await _one('claim_my_marketplace_driver_photo_cleanup', {
        'reconcile_only': false,
      });
      final paths = result['paths'];
      if (paths is! List || paths.isEmpty) return;
      await _client.storage
          .from('marketplace-media')
          .remove(paths.cast<String>());
      await _one('claim_my_marketplace_driver_photo_cleanup', {
        'reconcile_only': true,
      });
    } catch (_) {
      // El servidor conserva los pendientes para la próxima carga o guardado.
      // La confirmación de perfil ya terminó y no depende de Storage.
    }
  }

  Future<Map<String, dynamic>> identityDocuments() =>
      _one('get_my_marketplace_identity_documents');

  Future<Map<String, dynamic>> saveIdentityDocuments({
    String? frontId,
    String? backId,
    String? documentType,
  }) =>
      documentType == null
          // Compatibilidad con documentos opcionales de perfiles anteriores.
          ? _one('save_my_marketplace_identity_documents', {
              'target_front_asset_id': frontId,
              'target_back_asset_id': backId,
            })
          : _one('save_my_marketplace_identity_documents_v2', {
              'target_front_asset_id': frontId,
              'target_back_asset_id': backId,
              'target_document_type': documentType,
            });

  Future<MarketplaceMediaAsset> uploadIdentityMedia({
    required String side,
    required Uint8List bytes,
    required String idempotencyKey,
  }) async {
    final prepared = MarketplaceMediaAsset.fromMap(
      await _one('prepare_my_marketplace_identity_upload', {
        'target_side': side,
        'target_mime_type': 'image/jpeg',
        'target_byte_size': bytes.length,
        'target_sha256': sha256.convert(bytes).toString(),
        'target_idempotency_key': idempotencyKey,
      }),
    );

    if (prepared.isAvailable) return prepared;

    if (prepared.id.isEmpty ||
        prepared.storageBucket != 'marketplace-identity' ||
        prepared.storagePath == null) {
      throw const MarketplacePhotoException(
        'No se pudo preparar el documento privado.',
      );
    }

    try {
      await _client.storage.from('marketplace-identity').uploadBinary(
            prepared.storagePath!,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: false,
            ),
          );
    } on StorageException {
      // Recuperación idempotente si Storage recibió una subida anterior.
      try {
        final recovered = MarketplaceMediaAsset.fromMap(
          await _one('finalize_my_marketplace_identity_upload', {
            'target_asset_id': prepared.id,
          }),
        );
        if (recovered.isAvailable) return recovered;
      } catch (_) {
        rethrow;
      }
      rethrow;
    }

    return MarketplaceMediaAsset.fromMap(
      await _one('finalize_my_marketplace_identity_upload', {
        'target_asset_id': prepared.id,
      }),
    );
  }

  Future<MarketplaceOnboarding> saveVehicle(Map<String, dynamic> params) =>
      _one(
        'save_my_marketplace_vehicle_onboarding',
        params,
      ).then(MarketplaceOnboarding.fromMap);

  Future<MarketplaceOnboarding> setAcceptingJobs(
    String vehicleId,
    bool acceptingJobs,
  ) =>
      _one('set_my_marketplace_accepting_jobs', {
        'target_vehicle_id': vehicleId,
        'target_accepting_jobs': acceptingJobs,
      }).then(MarketplaceOnboarding.fromMap);

  Future<void> updateDriverOperationalLocation({
    required String vehicleId,
    required double latitude,
    required double longitude,
    double? accuracyM,
    double? headingDegrees,
    double? speedMps,
    required DateTime capturedAt,
  }) async {
    await _client.rpc(
      'update_my_marketplace_driver_location',
      params: {
        'target_vehicle_id': vehicleId,
        'target_latitude': latitude,
        'target_longitude': longitude,
        'target_accuracy_m': accuracyM,
        'target_heading_degrees': headingDegrees,
        'target_speed_mps': speedMps,
        'target_captured_at': capturedAt.toUtc().toIso8601String(),
      },
    );
  }

  /// Records a real authenticated connection without requesting GPS.
  /// False means the server no longer considers this vehicle's shift active.
  Future<bool> sendDriverPresenceHeartbeat({required String vehicleId}) async {
    final result = await _client.rpc(
      'marketplace_driver_presence_heartbeat_v2',
      params: {'target_vehicle_id': vehicleId},
    );
    if (result is! bool) throw StateError('PRESENCE_HEARTBEAT_INVALID');
    return result;
  }

  Future<void> clearDriverOperationalLocation() async {
    await _client.rpc('clear_my_marketplace_driver_location');
  }

  /// Creates an isolated Marketplace draft. Does not write to Control/Hive.
  Future<Map<String, dynamic>> createVehicle({
    required String name,
    required String idempotencyKey,
  }) =>
      _one('create_my_marketplace_vehicle', {
        'target_vehicle_name': name,
        'target_idempotency_key': idempotencyKey,
      });

  Future<MarketplaceMediaAsset> adoptGoogleAvatar({
    required String idempotencyKey,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'marketplace-driver-google-avatar',
        body: {'idempotency_key': idempotencyKey},
      );
      final value = response.data;

      if (value is Map && value['error'] != null) {
        throw MarketplacePhotoException(
          _marketplaceGoogleAvatarErrorMessage(value['error']),
        );
      }

      final data = value is Map ? value['data'] : null;
      if (data is! Map) {
        throw const MarketplacePhotoException(
          'No pudimos preparar tu foto de Google. Puedes elegir otra foto.',
        );
      }

      final asset = MarketplaceMediaAsset.fromMap(data);
      if (asset.id.isEmpty || !asset.isAvailable) {
        throw const MarketplacePhotoException(
          'No pudimos guardar tu foto de Google. Puedes elegir otra foto.',
        );
      }
      return asset;
    } on MarketplacePhotoException {
      rethrow;
    } on FunctionException catch (error) {
      final details = error.details;
      final code = details is Map ? details['error'] : null;
      throw MarketplacePhotoException(
        _marketplaceGoogleAvatarErrorMessage(code),
      );
    }
  }

  Future<MarketplaceMediaAsset> prepareMedia(Map<String, dynamic> params) =>
      _one(
        'prepare_my_marketplace_media_upload',
        params,
      ).then(MarketplaceMediaAsset.fromMap);

  Future<MarketplaceMediaAsset> uploadMedia({
    required String assetKind,
    required Uint8List bytes,
    required String mimeType,
    required String extension,
    required String idempotencyKey,
  }) async {
    final prepared = await prepareMedia({
      'target_asset_kind': assetKind,
      'target_mime_type': mimeType,
      'target_byte_size': bytes.length,
      'target_extension': extension,
      'target_sha256': sha256.convert(bytes).toString(),
      'target_idempotency_key': idempotencyKey,
    });

    if (prepared.isAvailable) return prepared;

    final bucket = prepared.storageBucket;
    final path = prepared.storagePath;

    if (prepared.id.isEmpty || bucket == null || path == null) {
      throw const FormatException(
        'El servidor no devolvió una ruta válida para la imagen.',
      );
    }

    try {
      await _client.storage.from(bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: false),
          );
    } on StorageException {
      // Si la subida anterior llegó a Storage pero el cliente perdió
      // la respuesta, intentamos finalizar el mismo asset idempotente.
      try {
        final existing = await finalizeMedia(prepared.id);
        if (existing.isAvailable) return existing;
      } catch (_) {
        // Conservamos el error original de Storage.
      }
      rethrow;
    }

    return finalizeMedia(prepared.id);
  }

  Future<MarketplaceMediaAsset> finalizeMedia(String assetId) => _one(
        'finalize_my_marketplace_media_upload',
        {'target_asset_id': assetId},
      ).then(MarketplaceMediaAsset.fromMap);

  Future<MarketplaceWorkAccess> access(String vehicleId) => _one(
        'get_my_marketplace_work_access',
        {'target_vehicle_id': vehicleId},
      ).then(MarketplaceWorkAccess.fromMap);

  Future<MarketplaceWallet> wallet() =>
      _one('get_my_marketplace_wallet').then(MarketplaceWallet.fromMap);

  /// No credit is advertised when the server has not confirmed eligibility.
  Future<MarketplaceWelcomeCredit?> welcomeCredit() async =>
      MarketplaceWelcomeCredit.fromOffer(
        await _one('get_my_marketplace_welcome_offer_v1'),
      );

  /// Consulta solo lectura: la deuda nunca se mezcla con el saldo Impulsa.
  Future<double> walletDebtCup() async {
    final summary = await _one('get_my_marketplace_wallet_transition_v1');
    return _marketNumber(summary['debt_cup']);
  }

  Future<List<MarketplacePaymentMethod>> paymentMethods() =>
      _list('list_my_marketplace_payment_methods').then(
        (items) => items.map(MarketplacePaymentMethod.fromMap).toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      );

  Future<List<MarketplaceTopup>> topups({
    int limit = 50,
    DateTime? beforeRequestedAt,
    String? beforeTopupId,
  }) =>
      _list('list_my_marketplace_topups', {
        'target_limit': limit,
        'target_before_requested_at':
            beforeRequestedAt?.toUtc().toIso8601String(),
        'target_before_topup_id': beforeTopupId,
      }).then((items) => items.map(MarketplaceTopup.fromMap).toList());

  Future<MarketplaceTopup> requestTopup({
    required double amount,
    required String method,
    String? reference,
    required String idempotencyKey,
  }) =>
      _one('request_my_marketplace_topup', {
        'target_amount': amount,
        'target_method': method,
        'target_reference': reference,
        'target_request_idempotency_key': idempotencyKey,
      }).then(MarketplaceTopup.fromMap);

  // Commercial capability is web-only for this release. Native builds remain
  // on the ordinary-offer RPC, even when they understand the display metadata.
  bool get supportsComfortOffers => kIsWeb;

  static const _availableLegacyRpc =
      'list_my_marketplace_available_jobs_with_details';
  static const _availableComfortRpc =
      'list_my_marketplace_available_jobs_with_details_v2';
  static const _acceptComfortRpc = 'accept_and_start_my_marketplace_job_v2';
  DateTime? _comfortListRetryAfter;

  Future<List<MarketplaceAvailableJob>> available(String vehicleId) async {
    final params = {'target_vehicle_id': vehicleId};
    if (supportsComfortOffers &&
        !(_comfortListRetryAfter?.isAfter(DateTime.now()) ?? false)) {
      try {
        final rows = await _list(_availableComfortRpc, params);
        return rows
            .map(MarketplaceAvailableJob.fromMap)
            .where((job) => !job.hasCommercialTier ||
                (job.isComfort && _marketplaceJobStartsNow(job)))
            .toList();
      } on PostgrestException catch (error) {
        // An old backend is compatible, but permission, network and unknown
        // errors must not silently change the result or retry through v1.
        if (error.code != 'PGRST202' ||
            !error.message.contains('public.$_availableComfortRpc(')) {
          rethrow;
        }
        // Avoid making two requests per poll until the schema rolls out.
        _comfortListRetryAfter = DateTime.now().add(const Duration(minutes: 1));
      }
    }
    final rows = await _list(_availableLegacyRpc, params);
    return rows
        .map(MarketplaceAvailableJob.fromMap)
        .where((job) => !job.hasCommercialTier)
        .toList();
  }

  Future<MarketplaceJob> acceptComfortAndStart(
    String jobId,
    String vehicleId,
    String idempotencyKey,
  ) async {
    if (!supportsComfortOffers) {
      throw StateError('COMFORT_CLIENT_VERSION_REQUIRED');
    }
    // Never downgrade a commercial acceptance to a legacy write, even if
    // the RPC is absent or the result timed out. The server is the authority.
    return _one(_acceptComfortRpc, {
      'target_job_id': jobId,
      'target_vehicle_id': vehicleId,
      'target_idempotency_key': idempotencyKey,
    }).then(MarketplaceJob.fromMap);
  }

  Future<List<MarketplaceJob>> jobs(String scope) => jobsPage(scope);

  /// Read-only status of jobs represented by old local Marketplace income rows.
  Future<List<Map<String, dynamic>>> incomeVerification(List<String> jobIds) =>
      _list('list_my_marketplace_income_verification', {
        'target_job_ids': jobIds,
      });

  Future<List<MarketplaceJob>> incomePage({MarketplaceJob? after}) => _list(
        'list_my_marketplace_income_changes',
        {
          'target_limit': 50,
          if (after != null) ...{
            'target_after_updated_at':
                after.updatedAt!.toUtc().toIso8601String(),
            'target_after_job_id': after.id,
          },
        },
      ).then((items) => items.map(MarketplaceJob.fromMap).toList());

  Future<List<MarketplaceJob>> jobsPage(String scope,
          {MarketplaceJob? before}) =>
      _list(
        'list_my_marketplace_jobs_with_details',
        {
          'target_scope': scope,
          'target_limit': 50,
          if (before != null) ...{
            'target_before_created_at':
                before.createdAt!.toUtc().toIso8601String(),
            'target_before_job_id': before.id,
          },
        },
      ).then((items) => items.map(MarketplaceJob.fromMap).toList());

  Future<List<MarketplaceJobCancellationDetail>> cancellationDetails(
    Iterable<String> jobIds,
  ) {
    final ids = jobIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .take(100)
        .toList();

    if (ids.isEmpty) {
      return Future.value(const <MarketplaceJobCancellationDetail>[]);
    }

    return _list('list_my_marketplace_job_cancellations', {
      'target_job_ids': ids,
    }).then(
      (items) => items
          .map(MarketplaceJobCancellationDetail.fromMap)
          .where((item) => item.jobId.isNotEmpty)
          .toList(),
    );
  }

  Future<MarketplaceJob> acceptAndStart(
    String jobId,
    String vehicleId,
    String idempotencyKey,
  ) =>
      _one('accept_and_start_my_marketplace_job', {
        'target_job_id': jobId,
        'target_vehicle_id': vehicleId,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceJob> accept(
    String jobId,
    String vehicleId,
    String idempotencyKey,
  ) =>
      _one('accept_job', {
        'target_job_id': jobId,
        'target_vehicle_id': vehicleId,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceScheduledManualFinishPolicy?> scheduledManualFinishPolicy(
    String jobId,
  ) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    try {
      final result = await _one(
        'driver_marketplace_scheduled_manual_finish_policy',
        {'target_job_id': jobId},
      ).timeout(const Duration(seconds: 8));
      if (_client.auth.currentUser?.id != userId) return null;
      return MarketplaceScheduledManualFinishPolicy.fromMap(result);
    } catch (_) {
      // No client-side fallback when the server does not prove eligibility.
      return null;
    }
  }

  Future<void> finishPrivateScheduledWithRating({
    required String jobId,
    required int stars,
    required String idempotencyKey,
    required bool confirmedCompleted,
    String? internalNote,
  }) async {
    if (!confirmedCompleted) {
      throw StateError('Confirma que la carrera terminó.');
    }
    final result = await _one('driver_finish_private_scheduled_job_with_rating', {
      'target_job_id': jobId,
      'target_stars': stars,
      'target_internal_note': internalNote,
      'target_idempotency_key': idempotencyKey,
      'target_confirmed_completed': confirmedCompleted,
    });
    if (result['job_id'] != jobId || result['status'] != 'settled') {
      throw StateError('No se confirmó el cierre de la reserva.');
    }
  }

  Future<MarketplaceJob> finishJob(
    String jobId,
    String idempotencyKey,
  ) =>
      _one('finish_my_marketplace_job', {
        'target_job_id': jobId,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceJob> advance(
    String jobId,
    String action,
    String idempotencyKey,
  ) =>
      _one('advance_my_marketplace_job', {
        'target_job_id': jobId,
        'target_action': action,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceDriverCustomerRating> rateCustomer({
    required String jobId,
    required int stars,
    required String idempotencyKey,
    String? internalNote,
  }) =>
      _one('create_my_marketplace_customer_rating', {
        'target_job_id': jobId,
        'target_stars': stars,
        'target_internal_note': internalNote,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceDriverCustomerRating.fromMap);

  Future<MarketplaceDriverCustomerRating?> customerRating(String jobId) =>
      _list('get_my_marketplace_customer_rating', {'target_job_id': jobId})
          .then((items) => items.isEmpty
              ? null
              : MarketplaceDriverCustomerRating.fromMap(items.single));

  Future<List<MarketplaceDriverRatingEntry>> ratings({int limit = 100}) =>
      _list('list_my_marketplace_ratings', {'target_limit': limit}).then(
        (items) => items.map(MarketplaceDriverRatingEntry.fromMap).toList(),
      );

  Future<MarketplaceDriverRatingSummary> ratingSummary() => _one(
        'get_my_marketplace_rating_summary',
      ).then(MarketplaceDriverRatingSummary.fromMap);
  Future<Map<String, dynamic>> cancellationPolicy(String jobId) =>
      _one('get_my_marketplace_cancellation_policy', {'target_job_id': jobId});

  Future<MarketplaceJob> cancel(
    String jobId,
    String reason,
    String idempotencyKey,
  ) =>
      _one('cancel_my_marketplace_job', {
        'target_job_id': jobId,
        'target_reason': reason,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceCustomerContact> contact(String jobId) => _one(
        'get_my_marketplace_customer_contact',
        {'target_job_id': jobId},
      ).then(MarketplaceCustomerContact.fromMap);

  Future<MarketplaceReferralProgram> referralProgram(String projectId) => _one(
        'get_my_referral_program',
        {'target_project_id': projectId},
      ).then(MarketplaceReferralProgram.fromMap);

  Future<List<MarketplaceReferralEntry>> referrals(String projectId) => _list(
        'get_my_referrals',
        {'target_project_id': projectId},
      ).then((items) => items.map(MarketplaceReferralEntry.fromMap).toList());

  Future<String> claimReferralCode(String projectId, String code) async {
    final value = await _client.rpc(
      'claim_referral_code',
      params: {'target_project_id': projectId, 'target_code': code},
    );
    final relationshipId = _marketText(value);
    if (relationshipId != null) return relationshipId;
    throw const FormatException('Claim sin identificador de relación');
  }
}
).hasMatch(v);
  final recipient=value['recipient'],primary=value['phone'],alternate=value['alternate'],address=value['address'],note=value['note'],products=value['products'];
  if(!text(recipient,120)||!phone(primary)||(alternate!=null&&!phone(alternate))||!text(address,400)||(note!=null&&!text(note,400))||products is! List||products.length>100||products.any((x)=>!text(x,250)))return null;
  return CompanyPreviewStopContact(ordinal:expected,recipient:recipient as String,phone:primary as String,alternate:alternate as String?,address:address as String,note:note as String?,products:List<String>.unmodifiable(products.cast<String>()));
 }
}

enum MarketplaceBillingMode { trialFree, platformFree, walletCommission, unknown }

MarketplaceBillingMode marketplaceBillingMode(Object? value) =>
    switch ('$value') {
      'trial_free' => MarketplaceBillingMode.trialFree,
      'platform_free' => MarketplaceBillingMode.platformFree,
      'wallet_commission' => MarketplaceBillingMode.walletCommission,
      _ => MarketplaceBillingMode.unknown,
    };

class MarketplaceCatalogItem {
  const MarketplaceCatalogItem({
    required this.code,
    required this.name,
    required this.sortOrder,
  });

  final String code;
  final String name;
  final int sortOrder;

  factory MarketplaceCatalogItem.fromMap(Map map) => MarketplaceCatalogItem(
        code: _marketText(map['code']) ?? '',
        name: _marketText(map['name']) ?? '',
        sortOrder: _marketInt(map['sort_order']),
      );
}

class MarketplaceMediaAsset {
  const MarketplaceMediaAsset({
    required this.id,
    required this.status,
    this.assetKind,
    this.storageBucket,
    this.storagePath,
  });

  final String id;
  final String status;
  final String? assetKind;
  final String? storageBucket;
  final String? storagePath;

  bool get isAvailable => status == 'available';

  factory MarketplaceMediaAsset.fromMap(Map map) => MarketplaceMediaAsset(
        id: _marketText(map['asset_id'] ?? map['id']) ?? '',
        status: _marketText(map['status']) ?? 'unknown',
        assetKind: _marketText(map['asset_kind']),
        storageBucket: _marketText(map['storage_bucket']),
        storagePath: _marketText(map['storage_path']),
      );
}

class MarketplacePhotoException implements Exception {
  const MarketplacePhotoException(this.message);

  final String message;

  @override
  String toString() => message;
}

String _marketplaceGoogleAvatarErrorMessage(Object? value) {
  final code = value?.toString().trim();
  return switch (code) {
    'AUTHENTICATION_REQUIRED' =>
      'Tu sesión de Google venció. Inicia sesión nuevamente e inténtalo otra vez.',
    'GOOGLE_AVATAR_NOT_AVAILABLE' =>
      'Tu cuenta de Google no tiene una foto disponible. Puedes añadir una manualmente.',
    'GOOGLE_AVATAR_FETCH_FAILED' =>
      'No pudimos descargar tu foto de Google. Puedes reintentar o elegir otra foto.',
    'GOOGLE_AVATAR_TOO_LARGE' =>
      'La foto de Google supera el tamaño permitido. Elige otra imagen.',
    'GOOGLE_AVATAR_INVALID_FORMAT' =>
      'La foto de Google tiene un formato no compatible. Elige otra imagen.',
    _ =>
      'No pudimos usar tu foto de Google. Puedes reintentar o elegir otra foto.',
  };
}

class MarketplaceVehicle {
  const MarketplaceVehicle({
    required this.id,
    required this.services,
    required this.onboardingComplete,
    required this.isActive,
    required this.isAvailable,
    this.acceptingJobs = true,
    this.name,
    this.registration,
    this.categoryCode,
    this.propulsionCode,
    this.categoryOtherDescription,
    this.brand,
    this.model,
    this.year,
    this.passengerCapacity,
    this.cargoCapacityKg,
    this.cargoVolumeM3,
    this.cargoLengthCm,
    this.cargoWidthCm,
    this.cargoHeightCm,
    this.bodyType,
    this.color,
    this.mainPhotoAssetId,
    this.marketplaceStatus,
  });

  final String id;
  final String? name;
  final String? registration;
  final String? categoryCode;
  final String? propulsionCode;
  final String? categoryOtherDescription;
  final String? brand;
  final String? model;
  final int? year;
  final int? passengerCapacity;
  final double? cargoCapacityKg;
  final double? cargoVolumeM3;
  final double? cargoLengthCm;
  final double? cargoWidthCm;
  final double? cargoHeightCm;
  final String? bodyType;
  final String? color;
  final String? mainPhotoAssetId;
  final String? marketplaceStatus;
  final List<String> services;
  final bool onboardingComplete;
  final bool isActive;
  final bool isAvailable;
  final bool acceptingJobs;

  factory MarketplaceVehicle.fromMap(Map map) => MarketplaceVehicle(
        id: _marketText(map['vehicle_id'] ?? map['id']) ?? '',
        name: _marketText(map['name']),
        registration: _marketText(map['registration']),
        categoryCode: _marketText(map['category_code']),
        propulsionCode: _marketText(map['propulsion_code']),
        categoryOtherDescription:
            _marketText(map['category_other_description']),
        brand: _marketText(map['brand']),
        model: _marketText(map['model']),
        year: map['year'] == null ? null : _marketInt(map['year']),
        passengerCapacity: map['passenger_capacity'] == null
            ? null
            : _marketInt(map['passenger_capacity']),
        cargoCapacityKg: map['cargo_capacity_kg'] == null
            ? null
            : _marketNumber(map['cargo_capacity_kg']),
        cargoVolumeM3: map['cargo_volume_m3'] == null
            ? null
            : _marketNumber(map['cargo_volume_m3']),
        cargoLengthCm: map['cargo_length_cm'] == null
            ? null
            : _marketNumber(map['cargo_length_cm']),
        cargoWidthCm: map['cargo_width_cm'] == null
            ? null
            : _marketNumber(map['cargo_width_cm']),
        cargoHeightCm: map['cargo_height_cm'] == null
            ? null
            : _marketNumber(map['cargo_height_cm']),
        bodyType: _marketText(map['body_type']),
        color: _marketText(map['color']),
        mainPhotoAssetId: _marketText(map['main_photo_asset_id']),
        marketplaceStatus: _marketText(map['marketplace_status']),
        services: _marketStrings(map['services']),
        onboardingComplete: _marketBool(map['onboarding_complete']),
        isActive: _marketBool(map['is_active']),
        isAvailable: _marketBool(map['is_available']),
        acceptingJobs: map.containsKey('accepting_jobs')
            ? _marketBool(map['accepting_jobs'])
            : true,
      );
}

// Un unico vehiculo operativo en Trabajos. Conserva historicos sin ofrecerlos
// como nuevas opciones de activacion durante el onboarding.
MarketplaceVehicle? marketplaceSingleOperationalVehicle(
  List<MarketplaceVehicle> vehicles, {
  String? preferredId,
}) {
  MarketplaceVehicle? active;
  MarketplaceVehicle? preferred;
  for (final vehicle in vehicles) {
    if (vehicle.id == preferredId) preferred = vehicle;
    if (active == null &&
        vehicle.isActive &&
        vehicle.onboardingComplete &&
        vehicle.marketplaceStatus == 'active') {
      active = vehicle;
    }
  }
  return active ?? preferred ?? (vehicles.isEmpty ? null : vehicles.first);
}

class MarketplaceOnboarding {
  const MarketplaceOnboarding({
    required this.driverProfileExists,
    required this.driverSuspended,
    required this.vehicles,
    required this.vehicleCategories,
    required this.propulsionTypes,
    required this.serviceTypes,
    required this.assets,
    this.serverTime,
    this.displayName,
    this.phone,
    this.driverStatus,
    this.driverPhotoAssetId,
  });

  final DateTime? serverTime;
  final String? displayName;
  final String? phone;
  final bool driverProfileExists;
  final String? driverStatus;
  final String? driverPhotoAssetId;
  final bool driverSuspended;
  final List<MarketplaceVehicle> vehicles;
  final List<MarketplaceCatalogItem> vehicleCategories;
  final List<MarketplaceCatalogItem> propulsionTypes;
  final List<MarketplaceCatalogItem> serviceTypes;
  final List<MarketplaceMediaAsset> assets;

  factory MarketplaceOnboarding.fromMap(Map map) => MarketplaceOnboarding(
        serverTime: _marketDate(map['server_time']),
        displayName: _marketText(map['display_name']),
        phone: _marketText(map['phone']),
        driverProfileExists: _marketBool(map['driver_profile_exists']),
        driverStatus: _marketText(map['driver_status']),
        driverPhotoAssetId: _marketText(map['driver_photo_asset_id']),
        driverSuspended: _marketBool(map['driver_suspended']),
        vehicles: _marketMaps(
          map['vehicles'],
        ).map(MarketplaceVehicle.fromMap).toList(),
        vehicleCategories: _marketMaps(
          map['vehicle_categories'],
        ).map(MarketplaceCatalogItem.fromMap).toList(),
        propulsionTypes: _marketMaps(
          map['propulsion_types'],
        ).map(MarketplaceCatalogItem.fromMap).toList(),
        serviceTypes: _marketMaps(
          map['service_types'],
        ).map(MarketplaceCatalogItem.fromMap).toList(),
        assets: _marketMaps(
          map['assets'],
        ).map(MarketplaceMediaAsset.fromMap).toList(),
      );
}

class MarketplaceWorkAccess {
  const MarketplaceWorkAccess({
    required this.onboardingComplete,
    required this.driverActive,
    required this.vehicleAvailable,
    required this.trialActive,
    required this.initialDepositConfirmed,
    required this.suiteActive,
    required this.canStartTrial,
    required this.canAcceptNewJob,
    required this.nextBillingMode,
    this.serverTime,
    this.trialStartedAt,
    this.trialEndsAt,
  });

  final DateTime? serverTime;
  final bool onboardingComplete;
  final bool driverActive;
  final bool vehicleAvailable;
  final bool trialActive;
  final DateTime? trialStartedAt;
  final DateTime? trialEndsAt;
  final bool initialDepositConfirmed;
  final bool suiteActive;
  final bool canStartTrial;
  final bool canAcceptNewJob;
  final MarketplaceBillingMode nextBillingMode;

  factory MarketplaceWorkAccess.fromMap(Map map) => MarketplaceWorkAccess(
        serverTime: _marketDate(map['server_time']),
        onboardingComplete: _marketBool(map['onboarding_complete']),
        driverActive: _marketBool(map['driver_active']),
        vehicleAvailable: _marketBool(map['vehicle_available']),
        trialActive: _marketBool(map['trial_active']),
        trialStartedAt: _marketDate(map['trial_started_at']),
        trialEndsAt: _marketDate(map['trial_ends_at']),
        initialDepositConfirmed: _marketBool(map['initial_deposit_confirmed']),
        suiteActive: _marketBool(map['suite_active']),
        canStartTrial: _marketBool(map['can_start_trial']),
        canAcceptNewJob: _marketBool(map['can_accept_new_job']),
        nextBillingMode: marketplaceBillingMode(map['next_billing_mode']),
      );
}

class MarketplaceTrial {
  const MarketplaceTrial({
    this.startedVehicleId,
    this.startedAt,
    this.endsAt,
    this.createdAt,
  });

  final String? startedVehicleId;
  final DateTime? startedAt;
  final DateTime? endsAt;
  final DateTime? createdAt;

  factory MarketplaceTrial.fromMap(Map map) => MarketplaceTrial(
        startedVehicleId: _marketText(map['started_vehicle_id']),
        startedAt: _marketDate(map['started_at']),
        endsAt: _marketDate(map['ends_at']),
        createdAt: _marketDate(map['created_at']),
      );
}

class MarketplacePaymentMethod {
  const MarketplacePaymentMethod({
    required this.code,
    required this.name,
    required this.confirmationMode,
    required this.requiresReference,
    required this.sortOrder,
  });

  final String code;
  final String name;
  final String confirmationMode;
  final bool requiresReference;
  final int sortOrder;

  factory MarketplacePaymentMethod.fromMap(Map map) => MarketplacePaymentMethod(
        code: _marketText(map['code']) ?? '',
        name: _marketText(map['name']) ?? '',
        confirmationMode: _marketText(map['confirmation_mode']) ?? '',
        requiresReference: _marketBool(map['requires_reference']),
        sortOrder: _marketInt(map['sort_order']),
      );
}

class MarketplaceTopup {
  const MarketplaceTopup({
    required this.id,
    required this.amount,
    required this.currency,
    required this.status,
    required this.method,
    this.methodName,
    this.reference,
    this.requestedAt,
    this.confirmedAt,
    this.rejectedAt,
    this.rejectionReason,
  });

  final String id;
  final double amount;
  final String currency;
  final String status;
  final String method;
  final String? methodName;
  final String? reference;
  final DateTime? requestedAt;
  final DateTime? confirmedAt;
  final DateTime? rejectedAt;
  final String? rejectionReason;

  factory MarketplaceTopup.fromMap(Map map) => MarketplaceTopup(
        id: _marketText(map['topup_id'] ?? map['id']) ?? '',
        amount: _marketNumber(map['amount']),
        currency: _marketText(map['currency']) ?? 'CUP',
        status: _marketText(map['status']) ?? 'unknown',
        method: _marketText(map['method']) ?? '',
        methodName: _marketText(map['method_name']),
        reference: _marketText(map['reference']),
        requestedAt: _marketDate(map['requested_at']),
        confirmedAt: _marketDate(map['confirmed_at']),
        rejectedAt: _marketDate(map['rejected_at']),
        rejectionReason: _marketText(map['rejection_reason']),
      );
}

/// Server-authorized welcome credit; never part of the wallet balance.
enum MarketplaceWelcomeCreditState { register, completeRegistration, available }

class MarketplaceWelcomeCredit {
  const MarketplaceWelcomeCredit._(this.limitCup,
    [this.state = MarketplaceWelcomeCreditState.available]);
  final double limitCup;
  final MarketplaceWelcomeCreditState state;

  bool get isAvailable => state == MarketplaceWelcomeCreditState.available;

  static MarketplaceWelcomeCredit? fromOffer(Map map) {
    final state = switch (map['offer_state']) {
      'register' => MarketplaceWelcomeCreditState.register,
      'complete_registration' => MarketplaceWelcomeCreditState.completeRegistration,
      'available' => MarketplaceWelcomeCreditState.available,
      _ => null,
    };
    final limit = _marketNumber(map['credit_limit_cup']);
    if (state == null || !limit.isFinite || limit <= 0) return null;
    return MarketplaceWelcomeCredit._(limit, state);
  }

  static MarketplaceWelcomeCredit? fromMap(Map map) {
    if (map['welcome_credit_available'] != true ||
        map['credit_available'] != true ||
        map['active'] != true) {
      return null;
    }
    final limit = _marketNumber(map['credit_limit_cup']);
    if (!limit.isFinite || limit <= 0) return null;
    return MarketplaceWelcomeCredit._(limit);
  }
}

class MarketplaceWallet {
  const MarketplaceWallet({
    required this.currency,
    required this.totalBalance,
    required this.reservedBalance,
    required this.availableBalance,
    required this.initialDepositConfirmed,
    required this.currentInitialMinimumDeposit,
    required this.commissionRate,
    this.initialDepositConfirmedAt,
    this.initialDepositAmount,
    this.initialMinimumSnapshot,
    this.realBalance,
    this.promotionalBalance,
    this.realAvailableBalance,
    this.promotionalAvailableBalance,
  });

  final String currency;
  final double totalBalance;
  final double reservedBalance;
  final double availableBalance;
  final double? realBalance;
  final double? promotionalBalance;
  final double? realAvailableBalance;
  final double? promotionalAvailableBalance;
  final bool initialDepositConfirmed;
  final DateTime? initialDepositConfirmedAt;
  final double? initialDepositAmount;
  final double? initialMinimumSnapshot;
  final double currentInitialMinimumDeposit;
  final double commissionRate;

  factory MarketplaceWallet.fromMap(Map map) => MarketplaceWallet(
        currency: _marketText(map['currency']) ?? 'CUP',
        totalBalance: _marketNumber(map['total_balance']),
        reservedBalance: _marketNumber(map['reserved_balance']),
        availableBalance: _marketNumber(map['available_balance']),
        realBalance: map['real_balance'] == null
            ? null
            : _marketNumber(map['real_balance']),
        promotionalBalance: map['promotional_balance'] == null
            ? null
            : _marketNumber(map['promotional_balance']),
        realAvailableBalance: map['real_available_balance'] == null
            ? null
            : _marketNumber(map['real_available_balance']),
        promotionalAvailableBalance:
            map['promotional_available_balance'] == null
                ? null
                : _marketNumber(map['promotional_available_balance']),
        initialDepositConfirmed: _marketBool(map['initial_deposit_confirmed']),
        initialDepositConfirmedAt:
            _marketDate(map['initial_deposit_confirmed_at']),
        initialDepositAmount: map['initial_deposit_amount'] == null
            ? null
            : _marketNumber(map['initial_deposit_amount']),
        initialMinimumSnapshot: map['initial_minimum_snapshot'] == null
            ? null
            : _marketNumber(map['initial_minimum_snapshot']),
        currentInitialMinimumDeposit: _marketNumber(
          map['current_initial_minimum_deposit'],
        ),
        commissionRate: _marketNumber(map['commission_rate']),
      );
}

// Ride settlement is informational, separate from wallet billing and top-ups.
String? marketplaceRidePaymentMethod(Object? value) => switch (value) {
      'cash' => 'cash',
      'transfer' => 'transfer',
      _ => null,
    };

String marketplaceRidePaymentLabel(String? value) => switch (value) {
      'cash' => 'Efectivo',
      'transfer' => 'Transferencia',
      _ => 'No especificado',
    };

class MarketplaceAvailableJob {
  const MarketplaceAvailableJob({
    required this.id,
    required this.serviceCode,
    required this.finalPrice,
    required this.currency,
    this.ridePaymentMethod,
    this.commercialTier,
    this.hasCommercialVehicleAlias = false,
    this.commissionRate,
    this.commissionAmount,
    this.missingBalance,
    this.canAccept,
    this.status,
    this.originText,
    this.destinationText,
    this.originLat,
    this.originLon,
    this.destinationLat,
    this.destinationLon,
    this.scheduledFor,
    this.passengerCount,
    this.cargoWeightKg,
    this.cargoVolumeM3,
    this.cargoLengthCm,
    this.cargoWidthCm,
    this.cargoHeightCm,
    this.requiredBodyType,
    this.customerNotes,
    this.loadHelp = false,
    this.unloadHelp = false,
    this.urgent = false,
    this.stopCount,
    this.publishedAt,
    this.expiresAt,
    this.createdAt,
  });

  final String id;
  final String? status;
  final String serviceCode;
  final String? originText;
  final String? destinationText;
  final double? originLat;
  final double? originLon;
  final double? destinationLat;
  final double? destinationLon;
  final DateTime? scheduledFor;
  final int? passengerCount;
  final double? cargoWeightKg;
  final double? cargoVolumeM3;
  final double? cargoLengthCm;
  final double? cargoWidthCm;
  final double? cargoHeightCm;
  final String? requiredBodyType;
  final String? customerNotes;
  final bool loadHelp;
  final bool unloadHelp;
  final bool urgent;
  final int? stopCount;
  final double finalPrice;
  final String currency;
  final String? ridePaymentMethod;
  /// Descriptive server metadata, not a grant to receive or accept work.
  final String? commercialTier;
  final bool hasCommercialVehicleAlias;
  bool get hasCommercialTier =>
      commercialTier != null || hasCommercialVehicleAlias;
  bool get isComfort => serviceCode == 'passenger' && commercialTier == 'comfort';
  final double? commissionRate;
  final double? commissionAmount;
  final double? missingBalance;
  final bool? canAccept;

  /// Solo ofrece el consentimiento si el servidor permite aceptar a crédito.
  bool get usesInitialCredit =>
      canAccept == true &&
      (commissionAmount ?? 0) > 0 &&
      (missingBalance ?? 0) > 0;

  final DateTime? publishedAt;
  final DateTime? expiresAt;
  final DateTime? createdAt;

  factory MarketplaceAvailableJob.fromMap(Map map) => MarketplaceAvailableJob(
        id: _marketText(map['job_id'] ?? map['id']) ?? '',
        status: _marketText(map['status']),
        serviceCode: _marketText(map['service_code']) ?? '',
        commercialTier: _marketText(map['commercial_tier']),
        hasCommercialVehicleAlias: const {'comfort', 'confort'}.contains(
          _marketText(map['vehicle_category_code']),
        ) || const {'comfort', 'confort'}.contains(
          _marketText(map['pricing_vehicle_category_code']),
        ),
        originText: _marketText(map['origin_text']),
        destinationText: _marketText(map['destination_text']),
        originLat:
            map['origin_lat'] == null ? null : _marketNumber(map['origin_lat']),
        originLon:
            map['origin_lon'] == null ? null : _marketNumber(map['origin_lon']),
        destinationLat: map['destination_lat'] == null
            ? null
            : _marketNumber(map['destination_lat']),
        destinationLon: map['destination_lon'] == null
            ? null
            : _marketNumber(map['destination_lon']),
        scheduledFor: _marketDate(map['scheduled_for']),
        passengerCount: map['passenger_count'] == null
            ? null
            : _marketInt(map['passenger_count']),
        cargoWeightKg: map['cargo_weight_kg'] == null
            ? null
            : _marketNumber(map['cargo_weight_kg']),
        cargoVolumeM3: map['cargo_volume_m3'] == null
            ? null
            : _marketNumber(map['cargo_volume_m3']),
        cargoLengthCm: map['cargo_length_cm'] == null
            ? null
            : _marketNumber(map['cargo_length_cm']),
        cargoWidthCm: map['cargo_width_cm'] == null
            ? null
            : _marketNumber(map['cargo_width_cm']),
        cargoHeightCm: map['cargo_height_cm'] == null
            ? null
            : _marketNumber(map['cargo_height_cm']),
        requiredBodyType: _marketText(map['required_body_type']),
        customerNotes: _marketText(map['customer_notes']),
        loadHelp: map['load_help'] == true,
        unloadHelp: map['unload_help'] == true,
        urgent: map['urgent'] == true,
        stopCount: map['stop_count'] == null ? null : _marketInt(map['stop_count']),
        finalPrice: _marketNumber(map['final_price']),
        currency: _marketText(map['currency']) ?? 'CUP',
        ridePaymentMethod: marketplaceRidePaymentMethod(map['ride_payment_method']),
        commissionRate: map['commission_rate'] == null
            ? null : _marketNumber(map['commission_rate']),
        commissionAmount: map['commission_amount'] == null
            ? null : _marketNumber(map['commission_amount']),
        missingBalance: map['missing_balance'] == null
            ? null : _marketNumber(map['missing_balance']),
        canAccept: map['can_accept'] == null
            ? null : _marketBool(map['can_accept']),
        publishedAt: _marketDate(map['published_at']),
        expiresAt: _marketDate(map['expires_at']),
        createdAt: _marketDate(map['created_at']),
      );
}

class MarketplaceJob {
  const MarketplaceJob({
    required this.id,
    required this.status,
    required this.billingMode,
    required this.finalPrice,
    required this.currency,
    this.ridePaymentMethod,
    this.commercialTier,
    this.isTest,
    this.vehicleName,
    this.vehicleRegistration,
    this.serviceCode,
    this.originText,
    this.destinationText,
    this.originLat,
    this.originLon,
    this.destinationLat,
    this.destinationLon,
    this.distanceKm,
    this.scheduledFor,
    this.passengerCount,
    this.cargoWeightKg,
    this.cargoVolumeM3,
    this.cargoLengthCm,
    this.cargoWidthCm,
    this.cargoHeightCm,
    this.requiredBodyType,
    this.customerNotes,
    this.loadHelp = false,
    this.unloadHelp = false,
    this.urgent = false,
    this.stopCount,
    this.vehicleId,
    this.commissionAmountSnapshot,
    this.trialStartedAtSnapshot,
    this.trialEndsAtSnapshot,
    this.acceptedAt,
    this.completedAt,
    this.cancelledAt,
    this.publishedAt,
    this.expiresAt,
    this.createdAt,
    this.updatedAt,
    this.incidentFromStatus,
    this.incidentOpenedAt,
    this.incidentReason,
    this.incidentResolution,
    this.incidentResolvedAt,
    this.nextAction,
  });

  final String id;
  final String status;
  // Unknown flags fail closed for income; trial_free is a separate billing rule.
  final bool? isTest;
  final String? vehicleName;
  final String? vehicleRegistration;
  final String? serviceCode;
  final String? originText;
  final String? destinationText;
  final double? originLat;
  final double? originLon;
  final double? destinationLat;
  final double? destinationLon;
  final double? distanceKm;
  final DateTime? scheduledFor;
  final int? passengerCount;
  final double? cargoWeightKg;
  final double? cargoVolumeM3;
  final double? cargoLengthCm;
  final double? cargoWidthCm;
  final double? cargoHeightCm;
  final String? requiredBodyType;
  final String? customerNotes;
  final bool loadHelp;
  final bool unloadHelp;
  final bool urgent;
  final int? stopCount;
  final double finalPrice;
  final String currency;
  final String? ridePaymentMethod;
  /// Descriptive server metadata, not a grant to receive or accept work.
  final String? commercialTier;
  bool get isComfort => serviceCode == 'passenger' && commercialTier == 'comfort';
  final String? vehicleId;
  final MarketplaceBillingMode billingMode;
  final double? commissionAmountSnapshot;
  final DateTime? trialStartedAtSnapshot;
  final DateTime? trialEndsAtSnapshot;
  final DateTime? acceptedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final DateTime? publishedAt;
  final DateTime? expiresAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? incidentFromStatus;
  final DateTime? incidentOpenedAt;
  final String? incidentReason;
  final String? incidentResolution;
  final DateTime? incidentResolvedAt;
  final String? nextAction;

  MarketplaceMapPoint? get originPoint => originLat == null || originLon == null
      ? null
      : MarketplaceMapPoint(
          label: originText ?? 'Recogida',
          lat: originLat!,
          lon: originLon!,
        );

  MarketplaceMapPoint? get destinationPoint =>
      destinationLat == null || destinationLon == null
          ? null
          : MarketplaceMapPoint(
              label: destinationText ?? 'Destino',
              lat: destinationLat!,
              lon: destinationLon!,
            );

  factory MarketplaceJob.fromMap(Map map) => MarketplaceJob(
        id: _marketText(map['job_id'] ?? map['id']) ?? '',
        status: _marketText(map['status']) ?? 'unknown',
        isTest: map['is_test'] is bool ? map['is_test'] as bool : null,
        vehicleName: _marketText(map['vehicle_name']),
        vehicleRegistration: _marketText(map['vehicle_registration']),
        serviceCode: _marketText(map['service_code']),
        commercialTier: _marketText(map['commercial_tier']),
        originText: _marketText(map['origin_text']),
        destinationText: _marketText(map['destination_text']),
        originLat:
            map['origin_lat'] == null ? null : _marketNumber(map['origin_lat']),
        originLon:
            map['origin_lon'] == null ? null : _marketNumber(map['origin_lon']),
        destinationLat: map['destination_lat'] == null
            ? null
            : _marketNumber(map['destination_lat']),
        destinationLon: map['destination_lon'] == null
            ? null
            : _marketNumber(map['destination_lon']),
        distanceKm: map['distance_km'] == null
            ? null
            : _marketNumber(map['distance_km']),
        scheduledFor: _marketDate(map['scheduled_for']),
        passengerCount: map['passenger_count'] == null
            ? null
            : _marketInt(map['passenger_count']),
        cargoWeightKg: map['cargo_weight_kg'] == null
            ? null
            : _marketNumber(map['cargo_weight_kg']),
        cargoVolumeM3: map['cargo_volume_m3'] == null
            ? null
            : _marketNumber(map['cargo_volume_m3']),
        cargoLengthCm: map['cargo_length_cm'] == null
            ? null
            : _marketNumber(map['cargo_length_cm']),
        cargoWidthCm: map['cargo_width_cm'] == null
            ? null
            : _marketNumber(map['cargo_width_cm']),
        cargoHeightCm: map['cargo_height_cm'] == null
            ? null
            : _marketNumber(map['cargo_height_cm']),
        requiredBodyType: _marketText(map['required_body_type']),
        customerNotes: _marketText(map['customer_notes']),
        loadHelp: map['load_help'] == true,
        unloadHelp: map['unload_help'] == true,
        urgent: map['urgent'] == true,
        stopCount: map['stop_count'] == null ? null : _marketInt(map['stop_count']),
        finalPrice: _marketNumber(map['final_price']),
        currency: _marketText(map['currency']) ?? 'CUP',
        ridePaymentMethod: marketplaceRidePaymentMethod(map['ride_payment_method']),
        vehicleId: _marketText(map['vehicle_id'] ?? map['assigned_vehicle_id']),
        billingMode: marketplaceBillingMode(map['billing_mode']),
        commissionAmountSnapshot: map['commission_amount_snapshot'] == null
            ? null
            : _marketNumber(map['commission_amount_snapshot']),
        trialStartedAtSnapshot: _marketDate(map['trial_started_at_snapshot']),
        trialEndsAtSnapshot: _marketDate(map['trial_ends_at_snapshot']),
        acceptedAt: _marketDate(map['accepted_at']),
        completedAt: _marketDate(map['completed_at']),
        cancelledAt: _marketDate(map['cancelled_at']),
        publishedAt: _marketDate(map['published_at']),
        expiresAt: _marketDate(map['expires_at']),
        createdAt: _marketDate(map['created_at']),
        updatedAt: _marketDate(map['updated_at']),
        incidentFromStatus: _marketText(map['incident_from_status']),
        incidentOpenedAt: _marketDate(map['incident_opened_at']),
        incidentReason: _marketText(map['incident_reason']),
        incidentResolution: _marketText(map['incident_resolution']),
        incidentResolvedAt: _marketDate(map['incident_resolved_at']),
        nextAction: _marketText(map['next_driver_action']),
      );
}

class MarketplaceJobCancellationDetail {
  const MarketplaceJobCancellationDetail({
    required this.jobId,
    this.cancelledBy,
    this.cancellationReason,
    this.cancelledAt,
  });

  final String jobId;
  final String? cancelledBy;
  final String? cancellationReason;
  final DateTime? cancelledAt;

  factory MarketplaceJobCancellationDetail.fromMap(Map map) =>
      MarketplaceJobCancellationDetail(
        jobId: _marketText(map['job_id']) ?? '',
        cancelledBy: _marketText(map['cancelled_by']),
        cancellationReason: _marketText(map['cancellation_reason']),
        cancelledAt: _marketDate(map['cancelled_at']),
      );
}

class MarketplaceCustomerContact {
  const MarketplaceCustomerContact({this.name, this.phone});

  final String? name;
  final String? phone;

  factory MarketplaceCustomerContact.fromMap(Map map) =>
      MarketplaceCustomerContact(
        name: _marketText(map['customer_display_name']),
        phone: _marketText(map['customer_whatsapp_phone']),
      );
}

class MarketplaceReferralProgram {
  const MarketplaceReferralProgram({
    required this.enabled,
    required this.rewardMode,
    required this.rewardEnabled,
    required this.rewardAmount,
    required this.rewardRuleVersion,
    required this.qualificationMode,
    required this.referredCount,
    required this.qualifiedCount,
    required this.rewardedCount,
    this.rewardCurrency,
    this.code,
    this.link,
    this.rewardDays,
  });

  final bool enabled;
  final String rewardMode;
  final bool rewardEnabled;
  final double rewardAmount;
  final String? rewardCurrency;
  final int rewardRuleVersion;
  final String qualificationMode;
  final String? code;
  final String? link;
  final int referredCount;
  final int qualifiedCount;
  final int rewardedCount;
  final int? rewardDays;

  bool get isWalletMode => rewardMode == 'marketplace_wallet_credit';

  factory MarketplaceReferralProgram.fromMap(Map map) =>
      MarketplaceReferralProgram(
        enabled: _marketBool(map['enabled']),
        rewardMode: _marketText(map['reward_mode']) ?? 'legacy_days',
        rewardEnabled: map.containsKey('reward_enabled')
            ? _marketBool(map['reward_enabled'])
            : _marketBool(map['enabled']),
        rewardAmount: _marketNumber(map['reward_amount']),
        rewardCurrency: _marketText(map['reward_currency']),
        rewardRuleVersion: _marketInt(map['reward_rule_version']),
        qualificationMode: _marketText(map['qualification_mode']) ?? 'unknown',
        code: _marketText(map['code']),
        link: _marketText(map['link']),
        referredCount: _marketInt(map['referred_count']),
        qualifiedCount: _marketInt(map['qualified_count']),
        rewardedCount: _marketInt(
          map['rewarded_count'] ??
              map['earned_rewards'] ??
              map['applied_rewards'],
        ),
        rewardDays:
            map['reward_days'] == null ? null : _marketInt(map['reward_days']),
      );
}

class MarketplaceReferralEntry {
  const MarketplaceReferralEntry({
    required this.status,
    required this.rewardAmount,
    this.relationshipId,
    this.name,
    this.rewardCurrency,
    this.rewardSource,
    this.qualificationJobId,
    this.rewardedAt,
    this.createdAt,
    this.qualifiedAt,
    this.rewardDays,
  });

  final String? relationshipId;
  final String? name;
  final String status;
  final double rewardAmount;
  final String? rewardCurrency;
  final String? rewardSource;
  final String? qualificationJobId;
  final DateTime? rewardedAt;
  final DateTime? createdAt;
  final DateTime? qualifiedAt;
  final int? rewardDays;

  factory MarketplaceReferralEntry.fromMap(Map map) => MarketplaceReferralEntry(
        relationshipId: _marketText(map['relationship_id']),
        name: _marketText(map['name']),
        status: _marketText(map['status']) ?? 'unknown',
        rewardAmount: _marketNumber(map['reward_amount']),
        rewardCurrency: _marketText(map['reward_currency']),
        rewardSource: _marketText(map['reward_source']),
        qualificationJobId: _marketText(map['qualification_job_id']),
        rewardedAt: _marketDate(map['rewarded_at']),
        createdAt: _marketDate(map['created_at']),
        qualifiedAt: _marketDate(map['qualified_at']),
        rewardDays:
            map['reward_days'] == null ? null : _marketInt(map['reward_days']),
      );
}

class MarketplaceDriverCustomerRating {
  const MarketplaceDriverCustomerRating({
    required this.jobId,
    required this.stars,
    this.createdAt,
  });

  final String jobId;
  final int stars;
  final DateTime? createdAt;

  factory MarketplaceDriverCustomerRating.fromMap(Map map) =>
      MarketplaceDriverCustomerRating(
        jobId: _marketText(map['job_id']) ?? '',
        stars: _marketInt(map['stars']),
        createdAt: _marketDate(map['created_at']),
      );
}

class MarketplaceDriverRatingEntry {
  const MarketplaceDriverRatingEntry({
    required this.jobId,
    required this.isTest,
    this.serviceCode,
    this.serviceDate,
    this.receivedStars,
    this.givenStars,
    this.receivedAt,
    this.givenAt,
  });

  final String jobId;
  final String? serviceCode;
  final DateTime? serviceDate;
  final int? receivedStars;
  final int? givenStars;
  final DateTime? receivedAt;
  final DateTime? givenAt;
  final bool isTest;

  factory MarketplaceDriverRatingEntry.fromMap(Map map) =>
      MarketplaceDriverRatingEntry(
        jobId: _marketText(map['job_id']) ?? '',
        serviceCode: _marketText(map['service_code']),
        serviceDate: _marketDate(map['service_date']),
        receivedStars: map['received_stars'] == null
            ? null
            : _marketInt(map['received_stars']),
        givenStars:
            map['given_stars'] == null ? null : _marketInt(map['given_stars']),
        receivedAt: _marketDate(map['received_at']),
        givenAt: _marketDate(map['given_at']),
        isTest: _marketBool(map['is_test']),
      );
}

class MarketplaceDriverRatingSummary {
  const MarketplaceDriverRatingSummary({
    required this.ratingCount,
    required this.rankedDriverCount,
    required this.rankingEligible,
    required this.minimumRatings,
    this.averageStars,
    this.rankPosition,
  });

  final double? averageStars;
  final int ratingCount;
  final int? rankPosition;
  final int rankedDriverCount;
  final bool rankingEligible;
  final int minimumRatings;

  factory MarketplaceDriverRatingSummary.fromMap(Map map) =>
      MarketplaceDriverRatingSummary(
        averageStars: map['average_stars'] == null
            ? null
            : _marketNumber(map['average_stars']),
        ratingCount: _marketInt(map['rating_count']),
        rankPosition: map['rank_position'] == null
            ? null
            : _marketInt(map['rank_position']),
        rankedDriverCount: _marketInt(map['ranked_driver_count']),
        rankingEligible: _marketBool(map['ranking_eligible']),
        minimumRatings: _marketInt(map['minimum_ratings']),
      );
}

/// Server-first Marketplace gateway. Jobs, wallet and trials never enter Hive/sync.
class MarketplaceService {
  MarketplaceService(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>> _one(
    String rpc, [
    Map<String, dynamic>? params,
  ]) async {
    final value = await _client.rpc(rpc, params: params);
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    if (value is List && value.isNotEmpty && value.first is Map) {
      return Map<String, dynamic>.from(value.first as Map);
    }
    return <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> _list(
    String rpc, [
    Map<String, dynamic>? params,
  ]) async {
    final value = await _client.rpc(rpc, params: params);
    return value is List
        ? value
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : const [];
  }

  // Read-only, server-authorized preview for the actual verified paid owner.
  // Web only; no actual company dispatch is enabled by this boolean.
  Future<bool> companyOwnerPreviewReady() async {
    final actor = _client.auth.currentUser?.id;
    if (!kIsWeb || actor == null) return false;
    try {
      final value = await _client.rpc('driver_tuktuk_company_owner_preview_ready_v1')
          .timeout(const Duration(seconds: 8));
      return value == true && _client.auth.currentUser?.id == actor;
    } catch (_) {
      return false;
    }
  }

  Future<bool> companyPrivateOffersReady() async {
    final actor = _client.auth.currentUser?.id;
    if(!companyPrivateOffersBuildEnabled || actor == null) return false;
    try {
      final v=await _client.rpc('driver_tuktuk_company_private_offers_ready_v2')
          .timeout(const Duration(seconds:8));
      return v==true && _client.auth.currentUser?.id==actor;
    }catch(_){return false;}
  }

  Future<List<CompanyPrivateOffer>> companyPrivateOffers() async {
    final actor=_client.auth.currentUser?.id;
    if(actor==null || !await companyPrivateOffersReady() || actor!=_client.auth.currentUser?.id) {
      throw StateError('Acceso no confirmado');
    }
    final rows=await _list('driver_list_tuktuk_company_private_offers_v2', {'p_limit':25}).timeout(const Duration(seconds:12));
    if(_client.auth.currentUser?.id!=actor)throw StateError('Sesión de conductor cambió');
    return rows.map(CompanyPrivateOffer.fromMap).whereType<CompanyPrivateOffer>().toList(growable:false);
  }

  Future<String> respondCompanyPrivateOffer(String id,bool accept,bool helperConfirmed) async {
    final actor=_client.auth.currentUser?.id;
    if(actor==null || !_openScheduledUuid(id) || !await companyPrivateOffersReady() || actor!=_client.auth.currentUser?.id) {
      throw StateError('Acceso no confirmado');
    }
    final value=await _client.rpc('driver_respond_tuktuk_company_private_offer_v3',params:{
      'p_offer':id,'p_accept':accept,'p_helper_confirmed':helperConfirmed,
      'p_key':companyPrivateOfferResponseKey(actor,id,accept),
    }).timeout(const Duration(seconds:20));
    if(_client.auth.currentUser?.id!=actor || value is! String ||
       !(accept?const {'accepted_pending_native','assigned_company','expired'}:const {'declined','expired'}).contains(value)) {
      throw StateError('Respuesta no confirmada');
    }
    return value;
  }


  Future<CompanyExecutionItinerary> companyExecutionItinerary(String id) async {
    final actor=_client.auth.currentUser?.id;
    if(actor==null||!companyPrivateOffersBuildEnabled||!_openScheduledUuid(id))throw StateError('Acceso no confirmado');
    final x=await _client.rpc('driver_get_tuktuk_company_itinerary_v3',params:{'p_execution':id}).timeout(const Duration(seconds:12));
    if(actor!=_client.auth.currentUser?.id||x is! Map)throw StateError('Sesión o recorrido no confirmado');
    final parsed=CompanyExecutionItinerary.fromMap(x,id);
    if(parsed==null)throw StateError('Recorrido incompleto');
    return parsed;
  }
  Future<void> companyExecutionTransition(String id,String event,bool helperPresent) async {
    final actor=_client.auth.currentUser?.id;
    if(actor==null||!companyPrivateOffersBuildEnabled||!_openScheduledUuid(id)||
       !const {'start','finish'}.contains(event)) { throw StateError('Acceso no confirmado'); }
    final x=await _client.rpc(event=='start'?'driver_start_tuktuk_company_execution_v4':'driver_finish_tuktuk_company_execution_v3',params:{
      'p_execution':id,'p_key':companyExecutionKey(actor,id,event),
      if(event=='start')'p_helper_present':helperPresent,
    }).timeout(const Duration(seconds:20));
    if(actor!=_client.auth.currentUser?.id||x!=id)throw StateError('Operación no confirmada');
  }


  Future<void> companyConfirmDelivery(String execution,String parcel,String request,
      String name,Uint8List signature,Uint8List photo) async {
    final actor=_client.auth.currentUser?.id;
    bool current()=>companyPrivateOffersBuildEnabled&&actor!=null&&_client.auth.currentUser?.id==actor;
    if(!current()||!_openScheduledUuid(execution)||!_openScheduledUuid(parcel)||!_openScheduledUuid(request)||
       name.trim().isEmpty||name.trim().length>120||signature.isEmpty||signature.length>1048576||photo.isEmpty||photo.length>5242880) {
      throw StateError('Comprobante inválido');
    }
    final api=_client.functions;
    final p=await api.invoke('company-delivery-media',headers:{'X-Entrega-Operacion':'prepare','Content-Type':'application/json'},
      body:{'execution':execution,'parcel':parcel,'request':request}).timeout(const Duration(seconds:20));
    final data=p.data;
    if(!current()||p.status!=200||data is! Map)throw StateError('Comprobante no preparado');
    final intent=_marketText(data['intent_id']);
    if(intent==null||!_openScheduledUuid(intent))throw StateError('Comprobante no preparado');
    Future<void> upload(String kind,String mime,Uint8List bytes) async {
      if(!current())throw StateError('Sesión cambió');
      final r=await api.invoke('company-delivery-media',headers:{
        'X-Entrega-Operacion':'upload','Content-Type':mime,'X-Entrega-Ejecucion':execution,
        'X-Entrega-Paquete':parcel,'X-Entrega-Solicitud':request,'X-Entrega-Intento':intent,
        'X-Entrega-Evidencia':kind,
      },body:bytes).timeout(const Duration(seconds:45));
      final x=r.data;
      if(!current()||r.status!=200||x is! Map||x['intent_id']!=intent||x['evidence']!=kind||x['verified']!=true) {
        throw StateError('Evidencia no confirmada');
      }
    }
    await upload('signature','image/png',signature);
    await upload('photo','image/jpeg',photo);
    if(!current())throw StateError('Sesión cambió');
    final receipt=await _client.rpc('tuktuk_company_confirm_delivery',params:{
      'p_execution':execution,'p_parcel':parcel,'p_intent':intent,'p_name':name.trim(),'p_request':request,
    }).timeout(const Duration(seconds:20));
    if(!current()||receipt is! Map||!_openScheduledUuid(_marketText(receipt['receipt_id'])??'')||
      _openScheduledInstant(receipt['delivered_at'])==null) {
      throw StateError('Entrega no confirmada');
    }
  }

  Future<bool> openScheduledOffersReady() async {
    final user = _client.auth.currentUser?.id;
    if (!marketplaceOpenScheduledOffersBuildEnabled || user == null) return false;
    try {
      final ready = await _client
          .rpc('driver_marketplace_open_scheduled_ready')
          .timeout(const Duration(seconds: 8));
      return ready == true && _client.auth.currentUser?.id == user;
    } catch (_) {
      return false;
    }
  }

  Future<List<MarketplaceOpenScheduledOffer>> openScheduledOffers() async {
    final user = _client.auth.currentUser?.id;
    if (!marketplaceOpenScheduledOffersBuildEnabled || user == null) {
      throw StateError('Acceso a reservas disponibles no confirmado.');
    }
    final rows = await _list('driver_list_marketplace_open_scheduled_offers')
        .timeout(const Duration(seconds: 12));
    if (_client.auth.currentUser?.id != user) {
      throw StateError('La sesión de conductor cambió.');
    }
    return rows.map(MarketplaceOpenScheduledOffer.fromMap)
        .whereType<MarketplaceOpenScheduledOffer>()
        .toList();
  }

  Future<Map<String, MarketplaceOpenScheduledClaimMarker>> myOpenScheduledClaimMarkers() async {
    final user = _client.auth.currentUser?.id;
    if (!marketplaceOpenScheduledOffersBuildEnabled || user == null) {
      return const {};
    }
    // This read is intentionally independent from the new-offer readiness
    // flag: existing accepted bookings must still obey their departure time.
    final rows = await _list('driver_list_my_open_scheduled_reservations')
        .timeout(const Duration(seconds: 8));
    if (_client.auth.currentUser?.id != user) return const {};
    return marketplaceOpenScheduledClaimMarkers(rows, DateTime.now());
  }

  Future<MarketplaceOpenScheduledOfferClaim> claimOpenScheduledOffer(
    String offerId,
    String vehicleId,
  ) async {
    final user = _client.auth.currentUser?.id;
    if (!marketplaceOpenScheduledOffersBuildEnabled ||
        user == null ||
        vehicleId.isEmpty ||
        !_openScheduledUuid(offerId) ||
        !await openScheduledOffersReady() ||
        _client.auth.currentUser?.id != user) {
      throw StateError('La sesión o el vehículo ya no están autorizados.');
    }
    final operationKey = marketplaceOpenScheduledClaimKey(
      driverId: user, offerId: offerId, vehicleId: vehicleId,
    );
    final value = await _one('driver_claim_marketplace_open_scheduled_offer', {
      'p_offer_id': offerId,
      'p_vehicle_id': vehicleId,
      'p_idempotency_key': operationKey,
    }).timeout(const Duration(seconds: 20));
    if (_client.auth.currentUser?.id != user) {
      throw StateError('La sesión de conductor cambió.');
    }
    final result = MarketplaceOpenScheduledOfferClaim.fromMap(value, offerId);
    if (result == null) {
      throw StateError('No se confirmó la reserva programada.');
    }
    return result;
  }

  Future<bool> scheduledAssignmentsReady() async {
    final user = _client.auth.currentUser?.id;
    if (user == null) return false;
    try {
      final ready = await _client
          .rpc('driver_marketplace_scheduled_assignments_ready')
          .timeout(const Duration(seconds: 8));
      return ready == true && _client.auth.currentUser?.id == user;
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> scheduledAssignments() async {
    final user = _client.auth.currentUser?.id;
    if (user == null) return const [];
    final rows = await _list('driver_list_marketplace_scheduled_assignments');
    return _client.auth.currentUser?.id == user ? rows : const [];
  }

  Future<void> confirmCommercialScheduledAssignment(
    String id,
    String vehicleId,
  ) async {
    // The key is stable across attempts and restarts for the same reservation.
    final digest = sha256.convert(utf8.encode('scheduled-accept-v1:$id')).toString();
    final operationKey = '${digest.substring(0, 8)}-${digest.substring(8, 12)}-'
        '8${digest.substring(13, 16)}-8${digest.substring(17, 20)}-'
        '${digest.substring(20, 32)}';
    final value = await _one('driver_confirm_marketplace_scheduled_commercial', {
      'p_assignment_id': id,
      'p_vehicle_id': vehicleId,
      'p_idempotency_key': operationKey,
    });
    if (value['status'] != 'accepted' || _marketText(value['job_id']) == null) {
      throw StateError('No se confirmó la carrera programada.');
    }
  }

  Future<void> respondToScheduledAssignment(String id, bool accept) async {
    final value = await _one(
      'driver_respond_marketplace_scheduled_assignment',
      {'p_assignment_id': id, 'p_accept': accept},
    );
    final expected = accept ? 'accepted' : 'rejected';
    if (value['id'] != id || value['status'] != expected) {
      throw StateError('No se confirmó la respuesta de la reserva.');
    }
  }

  Future<MarketplaceOnboarding> onboarding() => _one(
        'get_my_marketplace_onboarding_v2',
      ).then(MarketplaceOnboarding.fromMap);

  /// Borrador remoto privado. La activación sigue en los RPC definitivos.
  Future<Map<String, dynamic>> registrationDrafts() =>
      _one('get_my_marketplace_registration_drafts');

  Future<void> saveRegistrationDraftField({
    required String field,
    required Object value,
    String? vehicleId,
  }) async {
    if (field == 'identity_document_type') {
      await _one('save_my_marketplace_identity_document_type_draft', {
        'target_document_type': value,
      });
      return;
    }
    await _one('save_my_marketplace_registration_draft_field', {
      'target_vehicle_id': vehicleId,
      'target_field': field,
      'target_value': value,
    });
  }

  Future<void> clearRegistrationDrafts({String? vehicleId}) async {
    await _client.rpc('clear_my_marketplace_registration_drafts', params: {
      'target_vehicle_id': vehicleId,
    });
  }

  Future<MarketplaceOnboarding> saveDriver(Map<String, dynamic> params) => _one(
        'save_my_marketplace_driver_onboarding',
        params,
      ).then(MarketplaceOnboarding.fromMap);

  Future<MarketplaceOnboarding> replaceDriverPhoto({
    required String? expectedAssetId,
    required String assetId,
  }) async {
    final updated = MarketplaceOnboarding.fromMap(
      await _one('replace_my_marketplace_driver_photo', {
        'expected_photo_asset_id': expectedAssetId,
        'target_photo_asset_id': assetId,
      }),
    );
    confirmDriverPhoto(updated, assetId);
    return updated;
  }

  void confirmDriverPhoto(MarketplaceOnboarding profile, String assetId) {
    if (profile.driverPhotoAssetId != assetId ||
        !profile.assets.any((asset) => asset.id == assetId && asset.isAvailable)) {
      throw const MarketplacePhotoException(
        'El servidor no confirmó el cambio de foto. Reintenta el guardado.',
      );
    }
  }

  Future<void> retryDriverPhotoCleanup() async {
    try {
      final result = await _one('claim_my_marketplace_driver_photo_cleanup', {
        'reconcile_only': false,
      });
      final paths = result['paths'];
      if (paths is! List || paths.isEmpty) return;
      await _client.storage
          .from('marketplace-media')
          .remove(paths.cast<String>());
      await _one('claim_my_marketplace_driver_photo_cleanup', {
        'reconcile_only': true,
      });
    } catch (_) {
      // El servidor conserva los pendientes para la próxima carga o guardado.
      // La confirmación de perfil ya terminó y no depende de Storage.
    }
  }

  Future<Map<String, dynamic>> identityDocuments() =>
      _one('get_my_marketplace_identity_documents');

  Future<Map<String, dynamic>> saveIdentityDocuments({
    String? frontId,
    String? backId,
    String? documentType,
  }) =>
      documentType == null
          // Compatibilidad con documentos opcionales de perfiles anteriores.
          ? _one('save_my_marketplace_identity_documents', {
              'target_front_asset_id': frontId,
              'target_back_asset_id': backId,
            })
          : _one('save_my_marketplace_identity_documents_v2', {
              'target_front_asset_id': frontId,
              'target_back_asset_id': backId,
              'target_document_type': documentType,
            });

  Future<MarketplaceMediaAsset> uploadIdentityMedia({
    required String side,
    required Uint8List bytes,
    required String idempotencyKey,
  }) async {
    final prepared = MarketplaceMediaAsset.fromMap(
      await _one('prepare_my_marketplace_identity_upload', {
        'target_side': side,
        'target_mime_type': 'image/jpeg',
        'target_byte_size': bytes.length,
        'target_sha256': sha256.convert(bytes).toString(),
        'target_idempotency_key': idempotencyKey,
      }),
    );

    if (prepared.isAvailable) return prepared;

    if (prepared.id.isEmpty ||
        prepared.storageBucket != 'marketplace-identity' ||
        prepared.storagePath == null) {
      throw const MarketplacePhotoException(
        'No se pudo preparar el documento privado.',
      );
    }

    try {
      await _client.storage.from('marketplace-identity').uploadBinary(
            prepared.storagePath!,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: false,
            ),
          );
    } on StorageException {
      // Recuperación idempotente si Storage recibió una subida anterior.
      try {
        final recovered = MarketplaceMediaAsset.fromMap(
          await _one('finalize_my_marketplace_identity_upload', {
            'target_asset_id': prepared.id,
          }),
        );
        if (recovered.isAvailable) return recovered;
      } catch (_) {
        rethrow;
      }
      rethrow;
    }

    return MarketplaceMediaAsset.fromMap(
      await _one('finalize_my_marketplace_identity_upload', {
        'target_asset_id': prepared.id,
      }),
    );
  }

  Future<MarketplaceOnboarding> saveVehicle(Map<String, dynamic> params) =>
      _one(
        'save_my_marketplace_vehicle_onboarding',
        params,
      ).then(MarketplaceOnboarding.fromMap);

  Future<MarketplaceOnboarding> setAcceptingJobs(
    String vehicleId,
    bool acceptingJobs,
  ) =>
      _one('set_my_marketplace_accepting_jobs', {
        'target_vehicle_id': vehicleId,
        'target_accepting_jobs': acceptingJobs,
      }).then(MarketplaceOnboarding.fromMap);

  Future<void> updateDriverOperationalLocation({
    required String vehicleId,
    required double latitude,
    required double longitude,
    double? accuracyM,
    double? headingDegrees,
    double? speedMps,
    required DateTime capturedAt,
  }) async {
    await _client.rpc(
      'update_my_marketplace_driver_location',
      params: {
        'target_vehicle_id': vehicleId,
        'target_latitude': latitude,
        'target_longitude': longitude,
        'target_accuracy_m': accuracyM,
        'target_heading_degrees': headingDegrees,
        'target_speed_mps': speedMps,
        'target_captured_at': capturedAt.toUtc().toIso8601String(),
      },
    );
  }

  /// Records a real authenticated connection without requesting GPS.
  /// False means the server no longer considers this vehicle's shift active.
  Future<bool> sendDriverPresenceHeartbeat({required String vehicleId}) async {
    final result = await _client.rpc(
      'marketplace_driver_presence_heartbeat_v2',
      params: {'target_vehicle_id': vehicleId},
    );
    if (result is! bool) throw StateError('PRESENCE_HEARTBEAT_INVALID');
    return result;
  }

  Future<void> clearDriverOperationalLocation() async {
    await _client.rpc('clear_my_marketplace_driver_location');
  }

  /// Creates an isolated Marketplace draft. Does not write to Control/Hive.
  Future<Map<String, dynamic>> createVehicle({
    required String name,
    required String idempotencyKey,
  }) =>
      _one('create_my_marketplace_vehicle', {
        'target_vehicle_name': name,
        'target_idempotency_key': idempotencyKey,
      });

  Future<MarketplaceMediaAsset> adoptGoogleAvatar({
    required String idempotencyKey,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'marketplace-driver-google-avatar',
        body: {'idempotency_key': idempotencyKey},
      );
      final value = response.data;

      if (value is Map && value['error'] != null) {
        throw MarketplacePhotoException(
          _marketplaceGoogleAvatarErrorMessage(value['error']),
        );
      }

      final data = value is Map ? value['data'] : null;
      if (data is! Map) {
        throw const MarketplacePhotoException(
          'No pudimos preparar tu foto de Google. Puedes elegir otra foto.',
        );
      }

      final asset = MarketplaceMediaAsset.fromMap(data);
      if (asset.id.isEmpty || !asset.isAvailable) {
        throw const MarketplacePhotoException(
          'No pudimos guardar tu foto de Google. Puedes elegir otra foto.',
        );
      }
      return asset;
    } on MarketplacePhotoException {
      rethrow;
    } on FunctionException catch (error) {
      final details = error.details;
      final code = details is Map ? details['error'] : null;
      throw MarketplacePhotoException(
        _marketplaceGoogleAvatarErrorMessage(code),
      );
    }
  }

  Future<MarketplaceMediaAsset> prepareMedia(Map<String, dynamic> params) =>
      _one(
        'prepare_my_marketplace_media_upload',
        params,
      ).then(MarketplaceMediaAsset.fromMap);

  Future<MarketplaceMediaAsset> uploadMedia({
    required String assetKind,
    required Uint8List bytes,
    required String mimeType,
    required String extension,
    required String idempotencyKey,
  }) async {
    final prepared = await prepareMedia({
      'target_asset_kind': assetKind,
      'target_mime_type': mimeType,
      'target_byte_size': bytes.length,
      'target_extension': extension,
      'target_sha256': sha256.convert(bytes).toString(),
      'target_idempotency_key': idempotencyKey,
    });

    if (prepared.isAvailable) return prepared;

    final bucket = prepared.storageBucket;
    final path = prepared.storagePath;

    if (prepared.id.isEmpty || bucket == null || path == null) {
      throw const FormatException(
        'El servidor no devolvió una ruta válida para la imagen.',
      );
    }

    try {
      await _client.storage.from(bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: false),
          );
    } on StorageException {
      // Si la subida anterior llegó a Storage pero el cliente perdió
      // la respuesta, intentamos finalizar el mismo asset idempotente.
      try {
        final existing = await finalizeMedia(prepared.id);
        if (existing.isAvailable) return existing;
      } catch (_) {
        // Conservamos el error original de Storage.
      }
      rethrow;
    }

    return finalizeMedia(prepared.id);
  }

  Future<MarketplaceMediaAsset> finalizeMedia(String assetId) => _one(
        'finalize_my_marketplace_media_upload',
        {'target_asset_id': assetId},
      ).then(MarketplaceMediaAsset.fromMap);

  Future<MarketplaceWorkAccess> access(String vehicleId) => _one(
        'get_my_marketplace_work_access',
        {'target_vehicle_id': vehicleId},
      ).then(MarketplaceWorkAccess.fromMap);

  Future<MarketplaceWallet> wallet() =>
      _one('get_my_marketplace_wallet').then(MarketplaceWallet.fromMap);

  /// No credit is advertised when the server has not confirmed eligibility.
  Future<MarketplaceWelcomeCredit?> welcomeCredit() async =>
      MarketplaceWelcomeCredit.fromOffer(
        await _one('get_my_marketplace_welcome_offer_v1'),
      );

  /// Consulta solo lectura: la deuda nunca se mezcla con el saldo Impulsa.
  Future<double> walletDebtCup() async {
    final summary = await _one('get_my_marketplace_wallet_transition_v1');
    return _marketNumber(summary['debt_cup']);
  }

  Future<List<MarketplacePaymentMethod>> paymentMethods() =>
      _list('list_my_marketplace_payment_methods').then(
        (items) => items.map(MarketplacePaymentMethod.fromMap).toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      );

  Future<List<MarketplaceTopup>> topups({
    int limit = 50,
    DateTime? beforeRequestedAt,
    String? beforeTopupId,
  }) =>
      _list('list_my_marketplace_topups', {
        'target_limit': limit,
        'target_before_requested_at':
            beforeRequestedAt?.toUtc().toIso8601String(),
        'target_before_topup_id': beforeTopupId,
      }).then((items) => items.map(MarketplaceTopup.fromMap).toList());

  Future<MarketplaceTopup> requestTopup({
    required double amount,
    required String method,
    String? reference,
    required String idempotencyKey,
  }) =>
      _one('request_my_marketplace_topup', {
        'target_amount': amount,
        'target_method': method,
        'target_reference': reference,
        'target_request_idempotency_key': idempotencyKey,
      }).then(MarketplaceTopup.fromMap);

  // Commercial capability is web-only for this release. Native builds remain
  // on the ordinary-offer RPC, even when they understand the display metadata.
  bool get supportsComfortOffers => kIsWeb;

  static const _availableLegacyRpc =
      'list_my_marketplace_available_jobs_with_details';
  static const _availableComfortRpc =
      'list_my_marketplace_available_jobs_with_details_v2';
  static const _acceptComfortRpc = 'accept_and_start_my_marketplace_job_v2';
  DateTime? _comfortListRetryAfter;

  Future<List<MarketplaceAvailableJob>> available(String vehicleId) async {
    final params = {'target_vehicle_id': vehicleId};
    if (supportsComfortOffers &&
        !(_comfortListRetryAfter?.isAfter(DateTime.now()) ?? false)) {
      try {
        final rows = await _list(_availableComfortRpc, params);
        return rows
            .map(MarketplaceAvailableJob.fromMap)
            .where((job) => !job.hasCommercialTier ||
                (job.isComfort && _marketplaceJobStartsNow(job)))
            .toList();
      } on PostgrestException catch (error) {
        // An old backend is compatible, but permission, network and unknown
        // errors must not silently change the result or retry through v1.
        if (error.code != 'PGRST202' ||
            !error.message.contains('public.$_availableComfortRpc(')) {
          rethrow;
        }
        // Avoid making two requests per poll until the schema rolls out.
        _comfortListRetryAfter = DateTime.now().add(const Duration(minutes: 1));
      }
    }
    final rows = await _list(_availableLegacyRpc, params);
    return rows
        .map(MarketplaceAvailableJob.fromMap)
        .where((job) => !job.hasCommercialTier)
        .toList();
  }

  Future<MarketplaceJob> acceptComfortAndStart(
    String jobId,
    String vehicleId,
    String idempotencyKey,
  ) async {
    if (!supportsComfortOffers) {
      throw StateError('COMFORT_CLIENT_VERSION_REQUIRED');
    }
    // Never downgrade a commercial acceptance to a legacy write, even if
    // the RPC is absent or the result timed out. The server is the authority.
    return _one(_acceptComfortRpc, {
      'target_job_id': jobId,
      'target_vehicle_id': vehicleId,
      'target_idempotency_key': idempotencyKey,
    }).then(MarketplaceJob.fromMap);
  }

  Future<List<MarketplaceJob>> jobs(String scope) => jobsPage(scope);

  /// Read-only status of jobs represented by old local Marketplace income rows.
  Future<List<Map<String, dynamic>>> incomeVerification(List<String> jobIds) =>
      _list('list_my_marketplace_income_verification', {
        'target_job_ids': jobIds,
      });

  Future<List<MarketplaceJob>> incomePage({MarketplaceJob? after}) => _list(
        'list_my_marketplace_income_changes',
        {
          'target_limit': 50,
          if (after != null) ...{
            'target_after_updated_at':
                after.updatedAt!.toUtc().toIso8601String(),
            'target_after_job_id': after.id,
          },
        },
      ).then((items) => items.map(MarketplaceJob.fromMap).toList());

  Future<List<MarketplaceJob>> jobsPage(String scope,
          {MarketplaceJob? before}) =>
      _list(
        'list_my_marketplace_jobs_with_details',
        {
          'target_scope': scope,
          'target_limit': 50,
          if (before != null) ...{
            'target_before_created_at':
                before.createdAt!.toUtc().toIso8601String(),
            'target_before_job_id': before.id,
          },
        },
      ).then((items) => items.map(MarketplaceJob.fromMap).toList());

  Future<List<MarketplaceJobCancellationDetail>> cancellationDetails(
    Iterable<String> jobIds,
  ) {
    final ids = jobIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .take(100)
        .toList();

    if (ids.isEmpty) {
      return Future.value(const <MarketplaceJobCancellationDetail>[]);
    }

    return _list('list_my_marketplace_job_cancellations', {
      'target_job_ids': ids,
    }).then(
      (items) => items
          .map(MarketplaceJobCancellationDetail.fromMap)
          .where((item) => item.jobId.isNotEmpty)
          .toList(),
    );
  }

  Future<MarketplaceJob> acceptAndStart(
    String jobId,
    String vehicleId,
    String idempotencyKey,
  ) =>
      _one('accept_and_start_my_marketplace_job', {
        'target_job_id': jobId,
        'target_vehicle_id': vehicleId,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceJob> accept(
    String jobId,
    String vehicleId,
    String idempotencyKey,
  ) =>
      _one('accept_job', {
        'target_job_id': jobId,
        'target_vehicle_id': vehicleId,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceScheduledManualFinishPolicy?> scheduledManualFinishPolicy(
    String jobId,
  ) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    try {
      final result = await _one(
        'driver_marketplace_scheduled_manual_finish_policy',
        {'target_job_id': jobId},
      ).timeout(const Duration(seconds: 8));
      if (_client.auth.currentUser?.id != userId) return null;
      return MarketplaceScheduledManualFinishPolicy.fromMap(result);
    } catch (_) {
      // No client-side fallback when the server does not prove eligibility.
      return null;
    }
  }

  Future<void> finishPrivateScheduledWithRating({
    required String jobId,
    required int stars,
    required String idempotencyKey,
    required bool confirmedCompleted,
    String? internalNote,
  }) async {
    if (!confirmedCompleted) {
      throw StateError('Confirma que la carrera terminó.');
    }
    final result = await _one('driver_finish_private_scheduled_job_with_rating', {
      'target_job_id': jobId,
      'target_stars': stars,
      'target_internal_note': internalNote,
      'target_idempotency_key': idempotencyKey,
      'target_confirmed_completed': confirmedCompleted,
    });
    if (result['job_id'] != jobId || result['status'] != 'settled') {
      throw StateError('No se confirmó el cierre de la reserva.');
    }
  }

  Future<MarketplaceJob> finishJob(
    String jobId,
    String idempotencyKey,
  ) =>
      _one('finish_my_marketplace_job', {
        'target_job_id': jobId,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceJob> advance(
    String jobId,
    String action,
    String idempotencyKey,
  ) =>
      _one('advance_my_marketplace_job', {
        'target_job_id': jobId,
        'target_action': action,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceDriverCustomerRating> rateCustomer({
    required String jobId,
    required int stars,
    required String idempotencyKey,
    String? internalNote,
  }) =>
      _one('create_my_marketplace_customer_rating', {
        'target_job_id': jobId,
        'target_stars': stars,
        'target_internal_note': internalNote,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceDriverCustomerRating.fromMap);

  Future<MarketplaceDriverCustomerRating?> customerRating(String jobId) =>
      _list('get_my_marketplace_customer_rating', {'target_job_id': jobId})
          .then((items) => items.isEmpty
              ? null
              : MarketplaceDriverCustomerRating.fromMap(items.single));

  Future<List<MarketplaceDriverRatingEntry>> ratings({int limit = 100}) =>
      _list('list_my_marketplace_ratings', {'target_limit': limit}).then(
        (items) => items.map(MarketplaceDriverRatingEntry.fromMap).toList(),
      );

  Future<MarketplaceDriverRatingSummary> ratingSummary() => _one(
        'get_my_marketplace_rating_summary',
      ).then(MarketplaceDriverRatingSummary.fromMap);
  Future<Map<String, dynamic>> cancellationPolicy(String jobId) =>
      _one('get_my_marketplace_cancellation_policy', {'target_job_id': jobId});

  Future<MarketplaceJob> cancel(
    String jobId,
    String reason,
    String idempotencyKey,
  ) =>
      _one('cancel_my_marketplace_job', {
        'target_job_id': jobId,
        'target_reason': reason,
        'target_idempotency_key': idempotencyKey,
      }).then(MarketplaceJob.fromMap);

  Future<MarketplaceCustomerContact> contact(String jobId) => _one(
        'get_my_marketplace_customer_contact',
        {'target_job_id': jobId},
      ).then(MarketplaceCustomerContact.fromMap);

  Future<MarketplaceReferralProgram> referralProgram(String projectId) => _one(
        'get_my_referral_program',
        {'target_project_id': projectId},
      ).then(MarketplaceReferralProgram.fromMap);

  Future<List<MarketplaceReferralEntry>> referrals(String projectId) => _list(
        'get_my_referrals',
        {'target_project_id': projectId},
      ).then((items) => items.map(MarketplaceReferralEntry.fromMap).toList());

  Future<String> claimReferralCode(String projectId, String code) async {
    final value = await _client.rpc(
      'claim_referral_code',
      params: {'target_project_id': projectId, 'target_code': code},
    );
    final relationshipId = _marketText(value);
    if (relationshipId != null) return relationshipId;
    throw const FormatException('Claim sin identificador de relación');
  }
}
