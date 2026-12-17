import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../sales/sale_status_badge.dart';

/// Landing page after sign-in: EBM sales overview, filters, key figures and
/// the most recent transactions.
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
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _resetFilters() {
    setState(() {
      _taxType = 'All';
      _from = null;
      _to = null;
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final filtered = store.filterSales(
      from: _from,
      to: _to,
      taxType: _taxType,
      query: _searchController.text,
    );
    final invoices =
        filtered.where((s) => !s.isCreditNote && !s.isCanceled).toList();
    final totalSales = invoices.fold<double>(0, (sum, s) => sum + s.totAmt);
    final taxCollected = invoices.fold<double>(0, (sum, s) => sum + s.totTaxAmt);
    final pending = filtered.where((s) => !s.sent).length;
    final creditNotes = filtered.where((s) => s.isCreditNote).length;
    final stockUnits = store.items.fold<double>(0, (sum, i) => sum + i.stock);

    final recent = [...filtered]..sort((a, b) => b.invcNo.compareTo(a.invcNo));
    final recentTop = recent.take(8).toList();

    final stats = [
      StatCard(
        title: 'Total Sales',
        value: formatMoney(totalSales),
        caption: 'Invoices in view',
        icon: Icons.payments_outlined,
        accent: AppColors.navy,
      ),
      StatCard(
        title: 'Total Invoices',
        value: '${invoices.length}',
        caption: 'Approved + pending',
        icon: Icons.receipt_long_outlined,
        accent: AppColors.info,
      ),
      StatCard(
        title: 'Pending Sync',
        value: '$pending',
        caption: 'Awaiting VSDC upload',
        icon: Icons.cloud_upload_outlined,
        accent: AppColors.warning,
      ),
      StatCard(
        title: 'Credit Notes',
        value: '$creditNotes',
        caption: 'Refund receipts issued',
        icon: Icons.undo_rounded,
        accent: AppColors.purple,
      ),
      StatCard(
        title: 'Tax Collected',
        value: formatMoney(taxCollected),
        caption: 'VAT included (18%)',
        icon: Icons.account_balance_outlined,
        accent: AppColors.success,
      ),
      StatCard(
        title: 'Items in Stock',
        value: formatNumber(stockUnits),
        caption: '${store.items.length} active items',
        icon: Icons.inventory_2_outlined,
        accent: AppColors.navySoft,
      ),
    ];

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Dashboard',
            subtitle: 'Overview of your EBM sales, tax and sync status',
            actions: [
              OutlinedButton.icon(
                onPressed: _resetFilters,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Refresh'),
              ),
              FilledButton.icon(
                onPressed: widget.onOpenSales,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Sale'),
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
                        'Filter transactions',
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
                      label: const Text('Clear filters'),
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
                      width: 180,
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
                      width: 240,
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
              ],
            ),
          ),
          const SizedBox(height: 18),
          StatsGrid(children: stats),
          const SizedBox(height: 18),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Recent transactions',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: widget.onOpenSales,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('View all'),
                            SizedBox(width: 2),
                            Icon(Icons.arrow_forward_rounded, size: 16),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                if (recentTop.isEmpty)
                  const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No transactions found',
                    message: 'Adjust the filters or create your first invoice.',
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: appDataTable(
                      numericColumns: const {4},
                      columns: const [
                        'Invoice',
                        'Date',
                        'Customer',
                        'Tax Type',
                        'Amount',
                        'Status',
                      ],
                      rows: [
                        for (final sale in recentTop)
                          DataRow(
                            key: ValueKey(sale.invcNo),
                            onSelectChanged: (_) => widget.onOpenSales(),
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
                              DataCell(Text(sale.rateLabel)),
                              DataCell(Text(formatMoney(sale.totAmt))),
                              DataCell(SaleStatusBadge(sale: sale)),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
