import 'package:flutter/material.dart';

import '../../core/rbac/app_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

class RolesPage extends StatefulWidget {
  const RolesPage({super.key});

  @override
  State<RolesPage> createState() => RolesPageState();
}

class RolesPageState extends State<RolesPage> {
  Future<void> openNewRole() => _openRoleDialog(null);

  Future<void> _openRoleDialog(AppRole? role) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RoleDialog(role: role),
    );
    if (!mounted || saved != true) return;
    showAppSnack(
      context,
      role == null ? 'Role created.' : 'Role ${role.name} updated.',
    );
  }

  Future<void> _deleteRole(AppRole role) async {
    final store = StoreScope.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Delete role?',
      message:
          '${role.name} will no longer be available when assigning roles to staff accounts.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!mounted || !ok) return;
    final error = store.deleteRole(role.id);
    if (!mounted) return;
    if (error != null) {
      showAppSnack(context, error);
      return;
    }
    showAppSnack(context, 'Role ${role.name} deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final canManage = store.hasPermission(AppPermission.rolesManage);

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Roles control which modules and actions each staff account can access.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                PillBadge(
                  label:
                      '${store.roles.length} role${store.roles.length == 1 ? '' : 's'}',
                  tone: PillTone.neutral,
                  dense: true,
                ),
              ],
            ),
          ),
          if (!canManage) ...[
            const SizedBox(height: 12),
            const InlineMessage(
              message:
                  'You have read-only access to roles and permissions.',
              isError: false,
            ),
          ],
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: AppTable(
              minWidth: 880,
              columns: const [
                AppTableColumn('Role', flex: 1.35),
                AppTableColumn('Description', flex: 2.7),
                AppTableColumn('Permissions', flex: 1.0),
                AppTableColumn('Type', flex: 0.85),
                AppTableColumn('', flex: 0.9),
              ],
              rows: [
                for (final role in store.roles)
                  AppTableRow(
                    cells: [
                      appCell(role.name, bold: true),
                      appCell(
                        role.description.trim().isEmpty
                            ? 'No description'
                            : role.description,
                      ),
                      PillBadge(
                        label: role.isAdministrator
                            ? 'All (${allPermissionKeys.length})'
                            : '${role.permissions.length} permission${role.permissions.length == 1 ? '' : 's'}',
                        tone: role.isAdministrator
                            ? PillTone.info
                            : PillTone.neutral,
                        dense: true,
                      ),
                      PillBadge(
                        label: role.isSystem ? 'System' : 'Custom',
                        tone: role.isSystem
                            ? PillTone.purple
                            : PillTone.success,
                        dense: true,
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (role.isAdministrator)
                            const Tooltip(
                              message: 'Full access is locked for this role',
                              child: Icon(
                                Icons.lock_outline_rounded,
                                size: 18,
                                color: AppColors.muted,
                              ),
                            )
                          else if (canManage)
                            IconButton(
                              tooltip: 'Edit role',
                              constraints: const BoxConstraints(
                                minWidth: 30,
                                minHeight: 30,
                              ),
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.edit_outlined,
                                size: 18,
                                color: AppColors.info,
                              ),
                              onPressed: () => _openRoleDialog(role),
                            ),
                          if (!role.isSystem && canManage)
                            IconButton(
                              tooltip: 'Delete role',
                              constraints: const BoxConstraints(
                                minWidth: 30,
                                minHeight: 30,
                              ),
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: AppColors.danger,
                              ),
                              onPressed: () => _deleteRole(role),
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

class _RoleDialog extends StatefulWidget {
  const _RoleDialog({this.role});

  final AppRole? role;

  @override
  State<_RoleDialog> createState() => _RoleDialogState();
}

class _RoleDialogState extends State<_RoleDialog> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final Set<String> _selected;
  String? _error;

  bool get _isAdministrator => widget.role?.isAdministrator ?? false;
  bool get _locked => _isAdministrator;
  bool get _nameLocked => widget.role?.isSystem ?? false;

  @override
  void initState() {
    super.initState();
    final role = widget.role;
    _name = TextEditingController(text: role?.name ?? '');
    _description = TextEditingController(text: role?.description ?? '');
    _selected = role == null
        ? <String>{}
        : role.isAdministrator
            ? allPermissionKeys.toSet()
            : role.permissions.toSet();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _toggle(AppPermission permission, bool selected) {
    if (_locked) return;
    setState(() {
      if (selected) {
        _selected.add(permission.key);
      } else {
        _selected.remove(permission.key);
      }
    });
  }

  void _save() {
    final store = StoreScope.of(context);
    final existing = widget.role;
    final role = AppRole(
      id: existing?.id ?? '',
      name: existing?.isSystem == true ? existing!.name : _name.text,
      description: _description.text,
      permissions: allPermissionKeys
          .where((key) => _selected.contains(key))
          .toList(),
      isSystem: existing?.isSystem ?? false,
    );
    final error = existing == null
        ? store.addRole(role)
        : store.updateRole(existing.id, role);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final existing = widget.role;
    final canManage = store.hasPermission(AppPermission.rolesManage);

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.admin_panel_settings_outlined,
                title: existing == null ? 'New Role' : 'Edit Role',
                subtitle:
                    'Choose what staff accounts assigned to this role can see and do.',
                onClose: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_locked) ...[
                        const InlineMessage(
                          message:
                              'The Administrator role always has full access and cannot be changed.',
                          isError: false,
                        ),
                        const SizedBox(height: 12),
                      ],
                      FormRow(
                        children: [
                          LabeledField(
                            label: 'Role Name',
                            isRequired: true,
                            child: AppInput(
                              key: const ValueKey('role-name-input'),
                              controller: _name,
                              hint: 'e.g. Store Supervisor',
                              prefixIcon: Icons.badge_outlined,
                              readOnly: _locked || _nameLocked,
                            ),
                          ),
                          LabeledField(
                            label: 'Description',
                            child: AppInput(
                              key: const ValueKey('role-description-input'),
                              controller: _description,
                              hint: 'What this role is responsible for',
                              readOnly: _locked,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'PERMISSIONS',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.9,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                          if (!_locked && canManage)
                            TextButton(
                              onPressed: () => setState(() {
                                _selected.addAll(allPermissionKeys);
                              }),
                              child: const Text('Select all'),
                            ),
                          if (!_locked && canManage)
                            TextButton(
                              onPressed: () => setState(_selected.clear),
                              child: const Text('Clear'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (final group in PermissionGroup.values) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 6),
                          child: Text(
                            group.label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                        for (final permission in AppPermission.values)
                          if (permission.group == group)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: _PermissionTile(
                                key: ValueKey(
                                  'role-permission-${permission.key}',
                                ),
                                permission: permission,
                                selected: _selected.contains(permission.key),
                                enabled: !_locked && canManage,
                                onChanged: (value) =>
                                    _toggle(permission, value),
                              ),
                            ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        InlineMessage(message: _error!),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(_locked ? 'Close' : 'Cancel'),
                  ),
                  if (!_locked && canManage)
                    FilledButton.icon(
                      onPressed: _save,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                        existing == null ? 'Create Role' : 'Save Changes',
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

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    super.key,
    required this.permission,
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final AppPermission permission;
  final bool selected;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.infoBg : AppColors.surfaceTint,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: enabled ? () => onChanged(!selected) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppColors.info : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: enabled
                    ? (value) => onChanged(value ?? false)
                    : null,
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      permission.label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      permission.description,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
