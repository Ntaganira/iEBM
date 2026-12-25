/// Top-level modules reachable from the sidebar.
enum AppSection {
  dashboard,
  pos,
  users,
  changePassword,
  settings,
  posConfig,
  codes,
  items,
  locations,
  customers,
  sales,
  purchases,
  imports,
  stock,
}

extension AppSectionInfo on AppSection {
  /// Large page title shown in the top bar (mockup style).
  String get pageTitle => switch (this) {
        AppSection.dashboard => 'Dashboard',
        AppSection.pos => 'Point of Sale (POS)',
        AppSection.users => 'User Management',
        AppSection.changePassword => 'Change Password',
        AppSection.settings => 'System Setting',
        AppSection.posConfig => 'POS Configuration',
        AppSection.codes => 'Currency Management',
        AppSection.items => 'Item Management',
        AppSection.locations => 'Storage Locations',
        AppSection.customers => 'Customer Management',
        AppSection.sales => 'Sales Management',
        AppSection.purchases => 'Purchase Management',
        AppSection.imports => 'Import Management',
        AppSection.stock => 'Stock Management',
      };

  /// Small breadcrumb line above the page title.
  String get breadcrumb => switch (this) {
        AppSection.dashboard => 'Home',
        AppSection.pos => 'Home / Sales',
        AppSection.sales => 'Home / Sales',
        AppSection.items => 'Home / Items',
        AppSection.locations => 'Home / Storage',
        AppSection.customers => 'Home / Customers',
        AppSection.purchases => 'Home / Purchases',
        AppSection.imports => 'Home / Imports',
        AppSection.stock => 'Home / Stock',
        AppSection.users ||
        AppSection.changePassword ||
        AppSection.settings ||
        AppSection.posConfig ||
        AppSection.codes =>
          'Home / Environment',
      };

  bool get isEnvironmentSubpage =>
      this == AppSection.users ||
      this == AppSection.changePassword ||
      this == AppSection.settings ||
      this == AppSection.posConfig ||
      this == AppSection.codes;
}
