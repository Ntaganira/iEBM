import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/navigation/app_section.dart';
import '../../core/rbac/app_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../services/hardware_scanner_detector.dart';
import '../../shared/widgets/ui.dart';
import '../customers/customers_page.dart';
import '../dashboard/dashboard_page.dart';
import '../environment/environment_pages.dart';
import '../environment/pos_configuration_page.dart';
import '../environment/roles_page.dart';
import '../items/items_page.dart';
import '../locations/locations_page.dart';
import '../operations/operations_pages.dart';
import '../pos/pos_page.dart';
import '../scan/scan_search_dialog.dart';
import '../sales/sales_page.dart';

/// Signed-in application frame: navy sidebar, two-line top bar and the
/// active module page.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _sidebarPrefKey = 'iebm.sidebar.collapsed';

  AppSection _section = AppSection.pos;
  bool _envExpanded = true;
  bool _sidebarCollapsed = false;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<PosPageState> _posKey = GlobalKey<PosPageState>();
  final GlobalKey<ScanSearchDialogState> _scanKey =
      GlobalKey<ScanSearchDialogState>();
  final GlobalKey<SalesPageState> _salesKey = GlobalKey<SalesPageState>();
  final GlobalKey<ItemsPageState> _itemsKey = GlobalKey<ItemsPageState>();
  final GlobalKey<LocationsPageState> _locationsKey =
      GlobalKey<LocationsPageState>();
  final GlobalKey<CustomersPageState> _customersKey = GlobalKey<CustomersPageState>();
  final GlobalKey<UsersPageState> _usersKey = GlobalKey<UsersPageState>();
  final GlobalKey<RolesPageState> _rolesKey = GlobalKey<RolesPageState>();
  final GlobalKey<CodesPageState> _codesKey = GlobalKey<CodesPageState>();
  final GlobalKey<PurchasesPageState> _purchasesKey = GlobalKey<PurchasesPageState>();
  late final HardwareScannerDetector _scanner;
  bool _scanDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _scanner = HardwareScannerDetector(onScan: _onHardwareScan);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    _restoreSidebar();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = StoreScope.of(context);
    final currentPermission = _section.permission;
    if (currentPermission == null || store.hasPermission(currentPermission)) {
      return;
    }
    for (final candidate in AppSection.values) {
      final permission = candidate.permission;
      if (permission == null || store.hasPermission(permission)) {
        _section = candidate;
        break;
      }
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    super.dispose();
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted) return false;
    if (_scanDialogOpen) {
      if (_scanKey.currentState?.canAcceptHardwareScan == false) return false;
      return _scanner.handleKeyEvent(event);
    }
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    return _scanner.handleKeyEvent(event);
  }

  void _onHardwareScan(String code) {
    if (!mounted) return;
    if (_scanDialogOpen) {
      _scanKey.currentState?.submitHardwareScan(code);
      return;
    }
    unawaited(_openScanDialog(initialCode: code, target: _scanTargetForSection()));
  }

  ScanTarget _scanTargetForSection() =>
      _section == AppSection.items ? ScanTarget.inventory : ScanTarget.pos;

  Future<void> _openScanDialog({
    ScanTarget? target,
    String? initialCode,
    ScanInputMode? initialMode,
  }) async {
    if (_scanDialogOpen) {
      if (initialCode != null) {
        _scanKey.currentState?.submitHardwareScan(initialCode);
      }
      return;
    }
    final resolvedTarget = target ?? _scanTargetForSection();
    final store = StoreScope.of(context);
    final permission = resolvedTarget == ScanTarget.pos
        ? AppPermission.posUse
        : AppPermission.itemsView;
    if (!store.hasPermission(permission)) {
      showAppSnack(context, 'You do not have permission to use product search.');
      return;
    }
    _scanner.reset();
    if (resolvedTarget == ScanTarget.pos && _section != AppSection.pos) {
      setState(() => _section = AppSection.pos);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _scanDialogOpen) return;
    } else if (resolvedTarget == ScanTarget.inventory &&
        _section != AppSection.items) {
      setState(() => _section = AppSection.items);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _scanDialogOpen) return;
    }
    _scanDialogOpen = true;
    final result = await showDialog<Item>(
      context: context,
      builder: (_) => ScanSearchDialog(
        key: _scanKey,
        target: resolvedTarget,
        initialCode: initialCode,
        initialMode: initialMode,
      ),
    );
    _scanDialogOpen = false;
    _scanner.reset();
    if (!mounted || result == null) return;
    if (resolvedTarget == ScanTarget.pos) {
      _posKey.currentState?.addScannedItem(result);
    } else {
      final itemsState = _itemsKey.currentState;
      if (itemsState != null) await itemsState.revealItem(result);
    }
  }

  Future<void> _restoreSidebar() async {
    final prefs = await SharedPreferences.getInstance();
    final collapsed = prefs.getBool(_sidebarPrefKey) ?? false;
    if (!mounted || collapsed == _sidebarCollapsed) return;
    setState(() => _sidebarCollapsed = collapsed);
  }

  Future<void> _saveSidebar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sidebarPrefKey, _sidebarCollapsed);
  }

  void _toggleSidebar() {
    setState(() => _sidebarCollapsed = !_sidebarCollapsed);
    _saveSidebar();
  }

  void _toggleEnv() {
    final wasCollapsed = _sidebarCollapsed;
    setState(() {
      if (_sidebarCollapsed) {
        _sidebarCollapsed = false;
        _envExpanded = true;
      } else {
        _envExpanded = !_envExpanded;
      }
    });
    if (wasCollapsed) _saveSidebar();
  }

  void _go(AppSection section) {
    final store = StoreScope.of(context);
    final permission = section.permission;
    if (permission != null && !store.hasPermission(permission)) {
      showAppSnack(
        context,
        'You do not have permission to open ${section.pageTitle}.',
      );
      _scaffoldKey.currentState?.closeDrawer();
      return;
    }
    setState(() {
      _section = section;
      if (section.isEnvironmentSubpage) _envExpanded = true;
    });
    _scaffoldKey.currentState?.closeDrawer();
  }

  Future<void> _confirmSignOut() async {
    final store = StoreScope.of(context);
    final ok = await confirmDialog(
      context,
      title: 'Sign out?',
      message:
          'You will be returned to the sign-in screen. Make sure your work is saved before signing out.',
      confirmLabel: 'Sign Out',
      destructive: true,
    );
    if (!mounted || !ok) return;
    store.logout();
  }

  Widget _page() => switch (_section) {
        AppSection.dashboard => DashboardPage(
            onOpenSales: () => _go(AppSection.sales),
            onOpenPos: () => _go(AppSection.pos),
          ),
        AppSection.pos => PosPage(
            key: _posKey,
            onScan: () => unawaited(_openScanDialog(target: ScanTarget.pos)),
          ),
        AppSection.users => UsersPage(key: _usersKey),
        AppSection.roles => RolesPage(key: _rolesKey),
        AppSection.changePassword => const ChangePasswordPage(),
        AppSection.settings => SettingsPage(
            onOpenPosConfig: () => _go(AppSection.posConfig),
          ),
        AppSection.posConfig => const PosConfigurationPage(),
        AppSection.codes => CodesPage(key: _codesKey),
        AppSection.items => ItemsPage(
            key: _itemsKey,
            onScan: () =>
                unawaited(_openScanDialog(target: ScanTarget.inventory)),
          ),
        AppSection.locations => LocationsPage(key: _locationsKey),
        AppSection.customers => CustomersPage(key: _customersKey),
        AppSection.sales => SalesPage(
            key: _salesKey,
            onBack: () => _go(AppSection.dashboard),
          ),
        AppSection.purchases => PurchasesPage(key: _purchasesKey),
        AppSection.imports => const ImportsPage(),
        AppSection.stock => const StockPage(),
      };

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1024;
    final sidebarWidth = _sidebarCollapsed ? 72.0 : 264.0;
    final store = StoreScope.of(context);
    final sidebar = _Sidebar(
      section: _section,
      envExpanded: _envExpanded,
      onSelect: _go,
      onToggleEnv: _toggleEnv,
      canAccess: (section) {
        final permission = section.permission;
        return permission == null || store.hasPermission(permission);
      },
    );

    final pendingSales = store.pendingVsdcCount;
    final topActions = switch (_section) {
      AppSection.pos ||
      AppSection.dashboard ||
      AppSection.changePassword ||
      AppSection.settings ||
      AppSection.posConfig ||
      AppSection.imports ||
      AppSection.stock =>
        const <TopBarAction>[],
      AppSection.users =>
        store.hasPermission(AppPermission.usersManage)
            ? [
                TopBarAction(
                  icon: Icons.person_add_alt_1_rounded,
                  label: 'New User',
                  style: TopBarActionStyle.filled,
                  onPressed: () => _usersKey.currentState?.openNewUser(),
                ),
              ]
            : const <TopBarAction>[],
      AppSection.roles =>
        store.hasPermission(AppPermission.rolesManage)
            ? [
                TopBarAction(
                  icon: Icons.add_moderator_outlined,
                  label: 'New Role',
                  style: TopBarActionStyle.filled,
                  onPressed: () => _rolesKey.currentState?.openNewRole(),
                ),
              ]
            : const <TopBarAction>[],
      AppSection.items =>
        store.hasPermission(AppPermission.itemsManage)
            ? [
                TopBarAction(
                  icon: Icons.add_rounded,
                  label: 'New Item',
                  style: TopBarActionStyle.filled,
                  onPressed: () => _itemsKey.currentState?.openNewItem(),
                ),
              ]
            : const <TopBarAction>[],
      AppSection.locations =>
        store.hasPermission(AppPermission.locationsManage)
            ? [
                TopBarAction(
                  icon: Icons.add_location_alt_outlined,
                  label: 'New Location',
                  style: TopBarActionStyle.filled,
                  onPressed: () =>
                      _locationsKey.currentState?.openNewLocation(),
                ),
              ]
            : const <TopBarAction>[],
      AppSection.customers =>
        store.hasPermission(AppPermission.customersManage)
            ? [
                TopBarAction(
                  icon: Icons.person_add_alt_1_rounded,
                  label: 'New Customer',
                  style: TopBarActionStyle.filled,
                  onPressed: () =>
                      _customersKey.currentState?.openNewCustomer(),
                ),
              ]
            : const <TopBarAction>[],
      AppSection.codes =>
        store.hasPermission(AppPermission.codesSync)
            ? [
                TopBarAction(
                  icon: Icons.sync_rounded,
                  label: 'Sync Codes',
                  onPressed: () => _codesKey.currentState?.syncCodes(),
                ),
              ]
            : const <TopBarAction>[],
      AppSection.purchases =>
        store.hasPermission(AppPermission.purchasesSync)
            ? [
                TopBarAction(
                  icon: Icons.sync_rounded,
                  label: 'Sync Purchases',
                  onPressed: () =>
                      _purchasesKey.currentState?.syncPurchases(),
                ),
              ]
            : const <TopBarAction>[],
      AppSection.sales => [
          if (store.hasPermission(AppPermission.salesSubmit))
            TopBarAction(
              icon: Icons.cloud_upload_outlined,
              label: 'Send to RRA',
              tooltip: pendingSales == 0
                  ? 'All receipts are already sent to RRA'
                  : '$pendingSales receipt(s) awaiting submission to RRA',
              onPressed: () => _salesKey.currentState?.sendAll(),
            ),
          if (store.hasPermission(AppPermission.salesExport)) ...[
            TopBarAction(
              icon: Icons.download_rounded,
              label: 'Export VAT',
              onPressed: () => _salesKey.currentState?.exportVatReport(),
            ),
            TopBarAction(
              icon: Icons.download_rounded,
              label: 'Export',
              onPressed: () => _salesKey.currentState?.exportSalesReport(),
            ),
          ],
          TopBarAction(
            icon: Icons.undo_rounded,
            label: 'Back',
            style: TopBarActionStyle.text,
            onPressed: () => _go(AppSection.dashboard),
          ),
        ],
    };

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.page,
      drawer: desktop
          ? null
          : Drawer(
              width: 280,
              backgroundColor: AppColors.navy,
              child: SafeArea(child: sidebar),
            ),
      body: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (desktop)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeInOut,
                  width: sidebarWidth,
                  child: sidebar,
                ),
              Expanded(
                child: Column(
                  children: [
                    _TopBar(
                      title: _section.pageTitle,
                      breadcrumb: _section.breadcrumb,
                      showMenuButton: !desktop,
                      onMenu: () => _scaffoldKey.currentState?.openDrawer(),
                      actions: topActions,
                      user: store.currentUser,
                      tin: store.settings.tin,
                      onSignOut: () => unawaited(_confirmSignOut()),
                    ),
                    Expanded(
                      child: KeyedSubtree(
                        key: ValueKey(_section),
                        child: _page(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (desktop)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOut,
              left: sidebarWidth - 14,
              top: 62,
              child: _SidebarToggle(
                collapsed: _sidebarCollapsed,
                onTap: _toggleSidebar,
              ),
            ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.section,
    required this.envExpanded,
    required this.onSelect,
    required this.onToggleEnv,
    required this.canAccess,
  });

  final AppSection section;
  final bool envExpanded;
  final ValueChanged<AppSection> onSelect;
  final VoidCallback onToggleEnv;
  final bool Function(AppSection section) canAccess;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0C2C60), AppColors.navyDeep],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final expanded = constraints.maxWidth > 200;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: () => onSelect(AppSection.dashboard),
                    borderRadius: BorderRadius.circular(12),
                    hoverColor: AppColors.hover,
                    splashColor: AppColors.hover,
                    highlightColor: AppColors.hover,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: expanded ? 8 : 0,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: expanded
                            ? MainAxisAlignment.start
                            : MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Image.asset(
                              'assets/branding/logo_2030_icon.png',
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.high,
                              semanticLabel: 'Curuza',
                            ),
                          ),
                          if (expanded) ...[
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Smart Invoice',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Divider(
                  height: 20,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              if (expanded) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 26),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'MENU',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                        color: Colors.white38,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ] else
                const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 8),
                  children: [
                    if (canAccess(AppSection.dashboard))
                      _NavTile(
                        icon: Icons.dashboard_outlined,
                        label: 'Dashboard',
                        active: section == AppSection.dashboard,
                        collapsed: !expanded,
                        onTap: () => onSelect(AppSection.dashboard),
                      ),
                    if (canAccess(AppSection.pos))
                      _NavTile(
                        icon: Icons.point_of_sale_rounded,
                        label: 'Point of Sale',
                        active: section == AppSection.pos,
                        collapsed: !expanded,
                        onTap: () => onSelect(AppSection.pos),
                      ),
                    if (canAccess(AppSection.sales))
                      _NavTile(
                        icon: Icons.receipt_long_outlined,
                        label: 'Sales Management',
                        active: section == AppSection.sales,
                        collapsed: !expanded,
                        onTap: () => onSelect(AppSection.sales),
                      ),
                    if (canAccess(AppSection.customers))
                      _NavTile(
                        icon: Icons.people_outline_rounded,
                        label: 'Customer Management',
                        active: section == AppSection.customers,
                        collapsed: !expanded,
                        onTap: () => onSelect(AppSection.customers),
                      ),
                    if (canAccess(AppSection.items))
                      _NavTile(
                        icon: Icons.category_outlined,
                        label: 'Item Management',
                        active: section == AppSection.items,
                        collapsed: !expanded,
                        onTap: () => onSelect(AppSection.items),
                      ),
                    if (canAccess(AppSection.locations))
                      _NavTile(
                        icon: Icons.warehouse_outlined,
                        label: 'Storage Locations',
                        active: section == AppSection.locations,
                        collapsed: !expanded,
                        onTap: () => onSelect(AppSection.locations),
                      ),
                    if (canAccess(AppSection.purchases))
                      _NavTile(
                        icon: Icons.shopping_cart_outlined,
                        label: 'Purchase Management',
                        active: section == AppSection.purchases,
                        collapsed: !expanded,
                        onTap: () => onSelect(AppSection.purchases),
                      ),
                    if (canAccess(AppSection.imports))
                      _NavTile(
                        icon: Icons.local_shipping_outlined,
                        label: 'Import Management',
                        active: section == AppSection.imports,
                        collapsed: !expanded,
                        onTap: () => onSelect(AppSection.imports),
                      ),
                    if (canAccess(AppSection.stock))
                      _NavTile(
                        icon: Icons.inventory_2_outlined,
                        label: 'Stock Management',
                        active: section == AppSection.stock,
                        collapsed: !expanded,
                        onTap: () => onSelect(AppSection.stock),
                      ),
                    _NavTile(
                      icon: Icons.tune_rounded,
                      label: 'Environment',
                      active: section.isEnvironmentSubpage,
                      expanded: envExpanded,
                      collapsed: !expanded,
                      onTap: onToggleEnv,
                    ),
                    if (expanded && envExpanded)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          margin: const EdgeInsets.only(left: 12),
                          padding: const EdgeInsets.only(left: 6),
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(
                                color: Colors.white.withValues(alpha: 0.22),
                              ),
                            ),
                          ),
                          child: Column(
                            children: [
                              if (canAccess(AppSection.users))
                                _SubNavTile(
                                  label: 'User Management',
                                  active: section == AppSection.users,
                                  onTap: () => onSelect(AppSection.users),
                                ),
                              if (canAccess(AppSection.roles))
                                _SubNavTile(
                                  label: 'Roles & Permissions',
                                  active: section == AppSection.roles,
                                  onTap: () => onSelect(AppSection.roles),
                                ),
                              _SubNavTile(
                                label: 'Change Password',
                                active: section == AppSection.changePassword,
                                onTap: () => onSelect(AppSection.changePassword),
                              ),
                              if (canAccess(AppSection.settings))
                                _SubNavTile(
                                  label: 'System Setting',
                                  active: section == AppSection.settings,
                                  onTap: () => onSelect(AppSection.settings),
                                ),
                              if (canAccess(AppSection.posConfig))
                                _SubNavTile(
                                  label: 'POS Configuration',
                                  active: section == AppSection.posConfig,
                                  onTap: () => onSelect(AppSection.posConfig),
                                ),
                              if (canAccess(AppSection.codes))
                                _SubNavTile(
                                  label: 'Currency Management',
                                  active: section == AppSection.codes,
                                  onTap: () => onSelect(AppSection.codes),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.gold,
        shape: BoxShape.circle,
      ),
      child: Text(
        name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 14,
        ),
      ),
    );
  }
}

