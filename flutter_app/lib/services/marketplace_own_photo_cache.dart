import 'dart:async';
import 'dart:typed_data';

import 'package:hive/hive.dart';

/// Device-local cache for the authenticated conductor's own profile and vehicle
/// images. Never use for identity documents, customer data or signed URLs.
/// The server's current asset ID and immutable path must be known first.
class MarketplaceOwnPhotoCache {
  MarketplaceOwnPhotoCache(this._box, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final Box _box;
  final DateTime Function() _now;
  static const storageKey = 'marketplaceOwnPhotoCache:v1';
  static const ttl = Duration(hours: 24);
  static const maxEntries = 8;
  static const maxBytes = 2 * 1024 * 1024;
  static const maxImageBytes = 600 * 1024;
  final _entries = <String, _PhotoValue>{};
  final _requests = <String, _PhotoRequest>{};
  String? _owner;
  bool _initialized = false;
  int _generation = 0;
  Future<void> _writes = Future<void>.value();

  /// Called by the authenticated store, not by the requesting widget.
  void retainOwner(String? owner) {
    if (_initialized && owner == _owner) return;
    final restore = !_initialized && owner != null;
    _initialized = true;
    _owner = owner;
    _generation++;
    _requests.clear();
    _entries.clear();
    if (restore) {
      try {
        final stored = _box.get(storageKey);
        if (stored is Map && stored['owner'] == owner &&
            stored['entries'] is Map) {
          for (final entry in (stored['entries'] as Map).entries) {
            final key = entry.key;
            final value = entry.value;
            if (key is! String || value is! Map) continue;
            final bytes = value['bytes'];
            final expires = value['expires'];
            if (bytes is Uint8List && bytes.isNotEmpty &&
                bytes.length <= maxImageBytes && expires is int &&
                expires > _now().millisecondsSinceEpoch &&
                expires <= _now().add(ttl).millisecondsSinceEpoch) {
              _entries[key] = _PhotoValue(bytes, expires);
            }
          }
        }
      } catch (_) {
        // A corrupt or inaccessible local cache is not an application error.
        _entries.clear();
      }
    }
    _trim();
    _persist();
  }

  Future<void> purge() {
    retainOwner(null);
    return _writes;
  }

  Future<void> flush() => _writes;

  Future<Uint8List>? load({
    required String owner,
    required String assetId,
    required String path,
    required String kind,
    required bool Function() authorized,
    required Future<Uint8List> Function() download,
  }) {
    if (_owner != owner || !authorized() ||
        !const ['driver_photo', 'vehicle_photo'].contains(kind) ||
        assetId.isEmpty ||
        !RegExp(r'^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$')
            .hasMatch(path) || !path.startsWith('$owner/')) {
      return null;
    }
    final key = '$assetId|$path';
    // Same asset ID with a new path is a new immutable version.
    final prior = _entries.keys.where((k) => k.startsWith('$assetId|') && k != key).toList();
    for (final k in prior) {
      _entries.remove(k);
    }
    _requests.removeWhere((k, _) => k.startsWith('$assetId|') && k != key);
    final now = _now().millisecondsSinceEpoch;
    final beforeExpiry = _entries.length;
    _entries.removeWhere((_, entry) => entry.expires <= now);
    _requests.removeWhere((_, request) => request.expires <= now);
    if (prior.isNotEmpty || _entries.length != beforeExpiry) _persist();
    final existing = _requests[key];
    if (existing != null) return existing.future;
    final request = _PhotoRequest(now + ttl.inMilliseconds);
    _requests[key] = request;
    while (_requests.length > maxEntries) {
      _requests.remove(_requests.keys.first);
    }
    final saved = _entries[key];
    if (saved != null) {
      request.expires = saved.expires;
      request.future = Future.value(saved.bytes);
      return request.future;
    }
    final generation = _generation;
    request.future = () async {
      try {
        final bytes = await download();
        if (_generation != generation || _owner != owner ||
            !authorized() || _requests[key] != request) {
          throw StateError('Photo authorization or version changed');
        }
        if (bytes.isNotEmpty && bytes.length <= maxImageBytes) {
          _entries[key] = _PhotoValue(bytes, request.expires);
          _trim();
          _persist();
        } else {
          // Large files may still be displayed, but are not kept for a day.
          request.expires = _now().add(const Duration(seconds: 30)).millisecondsSinceEpoch;
        }
        return bytes;
      } catch (_) {
        // Brief cooldown avoids request storms on repeated widget rebuilds.
        request.expires = _now().add(const Duration(seconds: 30)).millisecondsSinceEpoch;
        rethrow;
      }
    }();
    return request.future;
  }

  void _trim() {
    var bytes = _entries.values.fold<int>(0, (sum, e) => sum + e.bytes.length);
    while (_entries.length > maxEntries || bytes > maxBytes) {
      final oldest = _entries.keys.first;
      bytes -= _entries.remove(oldest)!.bytes.length;
      _requests.remove(oldest);
    }
  }

  void _persist() {
    final owner = _owner;
    final snapshot = owner == null || _entries.isEmpty ? null : {
      'owner': owner,
      'entries': {
        for (final e in _entries.entries)
          e.key: {'bytes': e.value.bytes, 'expires': e.value.expires},
      },
    };
    final generation = _generation;
    _writes = _writes.then((_) async {
      if (generation != _generation) return;
      try {
        if (snapshot == null) {
          await _box.delete(storageKey);
        } else {
          await _box.put(storageKey, snapshot);
        }
      } catch (_) {
        // Cache is disposable and never blocks authentication or sync.
      }
    });
  }
}

class _PhotoValue {
  const _PhotoValue(this.bytes, this.expires);
  final Uint8List bytes;
  final int expires;
}

class _PhotoRequest {
  _PhotoRequest(this.expires);
  int expires;
  late Future<Uint8List> future;
}
