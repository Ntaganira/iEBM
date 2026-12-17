import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/tax_engine.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import 'sale_status_badge.dart';

const _paymentTypes = ['01', '02', '03', '04', '05'];

const _thStyle = TextStyle(
  fontSize: 10,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.5,
  color: AppColors.muted,
);

// -----------------------------------------------------------------------------
// New sale
// -----------------------------------------------------------------------------

/// Composes a new invoice: customer, cart lines, payment type and remark.
/// Pops with the created [Sale] on success.
class NewSaleDialog extends StatefulWidget {
  const NewSaleDialog({super.key});

  @override
  State<NewSaleDialog> createState() => _NewSaleDialogState();
}

class _NewSaleDialogState extends State<NewSaleDialog> {
  final List<SaleDraft> _drafts = [];
  final TextEditingController _qtyController = TextEditingController(text: '1');
  final TextEditingController _remarkController = TextEditingController();
  String? _custNo;
  String _itemCd = '';
  String _pmtTyCd = '01';
  String? _error;
  bool _initialised = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final store = StoreScope.of(context);
    if (store.customers.isNotEmpty) _custNo = store.customers.first.custNo;
    if (store.items.isNotEmpty) _itemCd = store.items.first.itemCd;
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  void _addLine() {
    final store = StoreScope.of(context);
    final qty = double.tryParse(_qtyController.text.trim().replaceAll(',', '.'));
    if (qty == null || qty <= 0) {
      setState(() => _error = 'Enter a quantity greater than 0.');
      return;
    }
    Item? found;
    for (final item in store.items) {
      if (item.itemCd == _itemCd) {
        found = item;
        break;
      }
    }
    if (found == null) {
      setState(() => _error = 'Select an item to add.');
      return;
    }
    final selected = found;
    final existingIndex =
        _drafts.indexWhere((draft) => draft.item.itemCd == selected.itemCd);
    final already = existingIndex >= 0 ? _drafts[existingIndex].qty : 0.0;
    if (already + qty > selected.stock) {
      setState(() {
        _error = 'Only ${formatQty(selected.stock)} ${selected.itemNm} available in stock.';
      });
      return;
    }
    setState(() {
      if (existingIndex >= 0) {
        _drafts[existingIndex] = SaleDraft(
          item: selected,
          qty: already + qty,
          discountRate: _drafts[existingIndex].discountRate,
        );
      } else {
        _drafts.add(SaleDraft(item: selected, qty: qty));
      }
      _qtyController.text = '1';
      _error = null;
    });
  }

  void _create() {
    final store = StoreScope.of(context);
    Customer? customer;
    for (final candidate in store.customers) {
      if (candidate.custNo == _custNo) {
        customer = candidate;
        break;
      }
    }
    if (customer == null) {
      setState(() => _error = 'Select a customer for this invoice.');
      return;
    }
    final sale = store.createSale(
      customer: customer,
      drafts: List<SaleDraft>.of(_drafts),
      pmtTyCd: _pmtTyCd,
      remark: _remarkController.text.trim(),
    );
    Navigator.of(context).pop(sale);
  }

