import 'dart:async';
import 'dart:typed_data';

import 'package:control_tuk_tuk/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:control_tuk_tuk/services/marketplace_image_decode.dart';
import 'package:image/image.dart' as img;

Uint8List _jpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  group('Marketplace image normalization', () {
    test('async photo worker preserves pixels, dimensions, size and JPEG settings', () async {
      final bytes = _jpeg(2400, 1600);
      for (final kind in ['driver_photo', 'vehicle_photo', 'identity_document']) {
        final expected = normalizeMarketplaceImage(sourceBytes: bytes, assetKind: kind);
        final actual = await normalizeMarketplaceImageAsync(sourceBytes: bytes, assetKind: kind);
        expect(actual.width, expected.width);
        expect(actual.height, expected.height);
        expect(actual.bytes, orderedEquals(expected.bytes));
        expect(actual.bytes.length, lessThan(5000000));
      }
    });

    test('native document normalization leaves the caller event loop responsive', () async {
      final bytes = _jpeg(2400, 1800);
      var yielded = false;
      Timer.run(() { yielded = true; });
      final result = await normalizeMarketplaceImageAsync(
        sourceBytes: bytes, assetKind: 'identity_document',
      );
      expect(yielded, isTrue);
      expect(result.width, 1800);
      expect(result.height, 1350);
    }, skip: kIsWeb);

    test('expired/invalid image cannot produce upload bytes', () async {
      await expectLater(normalizeMarketplaceImageAsync(
        sourceBytes: Uint8List.fromList([1, 2, 3, 4]),
        assetKind: 'identity_document',
      ), throwsA(isA<FormatException>()));
    });

    test('native photo bounds cap both compressed bytes and decoded pixel area', () async {
      expect(marketplaceNativeImageDimensionsAllowed(2400, 2400), isTrue);
      expect(marketplaceNativeImageDimensionsAllowed(100000, 100000), isFalse);
      expect(marketplaceNativeImageDimensionsAllowed(0, 2400), isFalse);
      await expectLater(normalizeMarketplaceImageAsync(
        sourceBytes: Uint8List(marketplaceNativeImageMaxBytes + 1),
        assetKind: 'identity_document',
      ), throwsA(isA<FormatException>()));
    }, skip: kIsWeb);

    test('EXIF rotation preserves all sides of a rectangular document', () async {
      final original = img.Image(width: 800, height: 1200);
      original.exif.imageIfd.orientation = 6;
      final bytes = Uint8List.fromList(img.encodeJpg(original, quality: 95));
      final result = await normalizeMarketplaceImageAsync(
        sourceBytes: bytes, assetKind: 'identity_document',
      );
      expect(result.width, 1200);
      expect(result.height, 800);
    });

    test('driver photo is always normalized to 720 x 720 JPEG', () {
      final result = normalizeMarketplaceImage(
        sourceBytes: _jpeg(3000, 2000),
        assetKind: 'driver_photo',
      );

      expect(result.width, 720);
      expect(result.height, 720);
      expect(result.mimeType, 'image/jpeg');
      expect(result.extension, 'jpg');
      expect(result.bytes.length, lessThan(5000000));
    });

    test('large landscape vehicle preserves proportion within 1280 x 960', () {
      final result = normalizeMarketplaceImage(
        sourceBytes: _jpeg(3000, 2000),
        assetKind: 'vehicle_photo',
      );

      expect(result.width, 1280);
      expect(result.height, 853);
      expect(result.bytes.length, lessThan(5000000));
    });

    test('portrait vehicle preserves proportion within 1280 x 960', () {
      final result = normalizeMarketplaceImage(
        sourceBytes: _jpeg(1200, 2000),
        assetKind: 'vehicle_photo',
      );

      expect(result.width, 576);
      expect(result.height, 960);
      expect(result.bytes.length, lessThan(5000000));
    });

    test('small vehicle image is not enlarged', () {
      final result = normalizeMarketplaceImage(
        sourceBytes: _jpeg(800, 600),
        assetKind: 'vehicle_photo',
      );

      expect(result.width, 800);
      expect(result.height, 600);
    });

    test('identity document preserves full rectangular proportions', () {
      final result = normalizeMarketplaceImage(
        sourceBytes: _jpeg(3000, 2000),
        assetKind: 'identity_document',
      );
      expect(result.width, 1800);
      expect(result.height, 1200);
      expect(result.width / result.height, closeTo(1.5, 0.01));
      expect(result.mimeType, 'image/jpeg');
      expect(result.bytes.length, lessThan(5000000));
    });

    test('invalid image is rejected', () {
      expect(
        () => normalizeMarketplaceImage(
          sourceBytes: Uint8List.fromList([1, 2, 3, 4]),
          assetKind: 'driver_photo',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('unsupported marketplace image kind is rejected', () {
      expect(
        () => normalizeMarketplaceImage(
          sourceBytes: _jpeg(800, 600),
          assetKind: 'unknown',
        ),
        throwsArgumentError,
      );
    });
  });
}
