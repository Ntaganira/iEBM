import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

const _qtyUnits = ['U', 'KGM', 'LTR', 'MTR', 'PCS'];
const _pkgUnits = ['NT', 'BX', 'PK'];
const _taxTypes = ['A', 'B', 'C', 'D'];

String _numberText(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toString();

/// Item master: search, list, create, edit and delete EBM items.
class ItemsPage extends StatefulWidget {
  const ItemsPage({super.key});

  @override
  State<ItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends State<ItemsPage> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openItemDialog(Item? item) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ItemDialog(item: item),
    );
    if (!mounted || saved != true) return;
    showAppSnack(
      context,
      item == null ? 'Item added to the item master.' : 'Item ${item.itemCd} updated.',
    );
  }

  Future<void> _deleteItem(Item item) async {
    final store = StoreScope.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Delete item?',
      message:
          '${item.itemNm} (${item.itemCd}) will be removed from the item master. Existing invoices keep their recorded lines.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!mounted || !ok) return;
    store.deleteItem(item.itemCd);
    showAppSnack(context, 'Item ${item.itemCd} deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final needle = _searchController.text.trim().toLowerCase();
    final filtered = store.items.where((item) {
      if (needle.isEmpty) return true;
      return item.itemCd.toLowerCase().contains(needle) ||
          item.itemNm.toLowerCase().contains(needle) ||
          item.itemClsCd.toLowerCase().contains(needle);
    }).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Item Management',
            subtitle: 'Maintain the products and services sold on your EBM invoices',
            actions: [
              FilledButton.icon(
                onPressed: () => _openItemDialog(null),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Item'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: AppInput(
                    controller: _searchController,
                    hint: 'Search by item code, name or class',
                    prefixIcon: Icons.search_rounded,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                PillBadge(
                  label: '${filtered.length} of ${store.items.length} items',
                  tone: PillTone.neutral,
                  dense: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: filtered.isEmpty
                ? const EmptyState(
                    icon: Icons.category_outlined,
                    title: 'No items found',
                    message: 'Adjust the search or add a new item to the master.',
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: appDataTable(
                      numericColumns: const {5, 6, 7},
                      columns: const [
                        'Code',
                        'Item',
                        'Class',
                        'Tax Type',
                        'Units',
                        'Price',
                        'RRP',
                        'Stock',
                        'Status',
                        '',
                      ],
                      rows: [
                        for (final item in filtered)
                          DataRow(
                            key: ValueKey(item.itemCd),
                            cells: [
                              DataCell(
                                Text(
                                  item.itemCd,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              DataCell(
                                SizedBox(
                                  width: 200,
                                  child: Text(
                                    item.itemNm,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                              DataCell(Text(item.itemClsCd)),
                              DataCell(Text(taxTypeLabel(item.taxTyCd))),
                              DataCell(Text('${item.qtyUnitCd} / ${item.pkgUnitCd}')),
                              DataCell(Text(formatMoney(item.dftPrc))),
                              DataCell(
                                Text(
                                  item.rrp == 0 ? '—' : formatMoney(item.rrp),
                                ),
                              ),
                              DataCell(Text(formatQty(item.stock))),
                              DataCell(
                                PillBadge(
                                  label: item.useYn ? 'Active' : 'Inactive',
                                  tone: item.useYn ? PillTone.success : PillTone.neutral,
                                  dense: true,
                                ),
                              ),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Edit item',
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                        color: AppColors.info,
                                      ),
                                      onPressed: () => _openItemDialog(item),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete item',
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: AppColors.danger,
                                      ),
                                      onPressed: () => _deleteItem(item),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({this.item});

  final Item? item;

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final TextEditingController _code;
  late final TextEditingController _name;
  late final TextEditingController _cls;
  late final TextEditingController _prc;
  late final TextEditingController _rrp;
  late final TextEditingController _stock;
  late String _taxTyCd;
  late String _qtyUnitCd;
  late String _pkgUnitCd;
  late bool _useYn;
  String? _error;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _code = TextEditingController(text: item?.itemCd ?? '');
    _name = TextEditingController(text: item?.itemNm ?? '');
    _cls = TextEditingController(text: item?.itemClsCd ?? '');
    _prc = TextEditingController(text: item == null ? '' : _numberText(item.dftPrc));
    _rrp = TextEditingController(text: item == null ? '' : _numberText(item.rrp));
    _stock = TextEditingController(text: item == null ? '' : _numberText(item.stock));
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
    final item = Item(
      itemCd: _code.text.trim(),
      itemNm: _name.text.trim(),
      itemClsCd: _cls.text.trim(),
      itemTyCd: widget.item?.itemTyCd ?? '1',
      pkgUnitCd: _pkgUnitCd,
      qtyUnitCd: _qtyUnitCd,
      taxTyCd: _taxTyCd,
      ttCatCd: widget.item?.ttCatCd ?? '',
      bcd: widget.item?.bcd ?? '',
      dftPrc: prc,
      rrp: rrp,
      stock: stock,
      useYn: _useYn,
    );
    final error = widget.item == null
        ? store.addItem(item)
        : store.updateItem(widget.item!.itemCd, item);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final qtyUnits = _options(_qtyUnits, _qtyUnitCd);
    final pkgUnits = _options(_pkgUnits, _pkgUnitCd);
    final taxTypes = _options(_taxTypes, _taxTyCd);

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.category_outlined,
                title: widget.item == null ? 'New Item' : 'Edit Item',
                subtitle:
                    'Item details are submitted to VSDC whenever the item is used on a receipt.',
                onClose: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: LabeledField(
                              label: 'Item Code',
                              isRequired: true,
                              child: AppInput(
                                controller: _code,
                                hint: 'e.g. RW1010111000001',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: LabeledField(
                              label: 'Item Name',
                              isRequired: true,
                              child: AppInput(
                                controller: _name,
                                hint: 'e.g. Drinking Water 1L',
                              ),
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
                      Row(
                        children: [
                          Expanded(
                            child: LabeledField(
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
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: LabeledField(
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
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: LabeledField(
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
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: LabeledField(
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
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: LabeledField(
                              label: 'RRP (RWF)',
                              child: AppInput(
                                controller: _rrp,
                                hint: '0',
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: LabeledField(
                              label: 'Stock',
                              child: AppInput(
                                controller: _stock,
                                hint: '0',
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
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
                              onChanged: (value) => setState(() => _useYn = value),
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
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(widget.item == null ? 'Create Item' : 'Save Changes'),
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
