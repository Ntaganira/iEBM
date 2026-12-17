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

/// Sales management: KPI cards, filters, invoice list, detail/action panel and
/// the EBM operations (credit notes, modify, delete, submit, Z report).
class SalesPage extends StatefulWidget {
  const SalesPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage> {
  String _status = 'All';
  String _taxType = 'All';
  DateTime? _from;
  DateTime? _to;
  final TextEditingController _searchController = TextEditingController();
  int? _selectedInvcNo;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _resetFilters() {
    setState(() {
      _status = 'All';
      _taxType = 'All';
      _from = null;
      _to = null;
      _searchController.clear();
    });
  }

  List<Sale> _filtered(AppStore store) => store.filterSales(
        from: _from,
        to: _to,
        status: _status,
        taxType: _taxType,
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

  Future<void> _copySalesReport() async {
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
      '${filtered.length} invoice(s) copied to clipboard as CSV.',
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
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: appDataTable(
        numericColumns: const {5},
        columns: const [
          'Invoice',
          'Date',
          'Customer',
          'TIN',
          'Tax Type',
          'Amount',
          'Status',
        ],
        rows: [
          for (final sale in filtered)
            DataRow(
              key: ValueKey(sale.invcNo),
              color: WidgetStateProperty.resolveWith((states) {
                if (selected?.invcNo == sale.invcNo) return AppColors.selectedRow;
                if (states.contains(WidgetState.hovered)) {
                  return const Color(0xFFF6F9FD);
                }
                return Colors.white;
              }),
              onSelectChanged: (_) =>
                  setState(() => _selectedInvcNo = sale.invcNo),
              cells: [
                DataCell(
                  Text(
                    '#${sale.invcNo}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                DataCell(Text(formatStamp(sale.salesDt))),
                DataCell(
                  SizedBox(
                    width: 190,
                    child: Text(
                      sale.custNm,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                DataCell(Text(sale.custTin)),
                DataCell(Text(sale.rateLabel)),
                DataCell(
                  Text(
                    formatMoney(sale.totAmt),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                DataCell(SaleStatusBadge(sale: sale)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildItemsTable(List<SaleItem> items) {
    return Container(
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
            for (final item in items)
              DataRow(
                cells: [
                  DataCell(Text('${item.itemSeq}')),
                  DataCell(
                    SizedBox(
                      width: 180,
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
                  DataCell(Text(formatMoney(item.prc, withCurrency: false))),
                  DataCell(Text(item.taxTyCd)),
                  DataCell(
                    Text(
                      formatMoney(item.taxblAmt - item.taxAmt, withCurrency: false),
                    ),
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
      backgroundColor: AppColors.gold,
      foregroundColor: AppColors.navyDeep,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      minimumSize: const Size(0, 46),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
    );
    final dangerStyle = OutlinedButton.styleFrom(
      foregroundColor: AppColors.danger,
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFFF3C4C4)),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      minimumSize: const Size(0, 46),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
    );

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sale.isCreditNote
                ? 'Credit Note #${sale.invcNo}'
                : 'Invoice #${sale.invcNo}',
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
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
                  label: 'Pending VSDC',
                  tone: PillTone.warning,
                  dense: true,
                ),
              if (sale.isCreditNote && sale.orgInvcNo > 0)
                PillBadge(
                  label: 'Refunds #${sale.orgInvcNo}',
                  tone: PillTone.purple,
                  dense: true,
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: canCredit ? () => _issueFullCredit(sale) : null,
                icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
                label: const Text('Value Credit Note'),
              ),
              OutlinedButton.icon(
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
                onPressed: _newSale,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('New'),
              ),
              OutlinedButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => SaleDetailDialog(sale: sale),
                ),
                icon: const Icon(Icons.visibility_outlined, size: 17),
                label: const Text('Detail'),
              ),
              OutlinedButton.icon(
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
                  onPressed: () => _submitSale(sale),
                  icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                  label: const Text('Submit'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 12,
            children: [
              InfoTile(label: 'Customer', value: sale.custNm, width: 220),
              InfoTile(label: 'Customer TIN', value: sale.custTin),
              InfoTile(
                label: 'Payment',
                value: paymentTypeLabel(sale.pmtTyCd),
              ),
              InfoTile(label: 'Sales Date', value: formatStamp(sale.salesDt)),
              InfoTile(
                label: 'Submitted',
                value: sale.sent ? formatStamp(sale.sentDt, time: true) : 'Not yet',
              ),
              InfoTile(label: 'Tax Type', value: sale.rateLabel, width: 110),
              if (sale.remark.isNotEmpty)
                InfoTile(label: 'Remark', value: sale.remark, width: 260),
            ],
          ),
          const SizedBox(height: 14),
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
          const SizedBox(height: 14),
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
    final creditCount = filtered.where((s) => s.isCreditNote).length;
    final totalSales = invoices.fold<double>(0, (sum, s) => sum + s.totAmt);
    final pending = filtered.where((s) => !s.sent).length;

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Sales Management',
            subtitle:
                'Issue EBM invoices, handle credit notes and submit receipts to RRA VSDC',
            actions: [
              OutlinedButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Back'),
              ),
              FilledButton.icon(
                onPressed: _newSale,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Sale'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          StatsGrid(
            maxColumns: 3,
            children: [
              StatCard(
                title: 'Total Sales',
                value: formatMoney(totalSales),
                caption: 'Approved + pending invoices',
                icon: Icons.payments_outlined,
                accent: AppColors.navy,
              ),
              StatCard(
                title: 'Invoices',
                value: '${invoices.length}',
                caption: '$creditCount credit note(s) in view',
                icon: Icons.receipt_long_outlined,
                accent: AppColors.info,
              ),
              StatCard(
                title: 'Pending Sync',
                value: '$pending',
                caption: 'Not yet submitted to RRA',
                icon: Icons.cloud_upload_outlined,
                accent: AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 18),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.tune_rounded, size: 17, color: AppColors.muted),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Filter invoices',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _resetFilters,
                      icon: const Icon(Icons.restart_alt_rounded, size: 17),
                      label: const Text('Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    SizedBox(
                      width: 150,
                      child: LabeledField(
                        label: 'Status',
                        child: AppDropdown<String>(
                          value: _status,
                          items: dropdownOptions([
                            for (final status in AppStore.statusFilters)
                              (value: status, label: status),
                          ]),
                          onChanged: (value) =>
                              setState(() => _status = value ?? 'All'),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 170,
                      child: LabeledField(
                        label: 'Tax Type',
                        child: AppDropdown<String>(
                          value: _taxType,
                          items: dropdownOptions([
                            for (final type in const ['All', 'A', 'B', 'C', 'D'])
                              (
                                value: type,
                                label: type == 'All'
                                    ? 'All tax types'
                                    : taxTypeLabel(type),
                              ),
                          ]),
                          onChanged: (value) =>
                              setState(() => _taxType = value ?? 'All'),
                        ),
                      ),
                    ),
                    LabeledField(
                      label: 'From Date',
                      child: AppDateField(
                        value: _from,
                        onChanged: (date) => setState(() => _from = date),
                      ),
                    ),
                    LabeledField(
                      label: 'To Date',
                      child: AppDateField(
                        value: _to,
                        onChanged: (date) => setState(() => _to = date),
                      ),
                    ),
                    SizedBox(
                      width: 210,
                      child: LabeledField(
                        label: 'Search',
                        child: AppInput(
                          controller: _searchController,
                          hint: 'Invoice, customer or TIN',
                          prefixIcon: Icons.search_rounded,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1),
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _showZReport,
                      icon: const Icon(Icons.summarize_outlined, size: 17),
                      label: const Text('Z Report'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _copySalesReport,
                      icon: const Icon(Icons.table_chart_outlined, size: 17),
                      label: const Text('Sales Rpt'),
                    ),
                    FilledButton.icon(
                      onPressed: _sendAll,
                      icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                      label: const Text('Send to RRA'),
                    ),
                    if (pending > 0)
                      Text(
                        '$pending invoice(s) awaiting submission',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                  child: Row(
                    children: [
                      const Text(
                        'Invoices',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      PillBadge(
                        label: '${filtered.length}',
                        tone: PillTone.neutral,
                        dense: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${invoices.length} sales · $creditCount credit notes',
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                _buildTable(selected: selected, filtered: filtered),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _buildDetail(selected),
        ],
      ),
    );
  }
}
