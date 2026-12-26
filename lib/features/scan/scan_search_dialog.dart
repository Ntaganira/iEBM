import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/products/product_search.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../services/label_parser.dart';
import '../../services/ocr_service.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/ui.dart';
import '../items/item_dialog.dart';
import '../locations/location_common.dart';

enum ScanTarget { pos, inventory }

enum ScanInputMode { scannerGun, camera, upload }

class ScanSearchDialog extends StatefulWidget {
  const ScanSearchDialog({
    super.key,
    required this.target,
    this.initialCode,
    this.initialMode,
    this.initialLabel,
  });

  final ScanTarget target;
  final String? initialCode;
  final ScanInputMode? initialMode;
  final ParsedLabel? initialLabel;

  @override
  State<ScanSearchDialog> createState() => ScanSearchDialogState();
}

class ScanSearchDialogState extends State<ScanSearchDialog> {
  final TextEditingController _manualController = TextEditingController();
  final GlobalKey _cameraBoundaryKey = GlobalKey();
  final OcrService _ocr = createOcrService();

  MobileScannerController? _cameraController;
  ScanInputMode _mode = ScanInputMode.scannerGun;
  List<ProductMatch>? _results;
  String _resultsQuery = '';
  ParsedLabel? _reviewLabel;
  ParsedLabel? _pendingDraft;
  String _ocrText = '';
  String? _reviewNotice;
  String? _error;
  String? _statusMessage;
  bool _searching = false;
  bool _resolving = false;
  bool _registrationOpen = false;
  int _operationId = 0;
  Uint8List? _latestCameraImage;
  Uint8List? _draftImageBytes;
  String? _draftImageName;

  void _resetDraftImage() {
    _draftImageBytes = null;
    _draftImageName = null;
  }

