import 'dart:typed_data';

import 'ocr_service_stub.dart'
    if (dart.library.io) 'ocr_service_native.dart' as impl;

class OcrException implements Exception {
  const OcrException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class OcrService {
  Future<String> recognizeText(Uint8List imageBytes);
}

bool get isOcrSupported => impl.isOcrSupported;

OcrService createOcrService() => impl.createOcrService();
