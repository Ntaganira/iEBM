import 'dart:typed_data';

import 'ocr_service.dart';

const bool isOcrSupported = false;

OcrService createOcrService() => _UnsupportedOcrService();

class _UnsupportedOcrService implements OcrService {
  @override
  Future<String> recognizeText(Uint8List imageBytes) {
    throw const OcrException(
      'On-device text recognition is not available in the web preview. '
      'Scan a barcode or search by product name instead.',
    );
  }
}
