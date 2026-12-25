import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../locations/location_common.dart';

class MasterFieldSpec {
  const MasterFieldSpec({
    required this.key,
    required this.label,
    this.hint = '',
    this.initial = '',
    this.required = false,
    this.fullWidth = false,
    this.keyboardType,
    this.maxLines = 1,
    this.showSwatch = false,
  });

  final String key;
  final String label;
  final String hint;
  final String initial;
  final bool required;
  final bool fullWidth;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool showSwatch;
}

class MasterFormData {
  const MasterFormData(this.values, this.active);

  final Map<String, String> values;
  final bool active;

  String text(String key) => values[key] ?? '';
}

class MasterEntityFormDialog extends StatefulWidget {
  const MasterEntityFormDialog({
    super.key,
    required this.title,
    required this.subtitle,
    required this.fields,
    required this.initialActive,
    required this.onSave,
    this.activeLabel = 'Active (available for new transactions)',
  });

  final String title;
  final String subtitle;
  final List<MasterFieldSpec> fields;
  final bool initialActive;
  final String activeLabel;
  final String? Function(BuildContext context, MasterFormData data) onSave;

  @override
  State<MasterEntityFormDialog> createState() =>
      _MasterEntityFormDialogState();
}

class _MasterEntityFormDialogState extends State<MasterEntityFormDialog> {
  late final Map<String, TextEditingController> _controllers;
  late bool _active;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final field in widget.fields)
        field.key: TextEditingController(text: field.initial),
    };
    _active = widget.initialActive;
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    final values = {
      for (final entry in _controllers.entries)
        entry.key: entry.value.text.trim(),
    };
    final error = widget.onSave(context, MasterFormData(values, _active));
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  Widget _field(MasterFieldSpec spec) {
    final controller = _controllers[spec.key]!;
    Widget input;
    if (spec.showSwatch) {
      input = AppInput(
        controller: controller,
        hint: spec.hint,
        keyboardType: spec.keyboardType,
        maxLines: spec.maxLines,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        suffix: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: parseLocationColor(value.text),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.border),
              ),
            ),
          ),
        ),
      );
    } else {
      input = AppInput(
        controller: controller,
        hint: spec.hint,
        keyboardType: spec.keyboardType,
        maxLines: spec.maxLines,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
      );
    }
    return LabeledField(
      label: spec.label,
      isRequired: spec.required,
      child: input,
    );
  }

  List<Widget> _fieldRows() {
    final fields = widget.fields;
    final rows = <Widget>[];
    var index = 0;
    while (index < fields.length) {
      final current = fields[index];
      if (current.fullWidth ||
          index + 1 >= fields.length ||
          fields[index + 1].fullWidth) {
        rows.add(_field(current));
        index += 1;
      } else {
        rows.add(
          FormRow(children: [_field(current), _field(fields[index + 1])]),
        );
        index += 2;
      }
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final rows = _fieldRows();
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: width < 620 ? 10 : 24,
        vertical: 18,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 620,
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.tune_rounded,
                title: widget.title,
                subtitle: widget.subtitle,
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        rows[i],
                      ],
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceTint,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.activeLabel,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.text,
                                ),
                              ),
                            ),
                            Switch(
                              key: const ValueKey('master-form-active'),
                              value: _active,
                              onChanged: (value) =>
                                  setState(() => _active = value),
                            ),
                          ],
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        InlineMessage(message: _error!),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('master-form-save'),
                    onPressed: _save,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Save'),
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

enum _StatusFilter { all, active, inactive }

class MasterDataCrudView<T> extends StatefulWidget {
  const MasterDataCrudView({
    super.key,
    required this.id,
    required this.entityLabel,
    required this.title,
    required this.description,
    required this.items,
    required this.isActive,
    required this.displayName,
    required this.columns,
    required this.cells,
    required this.canManage,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleActive,
  });

  final String id;
  final String entityLabel;
  final String title;
  final String description;
  final List<T> items;
  final bool Function(T item) isActive;
  final String Function(T item) displayName;
  final List<AppTableColumn> columns;
  final List<Widget> Function(T item) cells;
  final bool canManage;
  final Future<void> Function() onAdd;
  final Future<void> Function(T item) onEdit;
  final String? Function(T item) onDelete;
  final String? Function(T item) onToggleActive;

