import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:control_tuk_tuk/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the authenticated owner with an unexpired short server claim qualifies', () {
    final now = DateTime.utc(2026, 12, 21, 16);
    final expires = now.add(const Duration(minutes: 30));
    DateTime? check({
      bool web = true,
      bool blocked = false,
      String? session = 'demo-account',
      String? store = 'demo-account',
      Object? claim,
    }) =>
        marketplaceDriverCommunityPreviewDeadline(
          web: web,
          accountBlocked: blocked,
          storeOwner: store,
          sessionOwner: session,
          trustedClaim: claim,
          now: now,
        );

    final valid = expires.toIso8601String();
    expect(check(claim: valid), expires);
    expect(check(claim: now.toIso8601String()), isNull);
    expect(check(claim: now.add(const Duration(hours: 2, seconds: 1)).toIso8601String()), isNull);
    expect(check(claim: '2026-12-21T16:30:00-04:00'), isNull);
    expect(check(claim: valid, session: 'other'), isNull);
    expect(check(claim: valid, store: null), isNull);
    expect(check(claim: valid, blocked: true), isNull);
    expect(check(claim: valid, web: false), isNull);
    expect(check(), isNull);
  });

  test('only a successful launch in Inicio dismisses the welcome card', () {
    expect(marketplaceDriverCommunityShouldDismissAfterLaunch(
      welcome: true, opened: true,
    ), isTrue);
    expect(marketplaceDriverCommunityShouldDismissAfterLaunch(
      welcome: true, opened: false,
    ), isFalse);
    expect(marketplaceDriverCommunityShouldDismissAfterLaunch(
      welcome: false, opened: true,
    ), isFalse);
  });

  testWidgets('renders the actual welcome visual using demo-only button callbacks', (tester) async {
    var joins = 0;
    var dismissals = 0;
    const captureKey = ValueKey('community-demo-capture');
    final capture = Platform.environment['TUKTUK_CAPTURE_COMMUNITY_DEMO'] == '1';
    if (capture) {
      await tester.runAsync(() async {
        final fontFile = File(Platform.environment['TUKTUK_PREVIEW_FONT_FILE']!);
        final font = await fontFile.readAsBytes();
        await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(font)))).load();
        final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
        for (final spec in manifest.whereType<Map>()) {
          final family = spec['family'] as String?;
          if (family == null || !family.contains('FontAwesomeBrands')) continue;
          final assets = spec['fonts'] as List;
          final asset = (assets.first as Map)['asset'] as String;
          final icon = await rootBundle.load(asset);
          await (FontLoader(family)..addFont(Future.value(icon))).load();
        }
      });
    }
    tester.view.physicalSize = const Size(420, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(Brightness.dark),
      home: RepaintBoundary(
        key: captureKey,
        child: Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: Text('Inicio', style: TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 22,
                  )),
                ),
                marketplaceDriverCommunityDemoCardForTesting(
                  onJoin: () => joins++,
                  onDismiss: () => dismissals++,
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Vista de prueba · datos ficticios'), findsOneWidget);
    expect(find.text('Únete al grupo oficial de conductores'), findsOneWidget);
    expect(find.textContaining('terminado en 0000'), findsOneWidget);
    expect(
      find.textContaining('Si coincide, un administrador te dará acceso.'),
      findsOneWidget,
    );
    expect(find.textContaining('Unirte es opcional'), findsNothing);
    final cta = tester.widget<FilledButton>(find.ancestor(
      of: find.text('Unirme al grupo'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    ));
    expect(cta.style?.backgroundColor?.resolve(const <WidgetState>{}),
        const Color(0xFF075B6B));
    expect(cta.style?.foregroundColor?.resolve(const <WidgetState>{}), Colors.white);
    if (capture) {
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          final target = File('_preview_output/conductor-comunidad-inicio-demo.png');
          await target.create(recursive: true);
          await target.writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
        } finally {
          image.dispose();
        }
      });
    }
    await tester.tap(find.text('Unirme al grupo'));
    await tester.tap(find.text('Ahora no'));
    expect(joins, 1);
    expect(dismissals, 1);
    expect(tester.takeException(), isNull);
  });
}
