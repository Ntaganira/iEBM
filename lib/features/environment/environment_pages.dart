import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

const _roles = ['Administrator', 'Manager', 'Cashier'];

// -----------------------------------------------------------------------------
// User management
// -----------------------------------------------------------------------------

/// Device user accounts that can sign in to the Smart Invoice Client.
class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  Future<void> _openUserDialog(AppUser? user) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _UserDialog(user: user),
    );
    if (!mounted || saved != true) return;
    showAppSnack(
      context,
      user == null ? 'User created.' : 'User ${user.userId} updated.',
    );
  }

  Future<void> _deleteUser(AppUser user) async {
    final store = StoreScope.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Delete user?',
      message:
          '${user.userNm} (${user.userId}) will no longer be able to sign in on this device.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!mounted || !ok) return;
    final error = store.deleteUser(user.userId);
    if (!mounted) return;
    if (error != null) {
      showAppSnack(context, error);
      return;
    }
    showAppSnack(context, 'User ${user.userId} deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'User Management',
            subtitle: 'Staff accounts allowed to sign in to this EBM device',
            actions: [
              FilledButton.icon(
                onPressed: () => _openUserDialog(null),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('New User'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: appDataTable(
                columns: const ['User ID', 'Full Name', 'Role', 'Status', ''],
                rows: [
                  for (final user in store.users)
                    DataRow(
                      key: ValueKey(user.userId),
                      cells: [
                        DataCell(
                          Text(
                            user.userId,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        DataCell(
                          SizedBox(
                            width: 180,
                            child: Text(
                              user.userNm,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        DataCell(
                          PillBadge(
                            label: user.role,
                            tone: user.role == 'Administrator'
                                ? PillTone.info
                                : user.role == 'Manager'
                                    ? PillTone.purple
                                    : PillTone.neutral,
                            dense: true,
                          ),
                        ),
                        DataCell(
                          PillBadge(
                            label: user.useYn ? 'Active' : 'Disabled',
                            tone: user.useYn ? PillTone.success : PillTone.neutral,
                            dense: true,
                          ),
                        ),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit user',
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: AppColors.info,
                                ),
                                onPressed: () => _openUserDialog(user),
                              ),
                              IconButton(
                                tooltip: 'Delete user',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: AppColors.danger,
                                ),
                                onPressed: () => _deleteUser(user),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UserDialog extends StatefulWidget {
  const _UserDialog({this.user});

  final AppUser? user;

  @override
  State<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends State<_UserDialog> {
  late final TextEditingController _userId;
  late final TextEditingController _userNm;
  late final TextEditingController _pwd;
  late String _role;
  late bool _useYn;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = widget.user;
    _userId = TextEditingController(text: user?.userId ?? '');
    _userNm = TextEditingController(text: user?.userNm ?? '');
    _pwd = TextEditingController(text: user?.pwd ?? '');
    _role = _roles.contains(user?.role) ? user!.role : 'Cashier';
    _useYn = user?.useYn ?? true;
  }

  @override
  void dispose() {
    _userId.dispose();
    _userNm.dispose();
    _pwd.dispose();
    super.dispose();
  }

  void _save() {
    final store = StoreScope.of(context);
    if (widget.user != null &&
        widget.user!.userId == store.currentUser?.userId &&
        !_useYn) {
      setState(() => _error = 'You cannot disable the signed-in user.');
      return;
    }
    final user = AppUser(
      userId: _userId.text.trim(),
      userNm: _userNm.text.trim(),
      pwd: _pwd.text,
      role: _role,
      useYn: _useYn,
    );
    final error = widget.user == null
        ? store.addUser(user)
        : store.updateUser(widget.user!.userId, user);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final roleOptions = _roles.contains(_role) ? _roles : [..._roles, _role];

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.manage_accounts_outlined,
                title: widget.user == null ? 'New User' : 'Edit User',
                subtitle:
                    'Users sign in to this device with their user ID and password.',
                onClose: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: LabeledField(
                              label: 'User ID',
                              isRequired: true,
                              child: AppInput(
                                controller: _userId,
                                hint: 'e.g. cashier2',
                                prefixIcon: Icons.person_outline_rounded,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: LabeledField(
                              label: 'Full Name',
                              isRequired: true,
                              child: AppInput(
                                controller: _userNm,
                                hint: 'Display name',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: LabeledField(
                              label: 'Role',
                              child: AppDropdown<String>(
                                value: _role,
                                items: dropdownOptions([
                                  for (final role in roleOptions)
                                    (value: role, label: role),
                                ]),
                                onChanged: (value) =>
                                    setState(() => _role = value ?? 'Cashier'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: LabeledField(
                              label: 'Password',
                              isRequired: true,
                              child: AppInput(
                                controller: _pwd,
                                hint: 'Minimum 4 characters',
                                prefixIcon: Icons.lock_outline_rounded,
                                obscureText: _obscure,
                                suffix: IconButton(
                                  tooltip: _obscure ? 'Show password' : 'Hide password',
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 19,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceTint,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'User can sign in to this device',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.text,
                                ),
                              ),
                            ),
                            Switch(
                              value: _useYn,
                              onChanged: (value) => setState(() => _useYn = value),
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
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(widget.user == null ? 'Create User' : 'Save Changes'),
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

// -----------------------------------------------------------------------------
// Change password
// -----------------------------------------------------------------------------

/// Lets the signed-in user change their own password.
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final TextEditingController _current = TextEditingController();
  final TextEditingController _new = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    final store = StoreScope.of(context);
    if (_new.text != _confirm.text) {
      setState(() => _error = 'New password and confirmation do not match.');
      return;
    }
    final error = store.changePassword(_current.text, _new.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _error = null;
      _current.clear();
      _new.clear();
      _confirm.clear();
    });
    showAppSnack(context, 'Password updated successfully.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'Change Password',
            subtitle: 'Update the password you use to sign in on this device',
          ),
          const SizedBox(height: 18),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: AppCard(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.navy.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.lock_reset_rounded,
                          size: 20,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              store.currentUser == null
                                  ? 'Signed-in user'
                                  : '${store.currentUser!.userNm} (${store.currentUser!.userId})',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Passwords are stored for this device only and can be reset by an administrator.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  LabeledField(
                    label: 'Current Password',
                    isRequired: true,
                    child: AppInput(
                      controller: _current,
                      hint: 'Enter your current password',
                      prefixIcon: Icons.lock_outline_rounded,
                      obscureText: _obscure,
                      onChanged: (_) => setState(() => _error = null),
                    ),
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'New Password',
                    isRequired: true,
                    child: AppInput(
                      controller: _new,
                      hint: 'At least 4 characters',
                      prefixIcon: Icons.lock_outline_rounded,
                      obscureText: _obscure,
                      onChanged: (_) => setState(() => _error = null),
                    ),
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Confirm New Password',
                    isRequired: true,
                    child: AppInput(
                      controller: _confirm,
                      hint: 'Repeat the new password',
                      prefixIcon: Icons.lock_outline_rounded,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      onChanged: (_) => setState(() => _error = null),
                      suffix: IconButton(
                        tooltip: _obscure ? 'Show passwords' : 'Hide passwords',
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 19,
                        ),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    InlineMessage(message: _error!),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Update Password'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// System settings
// -----------------------------------------------------------------------------

/// Device configuration: taxpayer identity, branch, device serial and the
/// configurable VSDC server URL.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _tin;
  late final TextEditingController _bhfId;
  late final TextEditingController _taxprNm;
  late final TextEditingController _bhfNm;
  late final TextEditingController _serial;
  late final TextEditingController _url;
  bool _initialised = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tin = TextEditingController();
    _bhfId = TextEditingController();
    _taxprNm = TextEditingController();
    _bhfNm = TextEditingController();
    _serial = TextEditingController();
    _url = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final settings = StoreScope.of(context).settings;
    _tin.text = settings.tin;
    _bhfId.text = settings.bhfId;
    _taxprNm.text = settings.taxprNm;
    _bhfNm.text = settings.bhfNm;
    _serial.text = settings.deviceSerial;
    _url.text = settings.serverUrl;
  }

  @override
  void dispose() {
    _tin.dispose();
    _bhfId.dispose();
    _taxprNm.dispose();
    _bhfNm.dispose();
    _serial.dispose();
    _url.dispose();
    super.dispose();
  }

  void _save() {
    final store = StoreScope.of(context);
    final tin = _tin.text.trim();
    if (tin.isEmpty) {
      setState(() => _error = 'TIN is required.');
      return;
    }
    final url = _url.text.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      setState(() => _error = 'VSDC server URL must start with http:// or https://.');
      return;
    }
    store.updateSettings(
      store.settings.copyWith(
        tin: tin,
        bhfId: _bhfId.text.trim().isEmpty ? '00' : _bhfId.text.trim(),
        taxprNm: _taxprNm.text.trim(),
        bhfNm: _bhfNm.text.trim(),
        deviceSerial: _serial.text.trim(),
        serverUrl: url,
      ),
    );
    setState(() => _error = null);
    showAppSnack(context, 'System settings saved.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(
            title: 'System Setting',
            subtitle: 'Taxpayer identity, device serial and VSDC connection for this client',
          ),
          const SizedBox(height: 18),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: AppCard(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionLabel('Taxpayer & Branch'),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: LabeledField(
                          label: 'TIN',
                          isRequired: true,
                          child: AppInput(
                            controller: _tin,
                            hint: '9-digit taxpayer number',
                            prefixIcon: Icons.business_outlined,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: LabeledField(
                          label: 'Branch ID',
                          child: AppInput(
                            controller: _bhfId,
                            hint: '00',
                            prefixIcon: Icons.store_mall_directory_outlined,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: LabeledField(
                          label: 'Taxpayer Name',
                          child: AppInput(controller: _taxprNm, hint: 'Registered taxpayer name'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: LabeledField(
                          label: 'Branch Name',
                          child: AppInput(controller: _bhfNm, hint: 'e.g. Head Office'),
                        ),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Divider(height: 1),
                  ),
                  const _SectionLabel('Device & VSDC Connection'),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: LabeledField(
                          label: 'Device Serial',
                          child: AppInput(
                            controller: _serial,
                            hint: 'e.g. POS-001',
                            prefixIcon: Icons.devices_other_outlined,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: LabeledField(
                          label: 'VSDC Server URL',
                          isRequired: true,
                          child: AppInput(
                            controller: _url,
                            hint: 'https://sdcsandbox.rra.gov.rw',
                            prefixIcon: Icons.cloud_outlined,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 24,
                    runSpacing: 14,
                    children: [
                      InfoTile(
                        label: 'Last Sale Invoice No',
                        value: '#${store.settings.lastSaleInvcNo}',
                        width: 170,
                      ),
                      InfoTile(
                        label: 'Last Receipt No',
                        value: '${store.settings.lastRcptNo}',
                        width: 150,
                      ),
                      InfoTile(
                        label: 'Last Purchase Invoice No',
                        value: '${store.settings.lastPchsInvcNo}',
                        width: 200,
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    InlineMessage(message: _error!),
                  ],
                  const SizedBox(height: 20),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: _save,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Save Settings'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.9,
        color: AppColors.muted,
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Codes / currency management
// -----------------------------------------------------------------------------

/// Reference code lists received from RRA VSDC (`selectCodeList`).
class CodesPage extends StatefulWidget {
  const CodesPage({super.key});

  @override
  State<CodesPage> createState() => _CodesPageState();
}

class _CodesPageState extends State<CodesPage> {
  String _cls = 'All';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final classes = <String>[];
    for (final code in store.codes) {
      if (!classes.contains(code.clsNm)) classes.add(code.clsNm);
    }
    final needle = _searchController.text.trim().toLowerCase();
    final filtered = store.codes.where((code) {
      if (_cls != 'All' && code.clsNm != _cls) return false;
      if (needle.isEmpty) return true;
      return code.cd.toLowerCase().contains(needle) ||
          code.cdNm.toLowerCase().contains(needle) ||
          code.clsNm.toLowerCase().contains(needle) ||
          code.clsCd.toLowerCase().contains(needle);
    }).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Currency Management',
            subtitle: 'Reference codes synchronised from RRA VSDC (currencies, units, tax and payment codes)',
            actions: [
              OutlinedButton.icon(
                onPressed: () => showAppSnack(
                  context,
                  'Code list is up to date (${store.codes.length} codes from the last sync).',
                ),
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: const Text('Sync Codes'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 220,
                  child: LabeledField(
                    label: 'Code Class',
                    child: AppDropdown<String>(
                      value: _cls,
                      items: dropdownOptions([
                        (value: 'All', label: 'All classes'),
                        for (final cls in classes) (value: cls, label: cls),
                      ]),
                      onChanged: (value) => setState(() => _cls = value ?? 'All'),
                    ),
                  ),
                ),
                SizedBox(
                  width: 250,
                  child: LabeledField(
                    label: 'Search',
                    child: AppInput(
                      controller: _searchController,
                      hint: 'Code or description',
                      prefixIcon: Icons.search_rounded,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                PillBadge(
                  label: '${filtered.length} of ${store.codes.length} codes',
                  tone: PillTone.neutral,
                  dense: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: filtered.isEmpty
                ? const EmptyState(
                    icon: Icons.list_alt_rounded,
                    title: 'No codes found',
                    message: 'Adjust the class filter or search text.',
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: appDataTable(
                      columns: const ['Class Code', 'Class', 'Code', 'Description'],
                      rows: [
                        for (final code in filtered)
                          DataRow(
                            cells: [
                              DataCell(Text(code.clsCd)),
                              DataCell(
                                SizedBox(
                                  width: 190,
                                  child: Text(
                                    code.clsNm,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  code.cd,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              DataCell(
                                SizedBox(
                                  width: 240,
                                  child: Text(
                                    code.cdNm,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
