import 'package:control_tuk_tuk/services/push_notification_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('valida y separa oferta programada y recordatorio de oferta pública', () {
    const id = '1b5f840c-4a37-4c91-86d8-c24a535fc17d';
    for (final kind in ['marketplace_scheduled_assignment_offer', 'marketplace_scheduled_assignment_reminder']) {
      final data = {'kind': kind, 'scheduled_assignment_id': id};
      expect(scheduledAssignmentIdFromPush(data), id);
      expect(marketplaceJobIdFromPush(data), isNull);
      expect(scheduledAssignmentIdFromUrl(Uri.parse(
        'https://example.invalid/?scheduled_assignment_kind=$kind&scheduled_assignment_id=$id',
      )), id);
    }
    expect(scheduledAssignmentIdFromPush({'kind': 'unknown', 'scheduled_assignment_id': id}), isNull);
    expect(scheduledAssignmentIdFromPush({'kind': 'marketplace_scheduled_assignment_offer', 'scheduled_assignment_id': '../unsafe'}), isNull);
  });

  test('recovered notification IDs are stable and case insensitive', () {
    const jobId = '12345678-1234-4123-8123-123456789012';
    final id = marketplaceNativeOfferNotificationId(jobId);
    expect(id, inInclusiveRange(0x40000000, 0x7fffffff));
    expect(marketplaceNativeOfferNotificationId(jobId.toUpperCase()), id);
    expect(marketplaceNativeOfferNotificationId(
      '12345678-1234-4123-8123-123456789013'), isNot(id));
    expect(marketplaceOpenedOfferNotificationId({
      'kind': 'marketplace_job_available', 'job_id': jobId,
    }), isNull);
  });

  test('marca abierto solo una alerta pulsada con id validado', () async {
    const data = {
      'kind': 'marketplace_job_available',
      'job_id': '12345678-1234-4123-8123-123456789012',
      'notification_id': '182',
    };
    final sent = <int>[];
    expect(marketplaceOpenedOfferNotificationId(data), 182);
    await markMarketplaceOpenedOffer(data, markRead: (id) async {
      sent.add(id);
    });
    expect(sent, [182]);
    for (final rejected in [
      {...data, 'kind': 'daily_exchange_rate'},
      {...data, 'job_id': 'invalid'},
      {...data, 'notification_id': '0'},
      {...data, 'notification_id': '-2'},
      {...data, 'notification_id': 'not-an-id'},
      {...data, 'notification_id': '9007199254740992'},
    ]) {
      expect(marketplaceOpenedOfferNotificationId(rejected), isNull);
      await markMarketplaceOpenedOffer(rejected, markRead: (id) async {
        fail('No puede marcar otra notificación: $id');
      });
    }
    await expectLater(
      markMarketplaceOpenedOffer(data, markRead: (_) async {
        throw StateError('Sin red');
      }),
      completes,
    );
  });

  test('foreground job push requests refresh even without notification text',
      () {
    marketplaceJobPushPending.value = false;
    final revision = marketplaceJobRefreshRequests.value;
    const data = {
      'kind': 'marketplace_job_available',
      'job_id': '12345678-1234-4123-8123-123456789012',
    };
    handleForegroundPushData(data);
    expect(marketplaceJobPushPending.value, isTrue);
    expect(marketplaceJobRefreshRequests.value, revision + 1);
    handleForegroundPushData(data);
    expect(marketplaceJobRefreshRequests.value, revision + 2);
    marketplaceJobPushPending.value = false;
  });

  test('cancellation refreshes the active ride without creating a new offer', () {
    marketplaceJobPushPending.value = false;
    final revision = marketplaceJobRefreshRequests.value;
    handleForegroundPushData({
      'kind': 'marketplace_job_cancelled',
      'job_id': '12345678-1234-4123-8123-123456789012',
    });
    expect(marketplaceJobRefreshRequests.value, revision + 1);
    expect(marketplaceJobPushPending.value, isFalse);
    handleForegroundPushData({'kind': 'marketplace_job_cancelled', 'job_id': 'invalid'});
    expect(marketplaceJobRefreshRequests.value, revision + 1);
  });

  test('other or invalid pushes do not request job refresh', () {
    marketplaceJobPushPending.value = false;
    final revision = marketplaceJobRefreshRequests.value;
    handleForegroundPushData({'kind': 'app_update'});
    handleForegroundPushData({
      'kind': 'marketplace_job_available',
      'job_id': 'invalid',
    });
    expect(marketplaceJobPushPending.value, isFalse);
    expect(marketplaceJobRefreshRequests.value, revision);
  });
  test('alertas web: solo habilita trabajar tras registrar token', () async {
    String? registered;
    final result = await verifyMarketplaceWebAlertReadiness(
      checkPermission: () async => AuthorizationStatus.authorized,
      requestToken: () async => 'token-web',
      registerToken: (token) async { registered = token; },
    );
    expect(result, MarketplaceWebAlertReadiness.ready);
    expect(registered, 'token-web');
  });

  test('alertas web: permiso denegado impide registrar token', () async {
    var tokenRequests = 0;
    final result = await verifyMarketplaceWebAlertReadiness(
      checkPermission: () async => AuthorizationStatus.denied,
      requestToken: () async { tokenRequests++; return 'token'; },
      registerToken: (_) async {},
    );
    expect(result, MarketplaceWebAlertReadiness.notificationsBlocked);
    expect(tokenRequests, 0);
  });

  test('alertas web: token vacio bloquea activacion', () async {
    final result = await verifyMarketplaceWebAlertReadiness(
      checkPermission: () async => AuthorizationStatus.authorized,
      requestToken: () async => null,
      registerToken: (_) async { fail('No se debe registrar token vacio'); },
    );
    expect(result, MarketplaceWebAlertReadiness.tokenUnavailable);
  });

  test('alertas web: falla de registro bloquea activacion', () async {
    final result = await verifyMarketplaceWebAlertReadiness(
      checkPermission: () async => AuthorizationStatus.authorized,
      requestToken: () async => 'token-web',
      registerToken: (_) async { throw StateError('Red no disponible'); },
    );
    expect(result, MarketplaceWebAlertReadiness.registrationFailed);
  });

  test('permiso rechazado no interrumpe el inicio de la aplicación', () async {
    await expectLater(
      requestPushPermissionSafely(() async {
        throw const _PermissionRejected();
      }),
      completes,
    );
  });

  test('token web usa VAPID y service worker bajo la base actual', () async {
    String? capturedVapidKey;
    String? capturedServiceWorkerScriptPath;

    final token = await getPushTokenSafely(
      isWeb: true,
      getToken: ({vapidKey, serviceWorkerScriptPath}) async {
        capturedVapidKey = vapidKey;
        capturedServiceWorkerScriptPath = serviceWorkerScriptPath;
        return 'web-token';
      },
    );

    expect(token, 'web-token');
    expect(capturedVapidKey, tuktukWebVapidKey);
    expect(capturedServiceWorkerScriptPath, 'firebase-messaging-sw.js');
  });

  test('fallo al obtener token web no bloquea la aplicación', () async {
    final token = await getPushTokenSafely(
      isWeb: true,
      getToken: ({vapidKey, serviceWorkerScriptPath}) async {
        throw const _PermissionRejected();
      },
    );

    expect(token, isNull);
  });

  test('app_update usa action_url cuando está disponible', () async {
    Uri? openedUri;

    await openPushMessageAction(
      const {
        'kind': 'app_update',
        'action_url': 'https://play.google.com/store/apps/details?id=custom',
      },
      launcher: (uri) async {
        openedUri = uri;
        return true;
      },
    );

    expect(
      openedUri,
      Uri.parse('https://play.google.com/store/apps/details?id=custom'),
    );
  });

  test('app_update rechaza protocolos inseguros y credenciales en URL', () {
    for (final url in [
      'http://example.com/descarga',
      'intent://example.com/#Intent;scheme=https;end',
      'javascript:alert(1)',
      'file:///sdcard/Download/actualizacion.apk',
      'https://usuario:clave@example.com/descarga',
      'https://',
    ]) {
      expect(
        appUpdateUri({'kind': 'app_update', 'action_url': url}),
        Uri.parse(tuktukGooglePlayUrl),
        reason: 'No debe abrir: $url',
      );
    }
  });

  test('app_update mantiene los enlaces HTTPS validos', () {
    const url = 'https://play.google.com/store/apps/details?id=ejemplo';
    expect(
      appUpdateUri({'kind': 'app_update', 'action_url': url}),
      Uri.parse(url),
    );
  });

  test('app_update sin action_url usa la ficha oficial como fallback',
      () async {
    Uri? openedUri;

    await openPushMessageAction(
      const {'kind': 'app_update'},
      launcher: (uri) async {
        openedUri = uri;
        return true;
      },
    );

    expect(openedUri, Uri.parse(tuktukGooglePlayUrl));
  });

  test('otros tipos de notificación conservan el comportamiento actual',
      () async {
    var launches = 0;

    for (final kind in [
      'daily_exchange_rate',
      'exchange_rate_update',
      'app_announcement',
    ]) {
      await openPushMessageAction(
        {'kind': kind, 'action_url': 'https://example.com'},
        launcher: (_) async {
          launches += 1;
          return true;
        },
      );
    }

    expect(launches, 0);
  });

  test('payload local conserva kind y action_url', () {
    const data = {
      'kind': 'app_update',
      'action_url': tuktukGooglePlayUrl,
      'title': 'Nueva versión',
    };

    final restored = decodePushMessageData(encodePushMessageData(data));

    expect(restored, data);
  });

  test('solo una oferta Marketplace con UUID válido abre Trabajos', () {
    expect(
      marketplaceJobIdFromPush(const {
        'kind': 'marketplace_job_available',
        'job_id': 'e3ba1a2d-6a1a-4e53-9042-679d7e0f9d46',
      }),
      'e3ba1a2d-6a1a-4e53-9042-679d7e0f9d46',
    );
    expect(
      marketplaceJobIdFromUrl(Uri.parse(
        'https://tuktuk.example/?marketplace_job_id=e3ba1a2d-6a1a-4e53-9042-679d7e0f9d46',
      )),
      'e3ba1a2d-6a1a-4e53-9042-679d7e0f9d46',
    );
    expect(
      marketplaceJobIdFromPush(const {
        'kind': 'marketplace_job_available',
        'job_id': 'https://evil.example',
      }),
      isNull,
    );
  });

  test('payload local inválido se ignora sin bloquear la aplicación', () {
    expect(decodePushMessageData('{invalid'), isEmpty);
  });

  test('el acceso Google iniciado en Trabajos vuelve a esa vista incluso tras recarga web', () {
    expect(appShellIndexAfterAuthentication(currentIndex: 0, marketplaceJobId: null, returnToJobs: true), 2);
    expect(appShellIndexAfterAuthentication(currentIndex: 2, marketplaceJobId: null, returnToJobs: true), 2);
    expect(appShellIndexAfterAuthentication(currentIndex: 5, marketplaceJobId: null), 0);
  });

  test('la restauración de sesión conserva Trabajos desde una oferta válida',
      () {
    expect(
      appShellIndexAfterAuthentication(
        currentIndex: 2,
        marketplaceJobId: 'e3ba1a2d-6a1a-4e53-9042-679d7e0f9d46',
      ),
      2,
    );
    expect(
      appShellIndexAfterAuthentication(currentIndex: 2, marketplaceJobId: null),
      0,
    );
  });
}

class _PermissionRejected implements Exception {
  const _PermissionRejected();
}
