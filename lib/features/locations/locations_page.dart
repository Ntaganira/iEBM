import 'package:flutter/material.dart';

import '../../core/rbac/app_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import 'location_common.dart';

/// Manage the flexible storage hierarchy and its color palette.
class LocationsPage extends StatefulWidget {
  const LocationsPage({super.key});

  @override
  State<LocationsPage> createState() => LocationsPageState();
}

class LocationsPageState extends State<LocationsPage> {
  Future<bool> _canManageLocations() async {
    final store = StoreScope.of(context);
    if (store.hasPermission(AppPermission.locationsManage)) return true;
    showAppSnack(context, 'You do not have permission to manage locations.');
    return false;
  }

  Future<void> openNewLocation() async {
    if (!await _canManageLocations()) return;
    if (!mounted) return;
    final saved = await showDialog<StorageLocation>(
      context: context,
      builder: (_) => const LocationEditorDialog(),
    );
    if (!mounted || saved == null) return;
    showAppSnack(context, 'Location "${saved.name}" created.');
  }

  Future<void> _openEdit(StorageLocation location) async {
    if (!await _canManageLocations()) return;
    if (!mounted) return;
    final saved = await showDialog<StorageLocation>(
      context: context,
      builder: (_) => LocationEditorDialog(location: location),
    );
    if (!mounted || saved == null) return;
    showAppSnack(context, 'Location "${saved.name}" updated.');
  }

  Future<void> _delete(StorageLocation location) async {
    if (!await _canManageLocations()) return;
    if (!mounted) return;
    final store = StoreScope.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Delete location?',
      message:
          '"${location.name}" will be removed from the storage hierarchy.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!mounted || !ok) return;
    final error = store.deleteLocation(location.id);
    if (!mounted) return;
    if (error != null) {
      showAppSnack(context, error);
      return;
    }
    showAppSnack(context, 'Location "${location.name}" deleted.');
  }

