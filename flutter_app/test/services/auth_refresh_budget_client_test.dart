import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../lib/services/auth_refresh_budget_client.dart';

void main() {
  final base = Uri.parse('https://project.example.com');
  final refresh = base.resolve('/auth/v1/token?grant_type=refresh_token');
  late Duration elapsed;
  late int forwarded;
  late AuthRefreshBudgetClient client;

  setUp(() {
    elapsed = Duration.zero;
    forwarded = 0;
    client = AuthRefreshBudgetClient(
      inner: MockClient((request) async {
        forwarded++;
        return http.Response('ok', 200);
      }),
      supabaseUrl: base,
      elapsed: () => elapsed,
    );
  });

  tearDown(() => client.close());

  test('bounds a burst of 1000 concurrent refresh requests per instance', () async {
    final responses = await Future.wait(
      List.generate(1000, (_) => client.post(refresh)),
    );
    expect(forwarded, 4);
    expect(responses.where((r) => r.statusCode == 200).length, 4);
    expect(responses.where((r) => r.statusCode == 503).length, 996);
    expect(responses.last.headers['retry-after'], '60');
    elapsed = const Duration(seconds: 59);
    expect((await client.post(refresh)).statusCode, 503);
    elapsed = const Duration(minutes: 1);
    expect((await client.post(refresh)).statusCode, 200);
    expect(forwarded, 5);
  });

  test('ordinary login, logout and data requests are not throttled', () async {
    for (var i = 0; i < 4; i++) {
      await client.post(refresh);
    }
    final requests = [
      client.post(base.resolve('/auth/v1/token?grant_type=pkce')),
      client.post(base.resolve('/auth/v1/logout')),
      client.post(base.resolve('/rest/v1/rpc/example')),
      client.get(refresh),
      client.post(Uri.parse('https://other.example.com/auth/v1/token?grant_type=refresh_token')),
    ];
    expect((await Future.wait(requests)).every((r) => r.statusCode == 200), isTrue);
    expect(forwarded, 9);
    expect((await client.post(refresh)).statusCode, 503);
  });

  test('sliding window is independent of wall-clock changes', () async {
    for (var i = 0; i < 4; i++) {
      elapsed = Duration(seconds: i * 10);
      expect((await client.post(refresh)).statusCode, 200);
    }
    elapsed = const Duration(seconds: 60);
    expect((await client.post(refresh)).statusCode, 200);
    expect((await client.post(refresh)).statusCode, 503);
    elapsed = const Duration(seconds: 70);
    expect((await client.post(refresh)).statusCode, 200);
  });

  test('main wires shared refresh budget and install reporting ignores token events', () {
    final entry = File('lib/main.dart').readAsStringSync();
    final gate = File('lib/presentation/app_update_gate.dart').readAsStringSync();
    expect(entry, contains('httpClient: AuthRefreshBudgetClient('));
    expect(gate, contains('event.event == AuthChangeEvent.initialSession'));
    expect(gate, contains('event.event == AuthChangeEvent.signedIn'));
    expect(gate, contains('const Duration(hours: 6)'));
    expect(gate, contains('const Duration(minutes: 15)'));
    expect(gate, contains('_reporting = true;'));
    expect(gate, contains('_reporting = false;'));
  });
}
