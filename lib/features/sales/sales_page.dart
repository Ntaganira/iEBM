import 'package:flutter/material.dart';

import '../../core/rbac/app_permissions.dart';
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
/// invoice ledger, invoice detail modal and the EBM operations (credit notes,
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
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.posUse)) {
      showAppSnack(context, 'You do not have permission to create sales.');
      return;
    }
    final sale = await showDialog<Sale>(
      context: context,
      builder: (_) => const NewSaleDialog(),
    );
    if (!mounted || sale == null) return;
    await openInvoicePreview(context, sale);
    if (!mounted) return;
    showAppSnack(
      context,
      'Invoice #${sale.invcNo} created for ${_saleMoney(sale, sale.totAmt, withCurrency: true)} — pending VSDC submission.',
    );
  }

  Future<void> _issueFullCredit(Sale sale) async {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.salesManage)) {
      showAppSnack(context, 'You do not have permission to manage sales.');
      return;
    }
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
    showAppSnack(
      context,
      'Credit note #${credit.invcNo} issued for invoice #${sale.invcNo}.',
    );
  }

  Future<void> _issuePartialCredit(Sale sale) async {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.salesManage)) {
      showAppSnack(context, 'You do not have permission to manage sales.');
      return;
    }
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
    showAppSnack(
      context,
      'Partial credit note #${credit.invcNo} issued for invoice #${sale.invcNo}.',
    );
  }

  Future<void> _modifySale(Sale sale) async {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.salesManage)) {
      showAppSnack(context, 'You do not have permission to manage sales.');
      return;
    }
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
    if (!store.hasPermission(AppPermission.salesManage)) {
      showAppSnack(context, 'You do not have permission to manage sales.');
      return;
    }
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
    showAppSnack(context, 'Invoice #${sale.invcNo} deleted.');
  }

  Future<void> _submitSale(Sale sale) async {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.salesSubmit)) {
      showAppSnack(context, 'You do not have permission to submit sales.');
      return;
    }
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
    if (!store.hasPermission(AppPermission.salesSubmit)) {
      showAppSnack(context, 'You do not have permission to submit sales.');
      return;
    }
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
    if (!store.hasPermission(AppPermission.salesExport)) {
      showAppSnack(context, 'You do not have permission to export sales reports.');
      return;
    }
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
    if (!store.hasPermission(AppPermission.salesExport)) {
      showAppSnack(context, 'You do not have permission to export sales reports.');
      return;
    }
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
    if (!store.hasPermission(AppPermission.salesExport)) {
      showAppSnack(context, 'You do not have permission to export sales reports.');
      return;
    }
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

  Future<void> _openInvoiceDetails(Sale sale) async {
    final store = StoreScope.of(context);
    final canManage = store.hasPermission(AppPermission.salesManage);
    final canSubmit = store.hasPermission(AppPermission.salesSubmit);
    final canCreate = store.hasPermission(AppPermission.posUse);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => SaleDetailDialog(
        sale: sale,
        onNewSale: canCreate
            ? () async {
                Navigator.of(dialogContext).pop();
                await _newSale();
              }
            : null,
        onFullCredit: canManage
            ? () async {
                Navigator.of(dialogContext).pop();
                await _issueFullCredit(sale);
              }
            : null,
        onPartialCredit: canManage
            ? () async {
                Navigator.of(dialogContext).pop();
                await _issuePartialCredit(sale);
              }
            : null,
        onDebitNote: () => showAppSnack(
          context,
          'Debit notes are not supported in the EBM 2.1 client. Issue a credit note or a new sale instead.',
        ),
        onModify: canManage
            ? () async {
                Navigator.of(dialogContext).pop();
                await _modifySale(sale);
              }
            : null,
        onDelete: canManage
            ? () async {
                Navigator.of(dialogContext).pop();
                await _deleteSale(sale);
              }
            : null,
        onSubmit: canSubmit
            ? () async {
                Navigator.of(dialogContext).pop();
                await _submitSale(sale);
              }
            : null,
      ),
    );
  }

  Widget _buildTable({required List<Sale> filtered}) {
    if (filtered.isEmpty) {
      return const EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No invoices match these filters',
        message: 'Clear the filters or create a new sale to get started.',
      );
    }
    return AppTable(
      minWidth: 1260,
      paginationResetKey:
          '$_status|${_from?.millisecondsSinceEpoch ?? ''}|${_to?.millisecondsSinceEpoch ?? ''}|${_searchController.text.trim().toLowerCase()}',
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
            onTap: () => _openInvoiceDetails(sale),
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

  Widget _buildFilterCard() {
    final store = StoreScope.of(context);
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
            if (store.hasPermission(AppPermission.salesExport)) ...[
              OutlinedButton(
                onPressed: _showZReport,
                child: const Text('Z Report'),
              ),
              OutlinedButton(
                onPressed: exportSalesReport,
                child: const Text('Sales Rpt'),
              ),
            ],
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
            child: _buildTable(filtered: filtered),
          ),
        ],
      ),
    );
  }
}
