/// Top-level modules reachable from the sidebar.
enum AppSection {
  dashboard,
  users,
  changePassword,
  settings,
  codes,
  items,
  customers,
  sales,
  purchases,
  imports,
  stock,
}

extension AppSectionInfo on AppSection {
  /// Breadcrumb label after "Home /".
  String get crumb => switch (this) {
        AppSection.dashboard => 'Dashboard',
        AppSection.users => 'User Management',
        AppSection.changePassword => 'Change Password',
        AppSection.settings => 'System Setting',
        AppSection.codes => 'Currency Management',
        AppSection.items => 'Item Management',
        AppSection.customers => 'Customer Management',
        AppSection.sales => 'Sales',
        AppSection.purchases => 'Purchase Management',
        AppSection.imports => 'Import Management',
        AppSection.stock => 'Stock Management',
      };

  bool get isEnvironmentSubpage =>
      this == AppSection.users ||
      this == AppSection.changePassword ||
      this == AppSection.settings ||
      this == AppSection.codes;
}
