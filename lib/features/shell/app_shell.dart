import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/navigation/app_section.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../customers/customers_page.dart';
import '../dashboard/dashboard_page.dart';
import '../environment/environment_pages.dart';
import '../items/items_page.dart';
import '../operations/operations_pages.dart';
import '../sales/sales_page.dart';

/// Signed-in application frame: navy sidebar, two-line top bar and the
/// active module page.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppSection _section = AppSection.dashboard;
  bool _envExpanded = true;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<SalesPageState> _salesKey = GlobalKey<SalesPageState>();
  final GlobalKey<ItemsPageState> _itemsKey = GlobalKey<ItemsPageState>();
  final GlobalKey<CustomersPageState> _customersKey = GlobalKey<CustomersPageState>();
  final GlobalKey<UsersPageState> _usersKey = GlobalKey<UsersPageState>();
  final GlobalKey<CodesPageState> _codesKey = GlobalKey<CodesPageState>();
  final GlobalKey<PurchasesPageState> _purchasesKey = GlobalKey<PurchasesPageState>();

  void _go(AppSection section) {
    setState(() {
      _section = section;
      if (section.isEnvironmentSubpage) _envExpanded = true;
    });
    _scaffoldKey.currentState?.closeDrawer();
  }

  Widget _page() => switch (_section) {
        AppSection.dashboard => DashboardPage(
            onOpenSales: () => _go(AppSection.sales),
          ),
        AppSection.users => UsersPage(key: _usersKey),
        AppSection.changePassword => const ChangePasswordPage(),
        AppSection.settings => const SettingsPage(),
        AppSection.codes => CodesPage(key: _codesKey),
        AppSection.items => ItemsPage(key: _itemsKey),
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
    final sidebar = _Sidebar(
      section: _section,
      envExpanded: _envExpanded,
      onSelect: _go,
      onToggleEnv: () => setState(() => _envExpanded = !_envExpanded),
    );

    final store = StoreScope.of(context);
    final pendingSales = store.sales.where((s) => !s.sent).length;
    final topActions = switch (_section) {
      AppSection.dashboard ||
      AppSection.changePassword ||
      AppSection.settings ||
      AppSection.imports ||
      AppSection.stock =>
        const <TopBarAction>[],
      AppSection.users => [
          TopBarAction(
            icon: Icons.person_add_alt_1_rounded,
            label: 'New User',
            style: TopBarActionStyle.filled,
            onPressed: () => _usersKey.currentState?.openNewUser(),
          ),
        ],
      AppSection.items => [
          TopBarAction(
            icon: Icons.add_rounded,
            label: 'New Item',
            style: TopBarActionStyle.filled,
            onPressed: () => _itemsKey.currentState?.openNewItem(),
          ),
        ],
      AppSection.customers => [
          TopBarAction(
            icon: Icons.person_add_alt_1_rounded,
            label: 'New Customer',
            style: TopBarActionStyle.filled,
            onPressed: () => _customersKey.currentState?.openNewCustomer(),
          ),
        ],
      AppSection.codes => [
          TopBarAction(
            icon: Icons.sync_rounded,
            label: 'Sync Codes',
            onPressed: () => _codesKey.currentState?.syncCodes(),
          ),
        ],
      AppSection.purchases => [
          TopBarAction(
            icon: Icons.sync_rounded,
            label: 'Sync Purchases',
            onPressed: () => _purchasesKey.currentState?.syncPurchases(),
          ),
        ],
      AppSection.sales => [
          TopBarAction(
            icon: Icons.add_rounded,
            label: 'New Sale',
            style: TopBarActionStyle.filled,
            onPressed: () => _salesKey.currentState?.newSale(),
          ),
          TopBarAction(
            icon: Icons.cloud_upload_outlined,
            label: 'Send to RRA',
            tooltip: pendingSales == 0
                ? 'All receipts are already sent to RRA'
                : '$pendingSales receipt(s) awaiting submission to RRA',
            onPressed: () => _salesKey.currentState?.sendAll(),
          ),
          TopBarAction(
            icon: Icons.summarize_outlined,
            label: 'Z Report',
            onPressed: () => _salesKey.currentState?.showZReport(),
          ),
          TopBarAction(
            icon: Icons.table_chart_outlined,
            label: 'Sales Rpt',
            onPressed: () => _salesKey.currentState?.exportSalesReport(),
          ),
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
      body: Row(
        children: [
          if (desktop) SizedBox(width: 264, child: sidebar),
          Expanded(
            child: Column(
              children: [
                _TopBar(
                  title: _section.pageTitle,
                  breadcrumb: _section.breadcrumb,
                  showMenuButton: !desktop,
                  onMenu: () => _scaffoldKey.currentState?.openDrawer(),
                  actions: topActions,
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
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.section,
    required this.envExpanded,
    required this.onSelect,
    required this.onToggleEnv,
  });

  final AppSection section;
  final bool envExpanded;
  final ValueChanged<AppSection> onSelect;
  final VoidCallback onToggleEnv;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final user = store.currentUser;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0C2C60), AppColors.navyDeep],
        ),
      ),
      child: Column(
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.gold,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Text(
                          'RRA',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Smart Invoice',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                                letterSpacing: -0.3,
                              ),
                            ),
                            Text(
                              'Client',
                              style: TextStyle(
                                color: AppColors.goldBright,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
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
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _NavTile(
                  icon: Icons.tune_rounded,
                  label: 'Environment',
                  active: section.isEnvironmentSubpage,
                  expanded: envExpanded,
                  onTap: onToggleEnv,
                ),
                if (envExpanded)
                  Padding(
                    padding: const EdgeInsets.only(left: 14, bottom: 6),
                    child: Container(
                      padding: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: Colors.white.withValues(alpha: 0.10),
                          ),
                        ),
                      ),
                      child: Column(
                        children: [
                          _SubNavTile(
                            label: 'User Management',
                            active: section == AppSection.users,
                            onTap: () => onSelect(AppSection.users),
                          ),
                          _SubNavTile(
                            label: 'Change Password',
                            active: section == AppSection.changePassword,
                            onTap: () => onSelect(AppSection.changePassword),
                          ),
                          _SubNavTile(
                            label: 'System Setting',
                            active: section == AppSection.settings,
                            onTap: () => onSelect(AppSection.settings),
                          ),
                          _SubNavTile(
                            label: 'Currency Management',
                            active: section == AppSection.codes,
                            onTap: () => onSelect(AppSection.codes),
                          ),
                        ],
                      ),
                    ),
                  ),
                _NavTile(
                  icon: Icons.category_outlined,
                  label: 'Item Management',
                  active: section == AppSection.items,
                  onTap: () => onSelect(AppSection.items),
                ),
                _NavTile(
                  icon: Icons.people_outline_rounded,
                  label: 'Customer Management',
                  active: section == AppSection.customers,
                  onTap: () => onSelect(AppSection.customers),
                ),
                _NavTile(
                  icon: Icons.point_of_sale_rounded,
                  label: 'Sales Management',
                  active: section == AppSection.sales,
                  onTap: () => onSelect(AppSection.sales),
                ),
                _NavTile(
                  icon: Icons.shopping_cart_outlined,
                  label: 'Purchase Management',
                  active: section == AppSection.purchases,
                  onTap: () => onSelect(AppSection.purchases),
                ),
                _NavTile(
                  icon: Icons.local_shipping_outlined,
                  label: 'Import Management',
                  active: section == AppSection.imports,
                  onTap: () => onSelect(AppSection.imports),
                ),
                _NavTile(
                  icon: Icons.inventory_2_outlined,
                  label: 'Stock Management',
                  active: section == AppSection.stock,
                  onTap: () => onSelect(AppSection.stock),
                ),
              ],
            ),
          ),
          if (user != null)
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.gold,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      user.userNm.isEmpty ? '?' : user.userNm.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.userNm,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'TIN ${store.settings.tin}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sign out',
                    onPressed: store.logout,
                    icon: const Icon(Icons.logout_rounded, size: 18, color: Colors.white60),
                    splashRadius: 18,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
        ],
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
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: active ? const Color(0xFF14325F) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: active
              ? BorderSide(color: AppColors.gold.withValues(alpha: 0.55))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: AppColors.hover,
          splashColor: AppColors.hover,
          highlightColor: AppColors.hover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 18,
                  decoration: BoxDecoration(
                    color: active ? AppColors.goldBright : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 9),
                Icon(icon, size: 19, color: active ? Colors.white : Colors.white70),
                const SizedBox(width: 10),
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
        color: active ? const Color(0xFF14325F) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: active
              ? BorderSide(color: AppColors.gold.withValues(alpha: 0.45))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: AppColors.hover,
          splashColor: AppColors.hover,
          highlightColor: AppColors.hover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
  });

  final String title;
  final String breadcrumb;
  final bool showMenuButton;
  final VoidCallback onMenu;
  final List<TopBarAction> actions;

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
    final theme = Theme.of(context);
    final icon = Icon(action.icon, size: 17);
    final label = Text(action.label);
    final button = switch (action.style) {
      TopBarActionStyle.filled => FilledButton.icon(
          style: theme.filledButtonTheme.style?.copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
          ),
          onPressed: action.onPressed,
          icon: icon,
          label: label,
        ),
      TopBarActionStyle.outlined => OutlinedButton.icon(
          style: theme.outlinedButtonTheme.style?.copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
          ),
          onPressed: action.onPressed,
          icon: icon,
          label: label,
        ),
      TopBarActionStyle.text => TextButton.icon(
          style: theme.textButtonTheme.style?.copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
          onPressed: action.onPressed,
          icon: icon,
          label: label,
        ),
    };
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
          final available = constraints.maxWidth - menuWidth;
          final actionsWidth = widget.actions.fold<double>(
                0,
                (sum, action) => sum + action.label.length * 7.0 + 50,
              ) +
              (widget.actions.length > 1 ? (widget.actions.length - 1) * 8 : 0);
          final inlineActions =
              widget.actions.isNotEmpty && available >= actionsWidth + 200;
          final showOverflow = widget.actions.isNotEmpty && !inlineActions;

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
                      style: const TextStyle(
                        fontSize: 21,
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
                      color: const Color(0xFFF5F7FA),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.more_horiz_rounded, size: 19, color: AppColors.navy),
                        SizedBox(width: 4),
                        Text(
                          'Actions',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
            ],
          );
        },
      ),
    );
  }
}