  @override
  State<MasterDataCrudView<T>> createState() => _MasterDataCrudViewState<T>();
}

class _MasterDataCrudViewState<T> extends State<MasterDataCrudView<T>> {
  static const _pageSize = 8;
  final TextEditingController _search = TextEditingController();
  _StatusFilter _filter = _StatusFilter.all;
  int _page = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _itemSearchText(T item) {
    final buffer = StringBuffer(widget.displayName(item));
    if (item is ProductCategory) {
      buffer.write(' ${item.description} ${item.iconName} ${item.displayOrder}');
    } else if (item is StorageLocation) {
      buffer.write(
        ' ${item.code} ${item.description} ${item.address} ${item.levelType.label}',
      );
    } else if (item is ProductColor) {
      buffer.write(' ${item.hexCode}');
    } else if (item is UnitOfMeasure) {
      buffer.write(' ${item.symbol} ${item.description}');
    } else if (item is PaymentMethod) {
      buffer.write(' ${item.code} ${item.description} ${item.iconName}');
    } else if (item is InvoiceType) {
      buffer.write(' ${item.code} ${item.description}');
    } else if (item is Currency) {
      buffer.write(' ${item.code} ${item.symbol} ${item.decimalPrecision}');
    } else if (item is CustomerType) {
      buffer.write(' ${item.description}');
    } else if (item is TaxCategory) {
      buffer.write(' ${item.taxCode} ${item.taxRate} ${item.description}');
    }
    return buffer.toString();
  }

