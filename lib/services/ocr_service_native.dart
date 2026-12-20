import 'dart:typed_data';

import 'package:flutter_ocr_native/flutter_ocr_native.dart';

import 'ocr_service.dart';

const bool isOcrSupported = true;

OcrService createOcrService() => _NativeOcrService();

class _NativeOcrService implements OcrService {
  final OcrReader _reader = OcrReader();

  @override
  Future<String> recognizeText(Uint8List imageBytes) async {
    if (imageBytes.isEmpty) {
      throw const OcrException('The selected image is empty.');
    }
    try {
      final result = await _reader.readFromBytes(imageBytes);
      final text = result.text.trim();
      if (text.isEmpty) {
        throw const OcrException(
          'No readable text was found in the image. Hold steady in good light '
          'and keep the label flat, then try again.',
        );
      }
      return text;
    } on OcrException {
      rethrow;
    } catch (error) {
      throw OcrException('Text recognition could not read this image: $error');
    }
  }
}
