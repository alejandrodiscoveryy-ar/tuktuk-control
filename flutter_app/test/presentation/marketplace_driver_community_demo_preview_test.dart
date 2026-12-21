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

  testWidgets('renders actual Inicio and Más states at mobile widths',
      (tester) async {
    var joins = 0;
    const captureKey = ValueKey('community-demo-capture');
    const inviteTitle = 'Únete al grupo TukTuk Conductores';
    final capture = Platform.environment['TUKTUK_CAPTURE_COMMUNITY_DEMO'] == '1';
    if (capture) {
      await tester.runAsync(() async {
        final fontFile = File(Platform.environment['TUKTUK_PREVIEW_FONT_FILE']!);
        final font = await fontFile.readAsBytes();
        await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(font)))).load();
        final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
        for (final spec in manifest.whereType<Map>()) {
          final family = spec['family'] as String?;
          if (family == null ||
              (family != 'MaterialIcons' && !family.contains('FontAwesomeBrands'))) {
            continue;
          }
          final assets = spec['fonts'] as List;
          final asset = (assets.first as Map)['asset'] as String;
          final icon = await rootBundle.load(asset);
          await (FontLoader(family)..addFont(Future.value(icon))).load();
        }
      });
    }
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<void> mount(
      String heading,
      Widget card, {
      double width = 390,
      double height = 290,
      double textScale = 1,
    }) async {
      // Flutter's full-suite runner uses the wide Ahem fallback and may add
      // synthetic lines. Keep the width and semantics checks in both runners;
      // use real Roboto and the exact mobile height for the visual gate.
      tester.view.physicalSize = Size(width, capture ? height : height + 160);
      await tester.pumpWidget(const SizedBox.shrink());
      final appTheme = buildAppTheme(Brightness.dark);
      await tester.pumpWidget(MaterialApp(
        theme: appTheme.copyWith(
          textTheme: appTheme.textTheme.apply(fontFamily: 'Roboto'),
          primaryTextTheme: appTheme.primaryTextTheme.apply(fontFamily: 'Roboto'),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: RepaintBoundary(
          key: captureKey,
          child: Scaffold(
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Text(
                      heading,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 21,
                      ),
                    ),
                  ),
                  card,
                ],
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Future<void> snap(String name) async {
      if (!capture) return;
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(captureKey));
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          final target = File('_preview_output/conductor-comunidad-$name.png');
          await target.create(recursive: true);
          await target.writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
        } finally {
          image.dispose();
        }
      });
    }

    const moreJoin = 'Únete al grupo';

    Finder button([String label = 'Unirme al grupo']) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );

    int textLines(String text) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
      return paragraph
          .getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length))
          .map((box) => box.top.round())
          .toSet()
          .length;
    }

    void verifyNoWelcomeClipping() {
      final buttonRect = tester.getRect(button());
      final titleRect = tester.getRect(find.text(inviteTitle));
      expect(buttonRect.right, lessThanOrEqualTo(tester.view.physicalSize.width - 20));
      expect(buttonRect.bottom, lessThanOrEqualTo(tester.view.physicalSize.height - 16));
      if (capture) {
        expect(textLines('Unirme al grupo'), 1);
        expect(textLines(inviteTitle), lessThanOrEqualTo(2));
      }
      if (buttonRect.left >= titleRect.right) {
        expect(titleRect.width, greaterThanOrEqualTo(155));
        expect(buttonRect.width, lessThanOrEqualTo(150));
      } else {
        expect(buttonRect.top, greaterThan(titleRect.bottom));
      }
    }

    await mount('Inicio', marketplaceDriverCommunityDemoCardForTesting(onJoin: () => joins++),
        width: 320, height: 220);
    expect(find.text('Vista de prueba · datos ficticios'), findsOneWidget);
    expect(find.text(inviteTitle), findsOneWidget);
    expect(find.textContaining('terminado en'), findsNothing);
    expect(find.textContaining('un administrador'), findsNothing);
    expect(find.textContaining('https://'), findsNothing);
    expect(find.textContaining('Unirte es opcional'), findsNothing);
    expect(find.text('Ahora no'), findsNothing);
    final cta = tester.widget<FilledButton>(button());
    expect(cta.style?.backgroundColor?.resolve(const <WidgetState>{}),
        const Color(0xFF075B6B));
    expect(cta.style?.foregroundColor?.resolve(const <WidgetState>{}), Colors.white);
    expect(tester.getRect(button()).top, greaterThan(tester.getRect(find.text(inviteTitle)).bottom));
    expect(tester.getTopRight(button()).dx, greaterThan(290));
    expect(tester.getSize(button()).height, greaterThanOrEqualTo(48));
    verifyNoWelcomeClipping();
    await snap('inicio-demo');
    await tester.tap(button());
    expect(joins, 1);

    await mount('Inicio', marketplaceDriverCommunityWelcomeForTesting(onJoin: () => joins++),
        height: 210);
    expect(find.text(inviteTitle), findsOneWidget);
    expect(find.text('Vista de prueba · datos ficticios'), findsNothing);
    verifyNoWelcomeClipping();
    await snap('inicio');
    await mount('Inicio', marketplaceDriverCommunityWelcomeForTesting(onJoin: () => joins++),
        width: 320, height: 210);
    expect(tester.getRect(button()).top, greaterThan(tester.getRect(find.text(inviteTitle)).bottom));
    verifyNoWelcomeClipping();
    await snap('inicio-estrecho');

    void verifyMoreLayout() {
      expect(find.byIcon(Icons.forum_outlined), findsOneWidget);
      expect(tester.getSize(find.byIcon(Icons.forum_outlined)).width, 34);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
      expect(find.byType(ListTile), findsNothing);
      expect(find.text(inviteTitle), findsOneWidget);
      expect(find.text('Únete al grupo de conductores'), findsNothing);
      expect(find.text('Unirme al grupo'), findsNothing);
      expect(button(moreJoin), findsOneWidget);
      expect(tester.getSize(button(moreJoin)).height, greaterThanOrEqualTo(48));
      final style = tester.widget<FilledButton>(button(moreJoin)).style!;
      expect(style.minimumSize!.resolve({})!.height, 38);
      expect(style.tapTargetSize, MaterialTapTargetSize.padded);
      final title = tester.getRect(find.text(inviteTitle));
      final cta = tester.getRect(button(moreJoin));
      final viewport = tester.view.physicalSize;
      expect(cta.top, greaterThan(title.bottom));
      expect(cta.right, greaterThan(viewport.width - 60));
      expect(cta.right, lessThanOrEqualTo(viewport.width - 20));
      expect(cta.bottom, lessThanOrEqualTo(viewport.height - 16));
      expect(tester.takeException(), isNull);
      if (capture) expect(textLines(moreJoin), 1);
    }

    final complete = marketplaceDriverCommunityMoreForTesting(
      onJoin: () => joins++,
    );
    await mount('Más', complete, height: 225);
    verifyMoreLayout();
    expect(tester.widget<FilledButton>(button(moreJoin)).onPressed, isNotNull);
    if (capture) expect(textLines(inviteTitle), 1);
    await snap('mas-directa');
    await tester.tap(button(moreJoin));
    await tester.pumpAndSettle();
    expect(joins, 2);
    expect(button(moreJoin), findsOneWidget);

    await mount('Más', complete, width: 320, height: 270, textScale: 1.35);
    verifyMoreLayout();
    if (capture) expect(textLines(inviteTitle), lessThanOrEqualTo(2));
    await snap('mas-directa-estrecha');

    final incomplete = marketplaceDriverCommunityMoreForTesting(
      onJoin: () => joins++,
      hasWhatsApp: false,
    );
    await mount('Más', incomplete, width: 320, height: 280);
    const missingPrompt = 'Registra tu WhatsApp en el perfil para solicitar ingreso.';
    verifyMoreLayout();
    expect(find.text(missingPrompt), findsNothing);
    expect(tester.widget<FilledButton>(button(moreJoin)).onPressed, isNull);
    await snap('mas-sin-whatsapp');
    await tester.tap(button(moreJoin), warnIfMissed: false);
    expect(joins, 2);

    await mount('Más', incomplete, width: 320, height: 360, textScale: 1.35);
    verifyMoreLayout();
    expect(find.text(missingPrompt), findsNothing);
    expect(tester.widget<FilledButton>(button(moreJoin)).onPressed, isNull);

    await mount('Más', marketplaceDriverCommunityMoreForTesting(onJoin: null));
    verifyMoreLayout();
    expect(find.text('El enlace del grupo no está disponible en este momento.'),
        findsOneWidget);
    expect(tester.widget<FilledButton>(button(moreJoin)).onPressed, isNull);
  });
}
