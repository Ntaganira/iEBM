import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/app_theme.dart';
import '../../services/label_parser.dart';
import '../../services/ocr_service.dart';
import '../../shared/widgets/ui.dart';

/// Result returned by [LabelCaptureDialog]: the parsed label fields plus the
/// captured/uploaded photo when one is available, so the product form can
/// reuse it as a product image.
class LabelCaptureResult {
  const LabelCaptureResult({required this.label, this.imageBytes});

  final ParsedLabel label;
  final Uint8List? imageBytes;
}

/// Captures a product label with the camera or an uploaded image and returns
/// the parsed barcode and printed text. Everything runs on-device and offline.
class LabelCaptureDialog extends StatefulWidget {
  const LabelCaptureDialog({super.key});

  @override
  State<LabelCaptureDialog> createState() => _LabelCaptureDialogState();
}

enum _CaptureMode { camera, upload }

class _LabelCaptureDialogState extends State<LabelCaptureDialog> {
  final GlobalKey _cameraBoundaryKey = GlobalKey();
  final OcrService _ocr = createOcrService();

  MobileScannerController? _cameraController;
  _CaptureMode _mode = _CaptureMode.camera;
  ParsedLabel? _result;
  String _rawText = '';
  String? _detectedBarcode;
  String? _status;
  String? _error;
  bool _busy = false;
  int _operationId = 0;
  Uint8List? _latestCameraImage;
  Uint8List? _capturedImageBytes;

  @override
  void dispose() {
    _operationId += 1;
    final controller = _cameraController;
    _cameraController = null;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }

