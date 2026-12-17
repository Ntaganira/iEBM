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

/// Signed-in application frame: navy sidebar, top breadcrumb bar and the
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
        AppSection.users => const UsersPage(),
        AppSection.changePassword => const ChangePasswordPage(),
        AppSection.settings => const SettingsPage(),
        AppSection.codes => const CodesPage(),
        AppSection.items => const ItemsPage(),
        AppSection.customers => const CustomersPage(),
        AppSection.sales => SalesPage(
            onBack: () => _go(AppSection.dashboard),
          ),
        AppSection.purchases => const PurchasesPage(),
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

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.page,
      drawer: desktop
          ? null
          : Drawer(
              width: 272,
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
                  title: _section.crumb,
                  showMenuButton: !desktop,
                  onMenu: () => _scaffoldKey.currentState?.openDrawer(),
                  onHome: () => _go(AppSection.dashboard),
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
          colors: [AppColors.navy, AppColors.navyDeep],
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
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'RRA',
                          style: TextStyle(
                            color: AppColors.navy,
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
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                letterSpacing: -0.2,
                              ),
                            ),
                            Text(
                              'Client',
                              style: TextStyle(
                                color: AppColors.goldBright,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                                letterSpacing: 0.4,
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
              height: 18,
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
          const SizedBox(height: 8),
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
                if (envExpanded) ...[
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
                  const SizedBox(height: 6),
                ],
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
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.22),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      user.userNm.isEmpty ? '?' : user.userNm.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.goldBright,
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
                            fontSize: 13,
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
        color: active ? Colors.white.withValues(alpha: 0.1) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          hoverColor: AppColors.hover,
          splashColor: AppColors.hover,
          highlightColor: AppColors.hover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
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
                Icon(icon, size: 18, color: active ? Colors.white : Colors.white60),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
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
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: active ? Colors.white.withValues(alpha: 0.1) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppColors.hover,
          splashColor: AppColors.hover,
          highlightColor: AppColors.hover,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(34, 9, 10, 9),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? AppColors.goldBright : Colors.white38,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? Colors.white : Colors.white60,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatefulWidget {
  const _TopBar({
    required this.title,
    required this.showMenuButton,
    required this.onMenu,
    required this.onHome,
  });

  final String title;
  final bool showMenuButton;
  final VoidCallback onMenu;
  final VoidCallback onHome;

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

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Container(
      height: 64,
      padding: EdgeInsets.symmetric(horizontal: width < 600 ? 10 : 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (widget.showMenuButton)
            IconButton(
              tooltip: 'Menu',
              onPressed: widget.onMenu,
              icon: const Icon(Icons.menu_rounded, color: AppColors.navy),
            ),
          TextButton(
            onPressed: widget.onHome,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.muted,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            child: const Text('Home'),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Text('/', style: TextStyle(color: AppColors.muted, fontSize: 13)),
          ),
          Flexible(
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.schedule_rounded, size: 14, color: AppColors.muted),
                const SizedBox(width: 8),
                Text(
                  formatClock(_now),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                    fontFeatures: [FontFeature.tabularFigures()],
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
