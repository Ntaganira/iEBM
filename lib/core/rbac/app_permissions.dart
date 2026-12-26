enum PermissionGroup {
  dashboard('Dashboard'),
  sales('Point of Sale & Sales'),
  customers('Customers'),
  inventory('Items, Locations & Stock'),
  purchases('Purchases, Imports & Stock'),
  administration('Administration');

  const PermissionGroup(this.label);

  final String label;
}

enum AppPermission {
  dashboardView(
    'dashboard.view',
    'View Dashboard',
    'Open the dashboard and see business summaries.',
    PermissionGroup.dashboard,
  ),
  posUse(
    'pos.use',
    'Use Point of Sale',
    'Open the POS screen and create sales.',
    PermissionGroup.sales,
  ),
  salesView(
    'sales.view',
    'View Sales',
    'Open sales management and view receipt history.',
    PermissionGroup.sales,
  ),
  salesManage(
    'sales.manage',
    'Manage Sales',
    'Modify, void or credit existing sales.',
    PermissionGroup.sales,
  ),
  salesSubmit(
    'sales.submit',
    'Submit Sales to RRA',
    'Send pending receipts to the VSDC/RRA service.',
    PermissionGroup.sales,
  ),
  salesExport(
    'sales.export',
    'Export Sales Reports',
    'Export sales and VAT reports.',
    PermissionGroup.sales,
  ),
  customersView(
    'customers.view',
    'View Customers',
    'Open customer management and view customer records.',
    PermissionGroup.customers,
  ),
  customersManage(
    'customers.manage',
    'Manage Customers',
    'Create, edit and delete customer records.',
    PermissionGroup.customers,
  ),
  itemsView(
    'items.view',
    'View Items',
    'Open item management and view product details.',
    PermissionGroup.inventory,
  ),
  itemsManage(
    'items.manage',
    'Manage Items',
    'Create, edit, delete and attach photos or stock to items.',
    PermissionGroup.inventory,
  ),
  locationsView(
    'locations.view',
    'View Storage Locations',
    'Open storage locations and view location details.',
    PermissionGroup.inventory,
  ),
  locationsManage(
    'locations.manage',
    'Manage Storage Locations',
    'Create, edit and delete storage locations.',
    PermissionGroup.inventory,
  ),
  purchasesView(
    'purchases.view',
    'View Purchases',
    'Open purchase management and view supplier invoices.',
    PermissionGroup.purchases,
  ),
  purchasesSync(
    'purchases.sync',
    'Sync Purchases',
    'Synchronize purchase invoices with VSDC.',
    PermissionGroup.purchases,
  ),
  importsView(
    'imports.view',
    'View Imports',
    'Open import management and view customs declarations.',
    PermissionGroup.purchases,
  ),
  stockView(
    'stock.view',
    'View Stock',
    'Open stock management and view stock levels.',
    PermissionGroup.purchases,
  ),
  usersView(
    'users.view',
    'View Users',
    'Open user management and view staff accounts.',
    PermissionGroup.administration,
  ),
  usersManage(
    'users.manage',
    'Manage Users',
    'Create, edit, disable and delete staff accounts.',
    PermissionGroup.administration,
  ),
  rolesView(
    'roles.view',
    'View Roles & Permissions',
    'Open role management and view role definitions.',
    PermissionGroup.administration,
  ),
  rolesManage(
    'roles.manage',
    'Manage Roles & Permissions',
    'Create, edit and delete roles and their permissions.',
    PermissionGroup.administration,
  ),
  settingsView(
    'settings.view',
    'View System Settings',
    'Open system settings and view taxpayer and device setup.',
    PermissionGroup.administration,
  ),
  settingsManage(
    'settings.manage',
    'Manage System Settings',
    'Change taxpayer, branding, device and VSDC settings.',
    PermissionGroup.administration,
  ),
  posConfigView(
    'posConfig.view',
    'View POS Configuration',
    'Open POS configuration and view master data.',
    PermissionGroup.administration,
  ),
  posConfigManage(
    'posConfig.manage',
    'Manage POS Configuration',
    'Create, edit and delete POS master data.',
    PermissionGroup.administration,
  ),
  codesView(
    'codes.view',
    'View Currency Management',
    'Open currency management and view RRA reference codes.',
    PermissionGroup.administration,
  ),
  codesSync(
    'codes.sync',
    'Sync Reference Codes',
    'Synchronize RRA reference code lists.',
    PermissionGroup.administration,
  );

  const AppPermission(
    this.key,
    this.label,
    this.description,
    this.group,
  );

  final String key;
  final String label;
  final String description;
  final PermissionGroup group;
}

List<String> get allPermissionKeys => [
      for (final permission in AppPermission.values) permission.key,
    ];

AppPermission? permissionByKey(String key) {
  for (final permission in AppPermission.values) {
    if (permission.key == key) return permission;
  }
  return null;
}
