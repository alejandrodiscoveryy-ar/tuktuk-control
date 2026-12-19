import 'package:control_tuk_tuk/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.alejandrocruz.tuktukcontrol/version');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> render(
    WidgetTester tester,
    String? availability, {
    bool fail = false,
  }) async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getInstalledVersion') {
        return {'name': '1.1.5', 'build': 30};
      }
      if (call.method == 'getPlayUpdateAvailability') {
        if (fail) throw PlatformException(code: 'PLAY_UNAVAILABLE');
        return availability;
      }
      throw MissingPluginException();
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ConductorPlayUpdateCard(platform: TargetPlatform.android),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the installed version and update action when available',
      (tester) async {
    await render(tester, 'available');
    expect(find.text('Actualización'), findsOneWidget);
    expect(find.textContaining('Versión 1.1.5 · Compilación 30'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Actualizar'), findsOneWidget);
  });

  testWidgets('no update action when Play says current', (tester) async {
    await render(tester, 'current');
    expect(find.textContaining('Estás al día'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Actualizar'), findsNothing);
  });

  testWidgets('does not show current or open Play on a failed check',
      (tester) async {
    await render(tester, null, fail: true);
    expect(find.textContaining('No se pudo comprobar'), findsOneWidget);
    expect(find.textContaining('Estás al día'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Actualizar'), findsNothing);
    expect(find.byTooltip('Volver a comprobar'), findsOneWidget);
  });

  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.linux,
  ]) {
    testWidgets('web card has the right Play action on $platform',
        (tester) async {
      var calls = 0;
      final launched = <Uri>[];
      String? window;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls++;
        return null;
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConductorPlayUpdateCard(
              isWeb: true,
              platform: platform,
              launch: (
                uri, {
                mode = LaunchMode.platformDefault,
                webOnlyWindowName,
              }) async {
                launched.add(uri);
                window = webOnlyWindowName;
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Versión web'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Actualizar'), findsNothing);
      expect(
        find.widgetWithText(TextButton, 'Instalar en Android'),
        platform == TargetPlatform.android ? findsOneWidget : findsNothing,
      );
      if (platform == TargetPlatform.android) {
        await tester.tap(find.widgetWithText(TextButton, 'Instalar en Android'));
        await tester.pumpAndSettle();
        expect(launched.map((uri) => uri.toString()), [
          'https://play.google.com/store/apps/details?id=com.alejandrocruz.tuktukcontrol',
        ]);
        expect(window, '_self');
      } else {
        expect(launched, isEmpty);
      }
      expect(calls, 0);
    });
  }

  for (final width in [320.0, 360.0]) {
    testWidgets('Android web keeps text readable with the CTA below at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 560));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final launched = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 560),
              textScaler: TextScaler.linear(1.5),
            ),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ConductorPlayUpdateCard(
                    isWeb: true,
                    platform: TargetPlatform.android,
                    launch: (
                      uri, {
                      mode = LaunchMode.platformDefault,
                      webOnlyWindowName,
                    }) async {
                      launched.add(uri);
                      return true;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final title = tester.getRect(find.text('Actualización'));
      final subtitle = tester.getRect(find.text('Versión web'));
      final action = find.widgetWithText(TextButton, 'Instalar en Android');
      final button = tester.getRect(action);
      expect(title.height, lessThanOrEqualTo(31)); // one scaled line
      expect(subtitle.height, lessThanOrEqualTo(30));
      expect(button.top, greaterThanOrEqualTo(subtitle.bottom));
      expect(button.left, greaterThanOrEqualTo(16));
      expect(button.right, lessThanOrEqualTo(width - 16));
      expect(button.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(launched.single.host, 'play.google.com');
    });
  }
}
