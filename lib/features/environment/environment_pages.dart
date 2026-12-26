import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/rbac/app_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../services/image_optimizer.dart';
import '../../shared/widgets/ui.dart';

PillTone _roleTone(AppRole? role) => switch (role?.id) {
      AppRole.administratorId => PillTone.info,
      AppRole.managerId => PillTone.purple,
      AppRole.cashierId => PillTone.neutral,
      _ => PillTone.success,
    };

// -----------------------------------------------------------------------------
// User management
// -----------------------------------------------------------------------------

/// Device user accounts that can sign in to the Smart Invoice Client.
class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => UsersPageState();
}

class UsersPageState extends State<UsersPage> {
  Future<void> openNewUser() => _openUserDialog(null);

  Future<void> _openUserDialog(AppUser? user) async {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.usersManage)) {
      showAppSnack(context, 'You do not have permission to manage users.');
      return;
    }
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
    if (!store.hasPermission(AppPermission.usersManage)) {
      showAppSnack(context, 'You do not have permission to manage users.');
      return;
    }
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
    final canManage = store.hasPermission(AppPermission.usersManage);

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
                    'Staff accounts allowed to sign in to this EBM device',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                PillBadge(
                  label: '${store.users.length} user${store.users.length == 1 ? '' : 's'}',
                  tone: PillTone.neutral,
                  dense: true,
                ),
              ],
            ),
          ),
          if (!canManage) ...[
            const SizedBox(height: 12),
            const InlineMessage(
              message: 'You have read-only access to user accounts.',
              isError: false,
            ),
          ],
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: AppTable(
              minWidth: 660,
              columns: const [
                AppTableColumn('User ID', flex: 1.1),
                AppTableColumn('Full Name', flex: 1.8),
                AppTableColumn('Role', flex: 1.1),
                AppTableColumn('Status', flex: 0.9),
                AppTableColumn('', flex: 1.0),
              ],
              rows: [
                for (final user in store.users)
                  AppTableRow(
                    cells: [
                      appCell(user.userId, bold: true),
                      appCell(user.userNm),
                      PillBadge(
                        label: store.roleNameForUser(user),
                        tone: _roleTone(store.roleForUser(user)),
                        dense: true,
                      ),
                      PillBadge(
                        label: user.useYn ? 'Active' : 'Disabled',
                        tone: user.useYn ? PillTone.success : PillTone.neutral,
                        dense: true,
                      ),
                      if (canManage)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit user',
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
                              onPressed: () => _openUserDialog(user),
                            ),
                            IconButton(
                              tooltip: 'Delete user',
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
                              onPressed: () => _deleteUser(user),
                            ),
                          ],
                        )
                      else
                        const Tooltip(
                          message: 'User management access required',
                          child: Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: AppColors.muted,
                          ),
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
  bool _roleInitialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = widget.user;
    _userId = TextEditingController(text: user?.userId ?? '');
    _userNm = TextEditingController(text: user?.userNm ?? '');
    _pwd = TextEditingController();
    _role = AppRole.cashierId;
    _useYn = user?.useYn ?? true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_roleInitialized) return;
    _roleInitialized = true;
    final store = StoreScope.of(context);
    final existing = widget.user == null
        ? null
        : store.roleForUser(widget.user!);
    if (existing != null) {
      _role = existing.id;
    } else if (store.roles.isNotEmpty) {
      _role = store.roleByIdentifier(AppRole.cashierId)?.id ??
          store.roles.first.id;
    }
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
    final enteredPwd = _pwd.text;
    final pwd = widget.user != null && enteredPwd.isEmpty
        ? widget.user!.pwd
        : enteredPwd;
    final user = AppUser(
      userId: _userId.text.trim(),
      userNm: _userNm.text.trim(),
      pwd: pwd,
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
    final store = StoreScope.of(context);
    final roleOptions = store.roles;
    final selectedRole = roleOptions.any((role) => role.id == _role)
        ? _role
        : roleOptions.isEmpty
            ? _role
            : roleOptions.first.id;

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
                      FormRow(
                        children: [
                          LabeledField(
                            label: 'User ID',
                            isRequired: true,
                            child: AppInput(
                              controller: _userId,
                              hint: 'e.g. cashier2',
                              prefixIcon: Icons.person_outline_rounded,
                            ),
                          ),
                          LabeledField(
                            label: 'Full Name',
                            isRequired: true,
                            child: AppInput(
                              controller: _userNm,
                              hint: 'Display name',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FormRow(
                        children: [
                          LabeledField(
                            label: 'Role',
                            child: AppDropdown<String>(
                              value: selectedRole,
                              items: dropdownOptions([
                                for (final role in roleOptions)
                                  (value: role.id, label: role.name),
                              ]),
                              onChanged: (value) => setState(
                                () => _role = value ?? selectedRole,
                              ),
                            ),
                          ),
                          LabeledField(
                            label: widget.user == null ? 'Password' : 'New Password',
                            isRequired: widget.user == null,
                            child: AppInput(
                              controller: _pwd,
                              hint: widget.user == null
                                  ? 'Minimum 4 characters'
                                  : 'Leave blank to keep current password',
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
  const SettingsPage({super.key, this.onOpenPosConfig});

  final VoidCallback? onOpenPosConfig;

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
  late final TextEditingController _cmcKey;
  late final TextEditingController _contactAdrs;
  late final TextEditingController _contactTel;
  late final TextEditingController _contactEmail;
  late final TextEditingController _website;
  String _logoBase64 = '';
  bool _demoMode = true;
  bool _logoBusy = false;
  String? _logoError;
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
    _cmcKey = TextEditingController();
    _contactAdrs = TextEditingController();
    _contactTel = TextEditingController();
    _contactEmail = TextEditingController();
    _website = TextEditingController();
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
    _cmcKey.text = settings.cmcKey;
    _demoMode = settings.demoMode;
    _contactAdrs.text = settings.contactAdrs;
    _contactTel.text = settings.contactTel;
    _contactEmail.text = settings.contactEmail;
    _website.text = settings.website;
    _logoBase64 = settings.logoBase64;
  }

  @override
  void dispose() {
    _tin.dispose();
    _bhfId.dispose();
    _taxprNm.dispose();
    _bhfNm.dispose();
    _serial.dispose();
    _url.dispose();
    _cmcKey.dispose();
    _contactAdrs.dispose();
    _contactTel.dispose();
    _contactEmail.dispose();
    _website.dispose();
    super.dispose();
  }

  Uint8List? get _logoBytes {
    final raw = _logoBase64.trim();
    if (raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> _pickLogo() async {
    if (_logoBusy) return;
    setState(() {
      _logoBusy = true;
      _logoError = null;
    });
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: 'Choose company logo',
        type: FileType.custom,
        allowedExtensions: ImageOptimizer.supportedExtensions,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _logoBusy = false;
        _logoError =
            'The image picker could not be opened. Choose a JPG, PNG or WebP logo.';
      });
      return;
    }
    if (!mounted) return;
    if (files.isEmpty) {
      setState(() => _logoBusy = false);
      return;
    }
    final file = files.first;
    try {
      final bytes = await file.readAsBytes();
      final validation = ImageOptimizer.validate(file.name, bytes);
      if (validation != null) {
        if (!mounted) return;
        setState(() {
          _logoBusy = false;
          _logoError = validation;
        });
        return;
      }
      final optimized = await ImageOptimizer.process(
        bytes,
        fileName: file.name,
      );
      final stored = optimized.imageBytes.length <= 900 * 1024
          ? optimized.imageBytes
          : optimized.thumbnailBytes;
      if (!mounted) return;
      setState(() {
        _logoBase64 = base64Encode(stored);
        _logoBusy = false;
        _logoError = null;
      });
      showAppSnack(context, 'Logo ready. Save settings to keep it.');
    } on ImageOptimizerException catch (error) {
      if (!mounted) return;
      final message = error.message;
      setState(() {
        _logoBusy = false;
        _logoError = message.contains('5 MB')
            ? 'The logo must be 5 MB or smaller.'
            : message.contains('JPG')
                ? 'Choose a JPG, PNG or WebP logo.'
                : message.contains('empty')
                    ? 'The selected logo is empty.'
                    : 'The selected logo could not be read. Choose a JPG, PNG or WebP image.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _logoBusy = false;
        _logoError =
            'The selected logo could not be read. Choose a JPG, PNG or WebP image.';
      });
    }
  }

  Future<void> _removeLogo() async {
    if (_logoBase64.trim().isEmpty || _logoBusy) return;
    final ok = await confirmDialog(
      context,
      title: 'Remove company logo?',
      message:
          'After you save settings, invoices and PDFs will show the company initials instead of a logo.',
      confirmLabel: 'Remove Logo',
      destructive: true,
    );
    if (!mounted || !ok) return;
    setState(() {
      _logoBase64 = '';
      _logoError = null;
    });
  }

  void _save() {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.settingsManage)) {
      setState(
        () => _error = 'You do not have permission to change system settings.',
      );
      return;
    }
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
    final contactEmail = _contactEmail.text.trim();
    if (contactEmail.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(contactEmail)) {
      setState(() => _error = 'Enter a valid contact email address or leave it empty.');
      return;
    }
    final cmcKey = _cmcKey.text.trim();
    if (!_demoMode && cmcKey.isEmpty) {
      setState(() => _error = 'CMC key is required for live VSDC submission.');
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
        cmcKey: cmcKey,
        demoMode: _demoMode,
        contactAdrs: _contactAdrs.text.trim(),
        contactTel: _contactTel.text.trim(),
        contactEmail: contactEmail,
        website: _website.text.trim(),
        logoBase64: _logoBase64.trim(),
      ),
    );
    setState(() => _error = null);
    showAppSnack(context, 'System settings saved.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final canManage = store.hasPermission(AppPermission.settingsManage);

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.onOpenPosConfig != null &&
              store.hasPermission(AppPermission.posConfigView)) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: AppCard(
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
                            Icons.tune_rounded,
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
                                'POS Configuration & Master Data',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.text,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Manage product categories, locations, colors, units, payment methods, invoice types, currencies, customer types and tax categories in one place.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.muted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        PillBadge(
                          label:
                              '${store.masterData.categories.length + store.storageLocations.length + store.masterData.colors.length + store.masterData.units.length + store.masterData.paymentMethods.length + store.masterData.invoiceTypes.length + store.masterData.currencies.length + store.masterData.customerTypes.length + store.masterData.taxCategories.length} records',
                          tone: PillTone.info,
                          dense: true,
                        ),
                        FilledButton.icon(
                          key: const ValueKey('settings-open-pos-config'),
                          onPressed: widget.onOpenPosConfig,
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: const Text('Configure POS Data'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (!canManage) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: const InlineMessage(
                message: 'You have read-only access to system settings.',
                isError: false,
              ),
            ),
            const SizedBox(height: 12),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: AppCard(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionLabel('Taxpayer & Branch'),
                  const SizedBox(height: 12),
                  FormRow(
                    children: [
                      LabeledField(
                        label: 'TIN',
                        isRequired: true,
                        child: AppInput(
                          controller: _tin,
                          hint: '9-digit taxpayer number',
                          prefixIcon: Icons.business_outlined,
                        ),
                      ),
                      LabeledField(
                        label: 'Branch ID',
                        child: AppInput(
                          controller: _bhfId,
                          hint: '00',
                          prefixIcon: Icons.store_mall_directory_outlined,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FormRow(
                    children: [
                      LabeledField(
                        label: 'Taxpayer Name',
                        child: AppInput(controller: _taxprNm, hint: 'Registered taxpayer name'),
                      ),
                      LabeledField(
                        label: 'Branch Name',
                        child: AppInput(controller: _bhfNm, hint: 'e.g. Head Office'),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Divider(height: 1),
                  ),
                  const _SectionLabel('Invoice Branding & Contact'),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceTint,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _logoBytes != null
                            ? Image.memory(
                                _logoBytes!,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                              )
                            : const Icon(
                                Icons.business_rounded,
                                size: 32,
                                color: AppColors.muted,
                              ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Company logo',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.text,
                              ),
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              'Printed on invoices, PDFs and receipts. PNG, JPG or WebP up to 5 MB; processed only on this device.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    textStyle: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onPressed: _logoBusy || !canManage
                                      ? null
                                      : _pickLogo,
                                  icon: _logoBusy
                                      ? const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.upload_file_rounded,
                                          size: 17,
                                        ),
                                  label: Text(
                                    _logoBytes == null
                                        ? 'Choose logo'
                                        : 'Change logo',
                                  ),
                                ),
                                if (_logoBytes != null)
                                  TextButton.icon(
                                    onPressed: _logoBusy || !canManage
                                      ? null
                                      : _removeLogo,
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 17,
                                    ),
                                    label: const Text('Remove'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_logoError != null) ...[
                    const SizedBox(height: 10),
                    InlineMessage(message: _logoError!),
                  ],
                  const SizedBox(height: 16),
                  FormRow(
                    children: [
                      LabeledField(
                        label: 'Contact Address',
                        child: AppInput(
                          controller: _contactAdrs,
                          hint: 'e.g. KG 11 Ave, Kigali',
                          prefixIcon: Icons.location_on_outlined,
                        ),
                      ),
                      LabeledField(
                        label: 'Contact Phone',
                        child: AppInput(
                          controller: _contactTel,
                          hint: '+250 788 000 000',
                          prefixIcon: Icons.phone_outlined,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FormRow(
                    children: [
                      LabeledField(
                        label: 'Contact Email',
                        child: AppInput(
                          controller: _contactEmail,
                          hint: 'billing@company.rw',
                          prefixIcon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                        ),
                      ),
                      LabeledField(
                        label: 'Website',
                        child: AppInput(
                          controller: _website,
                          hint: 'www.company.rw',
                          prefixIcon: Icons.language_rounded,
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
                  FormRow(
                    flex: const [1, 2],
                    children: [
                      LabeledField(
                        label: 'Device Serial',
                        child: AppInput(
                          controller: _serial,
                          hint: 'e.g. POS-001',
                          prefixIcon: Icons.devices_other_outlined,
                        ),
                      ),
                      LabeledField(
                        label: 'VSDC Server URL',
                        isRequired: true,
                        child: AppInput(
                          controller: _url,
                          hint: 'https://sdcsandbox.rra.gov.rw',
                          prefixIcon: Icons.cloud_outlined,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FormRow(
                    flex: const [1, 2],
                    children: [
                      LabeledField(
                        label: 'CMC Key',
                        isRequired: !_demoMode,
                        child: AppInput(
                          controller: _cmcKey,
                          hint: 'CMC key from RRA VSDC',
                          prefixIcon: Icons.key_outlined,
                        ),
                      ),
                      LabeledField(
                        label: 'Submission Mode',
                        child: Container(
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
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Demo / Offline Simulation',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.text,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Simulate submissions locally until live VSDC credentials are ready.',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.muted,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                key: const Key('settings-demo-mode'),
                                value: _demoMode,
                                onChanged: canManage
                                    ? (value) =>
                                        setState(() => _demoMode = value)
                                    : null,
                              ),
                            ],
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
                      onPressed: canManage ? _save : null,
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
  State<CodesPage> createState() => CodesPageState();
}

class CodesPageState extends State<CodesPage> {
  String _cls = 'All';
  final TextEditingController _searchController = TextEditingController();

  void syncCodes() {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.codesSync)) {
      showAppSnack(context, 'You do not have permission to sync reference codes.');
      return;
    }
    showAppSnack(
      context,
      'Code list is up to date (${store.codes.length} codes from the last sync).',
    );
  }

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
                : AppTable(
                    minWidth: 760,
                    paginationResetKey:
                        '$_cls|${_searchController.text.trim().toLowerCase()}',
                    columns: const [
                      AppTableColumn('Class Code', flex: 1.0),
                      AppTableColumn('Class', flex: 2.0),
                      AppTableColumn('Code', flex: 1.2),
                      AppTableColumn('Description', flex: 3.0),
                    ],
                    rows: [
                      for (final code in filtered)
                        AppTableRow(
                          cells: [
                            appCell(code.clsCd),
                            appCell(code.clsNm),
                            appCell(code.cd, bold: true),
                            appCell(code.cdNm),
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
