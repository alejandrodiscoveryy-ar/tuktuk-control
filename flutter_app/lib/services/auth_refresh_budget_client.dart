import 'dart:collection';
import 'dart:convert';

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
  }) : _inner = inner,
       _origin = supabaseUrl.origin,
       _elapsed = elapsed ?? (Stopwatch()..start()).elapsedTime;

  final http.Client _inner;
  final String _origin;
  final Duration Function() _elapsed;
  final Queue<Duration> _attempts = Queue<Duration>();

  static const int maxAttempts = 4;
  static const Duration window = Duration(minutes: 1);

  bool _isRefresh(http.BaseRequest request) =>
      request.url.origin == _origin &&
      request.method == 'POST' &&
      request.url.path == '/auth/v1/token' &&
      request.url.queryParameters['grant_type'] == 'refresh_token';

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_isRefresh(request)) return _inner.send(request);

    final now = _elapsed();
    while (_attempts.isNotEmpty && now - _attempts.first >= window) {
      _attempts.removeFirst();
    }
    if (_attempts.length >= maxAttempts) {
      // Do not touch request bodies, credentials or persistent session storage.
      // This is not a server rejection or a revocation of the user's session.
      final remaining = window - (now - _attempts.first);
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
    // Reserve before awaiting the network, also bounding concurrent callers.
    _attempts.addLast(now);
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

extension on Stopwatch {
  Duration elapsedTime() => elapsed;
}
