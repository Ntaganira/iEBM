import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import 'item_dialog.dart';

/// Item master: search, list, create, edit and delete EBM items.
class ItemsPage extends StatefulWidget {
  const ItemsPage({super.key, this.onScan});

  final VoidCallback? onScan;

  @override
  State<ItemsPage> createState() => ItemsPageState();
}

class ItemsPageState extends State<ItemsPage> {
  final TextEditingController _searchController = TextEditingController();

  Future<void> openNewItem() => _openItemDialog(null);

  Future<void> revealItem(Item item) async {
    final store = StoreScope.of(context);
    final current = store.items.firstWhere(
      (candidate) => candidate.itemCd.toLowerCase() == item.itemCd.toLowerCase(),
      orElse: () => item,
    );
    await _openItemDialog(current, title: 'Item Details');
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openItemDialog(Item? item, {String? title}) async {
    final saved = await showDialog<Item>(
      context: context,
      builder: (_) => ItemDialog(item: item, dialogTitle: title),
    );
    if (!mounted || saved == null) return;
    showAppSnack(
      context,
      item == null
          ? 'Item ${saved.itemCd} added to the item master.'
          : 'Item ${saved.itemCd} updated.',
    );
  }

  Future<void> _deleteItem(Item item) async {
    final store = StoreScope.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Delete item?',
      message:
          '${item.itemNm} (${item.itemCd}) will be removed from the item master. Existing invoices keep their recorded lines.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!mounted || !ok) return;
    store.deleteItem(item.itemCd);
    showAppSnack(context, 'Item ${item.itemCd} deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final needle = _searchController.text.trim().toLowerCase();
    final filtered = store.items.where((item) {
      if (needle.isEmpty) return true;
      return item.itemCd.toLowerCase().contains(needle) ||
          item.itemNm.toLowerCase().contains(needle) ||
          item.itemClsCd.toLowerCase().contains(needle) ||
          item.bcd.toLowerCase().contains(needle) ||
          item.partNo.toLowerCase().contains(needle) ||
          item.batchNo.toLowerCase().contains(needle) ||
          item.aliases.any((alias) => alias.toLowerCase().contains(needle));
    }).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: AppInput(
                    controller: _searchController,
                    hint: 'Search by barcode, code, name or part number',
                    prefixIcon: Icons.search_rounded,
                    suffix: widget.onScan == null
                        ? null
                        : IconButton(
                            tooltip: 'Scan barcode or label',
                            onPressed: widget.onScan,
                            icon: const Icon(
                              Icons.qr_code_scanner_rounded,
                              size: 19,
                              color: AppColors.navy,
                            ),
                          ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(width: 12),
                  PillBadge(
                    label: '${filtered.length} of ${store.items.length} items',
                    tone: PillTone.neutral,
                    dense: true,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: filtered.isEmpty
                ? const EmptyState(
                    icon: Icons.category_outlined,
                    title: 'No items found',
                    message: 'Adjust the search or add a new item to the master.',
                  )
                : AppTable(
                    minWidth: 1180,
                    columns: const [
                      AppTableColumn('Code', flex: 1.2),
                      AppTableColumn('Item', flex: 2.2),
                      AppTableColumn('Class', flex: 1.2),
                      AppTableColumn('Tax Type', flex: 1.2),
                      AppTableColumn('Units', flex: 1.1),
                      AppTableColumn('Price', flex: 1.1, numeric: true),
                      AppTableColumn('RRP', flex: 1.1, numeric: true),
                      AppTableColumn('Stock', flex: 0.9, numeric: true),
                      AppTableColumn('Status', flex: 1.0),
                      AppTableColumn('', flex: 1.0),
                    ],
                    rows: [
                      for (final item in filtered)
                        AppTableRow(
                          cells: [
                            appCell(item.itemCd, bold: true),
                            appCell(item.itemNm),
                            appCell(item.itemClsCd),
                            appCell(taxTypeLabel(item.taxTyCd)),
                            appCell('${item.qtyUnitCd} / ${item.pkgUnitCd}'),
                            appCell(formatMoney(item.dftPrc)),
                            appCell(item.rrp == 0 ? '—' : formatMoney(item.rrp)),
                            appCell(formatQty(item.stock)),
                            PillBadge(
                              label: item.useYn ? 'Active' : 'Inactive',
                              tone: item.useYn ? PillTone.success : PillTone.neutral,
                              dense: true,
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Edit item',
                                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: AppColors.info,
                                  ),
                                  onPressed: () => _openItemDialog(item),
                                ),
                                IconButton(
                                  tooltip: 'Delete item',
                                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: AppColors.danger,
                                  ),
                                  onPressed: () => _deleteItem(item),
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
