import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../services/image_optimizer.dart';
import '../../services/label_parser.dart';
import '../../shared/widgets/ui.dart';
import '../locations/location_common.dart';
import '../locations/location_picker_dialog.dart';
import '../scan/label_capture_dialog.dart';
import 'product_image_editor.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _numberText(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toString();

String _classLabel(ItemClassification entry) =>
    '${entry.code} A� ${entry.description}';

class ItemDialog extends StatefulWidget {
  const ItemDialog({
    super.key,
    this.item,
    this.draft,
    this.dialogTitle,
    this.dialogSubtitle,
    this.initialImageBytes,
    this.initialImageName,
  });

  final Item? item;
  final Item? draft;
  final String? dialogTitle;
  final String? dialogSubtitle;
  final Uint8List? initialImageBytes;
  final String? initialImageName;

  @override
  State<ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<ItemDialog> {
  late final TextEditingController _code;
  late final TextEditingController _name;
  late final TextEditingController _class;
  final FocusNode _classFocus = FocusNode();
  late final TextEditingController _barcode;
  late final TextEditingController _partNo;
  late final TextEditingController _weight;
  late final TextEditingController _batchNo;
  late final TextEditingController _expiry;
  late final TextEditingController _prc;
  late final TextEditingController _minPrice;
  late final TextEditingController _maxPrice;
  late final TextEditingController _rrp;
  late final TextEditingController _stock;
  final List<TextEditingController> _aliases = [];
  final ImagePicker _imagePicker = ImagePicker();
  List<ProductImage> _images = [];
  List<_AllocationEntry> _allocations = [];
  bool _saveLabelPhoto = true;
  bool _photoBusy = false;

  late String _taxTyCd;
  late String _qtyUnitCd;
  late String _pkgUnitCd;
  late String _categoryId;
  late bool _useYn;
  ItemClassification? _selectedClass;
  final Set<String> _autofilled = {};
  bool _initialized = false;
  bool _applyingLabel = false;
  bool _initialImageScheduled = false;

  String? _error;
  String? _nameError;
  String? _classError;
  String? _priceError;
  String? _minPriceError;
  String? _maxPriceError;
  String? _rangeError;
  String? _rrpError;
  String? _stockError;
  String? _photoError;
  String? _allocationError;

  bool get _isEditing => widget.item != null;

  @override
  void initState() {
    super.initState();
    final item = widget.item ?? widget.draft;
    _code = TextEditingController(text: item?.itemCd ?? '');
    _name = TextEditingController(text: item?.itemNm ?? '');
    _class = TextEditingController(text: item?.itemClsCd ?? '');
    _barcode = TextEditingController(text: item?.bcd ?? '');
    _partNo = TextEditingController(text: item?.partNo ?? '');
    _weight = TextEditingController(text: item?.weight ?? '');
    _batchNo = TextEditingController(text: item?.batchNo ?? '');
    _expiry = TextEditingController(text: item?.expiryDate ?? '');
    _prc = TextEditingController(
      text: item == null ? '0' : _numberText(item.dftPrc),
    );
    _minPrice = TextEditingController(
      text: item?.minPrice == null ? '' : _numberText(item!.minPrice!),
    );
    _maxPrice = TextEditingController(
      text: item?.maxPrice == null ? '' : _numberText(item!.maxPrice!),
    );
    _rrp = TextEditingController(
      text: item == null ? '0' : _numberText(item.rrp),
    );
    _stock = TextEditingController(
      text: item == null ? '0' : _numberText(item.stock),
    );
    for (final alias in item?.aliases ?? const <String>[]) {
      final trimmed = alias.trim();
      if (trimmed.isEmpty) continue;
      _aliases.add(_createAliasController(trimmed));
    }
    _taxTyCd = item?.taxTyCd ?? 'B';
    _qtyUnitCd = item?.qtyUnitCd ?? 'U';
    _pkgUnitCd = item?.pkgUnitCd ?? 'PK';
    _categoryId = item?.categoryId ?? '';
    _useYn = item?.useYn ?? true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final store = StoreScope.of(context);
    if (!_isEditing && _code.text.trim().isEmpty) {
      _code.text = store.nextItemCode();
    }
    final source = widget.item ?? widget.draft;
    if (source == null) {
      final taxes = store.activeTaxCategories;
      if (taxes.isNotEmpty &&
          _taxTyCd == 'B' &&
          !taxes.any((tax) => tax.taxCode == 'B')) {
        _taxTyCd = taxes.first.taxCode;
      }
      final units = store.activeUnits;
      if (units.isNotEmpty) {
        final qtyPreferred = units.any((unit) => unit.symbol == 'U');
        _qtyUnitCd = qtyPreferred ? 'U' : units.first.symbol;
        final pkgPreferred = units.any((unit) => unit.symbol == 'PK');
        _pkgUnitCd = pkgPreferred
            ? 'PK'
            : units
                .firstWhere(
                  (unit) => unit.symbol != _qtyUnitCd,
                  orElse: () => units.first,
                )
                .symbol;
      }
    }
    final classCode = source?.itemClsCd.trim() ?? '';
    if (classCode.isNotEmpty) {
      final match = store.findItemClassificationByCode(classCode);
      if (match != null) {
        _selectedClass = match;
        _class.text = _classLabel(match);
      } else {
        _class.text = classCode;
      }
    }
    final editingItem = widget.item;
    if (editingItem != null) {
      _images = List<ProductImage>.of(store.imagesFor(editingItem.itemCd));
      _allocations = [
        for (final entry in store.allocationsFor(editingItem.itemCd))
          _AllocationEntry(
            locationId: entry.location.id,
            initialQuantity: _numberText(entry.quantity),
            onChanged: _onAllocationChanged,
          ),
      ];
    }
    final initialBytes = widget.initialImageBytes;
    if (!_initialImageScheduled &&
        initialBytes != null &&
        initialBytes.isNotEmpty) {
      _initialImageScheduled = true;
      final name = widget.initialImageName?.trim() ?? '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_importLabelPhoto(initialBytes, fileName: name));
      });
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _class.dispose();
    _classFocus.dispose();
    _barcode.dispose();
    _partNo.dispose();
    _weight.dispose();
    _batchNo.dispose();
    _expiry.dispose();
    _prc.dispose();
    _minPrice.dispose();
    _maxPrice.dispose();
    _rrp.dispose();
    _stock.dispose();
    for (final controller in _aliases) {
      controller
        ..removeListener(_onAliasChanged)
        ..dispose();
    }
    for (final allocation in _allocations) {
      allocation.dispose();
    }
    super.dispose();
  }

