import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

const _qtyUnits = ['U', 'KGM', 'LTR', 'MTR', 'PCS'];
const _pkgUnits = ['NT', 'BX', 'PK'];
const _taxTypes = ['A', 'B', 'C', 'D'];

String _numberText(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toString();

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
  late final TextEditingController _cls;
  late final TextEditingController _barcode;
  late final TextEditingController _partNo;
  late final TextEditingController _weight;
  late final TextEditingController _batchNo;
  late final TextEditingController _expiry;
  late final TextEditingController _prc;
  late final TextEditingController _rrp;
  late final TextEditingController _stock;
  late String _taxTyCd;
  late String _qtyUnitCd;
  late String _pkgUnitCd;
  late bool _useYn;
  String? _error;

  bool get _isEditing => widget.item != null;

  @override
  void initState() {
    super.initState();
    final item = widget.item ?? widget.draft;
    _code = TextEditingController(text: item?.itemCd ?? '');
    _name = TextEditingController(text: item?.itemNm ?? '');
    _cls = TextEditingController(text: item?.itemClsCd ?? '');
    _barcode = TextEditingController(text: item?.bcd ?? '');
    _partNo = TextEditingController(text: item?.partNo ?? '');
    _weight = TextEditingController(text: item?.weight ?? '');
    _batchNo = TextEditingController(text: item?.batchNo ?? '');
    _expiry = TextEditingController(text: item?.expiryDate ?? '');
    _prc = TextEditingController(
      text: item == null ? '' : _numberText(item.dftPrc),
    );
    _rrp = TextEditingController(text: item == null ? '' : _numberText(item.rrp));
    _stock = TextEditingController(
      text: item == null ? '' : _numberText(item.stock),
    );
    _taxTyCd = item?.taxTyCd ?? 'B';
    _qtyUnitCd = item?.qtyUnitCd ?? 'U';
    _pkgUnitCd = item?.pkgUnitCd ?? 'NT';
    _useYn = item?.useYn ?? true;
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _cls.dispose();
    _barcode.dispose();
    _partNo.dispose();
    _weight.dispose();
    _batchNo.dispose();
    _expiry.dispose();
    _prc.dispose();
    _rrp.dispose();
    _stock.dispose();
    super.dispose();
  }

  List<String> _options(List<String> base, String current) =>
      base.contains(current) ? base : [...base, current];

  double? _parse(String raw) => double.tryParse(raw.trim().replaceAll(',', '.'));

  void _save() {
    final store = StoreScope.of(context);
    final prc = _parse(_prc.text);
    if (prc == null || prc < 0) {
      setState(() => _error = 'Enter a valid default price (0 or more).');
      return;
    }
    final rrp = _rrp.text.trim().isEmpty ? 0.0 : _parse(_rrp.text);
    if (rrp == null || rrp < 0) {
      setState(() => _error = 'Enter a valid recommended retail price.');
      return;
    }
    final stock = _stock.text.trim().isEmpty ? 0.0 : _parse(_stock.text);
    if (stock == null || stock < 0) {
      setState(() => _error = 'Enter a valid stock quantity.');
      return;
    }
    final existing = widget.item;
    final item = Item(
      itemCd: _code.text.trim(),
      itemNm: _name.text.trim(),
      itemClsCd: _cls.text.trim(),
      itemTyCd: existing?.itemTyCd ?? '1',
      pkgUnitCd: _pkgUnitCd,
      qtyUnitCd: _qtyUnitCd,
      taxTyCd: _taxTyCd,
      ttCatCd: existing?.ttCatCd ?? '',
      bcd: _barcode.text.trim(),
      partNo: _partNo.text.trim(),
      weight: _weight.text.trim(),
      batchNo: _batchNo.text.trim(),
      expiryDate: _expiry.text.trim(),
      dftPrc: prc,
      rrp: rrp,
      stock: stock,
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

  @override
  Widget build(BuildContext context) {
    final qtyUnits = _options(_qtyUnits, _qtyUnitCd);
    final pkgUnits = _options(_pkgUnits, _pkgUnitCd);
    final taxTypes = _options(_taxTypes, _taxTyCd);
    final title =
        widget.dialogTitle ?? (_isEditing ? 'Edit Item' : 'New Item');
    final subtitle = widget.dialogSubtitle ??
        'Item details are submitted to VSDC whenever the item is used on a receipt.';

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.category_outlined,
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
                      FormRow(
                        flex: const [1, 2],
                        children: [
                          LabeledField(
                            label: 'Item Code',
                            isRequired: true,
                            child: AppInput(
                              controller: _code,
                              hint: 'e.g. RW1010111000001',
                            ),
                          ),
                          LabeledField(
                            label: 'Item Name',
                            isRequired: true,
                            child: AppInput(
                              controller: _name,
                              hint: 'e.g. Drinking Water 1L',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FormRow(
                        children: [
                          LabeledField(
                            label: 'Barcode / QR Code',
                            child: AppInput(
                              controller: _barcode,
                              hint: 'Scan or enter barcode',
                              prefixIcon: Icons.qr_code_2_rounded,
                            ),
                          ),
                          LabeledField(
                            label: 'Part Number / SKU',
                            child: AppInput(
                              controller: _partNo,
                              hint: 'e.g. PN-10245',
                              prefixIcon: Icons.tag_rounded,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FormRow(
                        flex: const [1, 1, 1],
                        children: [
                          LabeledField(
                            label: 'Weight / Volume',
                            child: AppInput(
                              controller: _weight,
                              hint: 'e.g. 500 g or 1 L',
                              prefixIcon: Icons.scale_outlined,
                            ),
                          ),
                          LabeledField(
                            label: 'Batch / Lot No.',
                            child: AppInput(
                              controller: _batchNo,
                              hint: 'e.g. LOT-24018',
                              prefixIcon: Icons.inventory_2_outlined,
                            ),
                          ),
                          LabeledField(
                            label: 'Expiry Date',
                            child: AppInput(
                              controller: _expiry,
                              hint: 'e.g. 12/2027',
                              prefixIcon: Icons.event_outlined,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LabeledField(
                        label: 'Item Class Code',
                        child: AppInput(
                          controller: _cls,
                          hint: 'e.g. 5020230100',
                          prefixIcon: Icons.sell_outlined,
                        ),
                      ),
                      const SizedBox(height: 12),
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
                                  (value: unit, label: unit),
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
                                  (value: unit, label: unit),
                              ]),
                              onChanged: (value) =>
                                  setState(() => _pkgUnitCd = value ?? 'NT'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FormRow(
                        spacing: 10,
                        children: [
                          LabeledField(
                            label: 'Default Price (RWF)',
                            isRequired: true,
                            child: AppInput(
                              controller: _prc,
                              hint: '0',
                              keyboardType: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                            ),
                          ),
                          LabeledField(
                            label: 'RRP (RWF)',
                            child: AppInput(
                              controller: _rrp,
                              hint: '0',
                              keyboardType: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                            ),
                          ),
                          LabeledField(
                            label: 'Stock',
                            child: AppInput(
                              controller: _stock,
                              hint: '0',
                              keyboardType: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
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
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        InlineMessage(message: _error!),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(_isEditing ? 'Save Changes' : 'Create Item'),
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