  List<T> _filtered() {
    final query = _search.text.trim().toLowerCase();
    return widget.items.where((item) {
      final active = widget.isActive(item);
      if (_filter == _StatusFilter.active && !active) return false;
      if (_filter == _StatusFilter.inactive && active) return false;
      if (query.isEmpty) return true;
      return widget.displayName(item).toLowerCase().contains(query) ||
          _itemSearchText(item).toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _delete(T item) async {
    final name = widget.displayName(item);
    final ok = await confirmDialog(
      context,
      title: 'Delete ${widget.entityLabel.toLowerCase()}?',
      message:
          '"$name" will be removed from POS configuration. Existing records keep their saved copies. Deactivate it instead to hide it from new selections.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!mounted || !ok) return;
    final error = widget.onDelete(item);
    if (!mounted) return;
    if (error != null) {
      showAppSnack(context, error, isError: true);
      return;
    }
    setState(() {});
    showAppSnack(context, '${widget.entityLabel} "$name" deleted.');
  }

  void _toggleActive(T item) {
    final error = widget.onToggleActive(item);
    if (!mounted) return;
    if (error != null) {
      showAppSnack(context, error, isError: true);
      return;
    }
    final name = widget.displayName(item);
    setState(() {});
    showAppSnack(
      context,
      widget.isActive(item)
          ? '${widget.entityLabel} "$name" activated.'
          : '${widget.entityLabel} "$name" deactivated.',
    );
  }

  Widget _filterChip(String label, _StatusFilter value) {
    final selected = _filter == value;
    return Material(
      key: ValueKey('master-filter-${widget.id}-${value.name}'),
      color: selected ? AppColors.navy : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: selected ? AppColors.navy : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() {
          _filter = value;
          _page = 0;
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppColors.text,
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback? onPressed,
    Key? key,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
      padding: EdgeInsets.zero,
      icon: Icon(icon, size: 18, color: color),
      onPressed: onPressed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered();
    final pageCount = filtered.isEmpty
        ? 1
        : (filtered.length + _pageSize - 1) ~/ _pageSize;
    final page = _page >= pageCount ? pageCount - 1 : _page;
    final start = page * _pageSize;
    final pageItems = filtered.skip(start).take(_pageSize).toList();
    final activeCount = widget.items.where(widget.isActive).length;
    final inactiveCount = widget.items.length - activeCount;
    final hasColumns = pageItems.every(
      (item) => widget.cells(item).length == widget.columns.length,
    );

    return AppCard(
      key: ValueKey('master-view-${widget.id}'),
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            widget.description,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              PillBadge(
                                label: '${widget.items.length} total',
                                tone: PillTone.info,
                                dense: true,
                              ),
                              PillBadge(
                                label: '$activeCount active',
                                tone: PillTone.success,
                                dense: true,
                              ),
                              if (inactiveCount > 0)
                                PillBadge(
                                  label: '$inactiveCount inactive',
                                  tone: PillTone.neutral,
                                  dense: true,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Tooltip(
                      message: widget.canManage
                          ? 'Add ${widget.entityLabel.toLowerCase()}'
                          : 'Admin or manager role required',
                      child: FilledButton.icon(
                        key: ValueKey('master-add-${widget.id}'),
                        onPressed: widget.canManage ? widget.onAdd : null,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text('Add ${widget.entityLabel}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final filterWrap = Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _filterChip('All', _StatusFilter.all),
                        _filterChip('Active', _StatusFilter.active),
                        _filterChip('Inactive', _StatusFilter.inactive),
                      ],
                    );
                    final search = KeyedSubtree(
                      key: ValueKey('master-search-${widget.id}'),
                      child: AppInput(
                        controller: _search,
                        hint: 'Search ${widget.title.toLowerCase()}...',
                        prefixIcon: Icons.search_rounded,
                        onChanged: (_) => setState(() => _page = 0),
                      ),
                    );
                    if (constraints.maxWidth < 640) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          filterWrap,
                          const SizedBox(height: 10),
                          search,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        filterWrap,
                        const SizedBox(width: 12),
                        Expanded(child: search),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (!hasColumns)
            const Padding(
              padding: EdgeInsets.all(20),
              child: InlineMessage(message: 'Configuration table is unavailable.'),
            )
          else if (widget.items.isEmpty)
            EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'No ${widget.title.toLowerCase()} yet',
              message: 'Use Add ${widget.entityLabel} to create the first entry.',
            )
          else if (filtered.isEmpty)
            const EmptyState(
              icon: Icons.search_off_rounded,
              title: 'No matching records',
              message: 'Try a different search term or status filter.',
            )
          else
            AppTable(
              minWidth: 780,
              columns: [
                ...widget.columns,
                const AppTableColumn('Actions', flex: 1.35),
              ],
              rows: [
                for (final item in pageItems)
                  AppTableRow(
                    cells: [
                      ...widget.cells(item),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _actionButton(
                            key: ValueKey('master-edit-${widget.id}'),
                            icon: Icons.edit_outlined,
                            tooltip: 'Edit ${widget.entityLabel.toLowerCase()}',
                            color: widget.canManage
                                ? AppColors.info
                                : AppColors.muted,
                            onPressed: widget.canManage
                                ? () => widget.onEdit(item)
                                : null,
                          ),
                          _actionButton(
                            key: ValueKey('master-toggle-${widget.id}'),
                            icon: widget.isActive(item)
                                ? Icons.toggle_on_rounded
                                : Icons.toggle_off_outlined,
                            tooltip:
                                widget.isActive(item) ? 'Deactivate' : 'Activate',
                            color: widget.isActive(item)
                                ? AppColors.success
                                : AppColors.muted,
                            onPressed: widget.canManage
                                ? () => _toggleActive(item)
                                : null,
                          ),
                          _actionButton(
                            key: ValueKey('master-delete-${widget.id}'),
                            icon: Icons.delete_outline_rounded,
                            tooltip: 'Delete ${widget.entityLabel.toLowerCase()}',
                            color: widget.canManage
                                ? AppColors.danger
                                : AppColors.muted,
                            onPressed: widget.canManage ? () => _delete(item) : null,
                          ),
                        ],
                      ),
                    ],
                  ),
              ],
            ),
          if (filtered.isNotEmpty) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Showing ${start + 1}-${start + pageItems.length} of ${filtered.length}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Page ${page + 1} of $pageCount',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: ValueKey('master-prev-${widget.id}'),
                    tooltip: 'Previous page',
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                    onPressed: page > 0
                        ? () => setState(() => _page = page - 1)
                        : null,
                  ),
                  IconButton(
                    key: ValueKey('master-next-${widget.id}'),
                    tooltip: 'Next page',
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.chevron_right_rounded, size: 20),
                    onPressed: page + 1 < pageCount
                        ? () => setState(() => _page = page + 1)
                        : null,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
