import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/tax_engine.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../../shared/widgets/vsdc_queue_card.dart';
import '../invoices/invoice_preview_screen.dart';
import 'sale_dialogs.dart';
import 'sale_status_badge.dart';

String _saleMoney(Sale sale, num value, {bool withCurrency = false}) =>
    formatMoney(
      value,
      withCurrency: withCurrency,
      currencySymbol: sale.effectiveCurrencySymbol,
      decimalDigits: sale.effectiveCurrencyPrecision,
    );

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

  Future<void> newSale() => _newSale();

  Future<void> showZReport() => _showZReport();

  void sendAll() {
    _sendAll();
  }

  Future<void> _newSale() async {
    final sale = await showDialog<Sale>(
      context: context,
      builder: (_) => const NewSaleDialog(),
    );
    if (!mounted || sale == null) return;
    setState(() => _selectedInvcNo = sale.invcNo);
    await openInvoicePreview(context, sale);
    if (!mounted) return;
    showAppSnack(
      context,
      'Invoice #${sale.invcNo} created for ${_saleMoney(sale, sale.totAmt, withCurrency: true)} — pending VSDC submission.',
    );
  }

  Future<void> _issueFullCredit(Sale sale) async {
    final store = StoreScope.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Issue value credit note?',
      message:
          'A full credit note for invoice #${sale.invcNo} (${_saleMoney(sale, sale.totAmt, withCurrency: true)}) will be created, stock will be restored and the original invoice marked Refunded.',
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

  Future<void> _submitSale(Sale sale) async {
    final store = StoreScope.of(context);
    final summary = await store.syncPendingVsdc(invcNo: sale.invcNo);
    if (!mounted) return;
    if (summary.attempted == 0) {
      showAppSnack(
        context,
        'Invoice #${sale.invcNo} was already submitted to RRA.',
      );
      return;
    }
    if (summary.submitted > 0 && summary.failed == 0) {
      showAppSnack(
        context,
        'Invoice #${sale.invcNo} submitted to RRA VSDC — marked Approved.',
      );
      return;
    }
    final error = store.vsdcLastError;
    showAppSnack(
      context,
      error == null
          ? 'Invoice #${sale.invcNo} could not be submitted to RRA VSDC.'
          : 'Invoice #${sale.invcNo}: $error',
    );
  }

  Future<void> _sendAll() async {
    final store = StoreScope.of(context);
    final summary = await store.syncPendingVsdc();
    if (!mounted) return;
    if (summary.attempted == 0) {
      showAppSnack(
        context,
        'All receipts in the ledger are already submitted to RRA.',
      );
      return;
    }
    if (summary.failed == 0) {
      showAppSnack(
        context,
        'Submitted ${summary.submitted} receipt(s) to RRA VSDC — pending invoices marked Approved.',
      );
      return;
    }
    final error = store.vsdcLastError;
    if (summary.submitted > 0) {
      showAppSnack(
        context,
        'Submitted ${summary.submitted} receipt(s); ${summary.failed} failed'
        '${error == null ? '.' : ': $error'}',
      );
      return;
    }
    showAppSnack(
      context,
      error == null
          ? 'VSDC submission failed for ${summary.failed} receipt(s).'
          : 'VSDC submission failed: $error',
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
            sale.receiptTypeDisplay,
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
            sale.receiptTypeDisplay,
            formatStamp(sale.salesDt),
            formatStamp(sale.salesDt, time: true),
            sale.custNm,
            sale.custTin,
            sale.rateLabel,
            TaxEngine.round2(sale.totTaxblAmt - sale.totTaxAmt),
            sale.totTaxAmt,
            sale.totAmt,
            sale.effectiveCurrencyCode,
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
              appCell(_saleMoney(sale, sale.totTaxAmt)),
              appCell(_saleMoney(sale, sale.totTaxblAmt - sale.totTaxAmt)),
              appCell(_saleMoney(sale, sale.totAmt), bold: true),
              appCell(sale.effectiveCurrencyCode),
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

  Widget _buildItemsTable(List<SaleItem> items, Sale sale) {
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
                appCell(_saleMoney(sale, item.prc)),
                appCell(_saleMoney(sale, item.taxblAmt - item.taxAmt)),
                appCell(_saleMoney(sale, item.totAmt), bold: true),
                appCell(_saleMoney(sale, item.taxAmt)),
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
      (
        label: 'Tax Amount',
        value: _saleMoney(sale, sale.totTaxAmt, withCurrency: true),
      ),
      (
        label: 'Total Amount',
        value: _saleMoney(
          sale,
          sale.totTaxblAmt - sale.totTaxAmt,
          withCurrency: true,
        ),
      ),
      (
        label: 'Total Amount (incl. tax)',
        value: _saleMoney(sale, sale.totAmt, withCurrency: true),
      ),
      if (sale.rcptNo > 0)
        (label: 'VSDC Receipt No', value: '${sale.rcptNo}'),
      if (sale.vsdcRcptPbctDate.isNotEmpty)
        (
          label: 'VSDC Receipt Date',
          value: formatStamp(sale.vsdcRcptPbctDate, time: true),
        ),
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
    final store = StoreScope.of(context);
    final queueEntry = store.queueEntryForSale(sale.invcNo);
    final inFlight = queueEntry?.status == VsdcQueueStatus.inFlight;
    final canCredit = !sale.isCreditNote &&
        sale.salesSttsCd != '04' &&
        sale.salesSttsCd != '05';
    final canModify = !sale.sent && !inFlight;

    final primaryStyle = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      minimumSize: const Size(0, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    );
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

    final actions = <Widget>[
      FilledButton.icon(
        style: primaryStyle,
        onPressed: () => openInvoicePreview(context, sale),
        icon: const Icon(Icons.receipt_long_rounded, size: 17),
        label: const Text('Preview Invoice'),
      ),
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
      OutlinedButton.icon(
        style: outlinedStyle,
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
          onPressed: inFlight ? null : () => _submitSale(sale),
          icon: inFlight
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_upload_outlined, size: 17),
          label: Text(
            inFlight
                ? 'Submitting…'
                : queueEntry?.status == VsdcQueueStatus.failed
                    ? 'Retry Submission'
                    : 'Submit',
          ),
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
              if (constraints.maxWidth < 680) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  title,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: actions,
                    ),
                  ),
                ],
              );
            },
          ),
          if (!sale.sent &&
              (inFlight ||
                  (queueEntry?.lastError.trim().isNotEmpty ?? false))) ...[
            const SizedBox(height: 14),
            if (inFlight)
              const InlineMessage(
                message: 'Submitting invoice to VSDC…',
                isError: false,
              )
            else
              InlineMessage(message: 'VSDC: ${queueEntry!.lastError.trim()}'),
          ],
          const SizedBox(height: 18),
          _buildInfoGrid(sale),
          const SizedBox(height: 18),
          _buildItemsTable(sale.items, sale),
        ],
      ),
    );
  }

  Widget _buildFilterCard() {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 920;
          final from = LabeledField(
            label: 'Date from',
            child: AppDateField(
              width: wide ? null : 148,
              value: _from,
              onChanged: (date) => setState(() => _from = date),
            ),
          );
          final to = LabeledField(
            label: 'Date to',
            child: AppDateField(
              width: wide ? null : 148,
              value: _to,
              onChanged: (date) => setState(() => _to = date),
            ),
          );
          final invoice = LabeledField(
            label: 'Invoice',
            child: AppInput(
              controller: _searchController,
              hint: 'Search invoice no.',
              prefixIcon: Icons.search_rounded,
              onChanged: (_) => setState(() {}),
            ),
          );
          final status = LabeledField(
            label: 'Status',
            child: AppDropdown<String>(
              value: _status,
              items: dropdownOptions([
                for (final item in AppStore.statusFilters)
                  (value: item, label: item),
              ]),
              onChanged: (value) => setState(() => _status = value ?? 'All'),
            ),
          );
          final actions = <Widget>[
            FilledButton.icon(
              onPressed: () => setState(() {}),
              icon: const Icon(Icons.search_rounded, size: 18),
              label: const Text('Search'),
            ),
            OutlinedButton(
              onPressed: _showZReport,
              child: const Text('Z Report'),
            ),
            OutlinedButton(
              onPressed: exportSalesReport,
              child: const Text('Sales Rpt'),
            ),
          ];
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SizedBox(width: 144, child: from),
                const SizedBox(width: 12),
                SizedBox(width: 144, child: to),
                const SizedBox(width: 12),
                Expanded(child: invoice),
                const SizedBox(width: 12),
                SizedBox(width: 132, child: status),
                const SizedBox(width: 12),
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  actions[i],
                ],
              ],
            );
          }
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              from,
              to,
              SizedBox(width: 190, child: invoice),
              SizedBox(width: 140, child: status),
              ...actions,
            ],
          );
        },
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
    final currency = store.defaultCurrency;
    final currencyLabel = currency.code.trim().isEmpty
        ? currency.symbol
        : currency.code;
    String formatTotal(num value) => formatMoney(
          value,
          withCurrency: false,
          currencySymbol: currency.symbol,
          decimalDigits: currency.decimalPrecision,
        );

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatsGrid(
            maxColumns: 3,
            children: [
              KpiCard(
                title: 'Total Tax ($currencyLabel)',
                value: formatTotal(totalTax),
              ),
              KpiCard(
                title: 'Total ($currencyLabel)',
                value: formatTotal(totalSales),
              ),
              KpiCard(
                title: 'Invoices',
                value: formatNumber(invoices.length),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const VsdcQueueCard(),
          const SizedBox(height: 16),
          _buildFilterCard(),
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