  String? _capturedImageName(Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) return null;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'label-$stamp.png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'label-$stamp.jpg';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'label-$stamp.webp';
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode ?? ScanInputMode.scannerGun;
    final initialCode = widget.initialCode?.trim();
    if (initialCode != null && initialCode.isNotEmpty) {
      _manualController.text = initialCode;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) submitHardwareScan(initialCode);
      });
    } else if (widget.initialLabel != null) {
      _reviewLabel = widget.initialLabel;
      _pendingDraft = widget.initialLabel;
      _ocrText = '';
    }
    if (_mode == ScanInputMode.camera && _reviewLabel == null) {
      _ensureCameraController();
    }
  }

  @override
  void dispose() {
    _operationId += 1;
    _manualController.dispose();
    final controller = _cameraController;
    _cameraController = null;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }

  bool get canAcceptHardwareScan =>
      mounted && !_registrationOpen && !_searching && !_resolving;

  MobileScannerController _ensureCameraController() {
    return _cameraController ??= MobileScannerController(
      returnImage: true,
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
  }

  void _selectMode(ScanInputMode mode) {
    if (_mode == mode && _error == null) return;
    setState(() {
      _mode = mode;
      _error = null;
      if (mode == ScanInputMode.camera) {
        _ensureCameraController();
      }
    });
  }

  void submitHardwareScan(String code) {
    final trimmed = code.trim();
    if (trimmed.isEmpty || _searching || _resolving) return;
    _manualController.text = trimmed;
    setState(() {
      _mode = ScanInputMode.scannerGun;
      _reviewLabel = null;
      _pendingDraft = null;
      _ocrText = '';
      _reviewNotice = null;
      _results = null;
      _resultsQuery = '';
      _error = null;
      _resetDraftImage();
    });
    unawaited(
      _runQueries(
        [trimmed],
        directCode: true,
        displayQuery: trimmed,
        pending: _draftFromQuery(trimmed),
      ),
    );
  }

  Future<void> _submitManual() async {
    final query = _manualController.text.trim();
    if (query.isEmpty) {
      setState(() => _error = 'Enter or scan a barcode, SKU or product name.');
      return;
    }
    final direct = _looksLikeCode(query);
    final pending = direct ? _draftFromQuery(query) : ParsedLabel(productName: query);
    setState(() {
      _reviewLabel = null;
      _ocrText = '';
      _reviewNotice = null;
      _error = null;
      _resetDraftImage();
    });
    await _runQueries(
      [query],
      directCode: direct,
      displayQuery: query,
      pending: pending,
    );
  }

  Future<void> _runQueries(
    List<String> queries, {
    required bool directCode,
    required String displayQuery,
    ParsedLabel? pending,
  }) async {
    final cleanQueries = <String>[];
    final seen = <String>{};
    for (final query in queries) {
      final trimmed = query.trim();
      if (trimmed.isEmpty) continue;
      if (seen.add(trimmed.toLowerCase())) cleanQueries.add(trimmed);
    }
    if (cleanQueries.isEmpty) {
      setState(() {
        _searching = false;
        _results = null;
        _error = 'Nothing readable was found to search. Check the fields and try again.';
      });
      return;
    }
    final operation = ++_operationId;
    setState(() {
      _searching = true;
      _resolving = false;
      _statusMessage = 'Searching products...';
      _error = null;
      _results = null;
      _resultsQuery = displayQuery;
      _pendingDraft = pending;
    });
    final store = StoreScope.of(context);
    final merged = <String, ProductMatch>{};
    try {
      for (final query in cleanQueries) {
        final matches = await store.searchProducts(query, limit: 20);
        if (!mounted || operation != _operationId) return;
        for (final match in matches) {
          final key = match.item.itemCd.toLowerCase();
          final existing = merged[key];
          if (existing == null || match.score > existing.score) {
            merged[key] = match;
          }
        }
        if (matches.any((match) => match.score >= 1050)) break;
      }
      final ranked = merged.values.toList()
        ..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          if (byScore != 0) return byScore;
          return a.item.itemNm.toLowerCase().compareTo(b.item.itemNm.toLowerCase());
        });
      final results = ranked.length > 20 ? ranked.sublist(0, 20) : ranked;
      if (!mounted || operation != _operationId) return;
      if (directCode && results.length == 1 && results.first.score >= 1050) {
        _resolve(results.first.item);
        return;
      }
      setState(() {
        _searching = false;
        _statusMessage = null;
        _results = results;
      });
    } catch (error) {
      if (!mounted || operation != _operationId) return;
      setState(() {
        _searching = false;
        _statusMessage = null;
        _results = null;
        _error = 'Product search failed: $error';
      });
    }
  }

  void _resolve(Item item) {
    if (_resolving || !mounted) return;
    _resolving = true;
    if (_mode == ScanInputMode.camera) {
      unawaited(_cameraController?.stop());
    }
    Navigator.of(context).pop(item);
  }

  bool _looksLikeCode(String value) {
    final trimmed = value.trim();
    if (trimmed.length < 4 || trimmed.contains(RegExp(r'\s'))) return false;
    if (!RegExp(r'^[A-Za-z0-9._/\-]+$').hasMatch(trimmed)) return false;
    return RegExp(r'\d').hasMatch(trimmed);
  }

  ParsedLabel _draftFromQuery(String raw) {
    final query = raw.trim();
    if (query.isEmpty) return const ParsedLabel();
    if (RegExp(r'^\d{8,14}$').hasMatch(query)) {
      return ParsedLabel(barcode: query);
    }
    if (!query.contains(RegExp(r'\s'))) {
      return ParsedLabel(itemCode: query);
    }
    return ParsedLabel(productName: query);
  }

  String? _barcodeValue(BarcodeCapture? capture) {
    if (capture == null) return null;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) return raw;
    }
    return null;
  }

  void _onCameraDetect(BarcodeCapture capture) {
    if (!mounted || _searching || _resolving) return;
    if (_mode != ScanInputMode.camera || _reviewLabel != null || _results != null) {
      return;
    }
    final image = capture.image;
    if (image != null && image.isNotEmpty) _latestCameraImage = image;
    final code = _barcodeValue(capture);
    if (code == null) return;
    final imageName = _capturedImageName(image);
    _manualController.text = code;
    setState(() {
      _error = null;
      _reviewLabel = null;
      _ocrText = '';
      _reviewNotice = null;
      _draftImageBytes = imageName == null ? null : image;
      _draftImageName = imageName;
    });
    unawaited(
      _runQueries(
        [code],
        directCode: true,
        displayQuery: code,
        pending: _draftFromQuery(code),
      ),
    );
  }

  Widget _cameraError(BuildContext context, MobileScannerException error) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    final unsupported = error.errorCode == MobileScannerErrorCode.unsupported;
    final message = denied
        ? 'Camera permission was denied. Allow camera access in your system settings, or use the Scanner Gun / Upload Image tabs.'
        : unsupported
            ? 'Live camera scanning is not supported on this device. Use the Scanner Gun or Upload Image tabs.'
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
            size: 34,
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.4),
          ),
          if (!unsupported) ...[
            const SizedBox(height: 12),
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

  Future<Uint8List?> _grabCameraFrame() async {
    final boundary = _cameraBoundaryKey.currentContext?.findRenderObject();
    if (boundary is RenderRepaintBoundary && boundary.hasSize && !boundary.size.isEmpty) {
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

  Future<void> _readLabelFromCamera() async {
    if (!isOcrSupported) {
      setState(() {
        _error =
            'Label text recognition is not available in this build. Use Scanner Gun or a native desktop/mobile build for OCR.';
      });
      return;
    }
    if (_searching || _resolving) return;
    final operation = ++_operationId;
    setState(() {
      _searching = true;
      _statusMessage = 'Capturing the label...';
      _error = null;
      _results = null;
      _resetDraftImage();
    });
    final bytes = await _grabCameraFrame();
    if (!mounted || operation != _operationId) return;
    if (bytes == null || bytes.isEmpty) {
      setState(() {
        _searching = false;
        _statusMessage = null;
        _error =
            'No camera frame is available yet. Point the camera at the printed label, hold steady, then tap "Read Label Text" again.';
      });
      return;
    }
    setState(() => _statusMessage = 'Reading label text on-device...');
    try {
      final text = await _ocr.recognizeText(bytes);
      if (!mounted || operation != _operationId) return;
      final imageName = _capturedImageName(bytes);
      _showOcrReview(
        text,
        imageBytes: imageName == null ? null : bytes,
        imageName: imageName,
      );
    } catch (error) {
      if (!mounted || operation != _operationId) return;
      setState(() {
        _searching = false;
        _statusMessage = null;
        _error = error is OcrException
            ? error.message
            : 'Text recognition could not read this label. Keep the label flat and well lit, then try again.';
      });
    }
  }

  Future<void> _pickUploadImage() async {
    if (kIsWeb) {
      setState(() {
        _error =
            'Image upload decoding and OCR are not available in the web preview. Use the live camera or Scanner Gun tab instead.';
      });
      return;
    }
    if (_searching || _resolving) return;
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
      _searching = true;
      _statusMessage = 'Reading the image on-device...';
      _error = null;
      _results = null;
      _reviewLabel = null;
      _ocrText = '';
      _reviewNotice = null;
      _resetDraftImage();
    });
    Uint8List bytes;
    try {
      bytes = await picked.readAsBytes();
    } catch (error) {
      if (!mounted || operation != _operationId) return;
      setState(() {
        _searching = false;
        _statusMessage = null;
        _error = 'The selected image could not be read: $error';
      });
      return;
    }
    if (!mounted || operation != _operationId) return;
    if (bytes.isEmpty) {
      setState(() {
        _searching = false;
        _statusMessage = null;
        _error = 'The selected image is empty. Choose another image.';
      });
      return;
    }

    String? code;
    String? barcodeError;
    final path = picked.path;
    if (path != null && path.isNotEmpty) {
      setState(() => _statusMessage = 'Decoding barcode or QR code...');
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
      setState(() => _statusMessage = 'Extracting printed text on-device...');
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

    final imageName = _capturedImageName(bytes);
    if (code != null) {
      ParsedLabel pending = ocrText == null
          ? const ParsedLabel()
          : LabelParser.parse(ocrText);
      if (pending.barcode.isEmpty) pending = _withBarcode(pending, code);
      _manualController.text = code;
      setState(() {
        _searching = false;
        _statusMessage = null;
        _error = null;
        _ocrText = ocrText ?? '';
        _reviewLabel = null;
        _reviewNotice = null;
        _pendingDraft = pending;
        _draftImageBytes = imageName == null ? null : bytes;
        _draftImageName = imageName;
      });
      await _runQueries(
        [code],
        directCode: true,
        displayQuery: code,
        pending: pending,
      );
      return;
    }

    if (ocrText != null && ocrText.trim().isNotEmpty) {
      _showOcrReview(
        ocrText,
        fromUpload: true,
        imageBytes: imageName == null ? null : bytes,
        imageName: imageName,
      );
      return;
    }

    setState(() {
      _searching = false;
      _statusMessage = null;
      if (barcodeError != null && ocrError != null) {
        _error = 'No barcode was found in this image, and text recognition failed. '
            '$ocrError You can still use the Scanner Gun or enter the product details manually.';
      } else if (barcodeError != null) {
        _error = '$barcodeError Try a clearer, closer photo of the barcode or printed label.';
      } else {
        _error = ocrError ??
            'No barcode or readable label text was found. Try a clearer photo in good light.';
      }
    });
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

  void _showOcrReview(
    String rawText, {
    bool fromUpload = false,
    Uint8List? imageBytes,
    String? imageName,
  }) {
    final parsed = LabelParser.parse(rawText);
    setState(() {
      _searching = false;
      _statusMessage = null;
      _resolving = false;
      _error = null;
      _results = null;
      _resultsQuery = '';
      _ocrText = rawText;
      _reviewLabel = parsed;
      _pendingDraft = parsed;
      _draftImageBytes = imageBytes;
      _draftImageName = imageName;
      _reviewNotice = parsed.isEmpty
          ? 'Text was detected, but no product fields were recognized automatically. Check the extracted text, fill in the fields, then search or register the product.'
          : null;
      if (fromUpload) {
        _mode = ScanInputMode.upload;
      }
    });
  }

  Future<void> _searchReviewed(ParsedLabel label) async {
    if (label.searchQueries.isEmpty) {
      setState(() {
        _reviewLabel = label;
        _pendingDraft = label;
        _error = 'Enter at least one barcode, item code, part number or product name to search.';
      });
      return;
    }
    setState(() {
      _reviewLabel = label;
      _pendingDraft = label;
      _error = null;
    });
    await _runQueries(
      label.searchQueries,
      directCode: false,
      displayQuery: label.productName.isNotEmpty
          ? label.productName
          : label.barcode.isNotEmpty
              ? label.barcode
              : label.itemCode.isNotEmpty
                  ? label.itemCode
                  : label.partNumber,
      pending: label,
    );
  }

  Future<void> _registerReviewed(ParsedLabel label) async {
    setState(() {
      _reviewLabel = label;
      _pendingDraft = label;
      _error = null;
    });
    await _openRegistration(label: label);
  }

  Future<void> _openRegistration({ParsedLabel? label}) async {
    final pending = label ?? _pendingDraft;
    var resolvedLabel = pending ?? const ParsedLabel();
    if (resolvedLabel.isEmpty && _resultsQuery.trim().isNotEmpty) {
      resolvedLabel = _draftFromQuery(_resultsQuery);
    }
    final draft = Item(
      itemCd: resolvedLabel.itemCode,
      itemNm: resolvedLabel.productName,
      itemClsCd: '',
      bcd: resolvedLabel.barcode,
      partNo: resolvedLabel.partNumber,
      weight: resolvedLabel.weight,
      batchNo: resolvedLabel.batchNo,
      expiryDate: resolvedLabel.expiryDate,
      aliases: [...resolvedLabel.alternateNames],
      dftPrc: 0,
      useYn: true,
    );
    _registrationOpen = true;
    final saved = await showDialog<Item>(
      context: context,
      builder: (dialogContext) => ItemDialog(
        draft: draft,
        dialogTitle: 'Register New Product',
        dialogSubtitle:
            'Complete the item details from the scanned code or label. The item is saved to the local catalog and applied immediately.',
        initialImageBytes: _draftImageBytes,
        initialImageName: _draftImageName,
      ),
    );
    if (mounted) _registrationOpen = false;
    if (!mounted || saved == null) return;
    _resolve(saved);
  }

  void _backFromResults() {
    setState(() {
      _results = null;
      _resultsQuery = '';
      _error = null;
      if (_reviewLabel == null) {
        _pendingDraft = null;
        _resetDraftImage();
      }
    });
  }

  void _closeReview() {
    setState(() {
      _reviewLabel = null;
      _ocrText = '';
      _reviewNotice = null;
      _pendingDraft = null;
      _error = null;
      _results = null;
      _resultsQuery = '';
      _resetDraftImage();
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

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final browsing = !_searching && _results == null && _reviewLabel == null;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 24,
        vertical: 18,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 820, maxHeight: maxHeight),
        child: Padding(
          padding: EdgeInsets.all(compact ? 16 : 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DialogHeader(
                icon: Icons.qr_code_scanner_rounded,
                title: 'Scan & Search Product',
                subtitle: widget.target == ScanTarget.pos
                    ? 'Scan a barcode or label, or search the local catalog to add a product to the current sale.'
                    : 'Scan a barcode or label, or search the local catalog to open an inventory item.',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 14),
              if (browsing) ...[
                _ModeSwitcher(mode: _mode, onSelect: _selectMode),
                const SizedBox(height: 14),
              ],
              if (_searching)
                Flexible(child: _busyView())
              else if (_results != null)
                Flexible(child: _resultsView())
              else if (_reviewLabel != null)
                Flexible(
                  child: LabelReviewView(
                    label: _reviewLabel!,
                    rawText: _ocrText,
                    notice: _reviewNotice,
                    error: _error,
                    imageBytes: _draftImageBytes,
                    onSearch: _searchReviewed,
                    onRegister: _registerReviewed,
                    onBack: _closeReview,
                  ),
                )
              else
                Flexible(child: SingleChildScrollView(child: _browseView())),
            ],
          ),
        ),
      ),
    );
  }

  Widget _busyView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.manage_search_rounded,
                  size: 19,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _statusMessage ?? 'Working...',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const SkeletonProductList(itemCount: 3),
          const SizedBox(height: 14),
          const Text(
            'Runs entirely on this device. No data leaves your computer or phone.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _browseView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[
          InlineMessage(message: _error!),
          const SizedBox(height: 12),
        ],
        switch (_mode) {
          ScanInputMode.scannerGun => _scannerGunView(),
          ScanInputMode.camera => _cameraView(),
          ScanInputMode.upload => _uploadView(),
        },
      ],
    );
  }

  Widget _scannerGunView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceTint,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                  Icons.sensors_rounded,
                  size: 20,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scanner gun ready',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Point a USB or Bluetooth barcode scanner at a barcode or QR code and scan. Input is captured globally, even when no field is focused; normal typing is never treated as a scan.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: 'Barcode, SKU, item code or product name',
          child: AppInput(
            controller: _manualController,
            hint: 'Scan, type or paste here...',
            prefixIcon: Icons.qr_code_2_rounded,
            autofocus: _mode == ScanInputMode.scannerGun,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => unawaited(_submitManual()),
            suffix: IconButton(
              tooltip: 'Search',
              onPressed: () => unawaited(_submitManual()),
              icon: const Icon(Icons.arrow_forward_rounded, size: 19),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: () => unawaited(_submitManual()),
              icon: const Icon(Icons.search_rounded, size: 18),
              label: const Text('Search Product'),
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _manualController.clear();
                _error = null;
              }),
              icon: const Icon(Icons.clear_rounded, size: 17),
              label: const Text('Clear'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Matching covers barcodes, QR codes, item codes, part numbers, product names, batch numbers and OCR keywords. Existing products are found locally; unknown codes can be registered as new items.',
          style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.45),
        ),
      ],
    );
  }

  Widget _cameraView() {
    final controller = _ensureCameraController();
    final previewHeight = MediaQuery.sizeOf(context).width < 520 ? 210.0 : 270.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: previewHeight,
            color: const Color(0xFF0B1E38),
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  key: _cameraBoundaryKey,
                  child: MobileScanner(
                    controller: controller,
                    fit: BoxFit.cover,
                    onDetect: _onCameraDetect,
                    errorBuilder: _cameraError,
                    placeholderBuilder: (context) => const ColoredBox(
                      color: Color(0xFF0B1E38),
                      child: Center(
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.8,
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
                      widthFactor: 0.7,
                      heightFactor: 0.52,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.92),
                            width: 2.2,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 8, color: Color(0xFF55E39A)),
                        SizedBox(width: 6),
                        Text(
                          'Live camera',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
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
            OutlinedButton.icon(
              onPressed: () => unawaited(_switchCamera()),
              icon: const Icon(Icons.cameraswitch_outlined, size: 18),
              label: const Text('Switch Camera'),
            ),
            FilledButton.tonalIcon(
              onPressed: isOcrSupported
                  ? () => unawaited(_readLabelFromCamera())
                  : null,
              icon: const Icon(Icons.document_scanner_outlined, size: 18),
              label: const Text('Read Label Text'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          isOcrSupported
              ? 'Hold a barcode or QR code inside the frame to scan automatically. To read a printed label, keep the text sharp and inside the frame, then tap "Read Label Text". OCR runs on-device.'
              : 'Live barcode scanning works in the camera above. Printed-label OCR is available in native desktop and mobile builds.',
          style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.45),
        ),
      ],
    );
  }

  Widget _uploadView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
          decoration: BoxDecoration(
            color: AppColors.surfaceTint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.image_search_rounded,
                  size: 28,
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
                style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.45),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: kIsWeb ? null : () => unawaited(_pickUploadImage()),
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('Choose Image'),
              ),
              if (kIsWeb) ...[
                const SizedBox(height: 12),
                const InlineMessage(
                  message:
                      'Image upload decoding and OCR are unavailable in the web preview. Use the live camera or Scanner Gun instead.',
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
          'Tips for a good scan: use good lighting, avoid glare on laminated labels, fill the frame with the label and keep the text upright. If the label is curved, flatten it as much as possible.',
          style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.45),
        ),
      ],
    );
  }

  Widget _resultsView() {
    final results = _results ?? const <ProductMatch>[];
    final actionLabel =
        widget.target == ScanTarget.pos ? 'Add to Cart' : 'Open Item';
    final actionIcon = widget.target == ScanTarget.pos
        ? Icons.add_shopping_cart_rounded
        : Icons.open_in_new_rounded;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: _backFromResults,
                icon: const Icon(Icons.arrow_back_rounded, size: 17),
                label: Text(
                  _reviewLabel != null ? 'Back to OCR Review' : 'Back to Scan',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              const Spacer(),
              if (results.isNotEmpty)
                PillBadge(
                  label:
                      '${results.length} match${results.length == 1 ? '' : 'es'}',
                  tone: PillTone.info,
                  dense: true,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Results for "$_resultsQuery"',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 12),
          if (results.isEmpty)
            _noResultsView()
          else
            for (var index = 0; index < results.length; index++) ...[
              if (index > 0) const SizedBox(height: 10),
              _resultTile(results[index], actionLabel, actionIcon),
            ],
        ],
      ),
    );
  }

  Widget _noResultsView() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: AppColors.surfaceTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.warningBg,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.search_off_rounded,
              size: 28,
              color: AppColors.warning,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Product not found',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'No product in the local catalog matches "$_resultsQuery". Register new item?',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.muted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: () => unawaited(_openRegistration()),
                icon: const Icon(Icons.add_box_outlined, size: 18),
                label: const Text('Register New Item'),
              ),
              OutlinedButton.icon(
                onPressed: _backFromResults,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('Try Another Search'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _resultTile(ProductMatch match, String actionLabel, IconData actionIcon) {
    final item = match.item;
    final store = StoreScope.of(context);
    final image = store.primaryImageFor(item.itemCd);
    final imageBytes = image == null
        ? null
        : (image.thumbnailBytes.isNotEmpty
            ? image.thumbnailBytes
            : image.imageBytes);
    final allocations = store.allocationsFor(item.itemCd);
    final meta = <String>['Code ${item.itemCd}'];
    if (item.bcd.isNotEmpty) meta.add('Barcode ${item.bcd}');
    if (item.partNo.isNotEmpty) meta.add('Part ${item.partNo}');
    if (item.batchNo.isNotEmpty) meta.add('Batch ${item.batchNo}');
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _resolve(item),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F7FA),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: imageBytes != null && imageBytes.isNotEmpty
                    ? Image.memory(
                        imageBytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.inventory_2_outlined,
                          size: 21,
                          color: AppColors.navy,
                        ),
                      )
                    : const Icon(
                        Icons.inventory_2_outlined,
                        size: 21,
                        color: AppColors.navy,
                      ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.itemNm.isEmpty ? 'Unnamed product' : item.itemNm,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      meta.join(' • '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          formatMoney(
                            item.dftPrc,
                            currencySymbol: store.defaultCurrency.symbol,
                            decimalDigits:
                                store.defaultCurrency.decimalPrecision,
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          'Stock ${formatQty(item.stock)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: item.stock > 0
                                ? AppColors.muted
                                : AppColors.danger,
                          ),
                        ),
                        PillBadge(
                          label: 'Matched: ${match.matchedField}',
                          tone: PillTone.info,
                          dense: true,
                        ),
                        if (item.stock <= 0)
                          const PillBadge(
                            label: 'Out of stock',
                            tone: PillTone.danger,
                            dense: true,
                          ),
                        for (final entry in allocations.take(2))
                          LocationTag(
                            label: store.locationPathLabel(entry.location.id),
                            color: parseLocationColor(
                              store.effectiveColorHex(entry.location.id),
                            ),
                            maxWidth: 150,
                          ),
                        if (allocations.length > 2)
                          Text(
                            '+${allocations.length - 2} more',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: () => _resolve(item),
                    icon: Icon(actionIcon, size: 16),
                    label: Text(actionLabel),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeSwitcher extends StatelessWidget {
  const _ModeSwitcher({required this.mode, required this.onSelect});

  final ScanInputMode mode;
  final ValueChanged<ScanInputMode> onSelect;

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
              icon: Icons.qr_code_scanner_rounded,
              label: 'Scanner Gun',
              selected: mode == ScanInputMode.scannerGun,
              onTap: () => onSelect(ScanInputMode.scannerGun),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _ModeTab(
              icon: Icons.photo_camera_outlined,
              label: 'Camera / Webcam',
              selected: mode == ScanInputMode.camera,
              onTap: () => onSelect(ScanInputMode.camera),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _ModeTab(
              icon: Icons.image_outlined,
              label: 'Upload Image',
              selected: mode == ScanInputMode.upload,
              onTap: () => onSelect(ScanInputMode.upload),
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
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? Colors.white : AppColors.navy,
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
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

class LabelReviewView extends StatefulWidget {
  const LabelReviewView({
    super.key,
    required this.label,
    required this.rawText,
    required this.onSearch,
    required this.onRegister,
    required this.onBack,
    this.notice,
    this.error,
    this.imageBytes,
  });

  final ParsedLabel label;
  final String rawText;
  final String? notice;
  final String? error;
  final Uint8List? imageBytes;
  final ValueChanged<ParsedLabel> onSearch;
  final ValueChanged<ParsedLabel> onRegister;
  final VoidCallback onBack;

  @override
  State<LabelReviewView> createState() => _LabelReviewViewState();
}

class _LabelReviewViewState extends State<LabelReviewView> {
  late final TextEditingController _name;
  late final TextEditingController _itemCode;
  late final TextEditingController _barcode;
  late final TextEditingController _partNo;
  late final TextEditingController _weight;
  late final TextEditingController _batch;
  late final TextEditingController _expiry;
  late final TextEditingController _aliases;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.label.productName);
    _itemCode = TextEditingController(text: widget.label.itemCode);
    _barcode = TextEditingController(text: widget.label.barcode);
    _partNo = TextEditingController(text: widget.label.partNumber);
    _weight = TextEditingController(text: widget.label.weight);
    _batch = TextEditingController(text: widget.label.batchNo);
    _expiry = TextEditingController(text: widget.label.expiryDate);
    _aliases = TextEditingController(
      text: widget.label.alternateNames.join(', '),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _itemCode.dispose();
    _barcode.dispose();
    _partNo.dispose();
    _weight.dispose();
    _batch.dispose();
    _expiry.dispose();
    _aliases.dispose();
    super.dispose();
  }

  ParsedLabel _current() {
    return ParsedLabel(
      productName: _name.text.trim(),
      itemCode: _itemCode.text.trim(),
      barcode: _barcode.text.trim(),
      partNumber: _partNo.text.trim(),
      weight: _weight.text.trim(),
      batchNo: _batch.text.trim(),
      expiryDate: _expiry.text.trim(),
      alternateNames: _aliases.text
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toList(),
      keywords: widget.label.keywords,
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 560;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 17),
                label: const Text(
                  'Back to Scan',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
              const Spacer(),
              const PillBadge(
                label: 'On-device OCR',
                tone: PillTone.purple,
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Review extracted label',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Check and correct the fields below before searching or registering the product.',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.4),
          ),
          if (widget.notice != null) ...[
            const SizedBox(height: 10),
            InlineMessage(message: widget.notice!, isError: false),
          ],
          if (widget.error != null) ...[
            const SizedBox(height: 10),
            InlineMessage(message: widget.error!),
          ],
          if (widget.imageBytes != null && widget.imageBytes!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.surfaceTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      widget.imageBytes!,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 64,
                        height: 64,
                        color: const Color(0xFFF5F7FA),
                        child: const Icon(
                          Icons.image_outlined,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Captured label image',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'This photo will be attached to the product gallery when you register the item.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          FormRow(
            flex: const [2, 1],
            children: [
              LabeledField(
                label: 'Product Name',
                child: AppInput(controller: _name, hint: 'e.g. Drinking Water 1L'),
              ),
              LabeledField(
                label: 'Item Code',
                child: AppInput(controller: _itemCode, hint: 'e.g. RW1010111000001'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LabeledField(
            label: 'Other Names / Aliases',
            child: AppInput(
              controller: _aliases,
              hint: 'Separate multiple names with commas',
              prefixIcon: Icons.alternate_email_rounded,
            ),
          ),
          const SizedBox(height: 12),
          FormRow(
            children: [
              LabeledField(
                label: 'Barcode / QR Code',
                child: AppInput(controller: _barcode, hint: 'e.g. 5901234123457'),
              ),
              LabeledField(
                label: 'Part Number / SKU',
                child: AppInput(controller: _partNo, hint: 'e.g. PN-10245'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FormRow(
            flex: const [1, 1, 1],
            children: [
              LabeledField(
                label: 'Weight / Volume',
                child: AppInput(controller: _weight, hint: 'e.g. 500 g'),
              ),
              LabeledField(
                label: 'Batch / Lot No.',
                child: AppInput(controller: _batch, hint: 'e.g. LOT-24018'),
              ),
              LabeledField(
                label: 'Expiry Date',
                child: AppInput(controller: _expiry, hint: 'e.g. 12/2027'),
              ),
            ],
          ),
          if (widget.rawText.trim().isNotEmpty) ...[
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
                initiallyExpanded: widget.label.isEmpty,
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
                    constraints: const BoxConstraints(maxHeight: 150),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        widget.rawText.trim(),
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
          if (compact)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: () => widget.onSearch(_current()),
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('Search Products'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => widget.onRegister(_current()),
                  icon: const Icon(Icons.add_box_outlined, size: 18),
                  label: const Text('Register New Item'),
                ),
              ],
            )
          else
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () => widget.onRegister(_current()),
                  icon: const Icon(Icons.add_box_outlined, size: 18),
                  label: const Text('Register New Item'),
                ),
                FilledButton.icon(
                  onPressed: () => widget.onSearch(_current()),
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('Search Products'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
