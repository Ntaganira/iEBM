import 'package:flutter/material.dart';

import '../../core/rbac/app_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/tax_engine.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../customers/customer_picker.dart';
import '../invoices/invoice_delivery.dart';
import '../invoices/invoice_document.dart';
import '../invoices/invoice_paper_format.dart';
import '../invoices/invoice_preferences.dart';
import '../invoices/invoice_preview_screen.dart';
import '../invoices/invoice_print_dialog.dart';
import '../invoices/invoice_share_dialog.dart';
import '../pos/product_price_dialog.dart';
import 'sale_status_badge.dart';

String _rateText(double rate) {
  final rounded = rate.roundToDouble();
  return (rate - rounded).abs() < 0.0001
      ? rounded.toInt().toString()
      : rate.toStringAsFixed(2);
}

String _money(
  num value,
  Currency currency, {
  bool withCurrency = true,
}) =>
    formatMoney(
      value,
      withCurrency: withCurrency,
      currencySymbol: currency.symbol,
      decimalDigits: currency.decimalPrecision,
    );

String _saleMoney(Sale sale, num value, {bool withCurrency = true}) =>
    formatMoney(
      value,
      withCurrency: withCurrency,
      currencySymbol: sale.effectiveCurrencySymbol,
      decimalDigits: sale.effectiveCurrencyPrecision,
    );

String _taxLabel(AppStore store, String code) {
  final category = store.taxCategoryByCode(code);
  if (category == null) return taxTypeLabel(code);
  return '${category.taxCode} · ${category.name} (${_rateText(category.taxRate)}%)';
}

String _saleTaxLabel(SaleItem item) => item.taxTyNm.trim().isEmpty
    ? taxTypeLabel(item.taxTyCd)
    : '${TaxEngine.normalizeTaxType(item.taxTyCd)} · ${item.taxTyNm.trim()}';

String _defaultPaymentCode(AppStore store) {
  final methods = store.activePaymentMethods;
  for (final method in methods) {
    if (method.code == '01') return method.code;
  }
  return methods.isEmpty ? '01' : methods.first.code;
}

String _paymentLabel(AppStore store, Sale sale) {
  if (sale.pmtTyNm.trim().isNotEmpty) return sale.pmtTyNm.trim();
  return store.paymentMethodByCode(sale.pmtTyCd)?.name ??
      paymentTypeLabel(sale.pmtTyCd);
}

const _thStyle = TextStyle(
  fontSize: 10,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.5,
  color: AppColors.muted,
);

final _detailOutlinedStyle = OutlinedButton.styleFrom(
  minimumSize: const Size(0, 42),
  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
);

