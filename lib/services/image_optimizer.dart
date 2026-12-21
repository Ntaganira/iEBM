import 'dart:typed_data';
import 'dart:ui' as ui;

class ImageOptimizerException implements Exception {
  const ImageOptimizerException(this.message);

  final String message;

  @override
  String toString() => message;
}

class OptimizedProductImage {
  const OptimizedProductImage({
    required this.thumbnailBytes,
    required this.imageBytes,
    required this.width,
    required this.height,
    required this.mimeType,
  });

  final Uint8List thumbnailBytes;
  final Uint8List imageBytes;
  final int width;
  final int height;
  final String mimeType;
}

/// Validates and prepares locally stored product photos. Everything is
/// processed on-device with `dart:ui`; no network service is involved.
abstract final class ImageOptimizer {
  static const int maxSourceBytes = 5 * 1024 * 1024;
  static const int thumbnailMaxDimension = 200;
  static const int standardMaxDimension = 800;

  static const List<String> supportedExtensions = ['jpg', 'jpeg', 'png', 'webp'];

  static String _extensionOf(String fileName) {
    final trimmed = fileName.trim();
    final dot = trimmed.lastIndexOf('.');
    if (dot < 0 || dot == trimmed.length - 1) return '';
    return trimmed.substring(dot + 1).toLowerCase();
  }

  static String? validate(String fileName, Uint8List bytes) {
    if (bytes.isEmpty) return 'The selected image is empty.';
    if (bytes.length > maxSourceBytes) {
      return 'Each product photo must be 5 MB or smaller.';
    }
    final ext = _extensionOf(fileName);
    if (ext.isEmpty || !supportedExtensions.contains(ext)) {
      return 'Only JPG, PNG or WebP images are supported.';
    }
    return null;
  }

  static String mimeTypeFor(String fileName) {
    final ext = _extensionOf(fileName);
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      _ => 'image/png',
    };
  }

  static Future<OptimizedProductImage> process(
    Uint8List bytes, {
    String fileName = '',
    int quarterTurns = 0,
    ui.Rect? crop,
  }) async {
    final validation = validate(fileName, bytes);
    if (validation != null) throw ImageOptimizerException(validation);
    ui.Codec? codec;
    ui.Image? decoded;
    ui.Image? rotated;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      decoded = frame.image;
      final turns = quarterTurns % 4;
      if (turns < 0) {
        rotated = await _rotateImage(decoded, turns + 4);
      } else if (turns > 0) {
        rotated = await _rotateImage(decoded, turns);
      } else {
        rotated = decoded;
      }
      final sourceRect = _clampCrop(rotated, crop);
      final standard = await _render(rotated, sourceRect, standardMaxDimension);
      final thumbnail = await _render(rotated, sourceRect, thumbnailMaxDimension);
      return OptimizedProductImage(
        thumbnailBytes: thumbnail.bytes,
        imageBytes: standard.bytes,
        width: standard.width,
        height: standard.height,
        mimeType: 'image/png',
      );
    } on ImageOptimizerException {
      rethrow;
    } catch (_) {
      throw const ImageOptimizerException(
        'The selected image could not be read. Choose a JPG, PNG or WebP photo.',
      );
    } finally {
      if (rotated != null && !identical(rotated, decoded)) rotated.dispose();
      decoded?.dispose();
      codec?.dispose();
    }
  }

  static ui.Rect? _clampCrop(ui.Image image, ui.Rect? crop) {
    if (crop == null) return null;
    final bounds = ui.Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final clamped = crop.intersect(bounds);
    if (clamped.width < 1 || clamped.height < 1) return null;
    return clamped;
  }

  static Future<ui.Image> _rotateImage(ui.Image source, int turns) async {
    final width = turns.isOdd ? source.height : source.width;
    final height = turns.isOdd ? source.width : source.height;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.translate(width / 2, height / 2);
    canvas.rotate(turns * (3.141592653589793 / 2));
    canvas.translate(-source.width / 2, -source.height / 2);
    canvas.drawImage(source, ui.Offset.zero, ui.Paint());
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
  }

  static Future<({Uint8List bytes, int width, int height})> _render(
    ui.Image image,
    ui.Rect? crop,
    int maxDimension,
  ) async {
    final source = crop ??
        ui.Rect.fromLTWH(
          0,
          0,
          image.width.toDouble(),
          image.height.toDouble(),
        );
    final longest = source.width > source.height ? source.width : source.height;
    final scale = longest <= 0 ? 1.0 : maxDimension / longest;
    final targetScale = scale > 1 ? 1.0 : scale;
    var width = (source.width * targetScale).round();
    var height = (source.height * targetScale).round();
    if (width < 1) width = 1;
    if (height < 1) height = 1;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.high;
    canvas.drawImageRect(
      image,
      source,
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      paint,
    );
    final picture = recorder.endRecording();
    ui.Image? rendered;
    try {
      rendered = await picture.toImage(width, height);
      final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (data == null || data.lengthInBytes == 0) {
        throw const ImageOptimizerException(
          'The selected image could not be processed.',
        );
      }
      return (
        bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        width: width,
        height: height,
      );
    } finally {
      rendered?.dispose();
      picture.dispose();
    }
  }
}