class _SidebarToggle extends StatelessWidget {
  const _SidebarToggle({required this.collapsed, required this.onTap});

  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tooltip = collapsed ? 'Expand sidebar' : 'Collapse sidebar';
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1F0B295B),
                    blurRadius: 10,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: AnimatedRotation(
                turns: collapsed ? 0.5 : 0,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                child: const Icon(
                  Icons.chevron_left_rounded,
                  size: 18,
                  color: AppColors.info,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.expanded,
    this.collapsed = false,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool? expanded;
  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final tile = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: active ? const Color(0xFF14325F) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: active
              ? BorderSide(color: AppColors.gold.withValues(alpha: 0.7))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: AppColors.hover,
          splashColor: AppColors.hover,
          highlightColor: AppColors.hover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: collapsed
                ? Center(
                    child: Icon(
                      icon,
                      size: 19,
                      color: active ? Colors.white : Colors.white70,
                    ),
                  )
                : Row(
                    children: [
                      Icon(icon, size: 19, color: active ? Colors.white : Colors.white70),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                            color: active ? Colors.white : Colors.white70,
                          ),
                        ),
                      ),
                      if (expanded != null)
                        Icon(
                          expanded! ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                          size: 18,
                          color: Colors.white54,
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
    if (!collapsed) return tile;
    return Tooltip(message: label, child: tile);
  }
}

