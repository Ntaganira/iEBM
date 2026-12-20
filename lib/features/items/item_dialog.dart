import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../services/label_parser.dart';
import '../../shared/widgets/ui.dart';
import '../scan/label_capture_dialog.dart';

const _qtyUnits = ['U', 'KGM', 'LTR', 'MTR', 'PCS', 'BX'];
const _pkgUnits = ['PK', 'NT', 'BX', 'CTN', 'BG'];
const _taxTypes = ['A', 'B', 'C', 'D'];

const _qtyUnitLabels = <String, String>{
  'U': 'Unit (U)',
  'KGM': 'Kilogram (KGM)',
  'LTR': 'Litre (LTR)',
  'MTR': 'Metre (MTR)',
  'PCS': 'Pieces (PCS)',
  'BX': 'Box (BX)',
};

const _pkgUnitLabels = <String, String>{
  'PK': 'Pack (PK)',
  'NT': 'Net (NT)',
  'BX': 'Box (BX)',
  'CTN': 'Carton (CTN)',
  'BG': 'Bag (BG)',
};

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
    '${entry.code} · ${entry.description}';

String _qtyUnitLabel(String code) => _qtyUnitLabels[code] ?? code;

String _pkgUnitLabel(String code) => _pkgUnitLabels[code] ?? code;

class ItemDialog extends StatefulWidget {
  const ItemDialog({
    super.key,
    this.item,
    this.draft,
    this.dialogTitle,
    this.dialogSubtitle,
  });

  final Item? item;
  final Item? draft;
  final String? dialogTitle;
  final String? dialogSubtitle;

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
  late final TextEditingController _rrp;
  late final TextEditingController _stock;
  final List<TextEditingController> _aliases = [];

  late String _taxTyCd;
  late String _qtyUnitCd;
  late String _pkgUnitCd;
  late bool _useYn;
  ItemClassification? _selectedClass;
  final Set<String> _autofilled = {};
  bool _initialized = false;
  bool _applyingLabel = false;

  String? _error;
  String? _nameError;
  String? _classError;
  String? _priceError;
  String? _rrpError;
  String? _stockError;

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
    _useYn = item?.useYn ?? true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final store = StoreScope.of(context);
    if (!_isEditing) {
      _code.text = store.nextItemCode();
    }
    final source = widget.item ?? widget.draft;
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
    _rrp.dispose();
    _stock.dispose();
    for (final controller in _aliases) {
      controller
        ..removeListener(_onAliasChanged)
        ..dispose();
    }
    super.dispose();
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

  void _onRrpChanged() {
    if (_rrpError == null && _error == null) return;
    setState(() {
      _rrpError = null;
      _error = null;
    });
  }

  void _onStockChanged() {
    if (_stockError == null && _error == null) return;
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
    final label = await showDialog<ParsedLabel>(
      context: context,
      builder: (_) => const LabelCaptureDialog(),
    );
    if (!mounted || label == null || label.isEmpty) return;
    _applyLabel(label);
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
    final store = StoreScope.of(context);
    final name = _name.text.trim();
    final classification = _selectedClass;
    final prcRaw = _prc.text.trim();
    final prc = prcRaw.isEmpty ? null : _parse(prcRaw);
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
    final rrpError =
        rrp == null || rrp < 0 ? 'Enter a valid recommended retail price.' : null;
    final stockError =
        stock == null || stock < 0 ? 'Enter a valid stock quantity.' : null;
    final codeError = code.isEmpty ? 'Item code is required.' : null;
    final firstError = nameError ??
        classError ??
        priceError ??
        rrpError ??
        stockError ??
        codeError;
    if (firstError != null) {
      setState(() {
        _nameError = nameError;
        _classError = classError;
        _priceError = priceError;
        _rrpError = rrpError;
        _stockError = stockError;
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
      rrp: rrp!,
      stock: stock!,
      useYn: _useYn,
    );
    final error = existing == null
        ? store.addItem(item)
        : store.updateItem(existing.itemCd, item);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(item);
  }

  List<String> _options(List<String> base, String current) =>
      base.contains(current) ? base : [...base, current];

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
          FilledButton.tonalIcon(
            onPressed: _captureLabel,
            icon: const Icon(Icons.photo_camera_outlined, size: 18),
            label: const Text('Scan Label / Capture Image'),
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
    final qtyUnits = _options(_qtyUnits, _qtyUnitCd);
    final pkgUnits = _options(_pkgUnits, _pkgUnitCd);
    final taxTypes = _options(_taxTypes, _taxTyCd);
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
                      const _SectionLabel('Tax & Units'),
                      const SizedBox(height: 10),
                      FormRow(
                        spacing: 10,
                        children: [
                          LabeledField(
                            label: 'Tax Type',
                            child: AppDropdown<String>(
                              value: _taxTyCd,
                              items: dropdownOptions([
                                for (final type in taxTypes)
                                  (value: type, label: taxTypeLabel(type)),
                              ]),
                              onChanged: (value) =>
                                  setState(() => _taxTyCd = value ?? 'B'),
                            ),
                          ),
                          LabeledField(
                            label: 'Qty Unit',
                            child: AppDropdown<String>(
                              value: _qtyUnitCd,
                              items: dropdownOptions([
                                for (final unit in qtyUnits)
                                  (value: unit, label: _qtyUnitLabel(unit)),
                              ]),
                              onChanged: (value) =>
                                  setState(() => _qtyUnitCd = value ?? 'U'),
                            ),
                          ),
                          LabeledField(
                            label: 'Pkg Unit',
                            child: AppDropdown<String>(
                              value: _pkgUnitCd,
                              items: dropdownOptions([
                                for (final unit in pkgUnits)
                                  (value: unit, label: _pkgUnitLabel(unit)),
                              ]),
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
                            label: 'Default Price (RWF)',
                            isRequired: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppInput(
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
                            label: 'RRP (RWF)',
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
                    onPressed: _save,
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
