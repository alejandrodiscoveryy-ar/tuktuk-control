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

  test('registration offer never marks unapproved users as available', () {
    for (final state in ['register', 'complete_registration', 'available']) {
      final offer = MarketplaceWelcomeCredit.fromOffer({
        'offer_state': state, 'credit_limit_cup': 500,
      })!;
      expect(offer.isAvailable, state == 'available');
      expect(offer.limitCup, 500);
    }
    for (final state in ['hidden', 'suspended', null, 'unknown']) {
      expect(MarketplaceWelcomeCredit.fromOffer({
        'offer_state': state, 'credit_limit_cup': 500,
      }), isNull);
    }
    expect(MarketplaceWelcomeCredit.fromOffer({
      'offer_state': 'register', 'credit_limit_cup': 0,
    }), isNull);
  });

  testWidgets('pending offer opens registration with the right action', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 900));
    for (final state in ['register', 'complete_registration']) {
      var pressed = 0;
      final offer = MarketplaceWelcomeCredit.fromOffer({
        'offer_state': state, 'credit_limit_cup': 500,
      })!;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: SingleChildScrollView(child: Padding(
          padding: const EdgeInsets.all(16),
          child: DashboardWelcomeCreditCard(credit: offer,
            onRegister: () { pressed++; }),
        )),
      ))));
      expect(find.text('Por activar'), findsOneWidget);
      expect(find.text('✓ Disponible'), findsNothing);
      expect(find.text(state == 'register' ? 'Inscribirme como conductor' :
        'Completar inscripción'), findsOneWidget);
      final action = find.byKey(const ValueKey('welcome-credit-register'));
      await tester.ensureVisible(action);
      await tester.tap(action);
      expect(pressed, 1);
      expect(tester.takeException(), isNull);
    }
  });

}