class _SubNavTile extends StatelessWidget {
  const _SubNavTile({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: active ? const Color(0xFF17396B) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: AppColors.hover,
          splashColor: AppColors.hover,
          highlightColor: AppColors.hover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? Colors.white : Colors.white60,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum TopBarActionStyle { filled, outlined, text }

/// Page-level action rendered in the top navigation bar. All modules use this
/// single pattern (primary = filled, secondary = outlined, navigation = text);
/// when space runs out the actions collapse into an overflow menu.
class TopBarAction {
  const TopBarAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.style = TopBarActionStyle.outlined,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final TopBarActionStyle style;
  final String? tooltip;
}

class _TopBar extends StatefulWidget {
  const _TopBar({
    required this.title,
    required this.breadcrumb,
    required this.showMenuButton,
    required this.onMenu,
    required this.actions,
    required this.user,
    required this.tin,
    required this.onSignOut,
  });

  final String title;
  final String breadcrumb;
  final bool showMenuButton;
  final VoidCallback onMenu;
  final List<TopBarAction> actions;
  final AppUser? user;
  final String tin;
  final VoidCallback onSignOut;

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _buildAction(BuildContext context, TopBarAction action) {
    final button = FilledButton.icon(
      style: FilledButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ).copyWith(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.navy.withValues(alpha: 0.35);
          }
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed) ||
              states.contains(WidgetState.focused)) {
            return AppColors.hover;
          }
          return AppColors.navy;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return Colors.white.withValues(alpha: 0.85);
          }
          return Colors.white;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      onPressed: action.onPressed,
      icon: Icon(action.icon, size: 17),
      label: Text(action.label),
    );
    if (action.tooltip == null) return button;
    return Tooltip(message: action.tooltip!, child: button);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 600 ? 10.0 : 24.0;
    return Container(
      height: 76,
      padding: EdgeInsets.symmetric(horizontal: horizontal),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final menuWidth = widget.showMenuButton ? 48.0 : 0.0;
          final showProfile = widget.user != null;
          final showProfileDetails = constraints.maxWidth >= 840;
          final profileWidth = showProfile
              ? (showProfileDetails ? 216.0 : 82.0)
              : 0.0;
          final profileGap = showProfile ? 12.0 : 0.0;
          final available =
              constraints.maxWidth - menuWidth - profileWidth - profileGap;
          final actionsWidth = widget.actions.fold<double>(
                0,
                (sum, action) => sum + action.label.length * 7.0 + 50,
              ) +
              (widget.actions.length > 1 ? (widget.actions.length - 1) * 8 : 0);
          final inlineActions =
              widget.actions.isNotEmpty && available >= actionsWidth + 200;
          final showOverflow = widget.actions.isNotEmpty && !inlineActions;
          final showClock = widget.actions.isEmpty && available >= 520;
          final narrow = constraints.maxWidth < 480;

          return Row(
            children: [
              if (widget.showMenuButton)
                IconButton(
                  tooltip: 'Menu',
                  onPressed: widget.onMenu,
                  icon: const Icon(Icons.menu_rounded, color: AppColors.navy),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.breadcrumb,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: narrow ? 18 : 21,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ],
                ),
              ),
              if (inlineActions) ...[
                const SizedBox(width: 12),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final action in widget.actions)
                      _buildAction(context, action),
                  ],
                ),
              ] else if (showOverflow) ...[
                const SizedBox(width: 12),
                PopupMenuButton<TopBarAction>(
                  tooltip: 'Page actions',
                  onSelected: (action) => action.onPressed?.call(),
                  itemBuilder: (menuContext) => [
                    for (final action in widget.actions)
                      PopupMenuItem<TopBarAction>(
                        value: action,
                        enabled: action.onPressed != null,
                        height: 42,
                        child: Row(
                          children: [
                            Icon(action.icon, size: 18, color: AppColors.navy),
                            const SizedBox(width: 10),
                            Text(
                              action.label,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.navy),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.more_horiz_rounded, size: 19, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          'Actions',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else if (showClock) ...[
                const SizedBox(width: 12),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: narrow ? 9 : 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F7FA),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.schedule_rounded, size: 15, color: AppColors.muted),
                      const SizedBox(width: 8),
                      Text(
                        formatClock(_now),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (widget.user != null) ...[
                SizedBox(width: profileGap),
                SizedBox(
                  width: profileWidth,
                  child: _TopBarUser(
                    user: widget.user!,
                    tin: widget.tin,
                    showDetails: showProfileDetails,
                    onSignOut: widget.onSignOut,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _TopBarUser extends StatelessWidget {
  const _TopBarUser({
    required this.user,
    required this.tin,
    required this.showDetails,
    required this.onSignOut,
  });

  final AppUser user;
  final String tin;
  final bool showDetails;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final signOut = SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        tooltip: 'Sign out',
        onPressed: onSignOut,
        icon: const Icon(
          Icons.logout_rounded,
          size: 18,
          color: Colors.white,
        ),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
        style: IconButton.styleFrom(
          minimumSize: const Size(32, 32),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
    return Container(
      key: const ValueKey('topbar-user-profile'),
      height: 48,
      padding: EdgeInsets.fromLTRB(showDetails ? 8 : 6, 5, 4, 5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0C2C60), AppColors.navyDeep],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: showDetails
          ? Row(
              children: [
                _UserAvatar(name: user.userNm),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.userNm,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'TIN $tin',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                signOut,
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [_UserAvatar(name: user.userNm), signOut],
            ),
    );
  }
}
