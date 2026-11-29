import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

/// Last-resort protection against a refresh storm (clock skew, concurrent
/// lifecycle callbacks or an unstable connection). Limits real network calls
/// without changing token expiration, rotation or authenticated authorization.
/// Local 503 is deliberately retryable; never manufacture a valid session.
class AuthRefreshBudgetClient extends http.BaseClient {
  AuthRefreshBudgetClient({
    required http.Client inner,
    required Uri supabaseUrl,
    Duration Function()? elapsed,
    Duration Function()? jitter,
  }) : _inner = inner,
       _origin = supabaseUrl.origin,
       _elapsed = elapsed ?? _monotonicClock(),
       _jitter = jitter ?? _randomJitter;

  final http.Client _inner;
  final String _origin;
  final Duration Function() _elapsed;
  final Duration Function() _jitter;
  final Queue<Duration> _attempts = Queue<Duration>();
  Duration? _blockedUntil;
  Duration? _lastAttempt;
  int _strikes = 0;

  static const int maxAttempts = 4;
  static const Duration window = Duration(minutes: 1);
  static const Duration quietReset = Duration(minutes: 10);
  static const List<int> _cooldownSeconds = [60, 120, 240, 300];

  static Duration Function() _monotonicClock() {
    final clock = Stopwatch()..start();
    return () => clock.elapsed;
  }

  static Duration _randomJitter() => Duration(seconds: Random().nextInt(16));

  bool _isRefresh(http.BaseRequest request) =>
      request.url.origin == _origin &&
      request.method == 'POST' &&
      request.url.path == '/auth/v1/token' &&
      request.url.queryParameters['grant_type'] == 'refresh_token';

  http.StreamedResponse _retryLater(http.BaseRequest request, Duration remaining) {
    // Do not touch request bodies, credentials or persistent session storage.
    // This is not a server rejection or a revocation of the user's session.
    final retryAfter = (remaining.inMilliseconds / 1000).ceil();
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode({
        'message': 'Temporary local authentication cooldown',
      }))),
      503,
      request: request,
      headers: {
        'content-type': 'application/json',
        'retry-after': retryAfter.toString(),
      },
    );
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_isRefresh(request)) return _inner.send(request);

    final now = _elapsed();
    final blockedUntil = _blockedUntil;
    if (blockedUntil != null && now < blockedUntil) {
      return _retryLater(request, blockedUntil - now);
    }

    final previous = _lastAttempt;
    if (previous != null && now - previous >= quietReset) {
      _strikes = 0;
    }
    while (_attempts.isNotEmpty && now - _attempts.first >= window) {
      _attempts.removeFirst();
    }
    if (_attempts.length >= maxAttempts) {
      // Persistent storms back off exponentially. Jitter spreads recovery
      // across devices instead of synchronizing thousands of refresh retries.
      final seconds = _cooldownSeconds[min(_strikes, _cooldownSeconds.length - 1)];
      _strikes = min(_strikes + 1, _cooldownSeconds.length - 1);
      final delay = Duration(seconds: seconds) + _jitter();
      _blockedUntil = now + delay;
      return _retryLater(request, delay);
    }
    // Reserve before awaiting the network, also bounding concurrent callers.
    _lastAttempt = now;
    _attempts.addLast(now);
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
