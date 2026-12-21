import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../locations/location_common.dart';
import '../locations/location_picker_dialog.dart';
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

  void _setLocationFilter(String? locationId) {
    if (_locationFilterId == locationId) return;
    setState(() => _locationFilterId = locationId);
  }

  Future<void> _pickLocationFilter() async {
    final picked = await showDialog<StorageLocation>(
      context: context,
      builder: (_) => LocationPickerDialog(
        selectedId: _locationFilterId,
        title: 'Filter Items by Storage Location',
      ),
    );
    if (!mounted || picked == null) return;
    _setLocationFilter(picked.id);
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

  Widget _filterChips(AppStore store) {
    final colors = store.availableLocationColors();
    final locationLabel = _locationFilterId == null
        ? 'Choose location...'
        : store.locationPathLabel(_locationFilterId);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _ItemFilterChip(
          label: 'All locations',
          selected: _locationFilterId == null,
          onTap: () => _setLocationFilter(null),
        ),
        _ItemFilterChip(
          label: locationLabel,
          selected: _locationFilterId != null,
          onTap: () => unawaited(_pickLocationFilter()),
        ),
        const SizedBox(width: 2),
        _ItemFilterChip(
          label: 'All colors',
          selected: _colorFilterHex == null,
          onTap: () => _setColorFilter(null),
        ),
        for (final color in colors)
          _ItemColorChip(
            label: color.name,
            color: parseLocationColor(color.hex),
            selected: _colorFilterHex == color.hex.toUpperCase(),
            onTap: () => _setColorFilter(color.hex),
          ),
      ],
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
                const SizedBox(height: 10),
                _filterChips(store),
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
                    minWidth: 1360,
                    columns: const [
                      AppTableColumn('Code', flex: 1.2),
                      AppTableColumn('Item', flex: 2.4),
                      AppTableColumn('Class', flex: 1.2),
                      AppTableColumn('Location', flex: 1.8),
                      AppTableColumn('Tax Type', flex: 1.1),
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
                            _itemNameCell(item),
                            appCell(item.itemClsCd),
                            _itemLocationCell(item),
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

class _ItemFilterChip extends StatelessWidget {
  const _ItemFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.navy : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: selected ? AppColors.navy : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemColorChip extends StatelessWidget {
  const _ItemColorChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: selected ? color : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LocationColorDot(
                color: color,
                size: 9,
                borderColor: selected ? Colors.white : color,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
