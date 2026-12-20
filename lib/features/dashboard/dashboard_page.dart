import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../sales/sale_status_badge.dart';

/// Landing page after sign-in (mockup page 2): background filter row,
/// six overview stat cards and the most recent EBM receipts.
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.onOpenSales});

  final VoidCallback onOpenSales;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  String _taxType = 'All';
  DateTime? _from;
  DateTime? _to;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final filtered = store.filterSales(
      from: _from,
      to: _to,
      taxType: _taxType,
    );
    final invoices =
        filtered.where((s) => !s.isCreditNote && !s.isCanceled).toList();
    final totalSales = invoices.fold<double>(0, (sum, s) => sum + s.totAmt);
    final taxCollected = invoices.fold<double>(0, (sum, s) => sum + s.totTaxAmt);
    final pending = filtered.where((s) => !s.sent).length;
    final creditNotes = filtered.where((s) => s.isCreditNote).length;

    final recent = [...filtered]..sort((a, b) => b.invcNo.compareTo(a.invcNo));
    final recentTop = recent.take(6).toList();

    final stats = [
      StatCard(
        title: 'Total Sales',
        currency: 'RWF',
        value: formatMoney(totalSales, withCurrency: false),
        caption: 'invoices in view',
        captionLeading: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Text(
              '▲',
              style: TextStyle(fontSize: 9, color: AppColors.success, height: 1.2),
            ),
            SizedBox(width: 4),
            Text(
              'Approved',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.success,
              ),
            ),
          ],
        ),
        icon: Icons.receipt_long_outlined,
        accent: AppColors.info,
      ),
      StatCard(
        title: 'Value of Tax',
        currency: 'RWF',
        value: formatMoney(taxCollected, withCurrency: false),
        caption: 'VAT 18% on taxable sales',
        icon: Icons.account_balance_outlined,
        accent: AppColors.gold,
      ),
      StatCard(
        title: 'Debit Notes',
        currency: 'RWF',
        value: '0.00',
        caption: 'No debit notes issued',
        icon: Icons.note_add_outlined,
        accent: AppColors.warning,
      ),
      StatCard(
        title: 'Number of Invoices',
        value: formatNumber(invoices.length),
        caption: 'Across all customers',
        icon: Icons.receipt_outlined,
        accent: AppColors.success,
      ),
      StatCard(
        title: 'Number of Credit Notes',
        value: formatNumber(creditNotes),
        caption: creditNotes == 0 ? 'No credit notes issued' : 'Refund receipts issued',
        icon: Icons.undo_rounded,
        accent: AppColors.danger,
      ),
      StatCard(
        title: 'Pending Submission',
        value: formatNumber(pending),
        caption: 'Not yet sent to RRA',
        icon: Icons.cloud_upload_outlined,
        accent: AppColors.purple,
      ),
    ];

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              final taxType = LabeledField(
                label: 'Tax Type',
                child: AppDropdown<String>(
                  value: _taxType,
                  items: dropdownOptions([
                    for (final type in const ['All', 'A', 'B', 'C', 'D'])
                      (
                        value: type,
                        label: type == 'All' ? 'All tax types' : taxTypeLabel(type),
                      ),
                  ]),
                  onChanged: (value) => setState(() => _taxType = value ?? 'All'),
                ),
              );
              final from = LabeledField(
                label: 'From',
                child: AppDateField(
                  value: _from,
                  width: wide ? null : 160,
                  onChanged: (date) => setState(() => _from = date),
                ),
              );
              final to = LabeledField(
                label: 'To',
                child: AppDateField(
                  value: _to,
                  width: wide ? null : 160,
                  onChanged: (date) => setState(() => _to = date),
                ),
              );
              final search = FilledButton.icon(
                onPressed: () => setState(() {}),
                icon: const Icon(Icons.search_rounded, size: 18),
                label: const Text('Search'),
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: taxType),
                    const SizedBox(width: 12),
                    Expanded(child: from),
                    const SizedBox(width: 12),
                    Expanded(child: to),
                    const SizedBox(width: 12),
                    search,
                  ],
                );
              }
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  SizedBox(width: 190, child: taxType),
                  from,
                  to,
                  search,
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          StatsGrid(maxColumns: 3, children: stats),
          const SizedBox(height: 20),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Recent transactions',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed: widget.onOpenSales,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: const Text('View all'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                if (recentTop.isEmpty)
                  const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No transactions found',
                    message: 'Adjust the filters or open Sales Management to create an invoice.',
                  )
                else
                  AppTable(
                    minWidth: 880,
                    columns: const [
                      AppTableColumn('Status', flex: 1.25),
                      AppTableColumn('Invoice', flex: 1.05),
                      AppTableColumn('Customer', flex: 2.0),
                      AppTableColumn('Date', flex: 1.05),
                      AppTableColumn('Tax', flex: 1.05, numeric: true),
                      AppTableColumn('Total (RWF)', flex: 1.3, numeric: true),
                      AppTableColumn('Sent to RRA', flex: 0.95),
                    ],
                    rows: [
                      for (final sale in recentTop)
                        AppTableRow(
                          onTap: widget.onOpenSales,
                          cells: [
                            SaleStatusBadge(sale: sale),
                            appCell('#${sale.invcNo}', bold: true),
                            appCell(sale.custNm),
                            appCell(formatStamp(sale.salesDt)),
                            appCell(formatMoney(sale.totTaxAmt, withCurrency: false)),
                            appCell(formatMoney(sale.totAmt, withCurrency: false), bold: true),
                            PillBadge(
                              label: sale.sent ? 'Sent' : 'Pending',
                              tone: sale.sent ? PillTone.success : PillTone.warning,
                              dense: true,
                            ),
                          ],
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
