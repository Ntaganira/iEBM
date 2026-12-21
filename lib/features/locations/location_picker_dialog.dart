import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/app_store.dart';
import '../../data/products/product_search.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import 'location_common.dart';

/// Searchable hierarchical location picker. Any node in the tree can be
/// selected as an assignment target.
class LocationPickerDialog extends StatefulWidget {
  const LocationPickerDialog({
    super.key,
    this.selectedId,
    this.title = 'Select Storage Location',
  });

  final String? selectedId;
  final String title;

  @override
  State<LocationPickerDialog> createState() => _LocationPickerDialogState();
}

class _LocationPickerDialogState extends State<LocationPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expanded = <String>{};
  String? _selectedId;
  String _query = '';
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.selectedId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final store = StoreScope.of(context);
    if (store.locationById(_selectedId) != null) {
      for (final node in store.locationPath(_selectedId)) {
        _expanded.add(node.id);
      }
    } else {
      for (final root in store.childrenOf(null)) {
        _expanded.add(root.id);
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesQuery(AppStore store, StorageLocation location, String query) {
    if (query.isEmpty) return true;
    final path = store.locationPath(location.id);
    final haystack = [
      location.name,
      location.levelType.label,
      store.effectiveColorName(location.id),
      ...path.map((node) => node.name),
      ...path.map((node) => node.levelType.label),
    ].join(' ');
    final hay = ProductSearchEngine.normalize(haystack);
    final tokens = ProductSearchEngine.tokenize(query);
    for (final token in tokens) {
      if (!hay.contains(token)) return false;
    }
    return true;
  }

  List<({StorageLocation node, int depth, bool hasChildren})> _flatten(
    AppStore store,
  ) {
    final query = ProductSearchEngine.normalize(_query);
    final result = <({StorageLocation node, int depth, bool hasChildren})>[];
    void visit(StorageLocation node, int depth) {
      final children = store.childrenOf(node.id);
      final matches = _matchesQuery(store, node, query);
      final hasMatchingDescendant = query.isEmpty ||
          _subtreeMatches(store, node, query);
      if (query.isEmpty || matches || hasMatchingDescendant) {
        result.add((
          node: node,
          depth: depth,
          hasChildren: children.isNotEmpty,
        ));
      }
      if (children.isEmpty) return;
      final expanded = query.isNotEmpty || _expanded.contains(node.id);
      if (!expanded) return;
      for (final child in children) {
        visit(child, depth + 1);
      }
    }

    for (final root in store.childrenOf(null)) {
      visit(root, 0);
    }
    return result;
  }

  bool _subtreeMatches(AppStore store, StorageLocation node, String query) {
    if (_matchesQuery(store, node, query)) return true;
    for (final child in store.childrenOf(node.id)) {
      if (_subtreeMatches(store, child, query)) return true;
    }
    return false;
  }

  void _toggle(StorageLocation node) {
    setState(() {
      if (!_expanded.remove(node.id)) _expanded.add(node.id);
    });
  }

  void _confirm(AppStore store) {
    final selected = store.locationById(_selectedId);
    if (selected == null) return;
    Navigator.of(context).pop(selected);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final rows = _flatten(store);
    final selected = store.locationById(_selectedId);
    final width = MediaQuery.sizeOf(context).width;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: width < 620 ? 10 : 24,
        vertical: 18,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: maxHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.warehouse_outlined,
                title: widget.title,
                subtitle:
                    'Choose any level of the storage hierarchy. Items can be split across multiple locations.',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 14),
              AppInput(
                controller: _searchController,
                hint: 'Search location, level or color...',
                prefixIcon: Icons.search_rounded,
                autofocus: true,
                suffix: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                onChanged: (value) {
                  setState(() => _query = value);
                },
              ),
              const SizedBox(height: 12),
              Flexible(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceTint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: rows.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(28),
                          child: Center(
                            child: Text(
                              'No storage locations match this search.',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          itemCount: rows.length,
                          itemBuilder: (context, index) {
                            final row = rows[index];
                            final node = row.node;
                            final color = parseLocationColor(
                              store.effectiveColorHex(node.id),
                            );
                            final isSelected = node.id == _selectedId;
                            final isExpanded =
                                _expanded.contains(node.id) ||
                                    _query.trim().isNotEmpty;
                            return _LocationPickerRow(
                              location: node,
                              depth: row.depth,
                              color: color,
                              colorName: store.effectiveColorName(node.id),
                              hasChildren: row.hasChildren,
                              expanded: isExpanded,
                              selected: isSelected,
                              onToggle: () => _toggle(node),
                              onTap: () =>
                                  setState(() => _selectedId = node.id),
                              onDoubleTap: () {
                                setState(() => _selectedId = node.id);
                                _confirm(store);
                              },
                            );
                          },
                        ),
                ),
              ),
              const SizedBox(height: 12),
              if (selected != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: parseLocationColor(
                      store.effectiveColorHex(selected.id),
                    ).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      LocationColorDot(
                        color: parseLocationColor(
                          store.effectiveColorHex(selected.id),
                        ),
                        size: 12,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              store.locationPathLabel(selected.id),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${selected.levelType.label} · ${store.effectiveColorName(selected.id)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: selected == null ? null : () => _confirm(store),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Select Location'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationPickerRow extends StatelessWidget {
  const _LocationPickerRow({
    required this.location,
    required this.depth,
    required this.color,
    required this.colorName,
    required this.hasChildren,
    required this.expanded,
    required this.selected,
    required this.onToggle,
    required this.onTap,
    required this.onDoubleTap,
  });

  final StorageLocation location;
  final int depth;
  final Color color;
  final String colorName;
  final bool hasChildren;
  final bool expanded;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;

  IconData get _icon => switch (location.levelType) {
        StorageLevel.store => Icons.store_mall_directory_outlined,
        StorageLevel.zone => Icons.meeting_room_outlined,
        StorageLevel.aisle => Icons.view_column_outlined,
        StorageLevel.block => Icons.dashboard_outlined,
        StorageLevel.rack => Icons.view_agenda_outlined,
        StorageLevel.bin => Icons.inbox_outlined,
      };

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: Container(
        color: selected ? AppColors.selectedRow : Colors.transparent,
        padding: EdgeInsets.only(
          left: 8 + depth * 18.0,
          right: 10,
          top: 7,
          bottom: 7,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: hasChildren
                  ? IconButton(
                      tooltip: expanded ? 'Collapse' : 'Expand',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 26,
                        minHeight: 26,
                      ),
                      onPressed: onToggle,
                      icon: Icon(
                        expanded
                            ? Icons.expand_more_rounded
                            : Icons.chevron_right_rounded,
                        size: 19,
                        color: AppColors.muted,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(_icon, size: 16, color: color),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          location.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                selected ? FontWeight.w800 : FontWeight.w600,
                            color: selected ? AppColors.navy : AppColors.text,
                          ),
                        ),
                      ),
                      if (location.colorHex.trim().isNotEmpty) ...[
                        const SizedBox(width: 6),
                        LocationColorDot(color: color, size: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${location.levelType.label} · $colorName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: AppColors.navy,
              ),
          ],
        ),
      ),
    );
  }
}
