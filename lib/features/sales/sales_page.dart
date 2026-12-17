import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/tax_engine.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import 'sale_dialogs.dart';
import 'sale_status_badge.dart';

/// Sales management (mockup page 3): summary KPI cards, filter card, the
/// invoice ledger, a detail list and the EBM operations (credit notes,
/// modify, delete, submit to RRA and Z report).
class SalesPage extends StatefulWidget {
  const SalesPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  State<SalesPage> createState() => SalesPageState();
}

class SalesPageState extends State<SalesPage> {
  String _status = 'All';
  DateTime? _from;
  DateTime? _to;
  final TextEditingController _searchController = TextEditingController();
  int? _selectedInvcNo;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Sale> _filtered(AppStore store) => store.filterSales(
        from: _from,
        to: _to,
        status: _status,
        query: _searchController.text,
      );

  Future<void> _newSale() async {
    final sale = await showDialog<Sale>(
      context: context,
      builder: (_) => const NewSaleDialog(),
    );
    if (!mounted || sale == null) return;
    setState(() => _selectedInvcNo = sale.invcNo);
    showAppSnack(
      context,
      'Invoice #${sale.invcNo} created for ${formatMoney(sale.totAmt)} — pending VSDC submission.',
    );
  }

  Future<void> _issueFullCredit(Sale sale) async {
    final store = StoreScope.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Issue value credit note?',
      message:
          'A full credit note for invoice #${sale.invcNo} (${formatMoney(sale.totAmt)}) will be created, stock will be restored and the original invoice marked Refunded.',
      confirmLabel: 'Issue Credit Note',
    );
    if (!mounted || !ok) return;
    final credit = store.issueCreditNote(sale.invcNo);
    if (!mounted) return;
    if (credit == null) {
      showAppSnack(context, 'A credit note cannot be issued for this invoice.');
      return;
    }
    setState(() => _selectedInvcNo = credit.invcNo);
    showAppSnack(
      context,
      'Credit note #${credit.invcNo} issued for invoice #${sale.invcNo}.',
    );
  }

  Future<void> _issuePartialCredit(Sale sale) async {
    final store = StoreScope.of(context);
    final quantities = await showDialog<Map<String, double>>(
      context: context,
      builder: (_) => PartialCreditNoteDialog(sale: sale),
    );
    if (!mounted || quantities == null) return;
    final credit = store.issueCreditNote(sale.invcNo, quantities: quantities);
    if (!mounted) return;
    if (credit == null) {
      showAppSnack(context, 'Enter at least one quantity to credit.');
      return;
    }
    setState(() => _selectedInvcNo = credit.invcNo);
    showAppSnack(
      context,
      'Partial credit note #${credit.invcNo} issued for invoice #${sale.invcNo}.',
    );
  }

  Future<void> _modifySale(Sale sale) async {
    final updated = await showDialog<bool>(
      context: context,
      builder: (_) => ModifySaleDialog(sale: sale),
    );
    if (!mounted) return;
    if (updated == true) {
      showAppSnack(context, 'Invoice #${sale.invcNo} updated.');
    }
  }

  Future<void> _deleteSale(Sale sale) async {
    final store = StoreScope.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Delete invoice #${sale.invcNo}?',
      message:
          'The invoice will be removed and its stock restored. Only invoices that have not been submitted to RRA can be deleted.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!mounted || !ok) return;
    final error = store.deleteSale(sale.invcNo);
    if (!mounted) return;
    if (error != null) {
      showAppSnack(context, error);
      return;
    }
    if (_selectedInvcNo == sale.invcNo) {
      setState(() => _selectedInvcNo = null);
    }
    showAppSnack(context, 'Invoice #${sale.invcNo} deleted.');
  }

  void _submitSale(Sale sale) {
    final store = StoreScope.of(context);
    final count = store.sendToRra(invcNo: sale.invcNo);
    showAppSnack(
      context,
      count == 0
          ? 'Invoice #${sale.invcNo} was already submitted to RRA.'
          : 'Invoice #${sale.invcNo} submitted to RRA VSDC — marked Approved.',
    );
  }

  void _sendAll() {
    final store = StoreScope.of(context);
    final count = store.sendToRra();
    showAppSnack(
      context,
      count == 0
          ? 'All receipts in the ledger are already submitted to RRA.'
          : 'Submitted $count receipt(s) to RRA VSDC — pending invoices marked Approved.',
    );
  }

  Future<void> _showZReport() async {
    final store = StoreScope.of(context);
    final filtered = _filtered(store);
    final submitted = await showDialog<bool>(
      context: context,
      builder: (_) => ZReportDialog(sales: filtered),
    );
    if (!mounted) return;
    if (submitted == true) {
      showAppSnack(context, 'Z report generated and queued for RRA VSDC submission.');
    }
  }

  /// Copies the VAT summary of the invoices in view as CSV.
  Future<void> exportVatReport() async {
    if (!mounted) return;
    final store = StoreScope.of(context);
    final filtered = _filtered(store);
    final csv = toCsv(
      [
        'Invoice',
        'Type',
        'Date',
        'Customer',
        'TIN',
        'Tax Type',
        'Taxable',
        'VAT',
        'Total',
        'Status',
        'Submitted',
      ],
      [
        for (final sale in filtered)
          [
            sale.invcNo,
            receiptTypeLabel(sale.rcptTyCd),
            formatStamp(sale.salesDt),
            sale.custNm,
            sale.custTin,
            sale.rateLabel,
            TaxEngine.round2(sale.totTaxblAmt - sale.totTaxAmt),
            sale.totTaxAmt,
            sale.totAmt,
            sale.statusLabel,
            sale.sent ? 'Yes' : 'No',
          ],
      ],
    );
    await copyText(
      context,
      csv,
      'VAT report for ${filtered.length} receipt(s) copied to clipboard as CSV.',
    );
  }

  /// Copies the detailed sales ledger in view as CSV.
  Future<void> exportSalesReport() async {
    if (!mounted) return;
    final store = StoreScope.of(context);
    final filtered = _filtered(store);
    final csv = toCsv(
      [
        'Ref Nbr',
        'Trans Nbr',
        'Type',
        'Proforma Date',
        'Transaction Date',
        'Customer',
        'TIN',
        'Tax Type',
        'Taxable',
        'VAT',
        'Total',
        'Currency',
        'Sent',
        'Status',
      ],
      [
        for (final sale in filtered)
          [
            sale.isCreditNote ? sale.orgInvcNo : sale.invcNo,
            sale.invcNo,
            receiptTypeLabel(sale.rcptTyCd),
            formatStamp(sale.salesDt),
            formatStamp(sale.salesDt, time: true),
            sale.custNm,
            sale.custTin,
            sale.rateLabel,
            TaxEngine.round2(sale.totTaxblAmt - sale.totTaxAmt),
            sale.totTaxAmt,
            sale.totAmt,
            'RWF',
            sale.sent ? 'Yes' : 'No',
            sale.statusLabel,
          ],
      ],
    );
    await copyText(
      context,
      csv,
      'Sales report for ${filtered.length} receipt(s) copied to clipboard as CSV.',
    );
  }

  Widget _buildTable({required Sale? selected, required List<Sale> filtered}) {
    if (filtered.isEmpty) {
      return const EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No invoices match these filters',
        message: 'Clear the filters or create a new sale to get started.',
      );
    }
    return AppTable(
      minWidth: 1260,
      columns: const [
        AppTableColumn('Status', flex: 1.35),
        AppTableColumn('Ref Nbr', flex: 0.75),
        AppTableColumn('Trans Nbr', flex: 0.8),
        AppTableColumn('Customer', flex: 2.1),
        AppTableColumn('Proforma Date', flex: 1.25),
        AppTableColumn('Transaction Date', flex: 1.5),
        AppTableColumn('Tax Amount', flex: 1.1, numeric: true),
        AppTableColumn('Taxable Amount', flex: 1.25, numeric: true),
        AppTableColumn('Total Amount', flex: 1.25, numeric: true),
        AppTableColumn('Currency', flex: 0.85),
        AppTableColumn('Rate', flex: 0.75),
        AppTableColumn('Sent', flex: 0.85),
      ],
      rows: [
        for (final sale in filtered)
          AppTableRow(
            selected: selected?.invcNo == sale.invcNo,
            onTap: () => setState(() => _selectedInvcNo = sale.invcNo),
            cells: [
              SaleStatusBadge(sale: sale),
              appCell('${sale.isCreditNote ? sale.orgInvcNo : sale.invcNo}'),
              appCell('${sale.invcNo}'),
              appCell(sale.custNm),
              appCell(formatStamp(sale.salesDt)),
              appCell(formatStamp(sale.salesDt, time: true)),
              appCell(formatMoney(sale.totTaxAmt, withCurrency: false)),
              appCell(formatMoney(sale.totTaxblAmt - sale.totTaxAmt, withCurrency: false)),
              appCell(formatMoney(sale.totAmt, withCurrency: false), bold: true),
              appCell('RWF'),
              appCell('1.0000'),
              PillBadge(
                label: sale.sent ? 'Yes' : 'No',
                tone: sale.sent ? PillTone.success : PillTone.warning,
                dense: true,
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildItemsTable(List<SaleItem> items) {
    if (items.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: const EmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'No line items',
          message: 'This receipt has no items attached.',
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: AppTable(
        minWidth: 780,
        headingHeight: 42,
        rowHeight: 48,
        horizontalPadding: 14,
        columns: const [
          AppTableColumn('Seq', flex: 0.5),
          AppTableColumn('Item Code', flex: 0.95),
          AppTableColumn('Item Name', flex: 2.2),
          AppTableColumn('Quantity', flex: 0.85, numeric: true),
          AppTableColumn('Unit Price', flex: 1.0, numeric: true),
          AppTableColumn('Amount', flex: 1.05, numeric: true),
          AppTableColumn('Sales Amount', flex: 1.15, numeric: true),
          AppTableColumn('Tax Amount', flex: 1.05, numeric: true),
        ],
        rows: [
          for (final item in items)
            AppTableRow(
              cells: [
                appCell('${item.itemSeq}'),
                appCell(item.itemCd),
                appCell(item.itemNm, bold: true),
                appCell(formatQty(item.qty)),
                appCell(formatMoney(item.prc, withCurrency: false)),
                appCell(formatMoney(item.taxblAmt - item.taxAmt, withCurrency: false)),
                appCell(formatMoney(item.totAmt, withCurrency: false), bold: true),
                appCell(formatMoney(item.taxAmt, withCurrency: false)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildInfoGrid(Sale sale) {
    final fields = <({String label, String value})>[
      (label: 'Status', value: sale.statusLabel),
      (label: 'Invoice ID', value: '${sale.invcNo}'),
      (label: 'Customer', value: sale.custNm),
      (label: 'Tax Amount', value: formatMoney(sale.totTaxAmt)),
      (
        label: 'Total Amount (net)',
        value: formatMoney(sale.totTaxblAmt - sale.totTaxAmt),
      ),
      (label: 'Total Amount (incl. tax)', value: formatMoney(sale.totAmt)),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 760 ? 3 : (width >= 480 ? 2 : 1);
        const spacing = 16.0;
        final itemWidth = (width - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: 14,
          children: [
            for (final field in fields)
              SizedBox(
                width: itemWidth,
                child: InfoTile(label: field.label, value: field.value),
              ),
          ],
        );
      },
    );
  }

  Widget _buildDetail(Sale? sale) {
    if (sale == null) {
      return const AppCard(
        padding: EdgeInsets.zero,
        clip: true,
        child: EmptyState(
          icon: Icons.touch_app_outlined,
          title: 'No invoice selected',
          message:
              'Select an invoice from the list to see its details and available actions.',
        ),
      );
    }
    final canCredit = !sale.isCreditNote &&
        sale.salesSttsCd != '04' &&
        sale.salesSttsCd != '05';
    final canModify = !sale.sent;

    final goldStyle = FilledButton.styleFrom(
      backgroundColor: const Color(0xFFB6924B),
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      minimumSize: const Size(0, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    );
    final dangerStyle = OutlinedButton.styleFrom(
      foregroundColor: AppColors.danger,
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFFF3C4C4)),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      minimumSize: const Size(0, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    );
    final outlinedStyle = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      minimumSize: const Size(0, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    );
    final filledStyle = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      minimumSize: const Size(0, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    );

    final actions = <Widget>[
      OutlinedButton.icon(
        style: outlinedStyle,
        onPressed: canCredit ? () => _issueFullCredit(sale) : null,
        icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
        label: const Text('Value Credit Note'),
      ),
      OutlinedButton.icon(
        style: outlinedStyle,
        onPressed: canCredit ? () => _issuePartialCredit(sale) : null,
        icon: const Icon(Icons.undo_rounded, size: 17),
        label: const Text('Partial Credit Note'),
      ),
      FilledButton.icon(
        style: goldStyle,
        onPressed: () => showAppSnack(
          context,
          'Debit notes are not supported in the EBM 2.1 client. Issue a credit note or a new sale instead.',
        ),
        icon: const Icon(Icons.note_add_outlined, size: 17),
        label: const Text('Debit Note'),
      ),
      FilledButton.icon(
        style: filledStyle,
        onPressed: _newSale,
        icon: const Icon(Icons.add_rounded, size: 17),
        label: const Text('New'),
      ),
      OutlinedButton.icon(
        style: outlinedStyle,
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => SaleDetailDialog(sale: sale),
        ),
        icon: const Icon(Icons.visibility_outlined, size: 17),
        label: const Text('Detail'),
      ),
      OutlinedButton.icon(
        style: outlinedStyle,
        onPressed: canModify ? () => _modifySale(sale) : null,
        icon: const Icon(Icons.edit_outlined, size: 17),
        label: const Text('Modify'),
      ),
      OutlinedButton.icon(
        style: dangerStyle,
        onPressed: canModify ? () => _deleteSale(sale) : null,
        icon: const Icon(Icons.delete_outline_rounded, size: 17),
        label: const Text('Delete'),
      ),
      if (!sale.sent)
        OutlinedButton.icon(
          style: outlinedStyle,
          onPressed: () => _submitSale(sale),
          icon: const Icon(Icons.cloud_upload_outlined, size: 17),
          label: const Text('Submit'),
        ),
    ];

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final title = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Detail list',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (sale.isCreditNote) ...[
                    const SizedBox(width: 10),
                    PillBadge(
                      label: 'Refunds #${sale.orgInvcNo}',
                      tone: PillTone.purple,
                      dense: true,
                    ),
                  ],
                ],
              );
              final buttons = Wrap(
                spacing: 8,
                runSpacing: 8,
                children: actions,
              );
              if (constraints.maxWidth >= 900 && sale.isCreditNote == false) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 12),
                    buttons,
                  ],
                );
              }
              if (constraints.maxWidth >= 1040) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 12),
                    buttons,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title,
                  const SizedBox(height: 12),
                  buttons,
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          _buildInfoGrid(sale),
          const SizedBox(height: 18),
          _buildItemsTable(sale.items),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final filtered = _filtered(store);

    Sale? selected;
    for (final sale in filtered) {
      if (sale.invcNo == _selectedInvcNo) {
        selected = sale;
        break;
      }
    }
    selected ??= filtered.isEmpty ? null : filtered.first;

    final invoices = filtered
        .where((s) => !s.isCreditNote && s.salesSttsCd != '04')
        .toList();
    final totalTax = invoices.fold<double>(0, (sum, s) => sum + s.totTaxAmt);
    final totalSales = invoices.fold<double>(0, (sum, s) => sum + s.totAmt);
    final pending = filtered.where((s) => !s.sent).length;

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatsGrid(
            maxColumns: 3,
            children: [
              KpiCard(
                title: 'Total Tax (RWF)',
                value: formatMoney(totalTax, withCurrency: false),
              ),
              KpiCard(
                title: 'Total (RWF)',
                value: formatMoney(totalSales, withCurrency: false),
              ),
              KpiCard(
                title: 'Invoices',
                value: formatNumber(invoices.length),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                LabeledField(
                  label: 'Date from',
                  child: AppDateField(
                    width: 148,
                    value: _from,
                    onChanged: (date) => setState(() => _from = date),
                  ),
                ),
                LabeledField(
                  label: 'Date to',
                  child: AppDateField(
                    width: 148,
                    value: _to,
                    onChanged: (date) => setState(() => _to = date),
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: LabeledField(
                    label: 'Invoice',
                    child: AppInput(
                      controller: _searchController,
                      hint: 'Search invoice no.',
                      prefixIcon: Icons.search_rounded,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: LabeledField(
                    label: 'Status',
                    child: AppDropdown<String>(
                      value: _status,
                      items: dropdownOptions([
                        for (final status in AppStore.statusFilters)
                          (value: status, label: status),
                      ]),
                      onChanged: (value) => setState(() => _status = value ?? 'All'),
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => setState(() {}),
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('Search'),
                ),
                OutlinedButton.icon(
                  onPressed: _showZReport,
                  icon: const Icon(Icons.summarize_outlined, size: 18),
                  label: const Text('Z Report'),
                ),
                OutlinedButton.icon(
                  onPressed: exportSalesReport,
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: const Text('Sales Rpt'),
                ),
                Tooltip(
                  message: pending == 0
                      ? 'All receipts in view are already sent to RRA'
                      : '$pending receipt(s) awaiting submission to RRA',
                  child: OutlinedButton.icon(
                    onPressed: _sendAll,
                    icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                    label: Text(
                      pending == 0 ? 'Send to RRA' : 'Send to RRA ($pending)',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: _buildTable(selected: selected, filtered: filtered),
          ),
          const SizedBox(height: 16),
          _buildDetail(selected),
        ],
      ),
    );
  }
}
