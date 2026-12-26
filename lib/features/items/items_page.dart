import 'package:flutter/material.dart';

import '../../core/rbac/app_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../locations/location_common.dart';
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
  String? _locationFilterId;
  String? _colorFilterHex;
  String? _categoryFilterId;

  void _setLocationFilter(String? locationId) {
    if (_locationFilterId == locationId) return;
    setState(() => _locationFilterId = locationId);
  }

  void _setColorFilter(String? hex) {
    final normalized = hex?.trim().toUpperCase();
    if (_colorFilterHex == normalized) return;
    setState(() => _colorFilterHex = normalized);
  }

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
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.itemsManage) &&
        title != 'Item Details') {
      showAppSnack(context, 'You do not have permission to manage items.');
      return;
    }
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
    if (!store.hasPermission(AppPermission.itemsManage)) {
      showAppSnack(context, 'You do not have permission to manage items.');
      return;
    }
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

  Widget _filterSelectors(AppStore store) {
    final locations = [...store.activeLocations]
      ..sort(
        (a, b) => store
            .locationPathLabel(a.id)
            .toLowerCase()
            .compareTo(store.locationPathLabel(b.id).toLowerCase()),
      );
    final selectedLocationId = _locationFilterId != null &&
            locations.any((location) => location.id == _locationFilterId)
        ? _locationFilterId
        : null;
    final colors = store.activeProductColors;
    String? selectedHex;
    for (final color in colors) {
      if (color.hexCode.toUpperCase() == _colorFilterHex) {
        selectedHex = color.hexCode.toUpperCase();
        break;
      }
    }
    final categories = store.activeProductCategories;
    final selectedCategoryId = _categoryFilterId != null &&
            categories.any((category) => category.id == _categoryFilterId)
        ? _categoryFilterId
        : null;
    final categoryFilter = AppFilterSelect<String>(
      allLabel: 'All categories',
      isAll: _categoryFilterId == null,
      onAll: () => setState(() => _categoryFilterId = null),
      value: selectedCategoryId,
      hint: 'Choose category...',
      dropdownKey: const ValueKey('items-category-filter'),
      allKey: const ValueKey('items-category-all'),
      items: [
        for (final category in categories)
          DropdownMenuItem<String?>(
            value: category.id,
            child: Text(
              category.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) => setState(() => _categoryFilterId = value),
    );
    final locationFilter = AppFilterSelect<String>(
      allLabel: 'All locations',
      isAll: _locationFilterId == null,
      onAll: () => _setLocationFilter(null),
      value: selectedLocationId,
      hint: 'Choose location...',
      dropdownKey: const ValueKey('items-location-filter'),
      allKey: const ValueKey('items-location-all'),
      items: [
        for (final location in locations)
          DropdownMenuItem<String?>(
            value: location.id,
            child: Text(
              store.locationPathLabel(location.id),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) => _setLocationFilter(value),
    );
    final colorFilter = AppFilterSelect<String>(
      allLabel: 'All colors',
      isAll: _colorFilterHex == null,
      onAll: () => _setColorFilter(null),
      value: selectedHex,
      hint: 'Choose Color...',
      dropdownKey: const ValueKey('items-color-filter'),
      allKey: const ValueKey('items-color-all'),
      items: [
        for (final color in colors)
          DropdownMenuItem<String?>(
            value: color.hexCode.toUpperCase(),
            child: Row(
              children: [
                LocationColorDot(
                  color: parseLocationColor(color.hexCode),
                  size: 9,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    color.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
      onChanged: (value) => _setColorFilter(value),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              categoryFilter,
              const SizedBox(height: 8),
              locationFilter,
              const SizedBox(height: 8),
              colorFilter,
            ],
          );
        }
        return Row(
          children: [
            Expanded(flex: 2, child: categoryFilter),
            const SizedBox(width: 10),
            Expanded(flex: 3, child: locationFilter),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: colorFilter),
          ],
        );
      },
    );
  }

  Widget _rowAction({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }

  Widget _itemNameCell(Item item) {
    final store = StoreScope.of(context);
    final image = store.primaryImageFor(item.itemCd);
    final bytes = image == null
        ? null
        : (image.thumbnailBytes.isNotEmpty
            ? image.thumbnailBytes
            : image.imageBytes);
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFF5F7FA),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: bytes != null && bytes.isNotEmpty
              ? Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.inventory_2_outlined,
                    size: 18,
                    color: AppColors.muted,
                  ),
                )
              : const Icon(
                  Icons.inventory_2_outlined,
                  size: 18,
                  color: AppColors.muted,
                ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            item.itemNm,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
        ),
      ],
    );
  }

  Widget _itemLocationCell(Item item) {
    final store = StoreScope.of(context);
    final allocations = store.allocationsFor(item.itemCd);
    if (allocations.isEmpty) {
      return const Text(
        '—',
        style: TextStyle(fontSize: 12.5, color: AppColors.muted),
      );
    }
    final first = allocations.first;
    final color = parseLocationColor(
      store.effectiveColorHex(first.location.id),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: LocationTag(
            label: store.locationPathLabel(first.location.id),
            color: color,
            maxWidth: 150,
          ),
        ),
        if (allocations.length > 1) ...[
          const SizedBox(width: 5),
          Text(
            '+${allocations.length - 1}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final needle = _searchController.text.trim().toLowerCase();
    final filtered = store.items.where((item) {
      if (_categoryFilterId != null && item.categoryId != _categoryFilterId) {
        return false;
      }
      if (_locationFilterId != null &&
          !store.itemMatchesLocationFilter(item.itemCd, _locationFilterId)) {
        return false;
      }
      if (_colorFilterHex != null &&
          !store.itemMatchesColorFilter(item.itemCd, _colorFilterHex)) {
        return false;
      }
      if (needle.isEmpty) return true;
      final direct = item.itemCd.toLowerCase().contains(needle) ||
          item.itemNm.toLowerCase().contains(needle) ||
          item.itemClsCd.toLowerCase().contains(needle) ||
          store
              .productCategoryLabel(item.categoryId)
              .toLowerCase()
              .contains(needle) ||
          item.bcd.toLowerCase().contains(needle) ||
          item.partNo.toLowerCase().contains(needle) ||
          item.batchNo.toLowerCase().contains(needle) ||
          item.aliases.any((alias) => alias.toLowerCase().contains(needle));
      return direct ||
          store.itemMatchesLocationText(item.itemCd, _searchController.text);
    }).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AppInput(
                        controller: _searchController,
                        hint:
                            'Search by barcode, code, name, part number or location',
                        prefixIcon: Icons.search_rounded,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (widget.onScan != null) ...[
                      SizedBox(width: compact ? 8 : 10),
                      Tooltip(
                        message: 'Scan barcode or label',
                        child: FilledButton.icon(
                          key: const ValueKey('items-scan-search-button'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: EdgeInsets.symmetric(
                              horizontal: compact ? 12 : 16,
                              vertical: 12,
                            ),
                          ),
                          onPressed: widget.onScan,
                          icon: const Icon(
                            Icons.qr_code_scanner_rounded,
                            size: 18,
                          ),
                          label: const Text('Scan / Search'),
                        ),
                      ),
                    ],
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
                const SizedBox(height: 10),
                _filterSelectors(store),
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
                    message:
                        'Adjust the search, location or color filter, or add a new item to the master.',
                  )
                : AppTable(
                    minWidth: 1460,
                    paginationResetKey:
                        '${_searchController.text.trim().toLowerCase()}|${_locationFilterId ?? ''}|${_colorFilterHex ?? ''}|${_categoryFilterId ?? ''}',
                    columns: const [
                      AppTableColumn('Code', flex: 1.2),
                      AppTableColumn('Item', flex: 2.4),
                      AppTableColumn('Category', flex: 1.2),
                      AppTableColumn('Class', flex: 1.2),
                      AppTableColumn('Location', flex: 1.8),
                      AppTableColumn('Tax Type', flex: 1.2),
                      AppTableColumn('Units', flex: 1.0),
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
                            _itemNameCell(item),
                            appCell(
                              store.productCategoryLabel(item.categoryId).isEmpty
                                  ? 'Uncategorized'
                                  : store.productCategoryLabel(
                                      item.categoryId,
                                    ),
                              color: AppColors.muted,
                            ),
                            appCell(item.itemClsCd),
                            _itemLocationCell(item),
                            appCell(store.taxCategoryLabel(item.taxTyCd)),
                            appCell('${item.qtyUnitCd} / ${item.pkgUnitCd}'),
                            appCell(
                              formatMoney(
                                item.dftPrc,
                                currencySymbol: store.defaultCurrency.symbol,
                                decimalDigits:
                                    store.defaultCurrency.decimalPrecision,
                              ),
                            ),
                            appCell(
                              item.rrp == 0
                                  ? '—'
                                  : formatMoney(
                                      item.rrp,
                                      currencySymbol:
                                          store.defaultCurrency.symbol,
                                      decimalDigits: store
                                          .defaultCurrency
                                          .decimalPrecision,
                                    ),
                            ),
                            appCell(formatQty(item.stock)),
                            PillBadge(
                              label: item.useYn ? 'Active' : 'Inactive',
                              tone: item.useYn ? PillTone.success : PillTone.neutral,
                              dense: true,
                            ),
                            if (store.hasPermission(
                                AppPermission.itemsManage))
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _rowAction(
                                    tooltip: 'Edit item',
                                    icon: Icons.edit_outlined,
                                    color: AppColors.info,
                                    onPressed: () => _openItemDialog(item),
                                  ),
                                  _rowAction(
                                    tooltip: 'Delete item',
                                    icon: Icons.delete_outline_rounded,
                                    color: AppColors.danger,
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


