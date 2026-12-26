import 'package:flutter/material.dart';

import '../../core/rbac/app_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../../shared/widgets/vsdc_queue_card.dart';

String _money(Currency currency, num value, {bool withCurrency = true}) =>
    formatMoney(
      value,
      withCurrency: withCurrency,
      currencySymbol: currency.symbol,
      decimalDigits: currency.decimalPrecision,
    );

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
class PurchasesPage extends StatefulWidget {
  const PurchasesPage({super.key});

  @override
  State<PurchasesPage> createState() => PurchasesPageState();
}

class PurchasesPageState extends State<PurchasesPage> {
  void syncPurchases() {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.purchasesSync)) {
      showAppSnack(context, 'You do not have permission to sync purchases.');
      return;
    }
    showAppSnack(context, 'Purchase list is up to date with VSDC.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final currency = store.defaultCurrency;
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
                value: _money(currency, totalValue),
                caption: 'VAT inclusive',
                icon: Icons.payments_outlined,
                accent: AppColors.info,
              ),
              StatCard(
                title: 'Input VAT',
                value: _money(currency, totalVat),
                caption: 'Claimable from suppliers',
                icon: Icons.account_balance_outlined,
                accent: AppColors.success,
              ),
            ],
          ),
          const SizedBox(height: 18),
          const VsdcQueueCard(),
          const SizedBox(height: 16),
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
                if (store.purchases.isEmpty)
                  const EmptyState(
                    icon: Icons.shopping_cart_outlined,
                    title: 'No supplier invoices yet',
                    message: 'Purchases fetched from the RRA VSDC ledger will appear here.',
                  )
                else
                  AppTable(
                    minWidth: 1020,
                    columns: const [
                      AppTableColumn('Supplier', flex: 2.0),
                      AppTableColumn('Supplier TIN', flex: 1.25),
                      AppTableColumn('Invoice No', flex: 1.2),
                      AppTableColumn('Date', flex: 1.1),
                      AppTableColumn('Taxable', flex: 1.15, numeric: true),
                      AppTableColumn('VAT', flex: 1.05, numeric: true),
                      AppTableColumn('Total', flex: 1.2, numeric: true),
                      AppTableColumn('Status', flex: 0.95),
                    ],
                    rows: [
                      for (final purchase in store.purchases)
                        AppTableRow(
                          cells: [
                            appCell(purchase.spplrNm),
                            appCell(purchase.spplrTin),
                            appCell(purchase.invcNo, bold: true),
                            appCell(formatStamp(purchase.pchsDt)),
                            appCell(
                              _money(
                                currency,
                                purchase.taxblAmt,
                                withCurrency: false,
                              ),
                            ),
                            appCell(
                              _money(
                                currency,
                                purchase.taxAmt,
                                withCurrency: false,
                              ),
                            ),
                            appCell(
                              _money(currency, purchase.totAmt),
                              bold: true,
                            ),
                            PillBadge(
                              label: purchase.status,
                              tone: _statusTone(purchase.status),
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

// -----------------------------------------------------------------------------
// Imports
// -----------------------------------------------------------------------------

/// Import declarations that can be linked to purchase invoice items.
class ImportsPage extends StatelessWidget {
  const ImportsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final currency = store.defaultCurrency;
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
                value: _money(currency, totalValue),
                caption: 'Customs value (${currency.code})',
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
                if (store.imports.isEmpty)
                  const EmptyState(
                    icon: Icons.local_shipping_outlined,
                    title: 'No import declarations',
                    message: 'Import items received from Rwanda Customs will appear here.',
                  )
                else
                  AppTable(
                    minWidth: 880,
                    columns: const [
                      AppTableColumn('Declaration No', flex: 1.6),
                      AppTableColumn('Item', flex: 2.4),
                      AppTableColumn('Qty', flex: 0.8, numeric: true),
                      AppTableColumn('Unit', flex: 0.8),
                      AppTableColumn('Value', flex: 1.25, numeric: true),
                      AppTableColumn('Status', flex: 1.0),
                    ],
                    rows: [
                      for (final item in store.imports)
                        AppTableRow(
                          cells: [
                            appCell(item.declarationNo, bold: true),
                            appCell(item.itemNm),
                            appCell(formatQty(item.qty)),
                            appCell(item.unit),
                            appCell(
                              _money(currency, item.value),
                              bold: true,
                            ),
                            PillBadge(
                              label: item.status,
                              tone: _statusTone(item.status),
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

// -----------------------------------------------------------------------------
// Stock
// -----------------------------------------------------------------------------

/// Stock on hand per item; updated automatically by sales and credit notes.
class StockPage extends StatelessWidget {
  const StockPage({super.key});

  AppTableRow _stockRow(Item item, Currency currency, String taxLabel) {
    final (label, tone) = item.stock <= 0
        ? ('Out of stock', PillTone.danger)
        : item.stock < 25
            ? ('Low stock', PillTone.warning)
            : ('In stock', PillTone.success);
    return AppTableRow(
      cells: [
        appCell(item.itemCd, bold: true),
        appCell(item.itemNm),
        appCell(taxLabel),
        appCell(item.qtyUnitCd),
        appCell(formatQty(item.stock), bold: true),
        appCell(_money(currency, item.dftPrc)),
        appCell(
          _money(
            currency,
            item.stock * item.dftPrc,
            withCurrency: false,
          ),
        ),
        PillBadge(label: label, tone: tone, dense: true),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final currency = store.defaultCurrency;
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
                value: _money(currency, stockValue),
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
                AppTable(
                  minWidth: 900,
                  columns: const [
                    AppTableColumn('Code', flex: 1.1),
                    AppTableColumn('Item', flex: 2.2),
                    AppTableColumn('Tax Type', flex: 1.1),
                    AppTableColumn('Unit', flex: 0.75),
                    AppTableColumn('Stock on Hand', flex: 1.05, numeric: true),
                    AppTableColumn('Unit Price', flex: 1.05, numeric: true),
                    AppTableColumn('Stock Value', flex: 1.15, numeric: true),
                    AppTableColumn('Status', flex: 1.0),
                  ],
                  rows: [
                    for (final item in store.items)
                      _stockRow(
                        item,
                        currency,
                        store.taxCategoryLabel(item.taxTyCd),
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
