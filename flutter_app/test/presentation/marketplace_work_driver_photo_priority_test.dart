import 'dart:io';

import 'package:control_tuk_tuk/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

void main() {
  final source = File('lib/presentation/marketplace_jobs.dart').readAsStringSync();
  final registration = File('lib/presentation/marketplace_onboarding.dart')
      .readAsStringSync();

  test('El aviso pide solo los datos que faltan en el perfil guardado', () {
    MarketplaceDriverProfileReminder? reminder(Map<String, dynamic> fields) =>
        MarketplaceDriverProfileReminder.forProfile(MarketplaceOnboarding.fromMap({
          'driver_profile_exists': true,
          'driver_status': 'incomplete',
          ...fields,
        }));

    const phone = '+5355555555';
    const photo = 'server-confirmed-photo';
    expect(reminder({}), MarketplaceDriverProfileReminder.both);
    expect(reminder({'google_avatar_url': 'https://example.invalid/avatar.jpg'}),
        MarketplaceDriverProfileReminder.both);
    expect(reminder({'phone': phone}), MarketplaceDriverProfileReminder.photo);
    const storedPhoto = {
      'driver_photo_asset_id': photo,
      'assets': [{'id': photo, 'asset_kind': 'driver_photo', 'status': 'available'}],
    };
    expect(reminder({'phone': phone, 'driver_photo_asset_id': photo}),
        MarketplaceDriverProfileReminder.photo);
    expect(reminder({'phone': phone, 'driver_photo_asset_id': photo, 'assets': [
      {'id': photo, 'asset_kind': 'vehicle_photo', 'status': 'available'},
      {'id': photo, 'asset_kind': 'driver_photo', 'status': 'unavailable'},
      {'id': 'generic', 'asset_kind': 'driver_photo', 'status': 'available'},
    ]}), MarketplaceDriverProfileReminder.photo);
    expect(reminder(storedPhoto),
        MarketplaceDriverProfileReminder.whatsApp);
    expect(reminder({'phone': '  ', ...storedPhoto}),
        MarketplaceDriverProfileReminder.whatsApp);
    expect(reminder({'phone': '55555555', ...storedPhoto}),
        MarketplaceDriverProfileReminder.whatsApp);
    expect(reminder({'phone': phone, ...storedPhoto}), isNull);
    expect(reminder({'driver_profile_exists': false}), isNull);
    expect(reminder({'driver_suspended': true}), isNull);
    expect(reminder({'driver_status': 'suspended'}), isNull);
  });

  test('El texto del aviso no vuelve a pedir los datos completos', () {
    const whatsApp = MarketplaceDriverProfileReminder.whatsApp;
    const photo = MarketplaceDriverProfileReminder.photo;
    const both = MarketplaceDriverProfileReminder.both;
    expect(whatsApp.title, contains('WhatsApp'));
    expect(whatsApp.body, isNot(contains('foto')));
    expect(whatsApp.action, 'Registrar WhatsApp');
    expect(photo.title, contains('foto'));
    expect(photo.body, isNot(contains('WhatsApp')));
    expect(photo.action, 'Subir foto');
    expect(both.body, allOf(contains('foto'), contains('WhatsApp')));
  });

  testWidgets('El título muestra el icono correspondiente y admite poco ancho', (tester) async {
    for (final reminder in MarketplaceDriverProfileReminder.values) {
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 270,
                child: ListView(
                  children: [
                    MarketplaceDriverProfileReminderCard(
                      reminder: reminder,
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      expect(find.text(reminder.title), findsOneWidget);
      expect(find.text(reminder.action), findsOneWidget);
      expect(tester.widget<GlassCard>(find.byType(GlassCard)).accent,
          Colors.amber.shade800);
      if (reminder == MarketplaceDriverProfileReminder.whatsApp) {
        expect(
          tester.widget<FaIcon>(find.byType(FaIcon)).icon?.codePoint,
          FontAwesomeIcons.whatsapp.codePoint,
        );
      } else {
        expect(find.byIcon(reminder.icon), findsNWidgets(2));
      }
      expect(tester.takeException(), isNull);
    }
  });

  test('Android y WebApp usan la misma cuenta sin piloto ni metadatos', () {
    bool allowed({String? session = 'owner', String? owner = 'owner'}) =>
        marketplaceDriverProfileReminderEnabled(
          reminderOwnerId: owner,
          sessionUserId: session,
        );

    expect(allowed(), isTrue);
    expect(allowed(session: 'different-account'), isFalse);
    expect(allowed(session: null), isFalse);
    expect(allowed(owner: null), isFalse);
    expect(allowed(owner: '', session: ''), isFalse);
    expect(allowed(owner: null, session: null), isFalse);
    // Inicio must not reintroduce the native-only pilot/metadata gate.
    final home = File('lib/presentation/screens.dart').readAsStringSync();
    final first = home.indexOf('!marketplaceDriverProfileReminderEnabled(');
    expect(first, greaterThanOrEqualTo(0));
    final last = home.indexOf('MarketplaceDriverProfileReminderCard(', first);
    expect(last, greaterThan(first));
    final gate = home.substring(first, last);
    expect(gate, contains('sessionUserId: currentUser?.id'));
    expect(gate, isNot(contains('appMetadata')));
    expect(gate, isNot(contains('kIsWeb')));
    expect(gate, contains('conductorAgencyAccessAllowed'));
  });

  test('Guardar el perfil o reemplazar una foto confirmada actualiza el aviso de Inicio', () {
    expect(registration, contains('_applyConfirmedDriverPhoto(confirmed, userId)'));
    expect(registration, contains('_applyConfirmedDriverPhoto(updated, userId)'));
    expect(registration, contains('_syncMarketplaceDriverProfileReminder(userId, confirmed)'));
    expect(source, contains('profileReminderRevision == _marketplaceDriverProfileReminderRevision'));
  });

  test('Trabajo prioriza foto TUKTUK y conserva Google como alternativa', () {
    final first = source.indexOf('Future<Uint8List>? _registeredWorkDriverPhoto()');
    final last = source.indexOf('Widget _workPremiumAvailability(', first);
    expect(first, greaterThan(0));
    expect(last, greaterThan(first));
    final avatar = source.substring(first, last);
    expect(avatar, contains('asset.id != photoId'));
    expect(avatar, contains("asset.storageBucket != 'marketplace-media'"));
    expect(avatar, contains('.download(asset.storagePath!)'));
    expect(avatar, contains('FutureBuilder<Uint8List>('));
    expect(avatar, contains('if (snapshot.hasData)'));
    expect(avatar, contains('return Image.memory('));
    expect(avatar, contains('return fallback();'));
    expect(avatar, contains('Image.network('));
    expect(avatar, contains('webHtmlElementStrategy: WebHtmlElementStrategy.fallback'));
  });

  test('Cambio de foto o usuario invalida foto privada anterior', () {
    expect(source, contains('final cacheKey ='));
    expect(source, contains('_workDriverPhotoKey != cacheKey'));
    expect(source, contains('_workOnboardingUserId != userId'));
    expect(source, contains('_workOnboardingUserId = userId;'));
    expect(source, contains('_workOnboardingUserId = null;'));
    expect(source, contains('onManagementChanged: _onManagementChanged'));
    expect(source, contains('unawaited(_load())'));
  });

  test('Mapa y menu usan la misma foto de conductor sin alterar acciones', () {
    final mapAvatar = source.indexOf('Widget _workPremiumAvatar(String? photo)');
    final menuAvatar = source.indexOf('Widget _workDrawerDriverHeader()');
    expect(mapAvatar, greaterThan(0));
    expect(menuAvatar, greaterThan(0));
    expect(source.substring(mapAvatar, mapAvatar + 1500),
        contains('_workDriverAvatarImage('));
    expect(source.substring(menuAvatar, menuAvatar + 1400),
        contains('_workDriverAvatarImage('));
    expect(source, contains("ValueKey('work-map-open-menu')"));
    expect(source, contains('_workDrawerOpen = true'));
  });

  test('El alta sigue exigiendo foto propia o importada de Google', () {
    expect(registration, contains('_service.adoptGoogleAvatar('));
    expect(registration, contains("_pickPhoto('driver_photo')"));
    expect(registration, contains('Añade una foto del conductor para completar el perfil.'));
    expect(source, contains('_marketplaceDriverNeedsSetup(onboarding)'));
  });
}