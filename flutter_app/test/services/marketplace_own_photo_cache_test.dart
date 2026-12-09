import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:control_tuk_tuk/services/marketplace_own_photo_cache.dart';

void main() {
  const actor = '00000000-0000-0000-0000-000000000001';
  const other = '00000000-0000-0000-0000-000000000002';
  const path = '$actor/00000000-0000-0000-0000-000000000003.jpg';
  const next = '$actor/00000000-0000-0000-0000-000000000004.jpg';
  late Directory dir;
  late Box box;
  late DateTime now;
  late MarketplaceOwnPhotoCache cache;
  late int calls;
  Future<Uint8List> download() async {
    calls++;
    return Uint8List.fromList([1, 2, 3]);
  }
  Future<Uint8List>? load({String owner = actor, String p = path,
      String kind = 'driver_photo', bool allowed = true,
      Future<Uint8List> Function()? fetch}) =>
    cache.load(owner: owner, assetId: 'asset', path: p, kind: kind,
      authorized: () => allowed, download: fetch ?? download);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tuktuk-photos-');
    Hive.init(dir.path);
    box = await Hive.openBox('test_photos');
    now = DateTime.utc(2026, 12, 9);
    calls = 0;
    cache = MarketplaceOwnPhotoCache(box, now: () => now);
    cache.retainOwner(actor);
  });
  tearDown(() async {
    await cache.flush();
    await box.close();
    await dir.delete(recursive: true);
  });

  test('deduplicates requests and restores across a restart', () async {
    final a = load();
    expect(identical(a, load()), isTrue);
    await a;
    await cache.flush();
    await box.close();
    box = await Hive.openBox('test_photos');
    cache = MarketplaceOwnPhotoCache(box, now: () => now);
    cache.retainOwner(actor);
    expect(await load(), orderedEquals([1, 2, 3]));
    expect(calls, 1);
  });
  test('expires and invalidates on new path with same asset ID', () async {
    await load();
    await load(p: next);
    expect(calls, 2);
    now = now.add(const Duration(hours: 25));
    await load(p: next);
    expect(calls, 3);
  });
  test('expired persisted bytes are removed even when the replacement fails', () async {
    await load();
    await cache.flush();
    now = now.add(const Duration(hours: 25));
    await expectLater(load(fetch: () async => throw StateError('offline'))!,
        throwsStateError);
    await cache.flush();
    expect(box.get(MarketplaceOwnPhotoCache.storageKey), isNull);
  });
  test('never caches identity documents, another owner or unauthorized access', () async {
    expect(load(kind: 'identity_front'), isNull);
    expect(load(owner: other), isNull);
    expect(load(allowed: false), isNull);
    expect(load(p: '$other/00000000-0000-0000-0000-000000000003.jpg'), isNull);
    expect(calls, 0);
  });
  test('late download cannot repopulate cache after logout', () async {
    final pending = Completer<Uint8List>();
    final request = load(fetch: () => pending.future)!;
    final failure = expectLater(request, throwsStateError);
    await cache.purge();
    pending.complete(Uint8List.fromList([4]));
    await failure;
    await cache.flush();
    expect(box.get(MarketplaceOwnPhotoCache.storageKey), isNull);
    expect(load(), isNull);
  });
  test('account change purges the original owner cache', () async {
    await load();
    await cache.flush();
    cache.retainOwner(other);
    await cache.flush();
    expect(box.get(MarketplaceOwnPhotoCache.storageKey), isNull);
    expect(load(), isNull);
  });
  test('failed download is retried after a brief cooldown', () async {
    final broken = load(fetch: () async => throw StateError('offline'))!;
    await expectLater(broken, throwsStateError);
    expect(identical(load(), broken), isTrue);
    now = now.add(const Duration(seconds: 31));
    expect(await load(), orderedEquals([1, 2, 3]));
    expect(calls, 1);
  });
}
