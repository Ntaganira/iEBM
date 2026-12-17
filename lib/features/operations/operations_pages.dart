import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

PillTone _statusTone(String status) {
  final normalized = status.toLowerCase();
  if (normalized == 'accepted' || normalized == 'cleared' || normalized == 'in stock') {
    return PillTone.success;
  }
  if (normalized.contains('pending') || normalized == 'low stock') {
    return PillTone.warning;
  }
  if (normalized == 'out of stock') return PillTone.danger;
  return PillTone.neutral;
}

// -----------------------------------------------------------------------------
// Purchases
// -----------------------------------------------------------------------------

/// Supplier invoices accepted from the RRA VSDC purchase ledger.
class PurchasesPage extends StatelessWidget {
  const PurchasesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final totalValue =
        store.purchases.fold<double>(0, (sum, purchase) => sum + purchase.totAmt);
    final totalVat =
        store.purchases.fold<double>(0, (sum, purchase) => sum + purchase.taxAmt);

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Purchase Management',
            subtitle: 'Supplier invoices recorded for input VAT (selectTrnsPurchaseList)',
            actions: [
              OutlinedButton.icon(
                onPressed: () => showAppSnack(
                  context,
                  'Purchase list is up to date with VSDC.',
                ),
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: const Text('Sync Purchases'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          StatsGrid(
            maxColumns: 3,
            children: [
              StatCard(
                title: 'Purchases',
                value: '${store.purchases.length}',
                caption: 'Supplier invoices on record',
                icon: Icons.shopping_cart_outlined,
                accent: AppColors.navy,
              ),
              StatCard(
                title: 'Purchase Value',
                value: formatMoney(totalValue),
                caption: 'VAT inclusive',
                icon: Icons.payments_outlined,
                accent: AppColors.info,
              ),
              StatCard(
                title: 'Input VAT',
                value: formatMoney(totalVat),
                caption: 'Claimable from suppliers',
                icon: Icons.account_balance_outlined,
                accent: AppColors.success,
              ),
            ],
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
                        'Supplier invoices',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      PillBadge(
                        label: '${store.purchases.length}',
                        tone: PillTone.neutral,
                        dense: true,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: appDataTable(
                    numericColumns: const {4, 5, 6},
                    columns: const [
                      'Supplier',
                      'Supplier TIN',
                      'Invoice No',
                      'Date',
                      'Taxable',
                      'VAT',
                      'Total',
                      'Status',
                    ],
                    rows: [
                      for (final purchase in store.purchases)
                        DataRow(
                          cells: [
                            DataCell(
                              SizedBox(
                                width: 200,
                                child: Text(
                                  purchase.spplrNm,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                            DataCell(Text(purchase.spplrTin)),
                            DataCell(
                              Text(
                                purchase.invcNo,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            DataCell(Text(formatStamp(purchase.pchsDt))),
                            DataCell(
                              Text(formatMoney(purchase.taxblAmt, withCurrency: false)),
                            ),
                            DataCell(Text(formatMoney(purchase.taxAmt, withCurrency: false))),
                            DataCell(
                              Text(
                                formatMoney(purchase.totAmt),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            DataCell(
                              PillBadge(
                                label: purchase.status,
                                tone: _statusTone(purchase.status),
                                dense: true,
                              ),
                            ),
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

// -----------------------------------------------------------------------------
// Imports
// -----------------------------------------------------------------------------

/// Import declarations that can be linked to purchase invoice items.
class ImportsPage extends StatelessWidget {
  const ImportsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final totalValue =
        store.imports.fold<double>(0, (sum, item) => sum + item.value);
    final pending = store.imports
        .where((item) => item.status.toLowerCase() != 'cleared')
        .length;

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Import Management',
            subtitle: 'Customs declarations attached to purchase items (selectImportItemList)',
          ),
          const SizedBox(height: 18),
          const InlineMessage(
            message:
                'Import item details received from Rwanda Customs are matched with purchase invoices before VSDC submission.',
            isError: false,
          ),
          const SizedBox(height: 18),
          StatsGrid(
            maxColumns: 3,
            children: [
              StatCard(
                title: 'Declarations',
                value: '${store.imports.length}',
                caption: 'Import items on record',
                icon: Icons.local_shipping_outlined,
                accent: AppColors.navy,
              ),
              StatCard(
                title: 'Declared Value',
                value: formatMoney(totalValue),
                caption: 'Customs value (RWF)',
                icon: Icons.payments_outlined,
                accent: AppColors.info,
              ),
              StatCard(
                title: 'Pending Clearance',
                value: '$pending',
                caption: 'Awaiting customs release',
                icon: Icons.hourglass_bottom_rounded,
                accent: AppColors.warning,
              ),
            ],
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
                        'Import items',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      PillBadge(
                        label: '${store.imports.length}',
                        tone: PillTone.neutral,
                        dense: true,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: appDataTable(
                    numericColumns: const {2, 4},
                    columns: const [
                      'Declaration No',
                      'Item',
                      'Qty',
                      'Unit',
                      'Value',
                      'Status',
                    ],
                    rows: [
                      for (final item in store.imports)
                        DataRow(
                          cells: [
                            DataCell(
                              Text(
                                item.declarationNo,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            DataCell(
                              SizedBox(
                                width: 220,
                                child: Text(
                                  item.itemNm,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                            DataCell(Text(formatQty(item.qty))),
                            DataCell(Text(item.unit)),
                            DataCell(
                              Text(
                                formatMoney(item.value),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            DataCell(
                              PillBadge(
                                label: item.status,
                                tone: _statusTone(item.status),
                                dense: true,
                              ),
                            ),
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

// -----------------------------------------------------------------------------
// Stock
// -----------------------------------------------------------------------------

/// Stock on hand per item; updated automatically by sales and credit notes.
class StockPage extends StatelessWidget {
  const StockPage({super.key});

  DataRow _stockRow(Item item) {
    final (label, tone) = item.stock <= 0
        ? ('Out of stock', PillTone.danger)
        : item.stock < 25
            ? ('Low stock', PillTone.warning)
            : ('In stock', PillTone.success);
    return DataRow(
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
            width: 190,
            child: Text(
              item.itemNm,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        DataCell(Text(item.taxTyCd)),
        DataCell(Text(item.qtyUnitCd)),
        DataCell(
          Text(
            formatQty(item.stock),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        DataCell(Text(formatMoney(item.dftPrc))),
        DataCell(
          Text(formatMoney(item.stock * item.dftPrc, withCurrency: false)),
        ),
        DataCell(PillBadge(label: label, tone: tone, dense: true)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final totalUnits = store.items.fold<double>(0, (sum, item) => sum + item.stock);
    final stockValue = store.items.fold<double>(
      0,
      (sum, item) => sum + item.stock * item.dftPrc,
    );
    final lowCount = store.items
        .where((item) => item.stock > 0 && item.stock < 25)
        .length;
    final outCount = store.items.where((item) => item.stock <= 0).length;

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Stock Management',
            subtitle: 'Stock on hand per item — adjusted by invoices and credit notes',
          ),
          const SizedBox(height: 18),
          StatsGrid(
            maxColumns: 3,
            children: [
              StatCard(
                title: 'Units in Stock',
                value: formatNumber(totalUnits),
                caption: '${store.items.length} items tracked',
                icon: Icons.inventory_2_outlined,
                accent: AppColors.navy,
              ),
              StatCard(
                title: 'Stock Value',
                value: formatMoney(stockValue),
                caption: 'At default selling price',
                icon: Icons.payments_outlined,
                accent: AppColors.success,
              ),
              StatCard(
                title: 'Stock Alerts',
                value: '${lowCount + outCount}',
                caption: '$lowCount low · $outCount out of stock',
                icon: Icons.warning_amber_rounded,
                accent: AppColors.warning,
              ),
            ],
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
                        'Stock on hand',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      PillBadge(
                        label: '${store.items.length} items',
                        tone: PillTone.neutral,
                        dense: true,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: appDataTable(
                    numericColumns: const {4, 5, 6},
                    columns: const [
                      'Code',
                      'Item',
                      'Tax Type',
                      'Unit',
                      'Stock on Hand',
                      'Unit Price',
                      'Stock Value',
                      'Status',
                    ],
                    rows: [
                      for (final item in store.items) _stockRow(item),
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