  void _onAllocationChanged() {
    if (!mounted) return;
    setState(() {
      _allocationError = null;
      _error = null;
    });
  }

  TextEditingController _createAliasController(String value) {
    final controller = TextEditingController(text: value);
    controller.addListener(_onAliasChanged);
    return controller;
  }

  void _onAliasChanged() {
    if (_applyingLabel) return;
    setState(() {
      _autofilled.remove('aliases');
      _error = null;
    });
  }

  void _addAlias([String value = '']) {
    setState(() {
      _aliases.add(_createAliasController(value));
      _error = null;
    });
  }

  void _removeAlias(int index) {
    if (index < 0 || index >= _aliases.length) return;
    final controller = _aliases.removeAt(index);
    controller
      ..removeListener(_onAliasChanged)
      ..dispose();
    setState(() {
      _autofilled.remove('aliases');
      _error = null;
    });
  }

  Widget? _badge(String key) =>
      _autofilled.contains(key) ? const _AutoFilledBadge() : null;

  void _onNameChanged(String value) {
    setState(() {
      _autofilled.remove('name');
      _nameError = null;
      _error = null;
    });
  }

  ValueChanged<String> _textHandler(String key) {
    return (_) {
      if (!_autofilled.contains(key) && _error == null) return;
      setState(() {
        _autofilled.remove(key);
        _error = null;
      });
    };
  }

  void _onPriceChanged() {
    if (_priceError == null && _error == null) return;
    setState(() {
      _priceError = null;
      _error = null;
    });
  }

  void _onPriceRangeChanged() {
    if (_minPriceError == null &&
        _maxPriceError == null &&
        _rangeError == null &&
        _error == null) {
      return;
    }
    setState(() {
      _minPriceError = null;
      _maxPriceError = null;
      _rangeError = null;
      _error = null;
    });
  }

  void _onRrpChanged() {
    if (_rrpError == null && _error == null) return;
    setState(() {
      _rrpError = null;
      _error = null;
    });
  }

  void _onStockChanged() {
    setState(() {
      _stockError = null;
      _error = null;
    });
  }

  void _onClassChanged(String value) {
    final selected = _selectedClass;
    final mismatch = selected != null && value.trim() != _classLabel(selected);
    if (!mismatch &&
        !_autofilled.contains('class') &&
        _classError == null &&
        _error == null) {
      return;
    }
    setState(() {
      if (mismatch) _selectedClass = null;
      _autofilled.remove('class');
      _classError = null;
      _error = null;
    });
  }

  void _applyClassification(ItemClassification entry) {
    setState(() {
      _selectedClass = entry;
      _class.text = _classLabel(entry);
      _autofilled.remove('class');
      _classError = null;
      _error = null;
    });
  }

  void _clearClassification() {
    setState(() {
      _selectedClass = null;
      _class.clear();
      _autofilled.remove('class');
      _classError = null;
      _error = null;
    });
  }

  double? _parse(String raw) =>
      double.tryParse(raw.trim().replaceAll(',', '.'));