  Widget _cartLine(int index) {
    final draft = _drafts[index];
    final line = draft.line;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  draft.item.itemNm,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${draft.item.itemCd} · ${taxTypeLabel(draft.item.taxTyCd)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(formatQty(draft.qty), style: const TextStyle(fontSize: 13)),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMoney(draft.item.dftPrc, withCurrency: false),
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMoney(line.totAmt, withCurrency: false),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            width: 34,
            child: IconButton(
              tooltip: 'Remove line',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: const Icon(Icons.close_rounded, size: 17, color: AppColors.danger),
              onPressed: () => setState(() {
                _drafts.removeAt(index);
                _error = null;
              }),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final summary = TaxEngine.summarize([
      for (final draft in _drafts) (taxType: draft.item.taxTyCd, line: draft.line),
    ]);
    final customerValue = (_custNo != null &&
            store.customers.any((c) => c.custNo == _custNo))
        ? _custNo!
        : (store.customers.isEmpty ? '' : store.customers.first.custNo);
    final itemValue = store.items.any((i) => i.itemCd == _itemCd)
        ? _itemCd
        : (store.items.isEmpty ? '' : store.items.first.itemCd);

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.receipt_long_rounded,
                title: 'New Sale',
                subtitle:
                    'Create an EBM invoice — VAT and stock are calculated automatically.',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: LabeledField(
                              label: 'Customer',
                              isRequired: true,
                              child: AppDropdown<String>(
                                value: customerValue,
                                items: dropdownOptions([
                                  for (final customer in store.customers)
                                    (
                                      value: customer.custNo,
                                      label: '${customer.custNm} (${customer.custTin})',
                                    ),
                                ]),
                                onChanged: (value) =>
                                    setState(() => _custNo = value),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 160,
                            child: LabeledField(
                              label: 'Payment Type',
                              child: AppDropdown<String>(
                                value: _pmtTyCd,
                                items: dropdownOptions([
                                  for (final code in _paymentTypes)
                                    (value: code, label: paymentTypeLabel(code)),
                                ]),
                                onChanged: (value) =>
                                    setState(() => _pmtTyCd = value ?? '01'),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      LabeledField(
                        label: 'Add item',
                        child: Row(
                          children: [
                            Expanded(
                              child: AppDropdown<String>(
                                value: itemValue,
                                items: dropdownOptions([
                                  for (final item in store.items)
                                    (
                                      value: item.itemCd,
                                      label:
                                          '${item.itemNm} · ${formatMoney(item.dftPrc)} · stock ${formatQty(item.stock)}',
                                    ),
                                ]),
                                onChanged: (value) =>
                                    setState(() => _itemCd = value ?? ''),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 96,
                              child: AppInput(
                                controller: _qtyController,
                                hint: 'Qty',
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _addLine(),
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.icon(
                              onPressed: store.items.isEmpty ? null : _addLine,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Add'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (_drafts.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceTint,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Text(
                            'No items yet — pick an item and quantity above, then tap Add.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                          ),
                        )
                      else
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: const [
                                    Expanded(flex: 5, child: Text('ITEM', style: _thStyle)),
                                    Expanded(flex: 2, child: Text('QTY', style: _thStyle)),
                                    Expanded(flex: 2, child: Text('PRICE', style: _thStyle)),
                                    Expanded(flex: 2, child: Text('TOTAL', style: _thStyle)),
                                    SizedBox(width: 34),
                                  ],
                                ),
                              ),
                              for (var index = 0; index < _drafts.length; index++)
                                _cartLine(index),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                      SummaryStrip(
                        items: [
                          (
                            label: 'Taxable',
                            value: formatMoney(summary.totTaxblAmt - summary.totTaxAmt),
                            emphasize: false,
                          ),
                          (
                            label: 'VAT (18%)',
                            value: formatMoney(summary.totTaxAmt),
                            emphasize: false,
                          ),
                          (
                            label: 'Total',
                            value: formatMoney(summary.totAmt),
                            emphasize: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LabeledField(
                        label: 'Remark',
                        child: AppInput(
                          controller: _remarkController,
                          hint: 'Optional note printed on the receipt',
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
                    onPressed: _drafts.isEmpty ? null : _create,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Create Invoice'),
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

// -----------------------------------------------------------------------------
// Partial credit note
// -----------------------------------------------------------------------------

/// Lets the user pick per-item refund quantities for a credit note. Pops with
/// a `itemCd -> qty` map, or `null` when cancelled.
class PartialCreditNoteDialog extends StatefulWidget {
  const PartialCreditNoteDialog({super.key, required this.sale});

  final Sale sale;

  @override
  State<PartialCreditNoteDialog> createState() => _PartialCreditNoteDialogState();
}

class _PartialCreditNoteDialogState extends State<PartialCreditNoteDialog> {
  final Map<int, TextEditingController> _controllers = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final line in widget.sale.items) {
      _controllers[line.itemSeq] = TextEditingController(text: '0');
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  double _priceFor(AppStore store, SaleItem line) {
    for (final item in store.items) {
      if (item.itemCd == line.itemCd) return item.dftPrc;
    }
    return line.prc;
  }

  double _requestedQty(SaleItem line) {
    final raw = _controllers[line.itemSeq]?.text.trim().replaceAll(',', '.') ?? '';
    final parsed = double.tryParse(raw);
    if (parsed == null || parsed < 0) return 0;
    return parsed > line.qty ? line.qty : parsed;
  }

  void _issue() {
    final quantities = <String, double>{};
    for (final line in widget.sale.items) {
      final raw = _controllers[line.itemSeq]?.text.trim().replaceAll(',', '.') ?? '';
      final parsed = double.tryParse(raw);
      if (parsed == null || parsed < 0 || parsed > line.qty) {
        setState(() {
          _error =
              'Enter a quantity between 0 and ${formatQty(line.qty)} for ${line.itemNm}.';
        });
        return;
      }
      if (parsed > 0) quantities[line.itemCd] = parsed;
    }
    if (quantities.isEmpty) {
      setState(() => _error = 'Enter a quantity greater than 0 for at least one item.');
      return;
    }
    Navigator.of(context).pop(quantities);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sale = widget.sale;
    var previewTotal = 0.0;
    var previewVat = 0.0;
    for (final line in sale.items) {
      final qty = _requestedQty(line);
      if (qty <= 0) continue;
      final calc = TaxEngine.calculateLine(
        price: _priceFor(store, line),
        qty: qty,
        discountRate: line.dcRt,
        taxType: line.taxTyCd,
      );
      previewTotal += calc.totAmt;
      previewVat += calc.taxAmt;
    }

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
                icon: Icons.undo_rounded,
                title: 'Partial Credit Note',
                subtitle:
                    'Invoice #${sale.invcNo} · ${sale.custNm}. The original invoice is marked Refunded only when every item is fully credited.',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final line in sale.items)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceTint,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      line.itemNm,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.text,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Billed ${formatQty(line.qty)} × ${formatMoney(line.prc)} · ${taxTypeLabel(line.taxTyCd)}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 96,
                                child: AppInput(
                                  controller: _controllers[line.itemSeq],
                                  hint: 'Qty',
                                  keyboardType: const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged: (_) => setState(() => _error = null),
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  _controllers[line.itemSeq]?.text = formatQty(line.qty);
                                  _error = null;
                                }),
                                child: const Text('Full'),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 6),
                      SummaryStrip(
                        items: [
                          (
                            label: 'Credit VAT',
                            value: formatMoney(TaxEngine.round2(previewVat)),
                            emphasize: false,
                          ),
                          (
                            label: 'Credit Total',
                            value: formatMoney(TaxEngine.round2(previewTotal)),
                            emphasize: true,
                          ),
                        ],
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
                    onPressed: _issue,
                    icon: const Icon(Icons.undo_rounded, size: 18),
                    label: const Text('Issue Credit Note'),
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

// -----------------------------------------------------------------------------
// Sale detail
// -----------------------------------------------------------------------------

/// Read-only receipt view with items, VAT breakdown and CSV copy.
class SaleDetailDialog extends StatelessWidget {
  const SaleDetailDialog({super.key, required this.sale});

  final Sale sale;

  Future<void> _copyCsv(BuildContext context) async {
    final csv = toCsv(
      [
        'Invoice',
        'Receipt Type',
        'Original Invoice',
        'Customer',
        'Customer TIN',
        'Item Code',
        'Item',
        'Qty',
        'Unit Price',
        'Tax Type',
        'Net',
        'VAT',
        'Total',
      ],
      [
        for (final item in sale.items)
          [
            sale.invcNo,
            sale.rcptTyCd,
            sale.orgInvcNo,
            sale.custNm,
            sale.custTin,
            item.itemCd,
            item.itemNm,
            item.qty,
            item.prc,
            item.taxTyCd,
            TaxEngine.round2(item.taxblAmt - item.taxAmt),
            item.taxAmt,
            item.totAmt,
          ],
      ],
    );
    await copyText(context, csv, 'Invoice copied to clipboard as CSV.');
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.description_outlined,
                title: 'Invoice #${sale.invcNo}',
                subtitle: '${receiptTypeLabel(sale.rcptTyCd)} · ${sale.custNm}',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          SaleStatusBadge(sale: sale),
                          if (sale.sent)
                            const PillBadge(
                              label: 'Submitted to VSDC',
                              tone: PillTone.success,
                              dense: true,
                            )
                          else
                            const PillBadge(
                              label: 'Pending VSDC submission',
                              tone: PillTone.warning,
                              dense: true,
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 16,
                        runSpacing: 14,
                        children: [
                          InfoTile(label: 'Receipt Type', value: receiptTypeLabel(sale.rcptTyCd)),
                          InfoTile(label: 'Customer TIN', value: sale.custTin),
                          InfoTile(label: 'Payment Type', value: paymentTypeLabel(sale.pmtTyCd)),
                          InfoTile(label: 'Sales Date', value: formatStamp(sale.salesDt)),
                          InfoTile(label: 'Registered', value: formatStamp(sale.regDt, time: true)),
                          if (sale.orgInvcNo > 0)
                            InfoTile(label: 'Original Invoice', value: '#${sale.orgInvcNo}'),
                          if (sale.sent)
                            InfoTile(label: 'Submitted', value: formatStamp(sale.sentDt, time: true)),
                          if (sale.rfdDt.isNotEmpty)
                            InfoTile(label: 'Refunded', value: formatStamp(sale.rfdDt, time: true)),
                          if (sale.remark.isNotEmpty)
                            InfoTile(label: 'Remark', value: sale.remark, width: 280),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: appDataTable(
                            numericColumns: const {3, 4, 6, 7, 8},
                            columns: const [
                              '#',
                              'Item',
                              'Code',
                              'Qty',
                              'Unit Price',
                              'Tax',
                              'Net',
                              'VAT',
                              'Total',
                            ],
                            rows: [
                              for (final item in sale.items)
                                DataRow(
                                  cells: [
                                    DataCell(Text('${item.itemSeq}')),
                                    DataCell(
                                      SizedBox(
                                        width: 170,
                                        child: Text(
                                          item.itemNm,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ),
                                    DataCell(Text(item.itemCd)),
                                    DataCell(Text(formatQty(item.qty))),
                                    DataCell(
                                      Text(formatMoney(item.prc, withCurrency: false)),
                                    ),
                                    DataCell(Text(item.taxTyCd)),
                                    DataCell(
                                      Text(formatMoney(item.taxblAmt - item.taxAmt, withCurrency: false)),
                                    ),
                                    DataCell(Text(formatMoney(item.taxAmt, withCurrency: false))),
                                    DataCell(
                                      Text(
                                        formatMoney(item.totAmt, withCurrency: false),
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SummaryStrip(
                        items: [
                          (
                            label: 'Taxable',
                            value: formatMoney(sale.totTaxblAmt - sale.totTaxAmt),
                            emphasize: false,
                          ),
                          (
                            label: 'VAT',
                            value: formatMoney(sale.totTaxAmt),
                            emphasize: false,
                          ),
                          (
                            label: 'Total',
                            value: formatMoney(sale.totAmt),
                            emphasize: true,
                          ),
                        ],
                      ),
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
                  OutlinedButton.icon(
                    onPressed: () => _copyCsv(context),
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text('Copy CSV'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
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

// -----------------------------------------------------------------------------
// Modify sale
// -----------------------------------------------------------------------------

/// Edits customer, payment type and remark of an invoice that has not yet
/// been submitted to VSDC. Pops with `true` after a successful save.
class ModifySaleDialog extends StatefulWidget {
  const ModifySaleDialog({super.key, required this.sale});

  final Sale sale;

  @override
  State<ModifySaleDialog> createState() => _ModifySaleDialogState();
}

class _ModifySaleDialogState extends State<ModifySaleDialog> {
  final TextEditingController _remarkController = TextEditingController();
  final List<Customer> _customerOptions = [];
  String _custNo = '';
  String _pmtTyCd = '01';
  String? _error;
  bool _initialised = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final store = StoreScope.of(context);
    final sale = widget.sale;
    _customerOptions.addAll(store.customers);
    if (!_customerOptions.any((c) => c.custTin == sale.custTin && c.custNm == sale.custNm)) {
      _customerOptions.add(Customer(
        custNo: '__original',
        custTin: sale.custTin,
        custNm: sale.custNm,
        custBhfId: sale.custBhfId,
      ));
    }
    _custNo = _customerOptions
        .firstWhere((c) => c.custTin == sale.custTin && c.custNm == sale.custNm)
        .custNo;
    _pmtTyCd = _paymentTypes.contains(sale.pmtTyCd) ? sale.pmtTyCd : '01';
    _remarkController.text = sale.remark;
  }

  @override
  void dispose() {
    _remarkController.dispose();
    super.dispose();
  }

  void _save() {
    final store = StoreScope.of(context);
    Customer? customer;
    for (final option in _customerOptions) {
      if (option.custNo == _custNo) {
        customer = option;
        break;
      }
    }
    if (customer == null) {
      setState(() => _error = 'Select a customer.');
      return;
    }
    final updated = store.modifySale(
      widget.sale.invcNo,
      customer: customer,
      pmtTyCd: _pmtTyCd,
      remark: _remarkController.text.trim(),
    );
    if (!updated) {
      setState(() {
        _error = 'This invoice can no longer be modified because it was submitted to RRA.';
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.edit_outlined,
                title: 'Modify Invoice #${widget.sale.invcNo}',
                subtitle:
                    'Update buyer details before the receipt is submitted to VSDC.',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LabeledField(
                        label: 'Customer',
                        isRequired: true,
                        child: AppDropdown<String>(
                          value: _custNo,
                          items: dropdownOptions([
                            for (final customer in _customerOptions)
                              (
                                value: customer.custNo,
                                label: '${customer.custNm} (${customer.custTin})',
                              ),
                          ]),
                          onChanged: (value) => setState(() => _custNo = value ?? ''),
                        ),
                      ),
                      const SizedBox(height: 14),
                      LabeledField(
                        label: 'Payment Type',
                        child: AppDropdown<String>(
                          value: _pmtTyCd,
                          items: dropdownOptions([
                            for (final code in _paymentTypes)
                              (value: code, label: paymentTypeLabel(code)),
                          ]),
                          onChanged: (value) =>
                              setState(() => _pmtTyCd = value ?? '01'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      LabeledField(
                        label: 'Remark',
                        child: AppInput(
                          controller: _remarkController,
                          hint: 'Optional note printed on the receipt',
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
                    label: const Text('Save Changes'),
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

// -----------------------------------------------------------------------------
// Z report
// -----------------------------------------------------------------------------

/// End-of-day Z report summarising the filtered sales. Pops with `true` when
/// the user chooses to submit it to VSDC.
class ZReportDialog extends StatelessWidget {
  const ZReportDialog({super.key, required this.sales});

  final List<Sale> sales;

  double _sum(Iterable<Sale> list, double Function(Sale) pick) =>
      list.fold<double>(0, (total, sale) => total + pick(sale));

  @override
  Widget build(BuildContext context) {
    final nonCredit =
        sales.where((s) => !s.isCreditNote && s.salesSttsCd != '04').toList();
    final credit = sales.where((s) => s.isCreditNote).toList();
    final gross = _sum(nonCredit, (s) => s.totAmt);
    final creditTotal = _sum(credit, (s) => s.totAmt);
    final vat =
        TaxEngine.round2(_sum(nonCredit, (s) => s.totTaxAmt) - _sum(credit, (s) => s.totTaxAmt));
    final taxable = TaxEngine.round2((gross - _sum(nonCredit, (s) => s.totTaxAmt)) -
        (creditTotal - _sum(credit, (s) => s.totTaxAmt)));
    final paymentTotals = <String, double>{};
    for (final sale in nonCredit) {
      paymentTotals[sale.pmtTyCd] =
          (paymentTotals[sale.pmtTyCd] ?? 0) + sale.totAmt;
    }
    for (final sale in credit) {
      paymentTotals[sale.pmtTyCd] =
          (paymentTotals[sale.pmtTyCd] ?? 0) - sale.totAmt;
    }
    final invcNos = sales.map((s) => s.invcNo).toList()..sort();
    final firstInvc = invcNos.isEmpty ? '—' : '#${invcNos.first}';
    final lastInvc = invcNos.isEmpty ? '—' : '#${invcNos.last}';

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.summarize_outlined,
                title: 'Z Report',
                subtitle:
                    'Daily sales summary generated ${formatClock(DateTime.now())} for the current filter selection.',
                onClose: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 16,
                        runSpacing: 14,
                        children: [
                          InfoTile(label: 'Transactions', value: '${sales.length}'),
                          InfoTile(label: 'First Invoice', value: firstInvc),
                          InfoTile(label: 'Last Invoice', value: lastInvc),
                          InfoTile(label: 'Invoices', value: '${nonCredit.length}'),
                          InfoTile(label: 'Credit Notes', value: '${credit.length}'),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SummaryStrip(
                        items: [
                          (label: 'Taxable sales', value: formatMoney(taxable), emphasize: false),
                          (label: 'VAT collected', value: formatMoney(vat), emphasize: false),
                          (label: 'Credit notes', value: formatMoney(creditTotal), emphasize: false),
                          (
                            label: 'Net sales',
                            value: formatMoney(TaxEngine.round2(gross - creditTotal)),
                            emphasize: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'PAYMENT BREAKDOWN',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (paymentTotals.isEmpty)
                        const Text(
                          'No transactions in the selected period.',
                          style: TextStyle(fontSize: 13, color: AppColors.muted),
                        )
                      else
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final entry in paymentTotals.entries)
                              PillBadge(
                                label:
                                    '${paymentTypeLabel(entry.key)} · ${formatMoney(entry.value)}',
                                tone: PillTone.info,
                                dense: true,
                              ),
                          ],
                        ),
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
                    child: const Text('Close'),
                  ),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(true),
                    icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                    label: const Text('Submit Z Report'),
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