  MobileScannerController _ensureCameraController() {
    return _cameraController ??= MobileScannerController(
      returnImage: true,
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
  }

  void _selectMode(_CaptureMode mode) {
    if (_mode == mode && _error == null) return;
    setState(() {
      _mode = mode;
      _error = null;
      if (mode == _CaptureMode.camera) _ensureCameraController();
    });
  }

  String? _barcodeValue(BarcodeCapture? capture) {
    if (capture == null) return null;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) return raw;
    }
    return null;
  }

  void _onDetect(BarcodeCapture capture) {
    if (!mounted || _busy || _result != null) return;
    final image = capture.image;
    if (image != null && image.isNotEmpty) _latestCameraImage = image;
    final code = _barcodeValue(capture);
    if (code == null || code == _detectedBarcode) return;
    setState(() => _detectedBarcode = code);
  }

  Future<Uint8List?> _grabCameraFrame() async {
    final boundary = _cameraBoundaryKey.currentContext?.findRenderObject();
    if (boundary is RenderRepaintBoundary &&
        boundary.hasSize &&
        !boundary.size.isEmpty) {
      try {
        final image = await boundary.toImage(pixelRatio: 1.5);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final bytes = data?.buffer.asUint8List();
        if (bytes != null && bytes.isNotEmpty) return bytes;
      } catch (_) {}
    }
    return _latestCameraImage;
  }

  ParsedLabel _withBarcode(ParsedLabel label, String barcode) {
    return ParsedLabel(
      productName: label.productName,
      partNumber: label.partNumber,
      itemCode: label.itemCode,
      barcode: barcode,
      weight: label.weight,
      batchNo: label.batchNo,
      expiryDate: label.expiryDate,
      alternateNames: label.alternateNames,
      keywords: label.keywords,
    );
  }

  Future<void> _captureCamera() async {
    if (_busy) return;
    final operation = ++_operationId;
    final detected = _detectedBarcode;
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Capturing the label...';
    });

    Uint8List? bytes;
    if (isOcrSupported) {
      bytes = await _grabCameraFrame();
    } else {
      bytes = _latestCameraImage;
    }
    if (!mounted || operation != _operationId) return;

    if (!isOcrSupported) {
      if (detected == null) {
        setState(() {
          _busy = false;
          _status = null;
          _error =
              'Label text recognition is not available in this build. Keep a barcode inside the frame to use its code, or run the native desktop or mobile app for OCR.';
        });
        return;
      }
      setState(() {
        _busy = false;
        _status = null;
        _rawText = '';
        _error = null;
        _capturedImageBytes = bytes;
        _result = ParsedLabel(barcode: detected);
      });
      return;
    }

    String? text;
    String? ocrError;
    if (bytes == null || bytes.isEmpty) {
      ocrError =
          'No camera frame is available yet. Point the camera at the printed label, hold steady, then capture again.';
    } else {
      setState(() => _status = 'Reading label text on-device...');
      try {
        text = await _ocr.recognizeText(bytes);
      } catch (error) {
        ocrError = error is OcrException
            ? error.message
            : 'Text recognition could not read this label.';
      }
    }
    if (!mounted || operation != _operationId) return;

    if (detected == null && (text == null || text.trim().isEmpty)) {
      setState(() {
        _busy = false;
        _status = null;
        _error = ocrError ??
            'No barcode or readable label text was found. Keep the label flat and well lit, then try again.';
      });
      return;
    }

    var parsed = text != null && text.trim().isNotEmpty
        ? LabelParser.parse(text)
        : const ParsedLabel();
    if (detected != null) parsed = _withBarcode(parsed, detected);
    setState(() {
      _busy = false;
      _status = null;
      _rawText = text ?? '';
      _error = null;
      _capturedImageBytes = bytes;
      _result = parsed;
    });
  }

  Future<void> _pickUploadImage() async {
    if (_busy) return;
    if (kIsWeb) {
      setState(() {
        _error =
            'Image upload decoding and OCR are not available in the web preview. Use the camera barcode scan or fill in the fields manually.';
      });
      return;
    }
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        dialogTitle: 'Choose a barcode or product label image',
        type: FileType.image,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'The image picker could not be opened: $error');
      return;
    }
    if (!mounted || picked == null) return;

    final operation = ++_operationId;
    setState(() {
      _busy = true;
      _status = 'Reading the image on-device...';
      _error = null;
    });

    Uint8List bytes;
    try {
      bytes = await picked.readAsBytes();
    } catch (error) {
      if (!mounted || operation != _operationId) return;
      setState(() {
        _busy = false;
        _status = null;
        _error = 'The selected image could not be read: $error';
      });
      return;
    }
    if (!mounted || operation != _operationId) return;
    if (bytes.isEmpty) {
      setState(() {
        _busy = false;
        _status = null;
        _error = 'The selected image is empty. Choose another image.';
      });
      return;
    }

    String? code;
    String? barcodeError;
    final path = picked.path;
    if (path != null && path.isNotEmpty) {
      setState(() => _status = 'Decoding barcode or QR code...');
      final analyzer = MobileScannerController(autoStart: false);
      try {
        final capture = await analyzer.analyzeImage(path);
        code = _barcodeValue(capture);
      } on UnsupportedError catch (error) {
        barcodeError = error.message ?? 'Barcode image analysis is unsupported.';
      } catch (error) {
        barcodeError = 'Barcode decoding failed: $error';
      } finally {
        try {
          await analyzer.dispose();
        } catch (_) {}
      }
    } else {
      barcodeError = 'The image path is unavailable on this platform.';
    }
    if (!mounted || operation != _operationId) return;

    String? ocrText;
    String? ocrError;
    if (isOcrSupported) {
      setState(() => _status = 'Extracting printed text on-device...');
      try {
        ocrText = await _ocr.recognizeText(bytes);
      } catch (error) {
        ocrError = error is OcrException
            ? error.message
            : 'Text recognition could not read this image.';
      }
    } else {
      ocrError = 'On-device text recognition is unavailable in this build.';
    }
    if (!mounted || operation != _operationId) return;

    if (code == null && (ocrText == null || ocrText.trim().isEmpty)) {
      setState(() {
        _busy = false;
        _status = null;
        if (barcodeError != null && ocrError != null) {
          _error = 'No barcode was found in this image, and text recognition failed. $ocrError';
        } else if (barcodeError != null) {
          _error =
              '$barcodeError Try a clearer, closer photo of the barcode or printed label.';
        } else {
          _error = ocrError ??
              'No barcode or readable label text was found. Try a clearer photo in good light.';
        }
      });
      return;
    }

    var parsed = ocrText != null && ocrText.trim().isNotEmpty
        ? LabelParser.parse(ocrText)
        : const ParsedLabel();
    if (code != null) parsed = _withBarcode(parsed, code);
    setState(() {
      _busy = false;
      _status = null;
      _rawText = ocrText ?? '';
      _error = null;
      _capturedImageBytes = Uint8List.fromList(bytes);
      _result = parsed;
    });
  }

  void _resetCapture() {
    _operationId += 1;
    setState(() {
      _result = null;
      _rawText = '';
      _detectedBarcode = null;
      _error = null;
      _status = null;
      _busy = false;
      _capturedImageBytes = null;
    });
  }

  Future<void> _switchCamera() async {
    try {
      await _cameraController?.switchCamera();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Could not switch camera: $error');
    }
  }

  Widget _cameraError(BuildContext context, MobileScannerException error) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    final unsupported = error.errorCode == MobileScannerErrorCode.unsupported;
    final message = denied
        ? 'Camera permission was denied. Allow camera access in your system settings, or upload an image on a native build.'
        : unsupported
            ? 'Live camera scanning is not supported on this device. Upload a label image on a native build or enter the fields manually.'
            : 'The camera could not be started. ${error.errorDetails?.message ?? ''} Check that no other app is using it and try again.';
    return Container(
      color: const Color(0xFF0B1E38),
      padding: const EdgeInsets.all(18),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            denied ? Icons.no_photography_outlined : Icons.videocam_off_outlined,
            color: Colors.white70,
            size: 32,
          ),
          const SizedBox(width: 10, height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          if (!unsupported) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
              ),
              onPressed: () async {
                try {
                  await _cameraController?.start();
                } catch (_) {}
              },
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Try Again'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _busyView() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(
              strokeWidth: 3.1,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _status ?? 'Reading the label...',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Runs entirely on this device. No data leaves your computer or phone.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _cameraView() {
    final controller = _ensureCameraController();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 240,
            color: const Color(0xFF0B1E38),
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  key: _cameraBoundaryKey,
                  child: MobileScanner(
                    controller: controller,
                    fit: BoxFit.cover,
                    onDetect: _onDetect,
                    errorBuilder: _cameraError,
                    placeholderBuilder: (context) => const ColoredBox(
                      color: Color(0xFF0B1E38),
                      child: Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.7,
                            color: AppColors.goldBright,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Center(
                    child: FractionallySizedBox(
                      widthFactor: 0.72,
                      heightFactor: 0.55,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.92),
                            width: 2.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_detectedBarcode != null)
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.qr_code_2_rounded,
                            size: 15,
                            color: Color(0xFF55E39A),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Barcode detected: $_detectedBarcode',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () => unawaited(_captureCamera()),
              icon: const Icon(Icons.document_scanner_outlined, size: 18),
              label: Text(
                isOcrSupported ? 'Capture & Read Label' : 'Use Detected Barcode',
              ),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => unawaited(_switchCamera()),
              icon: const Icon(Icons.cameraswitch_outlined, size: 18),
              label: const Text('Switch Camera'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          isOcrSupported
              ? 'Point the camera at a barcode or QR code and keep a printed label sharp inside the frame. Tap "Capture & Read Label" to extract the barcode and text on-device.'
              : 'Live barcode scanning works in this build. Printed-label OCR is available in native desktop and mobile builds.',
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.muted,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _uploadView() {
    final enabled = !kIsWeb && !_busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          decoration: BoxDecoration(
            color: AppColors.surfaceTint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.image_search_rounded,
                  size: 27,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Upload a barcode or label image',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Choose a clear photo or scan of a product barcode, QR code or printed price label. Barcodes are decoded and label text is extracted entirely on this device.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.muted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: enabled ? () => unawaited(_pickUploadImage()) : null,
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('Choose Image'),
              ),
              if (kIsWeb) ...[
                const SizedBox(height: 12),
                const InlineMessage(
                  message:
                      'Image upload decoding and OCR are unavailable in the web preview. Use the camera barcode scan or fill in the fields manually.',
                  isError: false,
                ),
              ] else if (!isOcrSupported) ...[
                const SizedBox(height: 12),
                const InlineMessage(
                  message:
                      'Barcode images will be decoded, but printed-label OCR is unavailable in this build.',
                  isError: false,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Tips for a good scan: use good lighting, avoid glare on laminated labels, fill the frame with the label and keep the text upright.',
          style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.45),
        ),
      ],
    );
  }

  Widget _resultView(ParsedLabel label) {
    final rows = <({String label, String value})>[
      if (label.productName.isNotEmpty)
        (label: 'Product name', value: label.productName),
      if (label.alternateNames.isNotEmpty)
        (label: 'Other names', value: label.alternateNames.join(', ')),
      if (label.barcode.isNotEmpty) (label: 'Barcode', value: label.barcode),
      if (label.itemCode.isNotEmpty) (label: 'Item code', value: label.itemCode),
      if (label.partNumber.isNotEmpty)
        (label: 'Part / SKU', value: label.partNumber),
      if (label.weight.isNotEmpty) (label: 'Weight', value: label.weight),
      if (label.batchNo.isNotEmpty) (label: 'Batch / Lot', value: label.batchNo),
      if (label.expiryDate.isNotEmpty)
        (label: 'Expiry', value: label.expiryDate),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.successBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.task_alt_rounded,
                size: 20,
                color: AppColors.success,
              ),
            ),
            const SizedBox(width: 11),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Label details captured',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Review what was read, then apply it to the product form.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const PillBadge(
              label: 'On-device',
              tone: PillTone.purple,
              dense: true,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (rows.isEmpty)
          const InlineMessage(
            message:
                'A barcode or some text was read, but no product fields were recognized. You can go back and capture again or fill in the form manually.',
            isError: false,
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surfaceTint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 104,
                          child: Text(
                            rows[i].label,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            rows[i].value,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (_rawText.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceTint,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              shape: const Border(),
              collapsedShape: const Border(),
              iconColor: AppColors.navy,
              collapsedIconColor: AppColors.muted,
              title: const Text(
                'Extracted OCR text',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
              children: [
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 140),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      _rawText.trim(),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.text,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(
                LabelCaptureResult(
                  label: label,
                  imageBytes: _capturedImageBytes,
                ),
              ),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Use These Details'),
            ),
            OutlinedButton.icon(
              onPressed: _resetCapture,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Capture Again'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final result = _result;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 24,
        vertical: 18,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 660, maxHeight: maxHeight),
        child: Padding(
          padding: EdgeInsets.all(compact ? 16 : 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DialogHeader(
                icon: Icons.document_scanner_outlined,
                title: 'Scan Label / Capture Image',
                subtitle:
                    'Read a barcode and printed label text on this device. Extracted details are applied to the product form and marked as auto-filled.',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (result != null)
                        _resultView(result)
                      else ...[
                        _ModeToggle(mode: _mode, onSelect: _selectMode),
                        const SizedBox(height: 14),
                        if (_error != null) ...[
                          InlineMessage(message: _error!),
                          const SizedBox(height: 12),
                        ],
                        if (_busy)
                          _busyView()
                        else
                          switch (_mode) {
                            _CaptureMode.camera => _cameraView(),
                            _CaptureMode.upload => _uploadView(),
                          },
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onSelect});

  final _CaptureMode mode;
  final ValueChanged<_CaptureMode> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F4F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTab(
              icon: Icons.photo_camera_outlined,
              label: 'Camera',
              selected: mode == _CaptureMode.camera,
              onTap: () => onSelect(_CaptureMode.camera),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _ModeTab(
              icon: Icons.image_outlined,
              label: 'Upload Image',
              selected: mode == _CaptureMode.upload,
              onTap: () => onSelect(_CaptureMode.upload),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.navy : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 17,
                color: selected ? Colors.white : AppColors.navy,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
