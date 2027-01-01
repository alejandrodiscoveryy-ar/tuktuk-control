import 'dart:typed_data';

import 'package:image/image.dart' as img;

// The image picker already scales photos to at most 2400x2400 and the
// guided camera uses veryHigh (typically 1080p). These defensive limits also
// cover unusually large camera output and prevent decompression surprises.
const marketplaceNativeImageMaxBytes = 16 * 1024 * 1024;
const marketplaceNativeImageMaxPixels = 16 * 1024 * 1024;

void requireMarketplaceNativeImageBytes(Uint8List bytes) {
  if (bytes.length > marketplaceNativeImageMaxBytes) {
    throw const FormatException('La fotografía es demasiado grande. Elige otra imagen.');
  }
}

bool marketplaceNativeImageDimensionsAllowed(int width, int height) =>
    width > 0 && height > 0 &&
    width <= marketplaceNativeImageMaxPixels ~/ height;

/// Run inside the photo worker, never in the native presentation isolate.
/// A photo/document is a still image. Reject animated or multi-page input
/// rather than allocating a potentially unbounded series of decoded frames.
img.Image decodeMarketplaceNativeImage(Uint8List bytes) {
  requireMarketplaceNativeImageBytes(bytes);
  try {
    final decoder = img.findDecoderForData(bytes);
    final info = decoder?.startDecode(bytes);
    if (decoder == null || info == null) {
      throw const FormatException('La imagen seleccionada no es válida.');
    }
    if (!marketplaceNativeImageDimensionsAllowed(info.width, info.height)) {
      throw const FormatException('La fotografía es demasiado grande. Elige otra imagen.');
    }
    if (decoder.numFrames() != 1) {
      throw const FormatException('Selecciona una fotografía fija.');
    }
    final image = decoder.decodeFrame(0);
    if (image == null) {
      throw const FormatException('La imagen seleccionada no es válida.');
    }
    return image;
  } on FormatException {
    rethrow;
  } catch (_) {
    // Some codec probes throw RangeError on a truncated header. Present a
    // predictable validation error, without exposing source image bytes.
    throw const FormatException('La imagen seleccionada no es válida.');
  }
}
