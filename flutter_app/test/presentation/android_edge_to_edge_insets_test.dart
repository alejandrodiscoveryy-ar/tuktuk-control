import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android opts into edge-to-edge and critical sheets preserve insets', () {
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('SystemUiMode.edgeToEdge'));
    final jobs = File('lib/presentation/marketplace_jobs.dart').readAsStringSync();
    final sheets = RegExp(
      r'showModalBottomSheet<[^>]+>\([\s\S]*?builder: \(sheetContext\)',
    ).allMatches(jobs).toList();
    expect(sheets, hasLength(3));
    for (final sheet in sheets) {
      expect(sheet.group(0), contains('isScrollControlled: true'));
      expect(sheet.group(0), contains('useSafeArea: true'));
    }
    final contact = jobs.substring(
      jobs.indexOf('Future<void> _showContactSheet'),
      jobs.indexOf('Future<void> _openWhatsApp'),
    );
    expect(contact, contains('SingleChildScrollView('));
    final shell = File('lib/presentation/screens.dart').readAsStringSync();
    final sync = shell.substring(
      shell.indexOf('Future<void> _showSyncStatus'),
      shell.indexOf('builder: (sheetContext)', shell.indexOf('Future<void> _showSyncStatus')),
    );
    expect(sync, contains('useSafeArea: true'));
  });

  // Synthetic Android cutout and gesture/three-button insets. This models the
  // same route configuration used by critical screens, without live services.
  for (final bottom in [24.0, 48.0]) {
    testWidgets('full-height sheet respects system insets (bottom $bottom)',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      final insets = FakeViewPadding(left: 28, top: 44, right: 16, bottom: bottom);
      tester.view.padding = insets;
      tester.view.viewPadding = insets;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      const content = ValueKey('sheet-content');
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) {
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => const SafeArea(
                      top: false,
                      child: SizedBox(
                        key: content,
                        width: double.infinity,
                        height: 1000,
                      ),
                    ),
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          );
        }),
      ));
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.byKey(content));
      expect(rect.top, greaterThanOrEqualTo(44));
      expect(rect.left, greaterThanOrEqualTo(28));
      expect(rect.right, lessThanOrEqualTo(360 - 16));
      expect(rect.bottom, lessThanOrEqualTo(640 - bottom));
      expect(tester.takeException(), isNull);
    });
  }
}