final _detailFilledStyle = FilledButton.styleFrom(
  minimumSize: const Size(0, 42),
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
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
  String _initialPmtTyCd = '01';
  String? _error;
  bool _initialised = false;
  bool _typing = false;
  bool _closing = false;

  bool get _hasUnsavedChanges =>
      _drafts.isNotEmpty ||
      _custNo != null ||
      _pmtTyCd != _initialPmtTyCd ||
      _typing;

  @override
  void initState() {
    super.initState();
    _qtyController.addListener(_onTypingChanged);
    _remarkController.addListener(_onTypingChanged);
  }

  void _onTypingChanged() {
    final typing = _qtyController.text.trim() != '1' ||
        _remarkController.text.trim().isNotEmpty;
    if (typing != _typing && mounted) {
      setState(() => _typing = typing);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final store = StoreScope.of(context);
    if (store.items.isNotEmpty) _itemCd = store.items.first.itemCd;
    _pmtTyCd = _defaultPaymentCode(store);
    _initialPmtTyCd = _pmtTyCd;
  }

  @override
  void dispose() {
    _qtyController.removeListener(_onTypingChanged);
    _remarkController.removeListener(_onTypingChanged);
    _qtyController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  Future<void> _requestClose() async {
    if (_closing) return;
    if (!_hasUnsavedChanges) {
      _closing = true;
      Navigator.of(context).pop();
      return;
    }
    final discard = await confirmDialog(
      context,
      title: 'Discard new sale?',
      message:
          'The customer, items and remark in this invoice have not been saved. Closing will discard them.',
      confirmLabel: 'Discard',
      destructive: true,
    );
    if (!mounted) return;
    if (!discard) {
      _closing = false;
      return;
    }
    _closing = true;
    Navigator.of(context).pop();
  }

  Future<void> _addLine() async {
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
    final existing = existingIndex >= 0 ? _drafts[existingIndex] : null;
    final already = existing?.qty ?? 0.0;
    if (already + qty > selected.stock) {
      setState(() {
        _error = 'Only ${formatQty(selected.stock)} ${selected.itemNm} available in stock.';
      });
      return;
    }
    double? unitPrice;
    if (selected.allowsPriceOverride) {
      unitPrice = await showProductPriceDialog(
        context,
        item: selected,
        initialPrice: existing?.price,
      );
      if (!mounted || unitPrice == null) return;
    }
    setState(() {
      if (existing != null) {
        _drafts[existingIndex] = existing.copyWith(
          qty: already + qty,
          unitPrice: unitPrice,
        );
      } else {
        _drafts.add(SaleDraft(item: selected, qty: qty, unitPrice: unitPrice));
      }
      _qtyController.text = '1';
      _error = null;
    });
  }

  Future<void> _editLinePrice(int index) async {
    if (index < 0 || index >= _drafts.length) return;
    final draft = _drafts[index];
    if (!draft.item.allowsPriceOverride) return;
    final picked = await showProductPriceDialog(
      context,
      item: draft.item,
      initialPrice: draft.price,
      confirmLabel: 'Update Price',
    );
    if (!mounted || picked == null) return;
    setState(() {
      _drafts[index] = draft.copyWith(unitPrice: picked);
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
    final activeMethods = store.activePaymentMethods;
    final paymentCode = activeMethods.any((method) => method.code == _pmtTyCd)
        ? _pmtTyCd
        : (activeMethods.isEmpty ? '' : activeMethods.first.code);
    if (paymentCode.isEmpty) {
      setState(() => _error = 'Enable a payment method in POS Configuration.');
      return;
    }
    final sale = store.createSale(
      customer: customer,
      drafts: List<SaleDraft>.of(_drafts),
      pmtTyCd: paymentCode,
      remark: _remarkController.text.trim(),
    );
    _closing = true;
    Navigator.of(context).pop(sale);
  }

  Widget _cartLine(int index) {
    final store = StoreScope.of(context);
    final currency = store.defaultCurrency;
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
                  '${draft.item.itemCd} · ${_taxLabel(store, draft.item.taxTyCd)}',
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
            child: draft.item.allowsPriceOverride
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Tooltip(
                      message: 'Edit unit price',
                      child: InkWell(
                        key: ValueKey('sale-edit-price-$index'),
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => _editLinePrice(index),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 3,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  _money(draft.price, currency,
                                      withCurrency: false),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              const SizedBox(width: 3),
                              const Icon(
                                Icons.edit_outlined,
                                size: 13,
                                color: AppColors.info,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : Text(
                    _money(draft.price, currency, withCurrency: false),
                    style: const TextStyle(fontSize: 13),
                  ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _money(line.totAmt, currency, withCurrency: false),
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
    Customer? selectedCustomer;
    for (final candidate in store.customers) {
      if (candidate.custNo == _custNo) {
        selectedCustomer = candidate;
        break;
      }
    }
    final itemValue = store.items.any((i) => i.itemCd == _itemCd)
        ? _itemCd
        : (store.items.isEmpty ? '' : store.items.first.itemCd);
    final paymentMethods = store.activePaymentMethods;
    final paymentValue = paymentMethods.any((method) => method.code == _pmtTyCd)
        ? _pmtTyCd
        : (paymentMethods.isEmpty ? '' : paymentMethods.first.code);
    final currency = store.defaultCurrency;
    final standardTax = store.taxCategoryByCode('B');
    final vatLabel = standardTax == null
        ? 'VAT'
        : 'VAT (${_rateText(standardTax.taxRate)}%)';

    return PopScope(
      canPop: !_hasUnsavedChanges && !_closing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestClose();
      },
      child: Dialog(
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
                onClose: _requestClose,
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FormRow(
                        flex: const [3, 2],
                        children: [
                          LabeledField(
                            label: 'Customer',
                            isRequired: true,
                            child: CustomerPickerField(
                              customer: selectedCustomer,
                              onChanged: (customer) =>
                                  setState(() => _custNo = customer.custNo),
                            ),
                          ),
                          LabeledField(
                            label: 'Payment Type',
                            child: AppDropdown<String>(
                              key: const ValueKey('new-sale-payment-type'),
                              value: paymentValue,
                              items: dropdownOptions([
                                if (paymentMethods.isEmpty)
                                  (
                                    value: '',
                                    label: 'No active payment methods',
                                  )
                                else
                                  for (final method in paymentMethods)
                                    (
                                      value: method.code,
                                      label: method.name,
                                    ),
                              ]),
                              onChanged: paymentMethods.isEmpty
                                  ? (_) {}
                                  : (value) => setState(
                                        () => _pmtTyCd = value ?? paymentValue,
                                      ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      LabeledField(
                        label: 'Add item',
                        child: FormRow(
                          flex: const [3, 1, 1],
                          spacing: 10,
                          breakpoint: 440,
                          children: [
                            AppDropdown<String>(
                              value: itemValue,
                              items: dropdownOptions([
                                for (final item in store.items)
                                  (
                                    value: item.itemCd,
                                    label:
                                        '${item.itemNm} · ${_money(item.dftPrc, currency)} · stock ${formatQty(item.stock)}',
                                  ),
                              ]),
                              onChanged: (value) =>
                                  setState(() => _itemCd = value ?? ''),
                            ),
                            AppInput(
                              controller: _qtyController,
                              hint: 'Qty',
                              keyboardType: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _addLine(),
                            ),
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
                            value: _money(
                              summary.totTaxblAmt - summary.totTaxAmt,
                              currency,
                            ),
                            emphasize: false,
                          ),
                          (
                            label: vatLabel,
                            value: _money(summary.totTaxAmt, currency),
                            emphasize: false,
                          ),
                          (
                            label: 'Total',
                            value: _money(summary.totAmt, currency),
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
                    onPressed: _requestClose,
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: _drafts.isEmpty || paymentMethods.isEmpty
                        ? null
                        : _create,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Create Invoice'),
                  ),
                ],
              ),
            ],
          ),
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

  double _priceFor(SaleItem line) => line.prc;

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
    final sale = widget.sale;
    var previewTotal = 0.0;
    var previewVat = 0.0;
    for (final line in sale.items) {
      final qty = _requestedQty(line);
      if (qty <= 0) continue;
      final calc = TaxEngine.calculateLine(
        price: _priceFor(line),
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
                                      'Billed ${formatQty(line.qty)} × ${_saleMoney(sale, line.prc)} · ${_saleTaxLabel(line)}',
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
                            value: _saleMoney(
                              sale,
                              TaxEngine.round2(previewVat),
                            ),
                            emphasize: false,
                          ),
                          (
                            label: 'Credit Total',
                            value: _saleMoney(
                              sale,
                              TaxEngine.round2(previewTotal),
                            ),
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

/// Full invoice modal with receipt details, line items, totals and actions.
class SaleDetailDialog extends StatefulWidget {
  const SaleDetailDialog({
    super.key,
    required this.sale,
    this.onNewSale,
    this.onFullCredit,
    this.onPartialCredit,
    this.onDebitNote,
    this.onModify,
    this.onDelete,
    this.onSubmit,
  });

  final Sale sale;
  final VoidCallback? onNewSale;
  final VoidCallback? onFullCredit;
  final VoidCallback? onPartialCredit;
  final VoidCallback? onDebitNote;
  final VoidCallback? onModify;
  final VoidCallback? onDelete;
  final VoidCallback? onSubmit;

  @override
  State<SaleDetailDialog> createState() => _SaleDetailDialogState();
}

class _SaleDetailDialogState extends State<SaleDetailDialog> {
  Sale get sale => widget.sale;

  bool _downloading = false;
  InvoiceSaveOutcome? _lastOutcome;
  String? _downloadMessage;
  bool _downloadError = false;

  InvoiceDocument _document() {
    final store = StoreScope.of(context);
    return InvoiceDocument.fromSale(
      sale: sale,
      settings: store.settings,
      customer: store.customerForSale(sale),
    );
  }

  Future<InvoicePaperFormat> _loadFormat() async {
    try {
      return (await InvoicePreferences.load()).format;
    } catch (_) {
      return InvoicePaperFormat.a4;
    }
  }

  void _preview() {
    openInvoicePreview(context, sale);
  }

  Future<void> _print() async {
    final format = await _loadFormat();
    if (!mounted) return;
    final doc = _document();
    await showDialog<void>(
      context: context,
      builder: (_) => InvoicePrintDialog(
        document: doc,
        initialFormat: format,
      ),
    );
  }

  Future<void> _share() async {
    final format = await _loadFormat();
    if (!mounted) return;
    final doc = _document();
    await showDialog<void>(
      context: context,
      builder: (_) => InvoiceShareDialog(document: doc, format: format),
    );
  }

  Future<void> _openOutcome(InvoiceSaveOutcome outcome) async {
    final opened = await InvoiceDelivery.openSaved(outcome);
    if (!mounted || opened) return;
    setState(() {
      _downloadError = true;
      _downloadMessage =
          'Could not open ${outcome.fileName}. Open it from your downloads or files app.';
    });
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _downloadMessage = null;
      _lastOutcome = null;
    });
    try {
      final format = await _loadFormat();
      if (!mounted) return;
      final outcome = await InvoiceDelivery.download(_document(), format);
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _lastOutcome = outcome;
        _downloadError = false;
        _downloadMessage = outcome.hasLocalPath
            ? 'Saved ${outcome.fileName}.'
            : 'Downloaded ${outcome.fileName}.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadError = true;
        _lastOutcome = null;
        _downloadMessage =
            'The invoice PDF could not be downloaded. Please try again.';
      });
    }
  }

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
            sale.receiptTypeDisplay,
            sale.orgInvcNo,
            sale.custNm,
            sale.custTin,
            item.itemCd,
            item.itemNm,
            item.qty,
            item.prc,
            _saleTaxLabel(item),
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
    final store = StoreScope.of(context);
    final queueEntry = store.queueEntryForSale(sale.invcNo);
    final queueError = queueEntry?.lastError.trim() ?? '';
    final isSubmitting = queueEntry?.status == VsdcQueueStatus.inFlight;
    final canManageSales = store.hasPermission(AppPermission.salesManage);
    final canCredit = canManageSales &&
        !sale.isCreditNote &&
        sale.salesSttsCd != '04' &&
        sale.salesSttsCd != '05';
    final canModify = canManageSales && !sale.sent && !isSubmitting;
    final managementActions = <Widget>[
      if (widget.onNewSale != null)
        OutlinedButton.icon(
          style: _detailOutlinedStyle,
          onPressed: widget.onNewSale,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: const Text('New'),
        ),
      if (widget.onFullCredit != null)
        OutlinedButton.icon(
          style: _detailOutlinedStyle,
          onPressed: canCredit ? widget.onFullCredit : null,
          icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
          label: const Text('Value Credit Note'),
        ),
      if (widget.onPartialCredit != null)
        OutlinedButton.icon(
          style: _detailOutlinedStyle,
          onPressed: canCredit ? widget.onPartialCredit : null,
          icon: const Icon(Icons.undo_rounded, size: 17),
          label: const Text('Partial Credit Note'),
        ),
      if (widget.onDebitNote != null)
        OutlinedButton.icon(
          style: _detailOutlinedStyle,
          onPressed: widget.onDebitNote,
          icon: const Icon(Icons.note_add_outlined, size: 17),
          label: const Text('Debit Note'),
        ),
      if (widget.onModify != null)
        OutlinedButton.icon(
          style: _detailOutlinedStyle,
          onPressed: canModify ? widget.onModify : null,
          icon: const Icon(Icons.edit_outlined, size: 17),
          label: const Text('Modify'),
        ),
      if (widget.onDelete != null)
        OutlinedButton.icon(
          style: _detailOutlinedStyle,
          onPressed: canModify ? widget.onDelete : null,
          icon: const Icon(Icons.delete_outline_rounded, size: 17),
          label: const Text('Delete'),
        ),
      if (widget.onSubmit != null && !sale.sent)
        OutlinedButton.icon(
          style: _detailOutlinedStyle,
          onPressed: isSubmitting ? null : widget.onSubmit,
          icon: isSubmitting
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_upload_outlined, size: 17),
          label: Text(
            isSubmitting
                ? 'Submitting...'
                : queueEntry?.status == VsdcQueueStatus.failed
                    ? 'Retry Submission'
                    : 'Submit',
          ),
        ),
    ];
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.description_outlined,
                title: 'Invoice #${sale.invcNo}',
                subtitle: '${sale.receiptTypeDisplay} · ${sale.custNm}',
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
                      if (!sale.sent && (isSubmitting || queueError.isNotEmpty)) ...[
                        const SizedBox(height: 10),
                        InlineMessage(
                          message: isSubmitting
                              ? 'Submitting invoice to VSDC…'
                              : 'VSDC: $queueError',
                          isError: !isSubmitting,
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            style: _detailFilledStyle,
                            onPressed: _preview,
                            icon: const Icon(
                              Icons.receipt_long_rounded,
                              size: 17,
                            ),
                            label: const Text('Preview Invoice'),
                          ),
                          OutlinedButton.icon(
                            style: _detailOutlinedStyle,
                            onPressed: _print,
                            icon: const Icon(Icons.print_outlined, size: 17),
                            label: const Text('Print'),
                          ),
                          OutlinedButton.icon(
                            style: _detailOutlinedStyle,
                            onPressed: _downloading ? null : _download,
                            icon: _downloading
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.download_rounded, size: 17),
                            label: Text(
                              _downloading ? 'Preparing...' : 'Download PDF',
                            ),
                          ),
                          OutlinedButton.icon(
                            style: _detailOutlinedStyle,
                            onPressed: _share,
                            icon: const Icon(Icons.ios_share_rounded, size: 16),
                            label: const Text('Share'),
                          ),
                        ],
                      ),
                      if (managementActions.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: managementActions,
                        ),
                      ],
                      if (_downloadMessage != null) ...[
                        const SizedBox(height: 10),
                        InlineMessage(
                          message: _downloadMessage!,
                          isError: _downloadError,
                        ),
                        if (_lastOutcome?.hasLocalPath ?? false)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _openOutcome(_lastOutcome!),
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 16,
                              ),
                              label: const Text('Open PDF'),
                            ),
                          ),
                      ],
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 16,
                        runSpacing: 14,
                        children: [
                          InfoTile(
                            label: 'Receipt Type',
                            value: sale.receiptTypeDisplay,
                          ),
                          InfoTile(label: 'Invoice ID', value: '${sale.invcNo}'),
                          InfoTile(label: 'Status', value: sale.statusLabel),
                          InfoTile(label: 'Customer', value: sale.custNm),
                          InfoTile(label: 'Customer TIN', value: sale.custTin),
                          InfoTile(
                            label: 'Customer Branch',
                            value: sale.custBhfId,
                          ),
                          InfoTile(
                            label: 'Payment Type',
                            value: _paymentLabel(store, sale),
                          ),
                          InfoTile(label: 'Tax Rate', value: sale.rateLabel),
                          InfoTile(
                            label: 'Currency',
                            value:
                                '${sale.effectiveCurrencyCode} · ${sale.effectiveCurrencyName}',
                          ),
                          InfoTile(label: 'Sales Date', value: formatStamp(sale.salesDt)),
                          InfoTile(label: 'Registered', value: formatStamp(sale.regDt, time: true)),
                          if (sale.cfmDt.isNotEmpty)
                            InfoTile(
                              label: 'Confirmed',
                              value: formatStamp(sale.cfmDt, time: true),
                            ),
                          if (sale.cnclDt.isNotEmpty)
                            InfoTile(
                              label: 'Canceled',
                              value: formatStamp(sale.cnclDt, time: true),
                            ),
                          if (sale.orgInvcNo > 0)
                            InfoTile(label: 'Original Invoice', value: '#${sale.orgInvcNo}'),
                          if (sale.sent)
                            InfoTile(label: 'Submitted', value: formatStamp(sale.sentDt, time: true)),
                          if (sale.rcptNo > 0)
                            InfoTile(label: 'VSDC Receipt No', value: '${sale.rcptNo}'),
                          if (sale.totRcptNo > 0)
                            InfoTile(label: 'VSDC Total Receipts', value: '${sale.totRcptNo}'),
                          if (sale.sdcId.isNotEmpty)
                            InfoTile(label: 'SDC ID', value: sale.sdcId),
                          if (sale.mrcNo.isNotEmpty)
                            InfoTile(label: 'MRC No', value: sale.mrcNo),
                          if (sale.vsdcRcptPbctDate.isNotEmpty)
                            InfoTile(
                              label: 'VSDC Receipt Date',
                              value: formatStamp(sale.vsdcRcptPbctDate, time: true),
                            ),
                          if (sale.vsdcResultCd.isNotEmpty)
                            InfoTile(
                              label: 'VSDC Result Code',
                              value: sale.vsdcResultCd,
                            ),
                          if (sale.vsdcResultMsg.isNotEmpty)
                            InfoTile(
                              label: 'VSDC Result Message',
                              value: sale.vsdcResultMsg,
                              width: 280,
                            ),
                          if (sale.vsdcResultDt.isNotEmpty)
                            InfoTile(
                              label: 'VSDC Result Date',
                              value: formatStamp(sale.vsdcResultDt, time: true),
                            ),
                          if (sale.intrlData.isNotEmpty)
                            InfoTile(
                              label: 'Internal Data',
                              value: sale.intrlData,
                              width: 260,
                            ),
                          if (sale.rcptSign.isNotEmpty)
                            InfoTile(
                              label: 'Receipt Signature',
                              value: sale.rcptSign,
                              width: 260,
                            ),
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
                        child: AppTable(
                          minWidth: 780,
                          headingHeight: 42,
                          rowHeight: 46,
                          horizontalPadding: 14,
                          columns: const [
                            AppTableColumn('#', flex: 0.45),
                            AppTableColumn('Item', flex: 2.0),
                            AppTableColumn('Code', flex: 1.1),
                            AppTableColumn('Qty', flex: 0.75, numeric: true),
                            AppTableColumn('Unit Price', flex: 1.05, numeric: true),
                            AppTableColumn('Tax', flex: 0.65),
                            AppTableColumn('Net', flex: 1.0, numeric: true),
                            AppTableColumn('VAT', flex: 0.95, numeric: true),
                            AppTableColumn('Total', flex: 1.05, numeric: true),
                          ],
                          rows: [
                            for (final item in sale.items)
                              AppTableRow(
                                cells: [
                                  appCell('${item.itemSeq}'),
                                  appCell(item.itemNm, bold: true),
                                  appCell(item.itemCd),
                                  appCell(formatQty(item.qty)),
                                  appCell(_saleMoney(sale, item.prc)),
                                  appCell(item.taxTyCd),
                                  appCell(
                                    _saleMoney(
                                      sale,
                                      item.taxblAmt - item.taxAmt,
                                    ),
                                  ),
                                  appCell(_saleMoney(sale, item.taxAmt)),
                                  appCell(
                                    _saleMoney(sale, item.totAmt),
                                    bold: true,
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SummaryStrip(
                        items: [
                          (
                            label: 'Taxable',
                            value: _saleMoney(
                              sale,
                              sale.totTaxblAmt - sale.totTaxAmt,
                            ),
                            emphasize: false,
                          ),
                          (
                            label: 'VAT',
                            value: _saleMoney(sale, sale.totTaxAmt),
                            emphasize: false,
                          ),
                          (
                            label: 'Total',
                            value: _saleMoney(sale, sale.totAmt),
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
                    child: const Text('Back'),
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
  final List<PaymentMethod> _paymentOptions = [];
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
    _paymentOptions.addAll(store.activePaymentMethods);
    if (sale.pmtTyCd.trim().isNotEmpty &&
        !_paymentOptions.any((method) => method.code == sale.pmtTyCd)) {
      final current = store.paymentMethodByCode(sale.pmtTyCd);
      _paymentOptions.add(
        current ??
            PaymentMethod(
              id: '__sale_${sale.invcNo}',
              name: _paymentLabel(store, sale),
              code: sale.pmtTyCd,
              isActive: false,
            ),
      );
    }
    _pmtTyCd = _paymentOptions.any((method) => method.code == sale.pmtTyCd)
        ? sale.pmtTyCd
        : (_paymentOptions.isEmpty ? '' : _paymentOptions.first.code);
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
      for (final option in store.customers) {
        if (option.custNo == _custNo) {
          customer = option;
          break;
        }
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
      final entry = store.queueEntryForSale(widget.sale.invcNo);
      setState(() {
        _error = entry?.status == VsdcQueueStatus.inFlight
            ? 'This invoice is being submitted to VSDC. Wait for it to finish before modifying.'
            : 'This invoice can no longer be modified because it was submitted to RRA.';
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    Customer? selectedCustomer;
    for (final option in _customerOptions) {
      if (option.custNo == _custNo) {
        selectedCustomer = option;
        break;
      }
    }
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
                        child: CustomerPickerField(
                          customer: selectedCustomer,
                          onChanged: (customer) => setState(() {
                            _custNo = customer.custNo;
                            if (!_customerOptions.any(
                              (option) => option.custNo == customer.custNo,
                            )) {
                              _customerOptions.add(customer);
                            }
                          }),
                        ),
                      ),
                      const SizedBox(height: 14),
                      LabeledField(
                        label: 'Payment Type',
                        child: AppDropdown<String>(
                          key: const ValueKey('modify-sale-payment-type'),
                          value: _pmtTyCd,
                          items: dropdownOptions([
                            if (_paymentOptions.isEmpty)
                              (
                                value: '',
                                label: 'No payment methods available',
                              )
                            else
                              for (final method in _paymentOptions)
                                (
                                  value: method.code,
                                  label: method.isActive
                                      ? method.name
                                      : '${method.name} (inactive)',
                                ),
                          ]),
                          onChanged: _paymentOptions.isEmpty
                              ? (_) {}
                              : (value) => setState(
                                    () => _pmtTyCd = value ?? _pmtTyCd,
                                  ),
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
    final store = StoreScope.of(context);
    final currency = store.defaultCurrency;
    String paymentName(String code) {
      final method = store.paymentMethodByCode(code);
      if (method != null) return method.name;
      for (final sale in sales) {
        if (sale.pmtTyCd == code && sale.pmtTyNm.trim().isNotEmpty) {
          return sale.pmtTyNm.trim();
        }
      }
      return paymentTypeLabel(code);
    }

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
                          (
                            label: 'Taxable sales',
                            value: _money(taxable, currency),
                            emphasize: false,
                          ),
                          (
                            label: 'VAT collected',
                            value: _money(vat, currency),
                            emphasize: false,
                          ),
                          (
                            label: 'Credit notes',
                            value: _money(creditTotal, currency),
                            emphasize: false,
                          ),
                          (
                            label: 'Net sales',
                            value: _money(
                              TaxEngine.round2(gross - creditTotal),
                              currency,
                            ),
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
                                    '${paymentName(entry.key)} · ${_money(entry.value, currency)}',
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