  List<({StorageLocation node, int depth})> _flatten(
    AppStore store, {
    String? parentId,
    int depth = 0,
  }) {
    final result = <({StorageLocation node, int depth})>[];
    for (final child in store.childrenOf(parentId)) {
      result.add((node: child, depth: depth));
      result.addAll(_flatten(store, parentId: child.id, depth: depth + 1));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final rows = _flatten(store);
    final colors = store.availableLocationColors();

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.navy.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.warehouse_outlined,
                        size: 22,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Storage Locations',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Build store, room, block, rack and row levels. Colors are inherited from the nearest ancestor and used to filter products in POS.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: openNewLocation,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(compact ? 'Add' : 'New Location'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Active palette:',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                    for (final entry in colors)
                      LocationTag(
                        label: entry.name,
                        color: parseLocationColor(entry.hex),
                      ),
                    PillBadge(
                      label: '${store.storageLocations.length} locations',
                      tone: PillTone.neutral,
                      dense: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: rows.isEmpty
                ? const EmptyState(
                    icon: Icons.warehouse_outlined,
                    title: 'No storage locations yet',
                    message:
                        'Create a Store / Branch root, then add rooms, blocks, racks and rows beneath it.',
                  )
                : Column(
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _LocationTreeRow(
                          store: store,
                          location: rows[i].node,
                          depth: rows[i].depth,
                          onEdit: store.hasPermission(
                                  AppPermission.locationsManage)
                              ? () => _openEdit(rows[i].node)
                              : null,
                          onDelete: store.hasPermission(
                                  AppPermission.locationsManage)
                              ? () => _delete(rows[i].node)
                              : null,
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _LocationTreeRow extends StatelessWidget {
  const _LocationTreeRow({
    required this.store,
    required this.location,
    required this.depth,
    required this.onEdit,
    required this.onDelete,
  });

  final AppStore store;
  final StorageLocation location;
  final int depth;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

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
    final colorHex = store.effectiveColorHex(location.id);
    final color = parseLocationColor(colorHex);
    final colorName = store.effectiveColorName(location.id);
    final inherited = location.colorHex.trim().isEmpty;
    final compact = MediaQuery.sizeOf(context).width < 640;
    return Padding(
      padding: EdgeInsets.only(
        left: 16 + (compact ? depth * 14.0 : depth * 22.0),
        right: 10,
        top: 10,
        bottom: 10,
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(_icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  location.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  location.levelType.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          if (!compact) ...[
            LocationTag(
              label: inherited ? '$colorName · inherited' : colorName,
              color: color,
            ),
            const SizedBox(width: 8),
          ],
          if (onEdit != null)
            IconButton(
              tooltip: 'Edit location',
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              padding: EdgeInsets.zero,
              onPressed: onEdit,
              icon: const Icon(
                Icons.edit_outlined,
                size: 18,
                color: AppColors.info,
              ),
            ),
          if (onDelete != null)
            IconButton(
              tooltip: 'Delete location',
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              padding: EdgeInsets.zero,
              onPressed: onDelete,
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: AppColors.danger,
              ),
            ),
        ],
      ),
    );
  }
}

class LocationEditorDialog extends StatefulWidget {
  const LocationEditorDialog({super.key, this.location});

  final StorageLocation? location;

  @override
  State<LocationEditorDialog> createState() => _LocationEditorDialogState();
}

class _LocationEditorDialogState extends State<LocationEditorDialog> {
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _description;
  late final TextEditingController _address;
  String _parentId = '';
  late StorageLevel _levelType;
  late String _colorHex;
  late String _colorName;
  late bool _isActive;
  String? _error;

  bool get _isEditing => widget.location != null;

  @override
  void initState() {
    super.initState();
    final source = widget.location;
    _name = TextEditingController(text: source?.name ?? '');
    _code = TextEditingController(text: source?.code ?? '');
    _description = TextEditingController(text: source?.description ?? '');
    _address = TextEditingController(text: source?.address ?? '');
    _parentId = source?.parentId ?? '';
    _levelType = source?.levelType ??
        (_parentId.isEmpty ? StorageLevel.store : StorageLevel.zone);
    _colorHex = source?.colorHex ?? '';
    _colorName = source?.colorName ?? '';
    _isActive = source?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _description.dispose();
    _address.dispose();
    super.dispose();
  }

  List<StorageLocation> _parentOptions(AppStore store) {
    final excluded = _isEditing
        ? store.locationSubtreeIds(widget.location!.id)
        : const <String>{};
    final options = store.storageLocations
        .where((location) => !excluded.contains(location.id))
        .toList();
    options.sort((a, b) {
      final byPath = store
          .locationPathLabel(a.id)
          .toLowerCase()
          .compareTo(store.locationPathLabel(b.id).toLowerCase());
      return byPath;
    });
    return options;
  }

  String _previewColorHex(AppStore store) {
    if (_colorHex.trim().isNotEmpty) return _colorHex.trim();
    if (_parentId.isEmpty) return AppStore.defaultLocationColorHex;
    return store.effectiveColorHex(_parentId);
  }

  String _previewColorName(AppStore store) {
    if (_colorHex.trim().isNotEmpty) {
      if (_colorName.trim().isNotEmpty) return _colorName.trim();
      for (final entry in store.activeProductColors) {
        if (entry.hexCode.toUpperCase() == _colorHex.trim().toUpperCase()) {
          return entry.name;
        }
      }
      for (final entry in AppStore.locationPalette) {
        if (entry.hex.toUpperCase() == _colorHex.trim().toUpperCase()) {
          return entry.name;
        }
      }
      return 'Custom';
    }
    if (_parentId.isEmpty) return AppStore.defaultLocationColorName;
    return store.effectiveColorName(_parentId);
  }

  void _save() {
    final store = StoreScope.of(context);
    final id = widget.location?.id ?? store.newLocationId();
    final location = StorageLocation(
      id: id,
      parentId: _parentId.trim().isEmpty ? null : _parentId.trim(),
      name: _name.text.trim(),
      code: _code.text.trim(),
      description: _description.text.trim(),
      address: _address.text.trim(),
      levelType: _levelType,
      colorHex: _colorHex,
      colorName: _colorName,
      sortOrder: widget.location?.sortOrder ?? 0,
      isActive: _isActive,
    );
    final error = widget.location == null
        ? store.addLocation(location)
        : store.updateLocation(widget.location!.id, location);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final saved = store.locationById(id);
    if (saved == null) {
      setState(() => _error = 'Location was not saved.');
      return;
    }
    Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final parents = _parentOptions(store);
    final previewColor = parseLocationColor(_previewColorHex(store));
    final previewName = _previewColorName(store);

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: width < 620 ? 10 : 24,
        vertical: 18,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 580,
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: _isEditing
                    ? Icons.edit_location_alt_outlined
                    : Icons.add_location_alt_outlined,
                title: _isEditing
                    ? 'Edit Storage Location'
                    : 'New Storage Location',
                subtitle:
                    'Pick a parent to nest the location, a hierarchy level and an optional color. Leave color blank to inherit from the parent.',
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LabeledField(
                        label: 'Location Name',
                        isRequired: true,
                        child: AppInput(
                          controller: _name,
                          hint: 'e.g. Block A, Cold Room, Rack 3',
                          prefixIcon: Icons.warehouse_outlined,
                          autofocus: true,
                          onChanged: (_) {
                            if (_error != null) setState(() => _error = null);
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      FormRow(
                        children: [
                          LabeledField(
                            label: 'Location Code',
                            child: AppInput(
                              controller: _code,
                              hint: 'e.g. STR-01',
                              prefixIcon: Icons.qr_code_2_rounded,
                              onChanged: (_) {
                                if (_error != null) {
                                  setState(() => _error = null);
                                }
                              },
                            ),
                          ),
                          LabeledField(
                            label: 'Availability',
                            child: Container(
                              height: 48,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceTint,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _isActive
                                          ? 'Active for new sales'
                                          : 'Inactive (hidden from new selections)',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.text,
                                      ),
                                    ),
                                  ),
                                  Switch(
                                    key: const ValueKey(
                                      'location-editor-active',
                                    ),
                                    value: _isActive,
                                    onChanged: (value) =>
                                        setState(() => _isActive = value),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FormRow(
                        children: [
                          LabeledField(
                            label: 'Description',
                            child: AppInput(
                              controller: _description,
                              hint: 'Optional notes about this location',
                              maxLines: 2,
                            ),
                          ),
                          LabeledField(
                            label: 'Address',
                            child: AppInput(
                              controller: _address,
                              hint: 'Optional physical address',
                              prefixIcon: Icons.location_on_outlined,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FormRow(
                        children: [
                          LabeledField(
                            label: 'Parent Location',
                            child: AppDropdown<String>(
                              value: _parentId,
                              items: [
                                const DropdownMenuItem<String>(
                                  value: '',
                                  child: Text('No parent (top-level store)'),
                                ),
                                for (final parent in parents)
                                  DropdownMenuItem<String>(
                                    value: parent.id,
                                    child: Text(
                                      store.locationPathLabel(parent.id),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (value) {
                                setState(() {
                                  _parentId = value ?? '';
                                  if (_parentId.isEmpty &&
                                      _levelType != StorageLevel.store) {
                                    _levelType = StorageLevel.store;
                                  } else if (_parentId.isNotEmpty &&
                                      _levelType == StorageLevel.store) {
                                    _levelType = StorageLevel.zone;
                                  }
                                  _error = null;
                                });
                              },
                            ),
                          ),
                          LabeledField(
                            label: 'Hierarchy Level',
                            isRequired: true,
                            child: AppDropdown<StorageLevel>(
                              value: _levelType,
                              items: [
                                for (final level in StorageLevel.values)
                                  DropdownMenuItem<StorageLevel>(
                                    value: level,
                                    child: Text(level.label),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;
                                setState(() {
                                  _levelType = value;
                                  _error = null;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      LabeledField(
                        label: 'Color',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: previewColor,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _colorHex.trim().isEmpty
                                        ? 'Inherited · $previewName'
                                        : 'Selected · $previewName',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.text,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _ColorOption(
                                  label: 'Inherit from parent',
                                  color: parseLocationColor(
                                    _parentId.isEmpty
                                        ? AppStore.defaultLocationColorHex
                                        : store.effectiveColorHex(_parentId),
                                  ),
                                  selected: _colorHex.trim().isEmpty,
                                  onTap: () => setState(() {
                                    _colorHex = '';
                                    _colorName = '';
                                    _error = null;
                                  }),
                                ),
                                for (final entry
                                    in store.activeProductColors)
                                  _ColorOption(
                                    label: entry.name,
                                    color: parseLocationColor(entry.hexCode),
                                    selected: _colorHex.toUpperCase() ==
                                        entry.hexCode.toUpperCase(),
                                    onTap: () => setState(() {
                                      _colorHex = entry.hexCode;
                                      _colorName = entry.name;
                                      _error = null;
                                    }),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: InlineMessage(message: _error!),
                        ),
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
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      _isEditing ? 'Save Changes' : 'Create Location',
                    ),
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

class _ColorOption extends StatelessWidget {
  const _ColorOption({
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.12)
              : AppColors.surfaceTint,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? color : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LocationColorDot(color: color, size: 10, borderColor: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? color : AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
