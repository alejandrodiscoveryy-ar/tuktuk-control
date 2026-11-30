import 'package:control_tuk_tuk/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> summary() => {
    'active': true, 'credit_available': true,
    'welcome_credit_available': true, 'credit_limit_cup': 500,
  };
  test('credit is separate, server-authorized and fails closed', () {
    expect(MarketplaceWelcomeCredit.fromMap(summary())?.limitCup, 500);
    expect(MarketplaceWelcomeCredit.fromMap({...summary(), 'credit_limit_cup': '750'} )?.limitCup, 750);
    for (final flag in ['active', 'credit_available', 'welcome_credit_available']) {
      expect(MarketplaceWelcomeCredit.fromMap({...summary(), flag: false}), isNull);
      expect(MarketplaceWelcomeCredit.fromMap(summary()..remove(flag)), isNull);
    }
    for (final limit in [null, 0, -1, 'NaN', 'Infinity', 'invalid']) {
      expect(MarketplaceWelcomeCredit.fromMap({...summary(), 'credit_limit_cup': limit}), isNull);
    }
  });

  testWidgets('welcome banner fits narrow screens and large text', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final credit = MarketplaceWelcomeCredit.fromMap(summary())!;
    for (final width in [320.0, 390.0, 720.0]) {
      await tester.binding.setSurfaceSize(Size(width, 900));
      for (final brightness in Brightness.values) {
        for (final scale in [1.0, 2.0]) {
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: SingleChildScrollView(child: Padding(
                padding: const EdgeInsets.all(16),
                child: DashboardWelcomeCreditCard(credit: credit),
              )),
            )),
          ));
          expect(find.text('Crédito de bienvenida'), findsOneWidget);
          expect(find.text('¡Comienza a trabajar sin recargar!'), findsOneWidget);
          expect(find.textContaining('500'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    }
  });
}
