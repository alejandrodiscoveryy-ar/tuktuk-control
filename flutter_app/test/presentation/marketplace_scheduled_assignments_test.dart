import 'dart:io';

import 'package:control_tuk_tuk/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _reservation(String status) => {
  'id': 'synthetic-reservation',
  'status': status,
  'origin_text': 'Punto de prueba A',
  'destination_text': 'Punto de prueba B',
  'pickup_local': '2030-01-02 09:30',
  'price_cup': 3500,
};

Map<String, dynamic> _mapped(String status) => {
  ..._reservation(status),
  'driver_id': 'synthetic-driver',
  'vehicle_code': 'tricycle',
  'origin_lat': '23.1372',
  'origin_lng': -82.3585,
  'destination_lat': 23.1352,
  'destination_lng': '-82.3591',
};

void main() {
  test('el reloj del servidor controla la espera del cierre privado', () {
    const base = {
      'eligible_at': '2099-01-01T10:01:00Z',
      'server_now': '2099-01-01T10:00:00Z',
    };
    final waiting = MarketplaceScheduledManualFinishPolicy.fromMap({
      ...base, 'allowed': false,
    });
    expect(waiting?.allowed, false);
    expect(waiting?.wait, const Duration(minutes: 1));
    expect(MarketplaceScheduledManualFinishPolicy.fromMap({
      ...base, 'allowed': true,
    }), isNull);
    expect(MarketplaceScheduledManualFinishPolicy.fromMap({}), isNull);
  });

  testWidgets('en una reserva privada vuelve a consultar antes de habilitar Finalizar', (tester) async {
    var checks = 0;
    var opens = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            const Text('Tocar claxon'),
            MarketplaceScheduledManualFinishButton(
              loadPolicy: () async {
                checks++;
                return MarketplaceScheduledManualFinishPolicy(
                  allowed: checks > 1,
                  wait: const Duration(seconds: 5),
                );
              },
              onFinish: () => opens++,
              busy: false,
            ),
          ],
        ),
      ),
    ));
    await tester.pump();
    final action = find.byKey(const ValueKey('work-map-private-manual-finish'));
    expect(tester.widget<OutlinedButton>(action).onPressed, isNull);
    expect(tester.getTopLeft(action).dy, greaterThan(
      tester.getTopLeft(find.text('Tocar claxon')).dy,
    ));
    expect(checks, 1);
    await tester.pump(const Duration(seconds: 5));
    expect(tester.widget<OutlinedButton>(action).onPressed, isNull);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(checks, 2);
    expect(tester.widget<OutlinedButton>(action).onPressed, isNotNull);
    await tester.tap(action);
    expect(opens, 1);
  });

  testWidgets('un servidor sin reserva privada elegible no muestra el botón', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MarketplaceScheduledManualFinishButton(
          loadPolicy: () async => null,
          onFinish: () => fail('No se debe intentar un cierre sin permiso'),
          busy: false,
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('Finalizar carrera'), findsNothing);
  });

  test('el AAB firmado activa las reservas privadas', () {
    final workflow = [
      File('../.github/workflows/flutter-android.yml'),
      File('.github/workflows/flutter-android.yml'),
    ].firstWhere((file) => file.existsSync());
    final signedBuild = RegExp(
      r'^      - name: Build signed release AAB\r?\n'
      r'((?:[ ]{8}[^\r\n]*\r?\n)+)',
      multiLine: true,
    ).firstMatch(workflow.readAsStringSync())?.group(1);
    expect(signedBuild, isNotNull);
    expect(signedBuild, contains('flutter build appbundle --release'));
    expect(
      signedBuild,
      contains('--dart-define=TUKTUK_PRIVATE_RESERVATIONS_ENABLED=true'),
    );
  });

  test('el aviso privado solo cuenta pendientes del conductor conectado', () {
    final rows = [
      {'driver_id': 'me', 'status': 'pending'},
      {'driver_id': 'other', 'status': 'pending'},
      {'driver_id': 'me', 'status': 'accepted'},
      {'driver_id': 'me', 'status': 'cancelled'},
      {'driver_id': 'me', 'status': 'expired'},
      {'driver_id': 'me', 'status': 'rejected'},
      {'status': 'pending'},
    ];
    expect(marketplaceAgencyReservationCount(rows, 'me'), 1);
    expect(marketplaceAgencyReservationCount(rows, 'me', pendingOnly: false), 2);
    expect(marketplaceAgencyReservationCount(rows, 'unassigned'), 0);
    expect(marketplaceAgencyReservationCount(rows, null), 0);
    expect(marketplaceAgencyReservationCount(null, 'me'), 0);
    expect(marketplaceAgencyReservationCount([], 'me'), 0);
    expect(marketplaceAgencyReservationCount([
      {'driver_id': 'me', 'status': 'accepted'},
    ], 'me'), 0);
  });

  for (final width in [320.0, 390.0, 600.0]) {
    testWidgets('confirmada de agencia compacta a $width con acceso a mapa y cliente', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var map = 0;
      var contact = 0;
      var cancel = 0;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [
        MarketplaceConfirmedReservationCard(
          job: MarketplaceJob.fromMap({
            'job_id': 'synthetic-job', 'status': 'accepted',
            'final_price': 3500, 'currency': 'CUP', 'service_code': 'passenger',
            'origin_text': 'Parque Central', 'destination_text': 'Hotel Nacional',
            'customer_notes': 'Prueba de interfaz, sin viaje real',
            'passenger_count': 1,
          }),
          scheduledCubaLabel: '19/12/2026 · 11:00 · Cuba',
          busy: false,
          onPreview: () => map++,
          onContact: () => contact++,
          onCancel: () => cancel++,
        ),
      ]))));
      await tester.pumpAndSettle();
      expect(find.text('Reserva de agencia'), findsOneWidget);
      expect(find.text('Confirmada'), findsOneWidget);
      expect(find.text('19/12/2026 · 11:00 · Cuba'), findsOneWidget);
      expect(find.text('Parque Central'), findsOneWidget);
      expect(find.text('Hotel Nacional'), findsOneWidget);
      await tester.ensureVisible(find.text('Ver recorrido en el mapa'));
      await tester.tap(find.text('Ver recorrido en el mapa'));
      await tester.ensureVisible(find.text('Contactar cliente'));
      await tester.tap(find.text('Contactar cliente'));
      await tester.ensureVisible(find.text('Cancelar'));
      await tester.tap(find.text('Cancelar'));
      expect([map, contact, cancel], [1, 1, 1]);
      expect(tester.takeException(), isNull);
    });
  }

  test('la agenda conserva la hora cubana de la reserva vinculada', () {
    final rows = [
      {..._reservation('accepted'), 'market_job_id': 'job-1',
        'pickup_local': '2026-12-19 10:00',
        'pickup_at': '2026-12-19T14:00:00Z'},
      {..._reservation('cancelled'), 'market_job_id': 'job-2'},
    ];
    expect(marketplaceScheduledJobHavanaLabel('job-1', rows),
      '19/12/2026 · 10:00 · Cuba');
    expect(marketplaceScheduledJobHavanaLabel('job-2', rows), isNull);
    expect(marketplaceScheduledJobHavanaLabel('other', rows), isNull);
    expect(marketplaceScheduledJobHavanaLabel('job-1', null), isNull);
    expect(marketplaceAcceptedReservationForJob('job-1', rows), same(rows.first));
    expect(marketplaceAcceptedReservationForJob('job-2', rows), isNull);
  });

  test('conserva los vértices de la ruta vial y descarta trazados inválidos', () {
    const points = [
      MarketplaceMapPoint(label: 'A', lat: 23.1372, lon: -82.3585),
      MarketplaceMapPoint(label: 'Curva', lat: 23.1360, lon: -82.3584),
      MarketplaceMapPoint(label: 'B', lat: 23.1352, lon: -82.3591),
    ];
    MarketplaceRouteQuote preview(List<MarketplaceMapPoint> geometry) =>
        MarketplaceRouteQuote(distanceKm: .34, durationSeconds: 95,
          routePoints: geometry, routeToken: 'test', prices: const {'passenger': 9999});
    final path = marketplaceReservationPath(preview(points))!;
    expect(path.points, orderedEquals(points));
    expect(path.distanceKm, .34);
    expect(path.durationSeconds, 95);
    expect(marketplaceReservationPath(preview([points.first])), isNull);
    expect(marketplaceReservationPath(preview([
      points.first, const MarketplaceMapPoint(label: 'Error', lat: double.nan, lon: 0),
    ])), isNull);
  });

  for (final status in ['pending', 'accepted']) {
    testWidgets('mapa de reserva $status sin aceptar ni iniciar GPS', (tester) async {
      var answers = 0;
      await tester.pumpWidget(MaterialApp(
        home: MarketplaceScheduledAssignmentsScreen(
          loadAssignments: () async => [_mapped(status)],
          respond: (id, accept) async { answers++; },
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Ver recorrido en el mapa'), findsOneWidget);
      await tester.tap(find.text(status == 'pending'
          ? 'Recogida: Punto de prueba A' : 'Ver recorrido en el mapa'));
      await tester.pumpAndSettle();
      expect(find.text('Recorrido de la reserva'), findsOneWidget);
      expect(find.text('Destino: Punto de prueba B'), findsOneWidget);
      expect(find.text('3500 CUP'), findsOneWidget);
      // Without an authenticated map service, never invent a route.
      expect(find.text('Reintentar recorrido'), findsOneWidget);
      await tester.tap(find.text('Reintentar recorrido'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(answers, 0);
      expect(find.text('Ver recorrido en el mapa'), findsOneWidget);
    });
  }

  testWidgets('sin puntos válidos o reserva cancelada no hay mapa', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MarketplaceScheduledAssignmentsScreen(
        loadAssignments: () async => [
          {..._mapped('pending'), 'origin_lat': 'NaN'},
          {..._mapped('accepted'), 'destination_lng': null},
          {..._mapped('accepted'), 'destination_lng': -82.3585, 'destination_lat': 23.1372},
          _mapped('cancelled'),
        ],
        respond: (id, accept) async {},
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Ver recorrido en el mapa'), findsNothing);
  });

  for (final accept in [true, false]) {
    testWidgets('muestra y registra la respuesta privada: $accept', (tester) async {
      var status = 'pending';
      final responses = <(String, bool)>[];
      await tester.pumpWidget(MaterialApp(
        home: MarketplaceScheduledAssignmentsScreen(
          loadAssignments: () async => [_reservation(status)],
          respond: (id, answer) async {
            responses.add((id, answer));
            status = answer ? 'accepted' : 'rejected';
          },
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Miércoles 2/1/2030'), findsOneWidget);
      expect(find.text('09:30 · Cuba'), findsOneWidget);
      expect(find.byWidgetPredicate((widget) => widget is Semantics &&
          widget.properties.label == 'Miércoles · 2030-01-02 09:30 · hora de Cuba'), findsOneWidget);
      expect(find.text('3500 CUP'), findsOneWidget);
      expect(find.text('Pendiente de confirmar'), findsOneWidget);
      await tester.tap(find.text(accept ? 'Aceptar reserva' : 'Rechazar'));
      await tester.pumpAndSettle();
      expect(responses, [('synthetic-reservation', accept)]);
      expect(find.text(accept ? 'Confirmada' : 'Rechazada'), findsOneWidget);
      expect(find.text('Aceptar reserva'), findsNothing);
    });
  }

  testWidgets('sin evidencias no usa la confirmación comercial ni la de pruebas', (tester) async {
    var called = false;
    await tester.pumpWidget(MaterialApp(
      home: MarketplaceScheduledAssignmentsScreen(
        loadAssignments: () async => [{
          ..._reservation('pending'), 'commercial_mode': true, 'commercial_ready': false,
        }],
        respond: (id, accept) async { called = true; },
        confirmCommercial: (id) async { called = true; },
      ),
    ));
    await tester.pumpAndSettle();
    final confirmation = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Aceptar reserva'));
    expect(confirmation.onPressed, isNull);
    expect(called, isFalse);
  });

  testWidgets('una reserva comercial usa solo el puente real', (tester) async {
    var called = false;
    var oldResponse = false;
    await tester.pumpWidget(MaterialApp(
      home: MarketplaceScheduledAssignmentsScreen(
        loadAssignments: () async => [{
          ..._reservation(called ? 'accepted' : 'pending'),
          'commercial_mode': true, 'commercial_ready': true,
        }],
        respond: (id, accept) async { oldResponse = true; },
        confirmCommercial: (id) async {
          expect(id, 'synthetic-reservation');
          called = true;
        },
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar reserva'));
    await tester.pumpAndSettle();
    expect(called, isTrue);
    expect(oldResponse, isFalse);
    expect(find.text('Confirmada'), findsOneWidget);
  });

  testWidgets('un fallo de red no confirma la reserva localmente', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MarketplaceScheduledAssignmentsScreen(
        loadAssignments: () async => [_reservation('pending')],
        respond: (id, decision) async => throw StateError('No connection for $id ($decision)'),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar reserva'));
    await tester.pumpAndSettle();
    expect(find.text('Pendiente de confirmar'), findsOneWidget);
    expect(find.text('Confirmada'), findsNothing);
  });

  testWidgets('la notificación abre solo la carrera asignada indicada', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MarketplaceScheduledAssignmentsScreen(
        targetId: 'target',
        loadAssignments: () async => [
          {..._reservation('pending'), 'id': 'target', 'origin_text': 'Origen objetivo'},
          {..._reservation('pending'), 'id': 'other', 'origin_text': 'Otro origen'},
        ],
        respond: (id, decision) async {},
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Recogida: Origen objetivo'), findsOneWidget);
    expect(find.text('Recogida: Otro origen'), findsNothing);
    expect(find.text('Aceptar reserva'), findsOneWidget);
  });

  testWidgets('Programados solo lista las reservas confirmadas', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MarketplaceScheduledAssignmentsScreen(
        confirmedOnly: true,
        loadAssignments: () async => [
          {..._reservation('pending'), 'origin_text': 'Origen pendiente'},
          {..._reservation('accepted'), 'id': 'accepted', 'origin_text': 'Origen confirmado'},
        ],
        respond: (id, decision) async {},
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Recogida: Origen confirmado'), findsOneWidget);
    expect(find.text('Recogida: Origen pendiente'), findsNothing);
    expect(find.text('Aceptar reserva'), findsNothing);
  });

  for (final width in [320, 360, 390, 412]) {
    testWidgets('reserva privada a $width con texto ampliado', (tester) async {
      await tester.binding.setSurfaceSize(Size(width.toDouble(), 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: MarketplaceScheduledAssignmentsScreen(
            loadAssignments: () async => [
              {..._reservation('pending'), 'notes': 'Entrada lateral del edificio. Llamar al llegar.',
                'commercial_mode': true, 'commercial_ready': false},
            ],
            respond: (id, accept) async {},
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Indicaciones de la agencia'), findsOneWidget);
      await tester.ensureVisible(find.text('Rechazar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    });
  }

  testWidgets('recogida confirmada próxima con hora absoluta', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MarketplaceScheduledAssignmentsScreen(
        confirmedOnly: true,
        loadAssignments: () async => [
          {..._reservation('accepted'), 'pickup_at':
            DateTime.now().toUtc().add(const Duration(minutes: 20)).toIso8601String()},
        ],
        respond: (id, accept) async {},
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Próxima · en'), findsOneWidget);
    expect(find.text('Aceptar reserva'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
