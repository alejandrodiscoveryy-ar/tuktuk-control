import 'dart:convert';
import 'dart:io';

import 'package:control_tuk_tuk/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late String onboarding;
  late String service;
  late String recordStore;
  late String edge;
  late String jobs;

  setUpAll(() {
    onboarding = File(
      'lib/presentation/marketplace_onboarding.dart',
    ).readAsStringSync();
    service = File('lib/data/marketplace_service.dart').readAsStringSync();
    recordStore = File('lib/data/record_store.dart').readAsStringSync();
    edge = File(
      'supabase/functions/marketplace-driver-google-avatar/index.ts',
    ).readAsStringSync();
    jobs = File('lib/presentation/marketplace_jobs.dart').readAsStringSync();
  });

  test('manual and saved Marketplace photos have priority over Google', () {
    expect(onboarding, contains('if (pendingBytes != null) return image'));
    expect(
      onboarding,
      contains(
        'A private Marketplace asset has priority over the Google fallback',
      ),
    );
    expect(onboarding, contains('fallbackNetworkUrl: _googleDriverPhotoUrl'));
  });

  test('Google avatar is offered as the initial driver photo', () {
    expect(
      onboarding,
      contains(
        'Usaremos tu foto de Google como foto inicial. Puedes cambiarla.',
      ),
    );
    expect(onboarding, contains('_service.adoptGoogleAvatar('));
  });

  test('vehicle photo remains completely independent', () {
    final start = onboarding.indexOf('Future<void> _saveVehicle()');
    final end = onboarding.indexOf('Widget _buildAccessCard', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final saveVehicle = onboarding.substring(start, end);
    expect(saveVehicle, contains("assetKind: 'vehicle_photo'"));
    expect(saveVehicle, isNot(contains('adoptGoogleAvatar')));
  });

  test('MarketplaceService invokes the dedicated Google avatar function', () {
    expect(
      service,
      contains('Future<MarketplaceMediaAsset> adoptGoogleAvatar'),
    );
    expect(service, contains("'marketplace-driver-google-avatar'"));
    expect(service, contains("'idempotency_key': idempotencyKey"));
  });

  test('Edge source never accepts an arbitrary avatar URL from the client', () {
    expect(edge, contains('user.user_metadata'));
    expect(edge, contains('metadata.avatar_url'));
    expect(edge, contains('metadata.picture'));
    expect(edge, isNot(contains('body.avatar_url')));
    expect(edge, isNot(contains('body.url')));
    expect(edge, contains('googleusercontent.com'));
    expect(edge, contains('client.auth.getUser(accessToken)'));
  });

  test('Edge source reuses the private Marketplace media contracts', () {
    expect(edge, contains('prepare_my_marketplace_media_upload'));
    expect(edge, contains('finalize_my_marketplace_media_upload'));
    expect(edge, contains('target_asset_kind: "driver_photo"'));
    expect(edge, contains('MAX_BYTES = 5 * 1024 * 1024'));
    expect(edge, contains('upsert: false'));
  });

  test('profile synchronization does not overwrite custom display name', () {
    final start = recordStore.indexOf('Future<void> _ensureRemoteProfile()');
    final end = recordStore.indexOf('Future<void> _applyRemoteChanges', start);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final ensureProfile = recordStore.substring(start, end);
    expect(ensureProfile, contains("updates['avatar_url']"));
    expect(ensureProfile, contains("updates['email']"));
    expect(ensureProfile, isNot(contains("updates['display_name']")));
  });

  test('UI explains when conductor and vehicle photos are uploaded', () {
    expect(onboarding, contains('await _service.uploadMedia('));
    expect(onboarding, contains("field: isVehicle ? 'vehicle_photo_id' : 'driver_photo_id'"));
    expect(onboarding, contains('Fotografía guardada correctamente.'));
    expect(onboarding, contains('Fotografía pendiente de guardar. Reintenta antes de salir.'));
    expect(onboarding, contains('MarketplacePhotoException'));
    expect(onboarding, contains('StorageException'));
  });
  test('replacement requires confirmation of the selected and available asset',
      () async {
    var confirmed = 'previous';
    var status = 'available';
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        expect(request.url.path,
            '/rest/v1/rpc/replace_my_marketplace_driver_photo');
        expect(jsonDecode(request.body), {
          'expected_photo_asset_id': 'previous',
          'target_photo_asset_id': 'selected',
        });
        return http.Response(
          jsonEncode({
            'driver_photo_asset_id': confirmed,
            'assets': [
              {'asset_id': 'selected', 'status': status},
            ],
          }),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final service = MarketplaceService(client);

    Future<MarketplaceOnboarding> replace() => service.replaceDriverPhoto(
          expectedAssetId: 'previous',
          assetId: 'selected',
        );

    await expectLater(replace(), throwsA(isA<MarketplacePhotoException>()));
    confirmed = 'selected';
    status = 'pending';
    await expectLater(replace(), throwsA(isA<MarketplacePhotoException>()));
    status = 'available';
    expect((await replace()).driverPhotoAssetId, 'selected');
  });

  test('cleanup retries a failed Storage deletion and reconciles a success',
      () async {
    var deletions = 0;
    var reconciliations = 0;
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        final body = jsonDecode(request.body) as Map;
        Object response;
        var status = 200;
        if (request.url.path == '/storage/v1/object/marketplace-media') {
          expect(request.method, 'DELETE');
          expect(body['prefixes'], ['owner/retired.jpg']);
          deletions++;
          status = deletions == 1 ? 403 : 200;
          response = status == 200
              ? [{'name': 'owner/retired.jpg'}]
              : {'message': 'Forbidden'};
        } else {
          expect(request.url.path,
              '/rest/v1/rpc/claim_my_marketplace_driver_photo_cleanup');
          final reconcile = body['reconcile_only'] == true;
          if (reconcile) reconciliations++;
          response = {'paths': reconcile ? [] : ['owner/retired.jpg']};
        }
        return http.Response(jsonEncode(response), status,
            request: request,
            headers: {'content-type': 'application/json'});
      }),
    );
    addTearDown(client.dispose);
    final service = MarketplaceService(client);

    await service.retryDriverPhotoCleanup();
    expect(deletions, 1);
    expect(reconciliations, 0);
    await service.retryDriverPhotoCleanup();
    expect(deletions, 2);
    expect(reconciliations, 1);
  });

  test('Trabajos keeps onboarding mounted while the photo picker returns', () {
    expect(jobs, contains('if (_loading && _onboarding == null)'));
  });

  test('vehicle onboarding is compact and uses brand/model identity', () {
    expect(onboarding, isNot(contains("label: 'Nombre del vehículo'")));
    expect(
      onboarding,
      isNot(contains("labelText: 'Nombre para identificarlo'")),
    );
    expect(onboarding, contains("const draftName = 'Vehículo nuevo';"));
    expect(
      onboarding,
      contains(r"final vehicleName = '$brand $model'.trim();"),
    );
    expect(onboarding, contains("'Más datos del vehículo (opcional)'"));
    expect(onboarding, contains('final showPassengerCapacity ='));
    expect(onboarding, contains('final showCargoCapacity ='));
  });
}