  DateTime? _parseExpiry(String raw) {
    final text = raw.trim();
    final monthFirst = RegExp(r'^(\d{1,2})\s*[/\-.]\s*(\d{4})$').firstMatch(text);
    if (monthFirst != null) {
      final month = int.tryParse(monthFirst.group(1) ?? '');
      final year = int.tryParse(monthFirst.group(2) ?? '');
      if (month != null && month >= 1 && month <= 12 && year != null) {
        return DateTime(year, month);
      }
    }
    final yearFirst = RegExp(r'^(\d{4})\s*[/\-.]\s*(\d{1,2})$').firstMatch(text);
    if (yearFirst != null) {
      final year = int.tryParse(yearFirst.group(1) ?? '');
      final month = int.tryParse(yearFirst.group(2) ?? '');
      if (month != null && month >= 1 && month <= 12 && year != null) {
        return DateTime(year, month);
      }
    }
    return null;
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final initial = _parseExpiry(_expiry.text) ?? DateTime(now.year + 1, now.month);
    var year = initial.year;
    var month = initial.month;
    final firstYear = now.year - 2;
    final lastYear = now.year + 15;
    if (year < firstYear || year > lastYear) {
      year = initial.year < firstYear ? firstYear : lastYear;
    }
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'Select expiry month',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              content: SizedBox(
                width: 300,
                child: Row(
                  children: [
                    Expanded(
                      child: AppDropdown<int>(
                        value: month,
                        items: [
                          for (var m = 1; m <= 12; m++)
                            DropdownMenuItem<int>(
                              value: m,
                              child: Text(_monthNames[m - 1]),
                            ),
                        ],
                        onChanged: (value) => setDialogState(
                          () => month = value ?? month,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 104,
                      child: AppDropdown<int>(
                        value: year,
                        items: [
                          for (var y = firstYear; y <= lastYear; y++)
                            DropdownMenuItem<int>(
                              value: y,
                              child: Text('$y'),
                            ),
                        ],
                        onChanged: (value) => setDialogState(
                          () => year = value ?? year,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(
                    DateTime(year, month),
                  ),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      _expiry.text =
          '${picked.month.toString().padLeft(2, '0')}/${picked.year}';
      _autofilled.remove('expiry');
      _error = null;
    });
  }

  Future<void> _captureLabel() async {
    final result = await showDialog<LabelCaptureResult>(
      context: context,
      builder: (_) => const LabelCaptureDialog(),
    );
    if (!mounted || result == null) return;
    if (result.label.isNotEmpty) _applyLabel(result.label);
    final bytes = result.imageBytes;
    if (_saveLabelPhoto && bytes != null && bytes.isNotEmpty) {
      await _importLabelPhoto(bytes);
    }
  }

  Future<void> _importLabelPhoto(
    Uint8List bytes, {
    String fileName = '',
  }) async {
    setState(() {
      _photoBusy = true;
      _photoError = null;
    });
    final error = await _optimizeAndAppend(
      bytes: bytes,
      fileName: fileName.trim().isEmpty ? _labelPhotoName(bytes) : fileName,
    );
    if (!mounted) return;
    setState(() {
      _photoBusy = false;
      _photoError = error;
      if (error == null) _error = null;
    });
  }

  String _labelPhotoName(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'label-photo.png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'label-photo.jpg';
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
      return 'label-photo.webp';
    }
    return 'label-photo.png';
  }

  Future<String?> _optimizeAndAppend({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final validation = ImageOptimizer.validate(fileName, bytes);
    if (validation != null) return validation;
    try {
      final optimized = await ImageOptimizer.process(bytes, fileName: fileName);
      if (!mounted) return null;
      setState(() {
        _appendImages([
          _newProductImage(optimized, fileName),
        ]);
      });
      return null;
    } on ImageOptimizerException catch (error) {
      return error.message;
    } catch (_) {
      return 'The selected image could not be read. Choose a JPG, PNG or WebP photo.';
    }
  }

  ProductImage _newProductImage(
    OptimizedProductImage optimized,
    String fileName,
  ) {
    final cleaned = fileName.trim().isEmpty ? 'product-photo.png' : fileName.trim();
    return ProductImage(
      id: const Uuid().v4(),
      itemCd: _code.text.trim(),
      fileName: cleaned,
      mimeType: optimized.mimeType,
      thumbnailBytes: optimized.thumbnailBytes,
      imageBytes: optimized.imageBytes,
      width: optimized.width,
      height: optimized.height,
      isPrimary: false,
      sortOrder: 0,
    );
  }

  void _appendImages(Iterable<ProductImage> additions) {
    final list = additions.toList();
    if (list.isEmpty) return;
    var needsPrimary = !_images.any((image) => image.isPrimary);
    for (final image in list) {
      _images.add(image.copyWith(isPrimary: needsPrimary));
      needsPrimary = false;
    }
    _photoError = null;
  }

  Future<void> _pickUploadImages() async {
    if (_photoBusy) return;
    setState(() {
      _photoBusy = true;
      _photoError = null;
    });
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: 'Choose product photos',
        type: FileType.custom,
        allowedExtensions: ImageOptimizer.supportedExtensions,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _photoBusy = false;
        _photoError = 'The image picker could not be opened: $error';
      });
      return;
    }
    if (!mounted) return;
    if (files.isEmpty) {
      setState(() => _photoBusy = false);
      return;
    }
    final errors = <String>[];
    for (final file in files) {
      Uint8List bytes;
      try {
        bytes = await file.readAsBytes();
      } catch (_) {
        errors.add('${file.name}: The selected image could not be read.');
        continue;
      }
      if (!mounted) return;
      final error = await _optimizeAndAppend(
        bytes: bytes,
        fileName: file.name,
      );
      if (error != null) errors.add('${file.name}: $error');
    }
    if (!mounted) return;
    setState(() {
      _photoBusy = false;
      _photoError = errors.isEmpty ? null : errors.join('\n');
      if (errors.isEmpty) _error = null;
    });
  }

  Future<void> _takePhoto() async {
    if (_photoBusy) return;
    setState(() {
      _photoBusy = true;
      _photoError = null;
    });
    XFile? picked;
    try {
      picked = await _imagePicker.pickImage(source: ImageSource.camera);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _photoBusy = false;
        _photoError =
            'Camera capture is not available on this device. Upload a photo or use Scan Label / Capture Image.';
      });
      return;
    }
    if (!mounted) return;
    if (picked == null) {
      setState(() => _photoBusy = false);
      return;
    }
    Uint8List bytes;
    try {
      bytes = await picked.readAsBytes();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _photoBusy = false;
        _photoError = 'The captured photo could not be read. Try again.';
      });
      return;
    }
    if (!mounted) return;
    final name = picked.name.trim().isEmpty ? 'product-photo.jpg' : picked.name;
    final error = await _optimizeAndAppend(bytes: bytes, fileName: name);
    if (!mounted) return;
    setState(() {
      _photoBusy = false;
      _photoError = error;
      if (error == null) _error = null;
    });
  }

  String _editorFileName(ProductImage image) {
    final name = image.fileName.trim();
    if (name.isEmpty) return 'product-photo.png';
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    if (ImageOptimizer.supportedExtensions.contains(ext)) return name;
    return '$name.png';
  }

  Future<void> _editImage(int index) async {
    if (index < 0 || index >= _images.length || _photoBusy) return;
    final image = _images[index];
    final result = await showDialog<OptimizedProductImage>(
      context: context,
      builder: (_) => ProductImageEditorDialog(
        sourceBytes: image.imageBytes,
        fileName: _editorFileName(image),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _images[index] = image.copyWith(
        thumbnailBytes: result.thumbnailBytes,
        imageBytes: result.imageBytes,
        width: result.width,
        height: result.height,
        mimeType: result.mimeType,
      );
      _photoError = null;
      _error = null;
    });
  }

  Future<void> _removeImage(int index) async {
    if (index < 0 || index >= _images.length || _photoBusy) return;
    final ok = await confirmDialog(
      context,
      title: 'Remove product photo?',
      message: 'This photo will be removed from the item when you save.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!mounted || !ok || index >= _images.length) return;
    setState(() {
      final removed = _images.removeAt(index);
      if (removed.isPrimary && _images.isNotEmpty) {
        _images[0] = _images[0].copyWith(isPrimary: true);
      }
      _photoError = null;
      _error = null;
    });
  }

  void _moveImage(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _images.length) return;
    setState(() {
      final image = _images.removeAt(index);
      _images.insert(target, image);
    });
  }

  void _setPrimaryImage(int index) {
    if (index < 0 || index >= _images.length) return;
    setState(() {
      for (var i = 0; i < _images.length; i++) {
        _images[i] = _images[i].copyWith(isPrimary: i == index);
      }
    });
  }

  double _stockValue() {
    final raw = _stock.text.trim();
    if (raw.isEmpty) return 0;
    final value = _parse(raw);
    return value == null || value < 0 ? 0 : value;
  }

  double _allocationValue(_AllocationEntry entry) {
    final raw = entry.quantity.text.trim();
    if (raw.isEmpty) return 0;
    final value = _parse(raw);
    return value == null || value < 0 ? 0 : value;
  }

  double _allocatedTotal() {
    return _allocations.fold<double>(
      0,
      (sum, entry) => sum + _allocationValue(entry),
    );
  }

  Future<void> _assignLocation() async {
    final picked = await showDialog<StorageLocation>(
      context: context,
      builder: (_) => const LocationPickerDialog(),
    );
    if (!mounted || picked == null) return;
    if (_allocations.any((entry) => entry.locationId == picked.id)) {
      setState(() {
        _allocationError =
            '${picked.name} is already assigned. Change its quantity instead.';
      });
      return;
    }
    final remaining = _stockValue() - _allocatedTotal();
    setState(() {
      _allocations.add(
        _AllocationEntry(
          locationId: picked.id,
          initialQuantity: _numberText(remaining > 0 ? remaining : 0),
          onChanged: _onAllocationChanged,
        ),
      );
      _allocationError = null;
      _error = null;
    });
  }

  void _removeAllocation(int index) {
    if (index < 0 || index >= _allocations.length) return;
    final entry = _allocations.removeAt(index);
    entry.dispose();
    setState(() {
      _allocationError = null;
      _error = null;
    });
  }

  void _applyLabel(ParsedLabel label) {
    final store = StoreScope.of(context);
    _applyingLabel = true;
    final filled = <String>{};
    void applyText(TextEditingController controller, String value, String key) {
      final text = value.trim();
      if (text.isEmpty) return;
      controller.text = text;
      filled.add(key);
    }

    applyText(_name, label.productName, 'name');
    applyText(_barcode, label.barcode, 'barcode');
    applyText(_partNo, label.partNumber, 'partNo');
    applyText(_weight, label.weight, 'weight');
    applyText(_batchNo, label.batchNo, 'batchNo');
    applyText(_expiry, label.expiryDate, 'expiry');

    if (label.alternateNames.isNotEmpty) {
      final merged = <String>[];
      final seen = <String>{};
      final nameKey = _name.text.trim().toLowerCase();
      final sources = [
        ..._aliases.map((controller) => controller.text),
        ...label.alternateNames,
      ];
      for (final raw in sources) {
        final value = raw.trim();
        if (value.isEmpty) continue;
        final key = value.toLowerCase();
        if (key == nameKey || !seen.add(key)) continue;
        merged.add(value);
      }
      for (final controller in _aliases) {
        controller
          ..removeListener(_onAliasChanged)
          ..dispose();
      }
      _aliases.clear();
      for (final value in merged) {
        _aliases.add(_createAliasController(value));
      }
      if (merged.isNotEmpty) filled.add('aliases');
    }

    if (_selectedClass == null) {
      final suggestion = store.suggestItemClassification(
        '${_name.text} ${_aliases.map((c) => c.text).join(' ')}',
      );
      if (suggestion != null) {
        _selectedClass = suggestion;
        _class.text = _classLabel(suggestion);
        filled.add('class');
      }
    }

    _applyingLabel = false;
    setState(() {
      _autofilled.addAll(filled);
      _nameError = null;
      _classError = null;
      _error = null;
    });
  }

  void _save() {
    if (_photoBusy) {
      setState(() {
        _photoError = 'Wait for the photos to finish processing before saving.';
      });
      return;
    }
    final store = StoreScope.of(context);
    final name = _name.text.trim();
    final classification = _selectedClass;
    final prcRaw = _prc.text.trim();
    final prc = prcRaw.isEmpty ? null : _parse(prcRaw);
    final minRaw = _minPrice.text.trim();
    final minPrice = minRaw.isEmpty ? null : _parse(minRaw);
    final maxRaw = _maxPrice.text.trim();
    final maxPrice = maxRaw.isEmpty ? null : _parse(maxRaw);
    final rrpRaw = _rrp.text.trim();
    final rrp = rrpRaw.isEmpty ? 0.0 : _parse(rrpRaw);
    final stockRaw = _stock.text.trim();
    final stock = stockRaw.isEmpty ? 0.0 : _parse(stockRaw);
    final code = _isEditing
        ? _code.text.trim()
        : (_code.text.trim().isEmpty ? store.nextItemCode() : _code.text.trim());

    final nameError = name.isEmpty ? 'Product name is required.' : null;
    final classError =
        classification == null ? 'Select a valid item class from the catalog.' : null;
    final priceError =
        prc == null || prc < 0 ? 'Enter a valid default price (0 or more).' : null;
    final minPriceError = minRaw.isNotEmpty && (minPrice == null || minPrice < 0)
        ? 'Enter a valid minimum price (0 or more).'
        : null;
    final maxPriceError = maxRaw.isNotEmpty && (maxPrice == null || maxPrice < 0)
        ? 'Enter a valid maximum price (0 or more).'
        : null;
    final rangeError = minPriceError == null && maxPriceError == null
        ? Item.validatePriceRange(minPrice, maxPrice)
        : null;
    final rrpError =
        rrp == null || rrp < 0 ? 'Enter a valid recommended retail price.' : null;
    final stockError =
        stock == null || stock < 0 ? 'Enter a valid stock quantity.' : null;
    final codeError = code.isEmpty ? 'Item code is required.' : null;

    String? allocationError;
    final allocations = <ProductLocation>[];
    for (final entry in _allocations) {
      final raw = entry.quantity.text.trim();
      final quantity = raw.isEmpty ? 0.0 : _parse(raw);
      if (quantity == null || quantity < 0) {
        allocationError = 'Enter a valid location quantity (0 or more).';
        break;
      }
      if (quantity == 0) continue;
      if (store.locationById(entry.locationId) == null) {
        allocationError = 'Select a valid storage location.';
        break;
      }
      allocations.add(
        ProductLocation(
          itemCd: code,
          locationId: entry.locationId,
          quantity: quantity,
        ),
      );
    }
    final allocatedTotal =
        allocations.fold<double>(0, (sum, entry) => sum + entry.quantity);
    final stockValue = stock == null || stock < 0 ? 0.0 : stock;
    final effectiveStock =
        allocatedTotal > stockValue ? allocatedTotal : stockValue;

    final firstError = nameError ??
        classError ??
        priceError ??
        minPriceError ??
        maxPriceError ??
        rangeError ??
        rrpError ??
        stockError ??
        allocationError ??
        codeError;
    if (firstError != null) {
      setState(() {
        _nameError = nameError;
        _classError = classError;
        _priceError = priceError;
        _minPriceError = minPriceError;
        _maxPriceError = maxPriceError;
        _rangeError = rangeError;
        _rrpError = rrpError;
        _stockError = stockError;
        _allocationError = allocationError;
        _error = firstError;
      });
      return;
    }

    final existing = widget.item;
    final item = Item(
      itemCd: code,
      itemNm: name,
      itemClsCd: classification!.code,
      itemTyCd: existing?.itemTyCd ?? widget.draft?.itemTyCd ?? '1',
      categoryId: _categoryId,
      pkgUnitCd: _pkgUnitCd,
      qtyUnitCd: _qtyUnitCd,
      taxTyCd: _taxTyCd,
      ttCatCd: existing?.ttCatCd ?? widget.draft?.ttCatCd ?? '',
      bcd: _barcode.text.trim(),
      partNo: _partNo.text.trim(),
      weight: _weight.text.trim(),
      batchNo: _batchNo.text.trim(),
      expiryDate: _expiry.text.trim(),
      aliases: _aliases
          .map((controller) => controller.text.trim())
          .where((value) => value.isNotEmpty)
          .toList(),
      dftPrc: prc!,
      minPrice: minPrice,
      maxPrice: maxPrice,
      rrp: rrp!,
      stock: effectiveStock,
      useYn: _useYn,
    );
    final error = existing == null
        ? store.addItem(item)
        : store.updateItem(existing.itemCd, item);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final detailError = store.saveProductDetails(
      code,
      images: _images,
      allocations: allocations,
    );
    if (detailError != null) {
      setState(() => _error = detailError);
      return;
    }
    Navigator.of(context).pop(item);
  }

  Widget _ocrPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.infoBg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.navy.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.document_scanner_outlined,
                  size: 21,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scan Label / Capture Image',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Use the camera or upload a clear photo of the product label. The barcode and printed details are read on-device and filled into the form below with an Auto-filled marker.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                onPressed: _photoBusy ? null : _captureLabel,
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: const Text('Scan Label / Capture Image'),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: _saveLabelPhoto,
                    onChanged: (value) => setState(
                      () => _saveLabelPhoto = value ?? true,
                    ),
                    activeColor: AppColors.navy,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: 2),
                  const Flexible(
                    child: Text(
                      'Also save scanned label as product photo',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _photoGallery() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_images.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            decoration: BoxDecoration(
              color: AppColors.surfaceTint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 22,
                  color: AppColors.muted,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No product photos yet. Add photos from your device or take one with the camera.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          SizedBox(
            height: 166,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) => _photoTile(index),
            ),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonalIcon(
              onPressed: _photoBusy ? null : _pickUploadImages,
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(_photoBusy ? 'Processing...' : 'Upload Photos'),
            ),
            OutlinedButton.icon(
              onPressed: _photoBusy ? null : _takePhoto,
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: const Text('Take Photo'),
            ),
            if (_photoBusy)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.navy,
                ),
              ),
          ],
        ),
        if (_photoError != null) _FieldError(_photoError!),
        const SizedBox(height: 5),
        const Text(
          'JPG, PNG or WebP, up to 5 MB each. Photos are stored offline at 800px with a 200px thumbnail.',
          style: TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.35),
        ),
      ],
    );
  }

  Widget _photoTile(int index) {
    final image = _images[index];
    final bytes = image.thumbnailBytes.isNotEmpty
        ? image.thumbnailBytes
        : image.imageBytes;
    return Container(
      width: 150,
      decoration: BoxDecoration(
        color: AppColors.surfaceTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: image.isPrimary ? AppColors.gold : AppColors.border,
          width: image.isPrimary ? 1.6 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Stack(
            children: [
              SizedBox(
                width: double.infinity,
                height: 108,
                child: bytes.isEmpty
                    ? const ColoredBox(
                        color: Color(0xFFEEF2F8),
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: AppColors.muted,
                        ),
                      )
                    : Image.memory(
                        bytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: Color(0xFFEEF2F8),
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
              ),
              if (image.isPrimary)
                Positioned(
                  left: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Primary',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _photoAction(
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Move photo left',
                  onPressed: index == 0 || _photoBusy
                      ? null
                      : () => _moveImage(index, -1),
                ),
                _photoAction(
                  icon: image.isPrimary
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  tooltip: image.isPrimary
                      ? 'Primary product photo'
                      : 'Make primary photo',
                  color: image.isPrimary ? AppColors.gold : AppColors.muted,
                  onPressed: _photoBusy
                      ? null
                      : () => _setPrimaryImage(index),
                ),
                _photoAction(
                  icon: Icons.chevron_right_rounded,
                  tooltip: 'Move photo right',
                  onPressed: index == _images.length - 1 || _photoBusy
                      ? null
                      : () => _moveImage(index, 1),
                ),
                _photoAction(
                  icon: Icons.crop_rotate_rounded,
                  tooltip: 'Rotate or crop photo',
                  onPressed: _photoBusy ? null : () => _editImage(index),
                ),
                _photoAction(
                  icon: Icons.close_rounded,
                  tooltip: 'Remove photo',
                  color: AppColors.danger,
                  onPressed: _photoBusy ? null : () => _removeImage(index),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _photoAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    Color color = AppColors.navy,
  }) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            width: 26,
            height: 28,
            child: Icon(
              icon,
              size: 17,
              color: enabled ? color : AppColors.muted.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    );
  }

  Widget _allocationSection(AppStore store) {
    final allocated = _allocatedTotal();
    final stock = _stockValue();
    final exceeds = allocated > stock;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (store.storageLocations.isEmpty)
          const InlineMessage(
            message:
                'No storage locations exist yet. Add locations from the Storage Locations page before assigning stock.',
            isError: false,
          )
        else if (_allocations.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: AppColors.surfaceTint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: const Text(
              'Stock is not assigned to a storage location yet.',
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          )
        else
          Column(
            children: [
              for (var i = 0; i < _allocations.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _allocationRow(store, i),
              ],
            ],
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: store.storageLocations.isEmpty ? null : _assignLocation,
              icon: const Icon(Icons.add_location_alt_outlined, size: 18),
              label: const Text('Assign Location'),
            ),
            Text(
              'Assigned ${_numberText(allocated)} of ${_numberText(stock)} stock',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
        if (_allocationError != null) _FieldError(_allocationError!),
        if (exceeds)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: AppColors.warning,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Assigned quantity exceeds total stock. Saving will raise the item stock to match.',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.warning,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _allocationRow(AppStore store, int index) {
    final entry = _allocations[index];
    final location = store.locationById(entry.locationId);
    final color = parseLocationColor(store.effectiveColorHex(entry.locationId));
    final path = store.locationPathLabel(entry.locationId);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LocationTag(
                  label: location == null ? 'Unknown location' : path,
                  color: color,
                  maxWidth: 380,
                ),
                const SizedBox(height: 4),
                Text(
                  location == null
                      ? 'This location no longer exists.'
                      : '${location.levelType.label} · ${store.effectiveColorName(location.id)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 96,
            child: AppInput(
              controller: entry.quantity,
              hint: '0',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
          ),
          IconButton(
            tooltip: 'Remove location',
            onPressed: () => _removeAllocation(index),
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _classField(AppStore store, ItemClassification? suggestion) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LabeledField(
          label: 'Item Class',
          isRequired: true,
          badge: _badge('class'),
          child: RawAutocomplete<ItemClassification>(
            textEditingController: _class,
            focusNode: _classFocus,
            displayStringForOption: _classLabel,
            optionsBuilder: (value) {
              final query = value.text.trim();
              if (query.isEmpty) return store.itemClassifications.take(6);
              return store.searchItemClassifications(query, limit: 6);
            },
            onSelected: _applyClassification,
            fieldViewBuilder: (
              context,
              textController,
              focusNode,
              onFieldSubmitted,
            ) {
              return AppInput(
                controller: textController,
                focusNode: focusNode,
                hint: 'Search by class code or description',
                prefixIcon: Icons.sell_outlined,
                suffix: _selectedClass == null
                    ? null
                    : IconButton(
                        tooltip: 'Clear class',
                        onPressed: _clearClassification,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                onChanged: _onClassChanged,
                onSubmitted: (value) {
                  final match =
                      store.findItemClassificationByCode(value.trim());
                  if (match != null) {
                    _applyClassification(match);
                    return;
                  }
                  final query = value.trim();
                  if (query.isEmpty) return;
                  final results =
                      store.searchItemClassifications(query, limit: 1);
                  if (results.isNotEmpty) _applyClassification(results.first);
                },
              );
            },
            optionsViewBuilder: (context, onSelected, options) {
              final screenWidth = MediaQuery.sizeOf(context).width;
              final width = screenWidth < 640 ? screenWidth - 64 : 520.0;
              return Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 10,
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    width: width,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: ListView.separated(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        itemCount: options.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final option = options.elementAt(index);
                          return InkWell(
                            onTap: () => onSelected(option),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    option.code,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.navy,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      option.description,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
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
                          );
                        },
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (_classError != null) _FieldError(_classError!),
        if (_selectedClass != null)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Icon(
                  Icons.verified_outlined,
                  size: 15,
                  color: AppColors.success,
                ),
                SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Catalog classification selected',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.success,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (suggestion != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                const Text(
                  'Suggested class:',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                Text(
                  suggestion.label,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    minimumSize: const Size(0, 26),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () => _applyClassification(suggestion),
                  child: const Text('Use'),
                ),
              ],
            ),
          )
        else if (_class.text.trim().isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Pick a class from the catalog suggestions so the code is recognized by EBM.',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.muted,
                height: 1.35,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final isEditing = _isEditing;
    final compact = MediaQuery.sizeOf(context).width < 600;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final units = <({String value, String label})>[
      for (final unit in store.activeUnits)
        (
          value: unit.symbol,
          label: '${unit.name} (${unit.symbol})',
        ),
    ];
    for (final current in [_qtyUnitCd, _pkgUnitCd]) {
      if (units.any((entry) => entry.value == current)) continue;
      final existing = store.unitBySymbol(current);
      units.add((
        value: current,
        label: existing == null
            ? current
            : '${existing.name} (${existing.symbol})${existing.isActive ? '' : ' - inactive'}',
      ));
    }
    final taxTypes = <({String value, String label})>[
      for (final category in store.activeTaxCategories)
        (
          value: category.taxCode,
          label:
              '${category.taxCode} - ${category.name} (${_numberText(category.taxRate)}%)',
        ),
    ];
    if (!taxTypes.any((entry) => entry.value == _taxTyCd)) {
      final existing = store.taxCategoryByCode(_taxTyCd);
      taxTypes.add((
        value: _taxTyCd,
        label: existing == null
            ? taxTypeLabel(_taxTyCd)
            : '${existing.taxCode} - ${existing.name} (${_numberText(existing.taxRate)}%)${existing.isActive ? '' : ' - inactive'}',
      ));
    }
    final categories = <ProductCategory>[
      ...store.activeProductCategories,
    ];
    if (_categoryId.isNotEmpty &&
        !categories.any((category) => category.id == _categoryId)) {
      final existing = store.productCategoryById(_categoryId);
      if (existing != null) categories.add(existing);
    }
    final currency = store.defaultCurrency;
    final title =
        widget.dialogTitle ?? (isEditing ? 'Edit Item' : 'Register New Product');
    final subtitle = widget.dialogSubtitle ??
        (isEditing
            ? 'Item details are submitted to VSDC whenever the item is used on a receipt.'
            : 'Complete the item details from the scanned code or label. The item is saved to the local catalog and applied immediately.');
    final suggestion = _selectedClass == null
        ? store.suggestItemClassification(
            '${_name.text} ${_aliases.map((c) => c.text).join(' ')}',
          )
        : null;

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 24,
        vertical: 18,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 720, maxHeight: maxHeight),
        child: Padding(
          padding: EdgeInsets.all(compact ? 16 : 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: isEditing ? Icons.edit_outlined : Icons.add_box_outlined,
                title: title,
                subtitle: subtitle,
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ocrPanel(),
                      const SizedBox(height: 18),
                      const _SectionLabel('Product Photos'),
                      const SizedBox(height: 10),
                      _photoGallery(),
                      const SizedBox(height: 18),
                      const _SectionLabel('Identification'),
                      const SizedBox(height: 10),
                      FormRow(
                        flex: const [1, 2],
                        children: [
                          LabeledField(
                            label: 'Item Code',
                            isRequired: true,
                            badge: !isEditing
                                ? const PillBadge(
                                    label: 'Auto-generated',
                                    tone: PillTone.neutral,
                                    dense: true,
                                  )
                                : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppInput(
                                  controller: _code,
                                  readOnly: !isEditing,
                                  hint: 'Generated on save',
                                  prefixIcon: isEditing
                                      ? Icons.tag_rounded
                                      : Icons.lock_outline_rounded,
                                ),
                                if (!isEditing)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 5),
                                    child: Text(
                                      'Generated automatically and locked for EBM consistency.',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.muted,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          LabeledField(
                            label: 'Item Name',
                            isRequired: true,
                            badge: _badge('name'),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppInput(
                                  controller: _name,
                                  hint: 'e.g. Drinking Water 1L',
                                  onChanged: _onNameChanged,
                                ),
                                if (_nameError != null) _FieldError(_nameError!),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LabeledField(
                        label: 'Alternate Names',
                        badge: _badge('aliases'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < _aliases.length; i++) ...[
                              if (i > 0) const SizedBox(height: 8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: AppInput(
                                      controller: _aliases[i],
                                      hint: i == 0
                                          ? 'e.g. Eau, Amazi or a local name'
                                          : 'Another name',
                                      prefixIcon:
                                          Icons.alternate_email_rounded,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    tooltip: 'Remove alternate name',
                                    onPressed: () => _removeAlias(i),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (_aliases.isNotEmpty)
                              const SizedBox(height: 4),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => _addAlias(),
                              icon: const Icon(Icons.add_rounded, size: 17),
                              label: const Text(
                                'Add another name',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const _SectionLabel('Tracking'),
                      const SizedBox(height: 10),
                      FormRow(
                        children: [
                          LabeledField(
                            label: 'Barcode / QR Code',
                            badge: _badge('barcode'),
                            child: AppInput(
                              controller: _barcode,
                              hint: 'Scan or enter barcode',
                              prefixIcon: Icons.qr_code_2_rounded,
                              onChanged: _textHandler('barcode'),
                            ),
                          ),
                          LabeledField(
                            label: 'Part Number / SKU',
                            badge: _badge('partNo'),
                            child: AppInput(
                              controller: _partNo,
                              hint: 'e.g. PN-10245',
                              prefixIcon: Icons.tag_rounded,
                              onChanged: _textHandler('partNo'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const _SectionLabel('Physical & Batch'),
                      const SizedBox(height: 10),
                      FormRow(
                        flex: const [1, 1, 1],
                        children: [
                          LabeledField(
                            label: 'Weight / Volume',
                            badge: _badge('weight'),
                            child: AppInput(
                              controller: _weight,
                              hint: 'e.g. 500 g or 1 L',
                              prefixIcon: Icons.scale_outlined,
                              onChanged: _textHandler('weight'),
                            ),
                          ),
                          LabeledField(
                            label: 'Batch / Lot No.',
                            badge: _badge('batchNo'),
                            child: AppInput(
                              controller: _batchNo,
                              hint: 'e.g. LOT-24018',
                              prefixIcon: Icons.inventory_2_outlined,
                              onChanged: _textHandler('batchNo'),
                            ),
                          ),
                          LabeledField(
                            label: 'Expiry Date',
                            badge: _badge('expiry'),
                            child: AppInput(
                              controller: _expiry,
                              hint: 'MM/YYYY',
                              prefixIcon: Icons.event_outlined,
                              onChanged: _textHandler('expiry'),
                              suffix: IconButton(
                                tooltip: 'Pick expiry month',
                                onPressed: _pickExpiry,
                                icon: const Icon(
                                  Icons.calendar_month_outlined,
                                  size: 19,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const _SectionLabel('Classification'),
                      const SizedBox(height: 10),
                      _classField(store, suggestion),
                      const SizedBox(height: 12),
                      LabeledField(
                        label: 'POS Category',
                        child: AppDropdown<String>(
                          value: _categoryId,
                          items: dropdownOptions([
                            (value: '', label: 'Uncategorized'),
                            for (final category in categories)
                              (
                                value: category.id,
                                label: category.isActive
                                    ? category.name
                                    : '${category.name} (inactive)',
                              ),
                          ]),
                          onChanged: (value) =>
                              setState(() => _categoryId = value ?? ''),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const _SectionLabel('Tax & Units'),
                      const SizedBox(height: 10),
                      FormRow(
                        spacing: 10,
                        children: [
                          LabeledField(
                            label: 'Tax Type',
                            child: AppDropdown<String>(
                              value: _taxTyCd,
                              items: dropdownOptions(taxTypes),
                              onChanged: (value) =>
                                  setState(() => _taxTyCd = value ?? 'B'),
                            ),
                          ),
                          LabeledField(
                            label: 'Qty Unit',
                            child: AppDropdown<String>(
                              value: _qtyUnitCd,
                              items: dropdownOptions(units),
                              onChanged: (value) =>
                                  setState(() => _qtyUnitCd = value ?? 'U'),
                            ),
                          ),
                          LabeledField(
                            label: 'Pkg Unit',
                            child: AppDropdown<String>(
                              value: _pkgUnitCd,
                              items: dropdownOptions(units),
                              onChanged: (value) =>
                                  setState(() => _pkgUnitCd = value ?? 'PK'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const _SectionLabel('Pricing & Inventory'),
                      const SizedBox(height: 10),
                      FormRow(
                        spacing: 10,
                        children: [
                          LabeledField(
                            label: 'Default Price (${currency.symbol})',
                            isRequired: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppInput(
                                  key: const Key('item-default-price'),
                                  controller: _prc,
                                  hint: '0',
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged: (_) => _onPriceChanged(),
                                ),
                                if (_priceError != null)
                                  _FieldError(_priceError!),
                              ],
                            ),
                          ),
                          LabeledField(
                            label: 'RRP (${currency.symbol})',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppInput(
                                  controller: _rrp,
                                  hint: '0',
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged: (_) => _onRrpChanged(),
                                ),
                                if (_rrpError != null) _FieldError(_rrpError!),
                              ],
                            ),
                          ),
                          LabeledField(
                            label: 'Stock',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppInput(
                                  controller: _stock,
                                  hint: '0',
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged: (_) => _onStockChanged(),
                                ),
                                if (_stockError != null)
                                  _FieldError(_stockError!),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Optional price range for checkout negotiation. Leave both blank for a fixed price; set both to let cashiers adjust the unit price within the range.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FormRow(
                        spacing: 10,
                        children: [
                          LabeledField(
                            label: 'Min Price (${currency.symbol})',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppInput(
                                  key: const Key('item-min-price'),
                                  controller: _minPrice,
                                  hint: 'Optional',
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged: (_) => _onPriceRangeChanged(),
                                ),
                                if (_minPriceError != null)
                                  _FieldError(_minPriceError!),
                              ],
                            ),
                          ),
                          LabeledField(
                            label: 'Max Price (${currency.symbol})',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppInput(
                                  key: const Key('item-max-price'),
                                  controller: _maxPrice,
                                  hint: 'Optional',
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged: (_) => _onPriceRangeChanged(),
                                ),
                                if (_maxPriceError != null)
                                  _FieldError(_maxPriceError!),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (_rangeError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _rangeError!,
                            key: const Key('item-price-range-error'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                      const SizedBox(height: 18),
                      const _SectionLabel('Storage Locations'),
                      const SizedBox(height: 10),
                      _allocationSection(store),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceTint,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Active item (available for sale)',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.text,
                                ),
                              ),
                            ),
                            Switch(
                              value: _useYn,
                              onChanged: (value) =>
                                  setState(() => _useYn = value),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                InlineMessage(message: _error!),
              ],
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.start,
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: _photoBusy ? null : _save,
                    icon: Icon(
                      isEditing ? Icons.save_outlined : Icons.check_rounded,
                      size: 18,
                    ),
                    label: Text(isEditing ? 'Save Changes' : 'Create Item'),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.7,
        color: AppColors.muted,
      ),
    );
  }
}

class _AutoFilledBadge extends StatelessWidget {
  const _AutoFilledBadge();

  @override
  Widget build(BuildContext context) {
    return const PillBadge(
      label: 'Auto-filled',
      tone: PillTone.info,
      dense: true,
    );
  }
}

class _AllocationEntry {
  _AllocationEntry({
    required this.locationId,
    required String initialQuantity,
    required VoidCallback onChanged,
  }) : quantity = TextEditingController(text: initialQuantity) {
    quantity.addListener(onChanged);
  }

  final String locationId;
  final TextEditingController quantity;

  void dispose() {
    quantity.dispose();
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Text(
        message,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: AppColors.danger,
          height: 1.3,
        ),
      ),
    );
  }
}
