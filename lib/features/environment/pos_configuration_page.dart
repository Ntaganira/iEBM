import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../locations/location_common.dart';
import '../locations/locations_page.dart';
import 'master_data_crud.dart';

class PosConfigurationPage extends StatefulWidget {
  const PosConfigurationPage({super.key});

  @override
  State<PosConfigurationPage> createState() => _PosConfigurationPageState();
}

class _PosConfigurationPageState extends State<PosConfigurationPage> {
  String _domainId = 'categories';

  static Widget _statusBadge(bool active) => PillBadge(
        label: active ? 'Active' : 'Inactive',
        tone: active ? PillTone.success : PillTone.neutral,
        dense: true,
      );

  static Widget _stackedCell(String title, String subtitle) {
    if (subtitle.trim().isEmpty) return appCell(title, bold: true);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        appCell(title, bold: true),
        const SizedBox(height: 2),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.muted,
          ),
        ),
      ],
    );
  }

  static String _numberText(num value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toString();
  }

  static Widget _colorSwatch(String hex, {double size = 12}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: parseLocationColor(hex),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
    );
  }

  Future<bool> _showForm({
    required AppStore store,
    required String title,
    required String subtitle,
    required List<MasterFieldSpec> fields,
    required bool initialActive,
    required String? Function(AppStore store, MasterFormData data) onSave,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => MasterEntityFormDialog(
        title: title,
        subtitle: subtitle,
        fields: fields,
        initialActive: initialActive,
        onSave: (_, data) => onSave(store, data),
      ),
    );
    return result == true;
  }

  void _snack(String message) {
    if (!mounted) return;
    showAppSnack(context, message);
  }

  Future<void> _editCategory(
    AppStore store,
    ProductCategory? existing,
  ) async {
    if (!store.canManageMasterData) return;
    final saved = await _showForm(
      store: store,
      title: existing == null ? 'Add Product Category' : 'Edit Product Category',
      subtitle:
          'Categories group products in POS, item entry and inventory filters.',
      fields: [
        MasterFieldSpec(
          key: 'name',
          label: 'Category Name',
          hint: 'e.g. Beverages',
          initial: existing?.name ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'iconName',
          label: 'Icon Key',
          hint: 'Optional, e.g. coffee',
          initial: existing?.iconName ?? '',
        ),
        MasterFieldSpec(
          key: 'displayOrder',
          label: 'Display Order',
          hint: '0',
          initial: '${existing?.displayOrder ?? 0}',
          keyboardType: TextInputType.number,
        ),
        MasterFieldSpec(
          key: 'description',
          label: 'Description',
          hint: 'Optional description',
          initial: existing?.description ?? '',
          fullWidth: true,
          maxLines: 2,
        ),
      ],
      initialActive: existing?.isActive ?? true,
      onSave: (store, data) {
        final orderText = data.text('displayOrder');
        final order = orderText.isEmpty ? 0 : int.tryParse(orderText);
        if (order == null || order < 0) {
          return 'Display order must be a whole number 0 or higher.';
        }
        return store.saveProductCategory(
          ProductCategory(
            id: existing?.id ?? '',
            name: data.text('name'),
            description: data.text('description'),
            iconName: data.text('iconName'),
            displayOrder: order,
            isActive: data.active,
          ),
        );
      },
    );
    if (!saved) return;
    _snack(existing == null ? 'Product category created.' : 'Product category updated.');
  }

  Future<void> _editLocation(
    AppStore store,
    StorageLocation? existing,
  ) async {
    if (!store.canManageMasterData) return;
    final saved = await showDialog<StorageLocation>(
      context: context,
      builder: (_) => LocationEditorDialog(location: existing),
    );
    if (!mounted || saved == null) return;
    _snack(
      existing == null
          ? 'Location "${saved.name}" created.'
          : 'Location "${saved.name}" updated.',
    );
  }

  Future<void> _editColor(AppStore store, ProductColor? existing) async {
    if (!store.canManageMasterData) return;
    final saved = await _showForm(
      store: store,
      title: existing == null ? 'Add Product Color' : 'Edit Product Color',
      subtitle:
          'Colors are reused by locations and product color options. Hex values must be unique.',
      fields: [
        MasterFieldSpec(
          key: 'name',
          label: 'Color Name',
          hint: 'e.g. Ocean Blue',
          initial: existing?.name ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'hexCode',
          label: 'Hex Code',
          hint: '#1E9E6A',
          initial: existing?.hexCode ?? '',
          required: true,
          showSwatch: true,
        ),
      ],
      initialActive: existing?.isActive ?? true,
      onSave: (store, data) => store.saveProductColor(
        ProductColor(
          id: existing?.id ?? '',
          name: data.text('name'),
          hexCode: data.text('hexCode'),
          isActive: data.active,
        ),
      ),
    );
    if (!saved) return;
    _snack(existing == null ? 'Product color created.' : 'Product color updated.');
  }

  Future<void> _editUnit(AppStore store, UnitOfMeasure? existing) async {
    if (!store.canManageMasterData) return;
    final saved = await _showForm(
      store: store,
      title: existing == null ? 'Add Unit of Measure' : 'Edit Unit of Measure',
      subtitle: 'Units are shown when recording quantities for products and sales.',
      fields: [
        MasterFieldSpec(
          key: 'name',
          label: 'Unit Name',
          hint: 'e.g. Piece',
          initial: existing?.name ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'symbol',
          label: 'Symbol',
          hint: 'e.g. PCS',
          initial: existing?.symbol ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'description',
          label: 'Description',
          hint: 'Optional description',
          initial: existing?.description ?? '',
          fullWidth: true,
          maxLines: 2,
        ),
      ],
      initialActive: existing?.isActive ?? true,
      onSave: (store, data) => store.saveUnitOfMeasure(
        UnitOfMeasure(
          id: existing?.id ?? '',
          name: data.text('name'),
          symbol: data.text('symbol'),
          description: data.text('description'),
          isActive: data.active,
        ),
      ),
    );
    if (!saved) return;
    _snack(existing == null ? 'Unit created.' : 'Unit updated.');
  }

  Future<void> _editPaymentMethod(
    AppStore store,
    PaymentMethod? existing,
  ) async {
    if (!store.canManageMasterData) return;
    final saved = await _showForm(
      store: store,
      title: existing == null
          ? 'Add Payment Method'
          : 'Edit Payment Method',
      subtitle:
          'Payment methods appear at checkout. Existing invoices keep their saved codes and labels.',
      fields: [
        MasterFieldSpec(
          key: 'name',
          label: 'Method Name',
          hint: 'e.g. Cash',
          initial: existing?.name ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'code',
          label: 'Payment Code',
          hint: 'e.g. 01',
          initial: existing?.code ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'iconName',
          label: 'Icon Key',
          hint: 'Optional icon key',
          initial: existing?.iconName ?? '',
        ),
        MasterFieldSpec(
          key: 'description',
          label: 'Description',
          hint: 'Optional description',
          initial: existing?.description ?? '',
          fullWidth: true,
          maxLines: 2,
        ),
      ],
      initialActive: existing?.isActive ?? true,
      onSave: (store, data) => store.savePaymentMethod(
        PaymentMethod(
          id: existing?.id ?? '',
          name: data.text('name'),
          code: data.text('code'),
          iconName: data.text('iconName'),
          description: data.text('description'),
          isActive: data.active,
        ),
      ),
    );
    if (!saved) return;
    _snack(
      existing == null ? 'Payment method created.' : 'Payment method updated.',
    );
  }

  Future<void> _editInvoiceType(AppStore store, InvoiceType? existing) async {
    if (!store.canManageMasterData) return;
    final saved = await _showForm(
      store: store,
      title: existing == null ? 'Add Invoice Type' : 'Edit Invoice Type',
      subtitle:
          'Invoice types are available for new sales. Existing invoices keep their saved type labels.',
      fields: [
        MasterFieldSpec(
          key: 'name',
          label: 'Type Name',
          hint: 'e.g. Sale',
          initial: existing?.name ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'code',
          label: 'Type Code',
          hint: 'e.g. S',
          initial: existing?.code ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'description',
          label: 'Description',
          hint: 'Optional description',
          initial: existing?.description ?? '',
          fullWidth: true,
          maxLines: 2,
        ),
      ],
      initialActive: existing?.isActive ?? true,
      onSave: (store, data) => store.saveInvoiceType(
        InvoiceType(
          id: existing?.id ?? '',
          name: data.text('name'),
          code: data.text('code'),
          description: data.text('description'),
          isActive: data.active,
        ),
      ),
    );
    if (!saved) return;
    _snack(existing == null ? 'Invoice type created.' : 'Invoice type updated.');
  }

  Future<void> _editCurrency(AppStore store, Currency? existing) async {
    if (!store.canManageMasterData) return;
    final saved = await _showForm(
      store: store,
      title: existing == null ? 'Add Currency' : 'Edit Currency',
      subtitle:
          'Controls the symbol and decimal precision shown for amounts. Existing invoices keep their saved currency.',
      fields: [
        MasterFieldSpec(
          key: 'name',
          label: 'Currency Name',
          hint: 'e.g. Rwandan Franc',
          initial: existing?.name ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'code',
          label: 'ISO Code',
          hint: 'e.g. RWF',
          initial: existing?.code ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'symbol',
          label: 'Symbol',
          hint: 'e.g. RWF',
          initial: existing?.symbol ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'decimalPrecision',
          label: 'Decimal Precision',
          hint: '0 to 4',
          initial: '${existing?.decimalPrecision ?? 2}',
          required: true,
          keyboardType: TextInputType.number,
        ),
      ],
      initialActive: existing?.isActive ?? true,
      onSave: (store, data) {
        final precision = int.tryParse(data.text('decimalPrecision'));
        if (precision == null) {
          return 'Decimal precision must be a whole number between 0 and 4.';
        }
        return store.saveCurrency(
          Currency(
            id: existing?.id ?? '',
            name: data.text('name'),
            code: data.text('code'),
            symbol: data.text('symbol'),
            decimalPrecision: precision,
            isActive: data.active,
          ),
        );
      },
    );
    if (!saved) return;
    _snack(existing == null ? 'Currency created.' : 'Currency updated.');
  }

  Future<void> _editCustomerType(
    AppStore store,
    CustomerType? existing,
  ) async {
    if (!store.canManageMasterData) return;
    final saved = await _showForm(
      store: store,
      title: existing == null ? 'Add Customer Type' : 'Edit Customer Type',
      subtitle: 'Customer types classify customers in the customer directory.',
      fields: [
        MasterFieldSpec(
          key: 'name',
          label: 'Type Name',
          hint: 'e.g. Wholesale',
          initial: existing?.name ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'description',
          label: 'Description',
          hint: 'Optional description',
          initial: existing?.description ?? '',
          fullWidth: true,
          maxLines: 2,
        ),
      ],
      initialActive: existing?.isActive ?? true,
      onSave: (store, data) => store.saveCustomerType(
        CustomerType(
          id: existing?.id ?? '',
          name: data.text('name'),
          description: data.text('description'),
          isActive: data.active,
        ),
      ),
    );
    if (!saved) return;
    _snack(
      existing == null ? 'Customer type created.' : 'Customer type updated.',
    );
  }

  Future<void> _editTaxCategory(
    AppStore store,
    TaxCategory? existing,
  ) async {
    if (!store.canManageMasterData) return;
    final saved = await _showForm(
      store: store,
      title: existing == null ? 'Add Tax Category' : 'Edit Tax Category',
      subtitle:
          'Tax codes are applied to products and preserved on invoices. Only codes A, B, C and D are supported.',
      fields: [
        MasterFieldSpec(
          key: 'taxCode',
          label: 'Tax Code',
          hint: 'A, B, C or D',
          initial: existing?.taxCode ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'name',
          label: 'Tax Name',
          hint: 'e.g. Standard VAT',
          initial: existing?.name ?? '',
          required: true,
        ),
        MasterFieldSpec(
          key: 'taxRate',
          label: 'Tax Rate (%)',
          hint: 'e.g. 18',
          initial: existing == null ? '' : _numberText(existing.taxRate),
          required: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        MasterFieldSpec(
          key: 'description',
          label: 'Description',
          hint: 'Optional description',
          initial: existing?.description ?? '',
          fullWidth: true,
          maxLines: 2,
        ),
      ],
      initialActive: existing?.isActive ?? true,
      onSave: (store, data) {
        final rawRate = data.text('taxRate').replaceAll(',', '.');
        final rate = double.tryParse(rawRate);
        if (rate == null) return 'Enter a valid tax rate between 0 and 100.';
        return store.saveTaxCategory(
          TaxCategory(
            id: existing?.id ?? '',
            name: data.text('name'),
            taxCode: data.text('taxCode'),
            taxRate: rate,
            description: data.text('description'),
            isActive: data.active,
          ),
        );
      },
    );
    if (!saved) return;
    _snack(
      existing == null ? 'Tax category created.' : 'Tax category updated.',
    );
  }

  Widget _buildCategories(AppStore store) {
    return MasterDataCrudView<ProductCategory>(
      key: const ValueKey('master-view-categories'),
      id: 'categories',
      entityLabel: 'Category',
      title: 'Product Categories',
      description:
          'Organize products into POS groups, with display ordering and optional icon hints.',
      items: store.masterData.categories,
      isActive: (item) => item.isActive,
      displayName: (item) => item.name,
      canManage: store.canManageMasterData,
      columns: const [
        AppTableColumn('Category', flex: 1.5),
        AppTableColumn('Description', flex: 2.0),
        AppTableColumn('Order', flex: 0.6, numeric: true),
        AppTableColumn('Status', flex: 0.85),
      ],
      cells: (item) => [
        _stackedCell(
          item.name,
          item.iconName.trim().isEmpty ? '' : 'Icon: ${item.iconName}',
        ),
        appCell(item.description.isEmpty ? '—' : item.description),
        appCell('${item.displayOrder}', bold: true),
        _statusBadge(item.isActive),
      ],
      onAdd: () => _editCategory(store, null),
      onEdit: (item) => _editCategory(store, item),
      onDelete: (item) => store.deleteProductCategory(item.id),
      onToggleActive: (item) =>
          store.saveProductCategory(item.copyWith(isActive: !item.isActive)),
    );
  }

  Widget _buildLocations(AppStore store) {
    final locations = [...store.storageLocations]
      ..sort(
        (a, b) => store
            .locationPathLabel(a.id)
            .toLowerCase()
            .compareTo(store.locationPathLabel(b.id).toLowerCase()),
      );
    return MasterDataCrudView<StorageLocation>(
      key: const ValueKey('master-view-locations'),
      id: 'locations',
      entityLabel: 'Location',
      title: 'Product Locations',
      description:
          'Warehouses, branches, rooms, racks and bins. Open a location to edit hierarchy, color, address and availability.',
      items: locations,
      isActive: (item) => item.isActive,
      displayName: (item) => item.name,
      canManage: store.canManageMasterData,
      columns: const [
        AppTableColumn('Location', flex: 1.8),
        AppTableColumn('Code', flex: 0.8),
        AppTableColumn('Level', flex: 1.1),
        AppTableColumn('Color', flex: 1.0),
        AppTableColumn('Status', flex: 0.8),
      ],
      cells: (item) {
        final color = parseLocationColor(store.effectiveColorHex(item.id));
        return [
          _stackedCell(item.name, store.locationPathLabel(item.id)),
          appCell(item.code.isEmpty ? '—' : item.code, bold: true),
          appCell(item.levelType.label),
          Row(
            children: [
              LocationColorDot(color: color, size: 10, borderColor: color),
              const SizedBox(width: 6),
              Expanded(
                child: appCell(
                  store.effectiveColorName(item.id),
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          _statusBadge(item.isActive),
        ];
      },
      onAdd: () => _editLocation(store, null),
      onEdit: (item) => _editLocation(store, item),
      onDelete: (item) => store.deleteLocation(item.id),
      onToggleActive: (item) => store.updateLocation(
        item.id,
        item.copyWith(isActive: !item.isActive),
      ),
    );
  }

  Widget _buildColors(AppStore store) {
    return MasterDataCrudView<ProductColor>(
      key: const ValueKey('master-view-colors'),
      id: 'colors',
      entityLabel: 'Color',
      title: 'Product Colors',
      description:
          'Swatches available for locations and item color options. Hex codes must be unique.',
      items: store.masterData.colors,
      isActive: (item) => item.isActive,
      displayName: (item) => item.name,
      canManage: store.canManageMasterData,
      columns: const [
        AppTableColumn('Color', flex: 1.6),
        AppTableColumn('Hex Code', flex: 1.0),
        AppTableColumn('Status', flex: 0.8),
      ],
      cells: (item) => [
        Row(
          children: [
            _colorSwatch(item.hexCode, size: 16),
            const SizedBox(width: 8),
            Expanded(child: appCell(item.name, bold: true)),
          ],
        ),
        appCell(item.hexCode, bold: true),
        _statusBadge(item.isActive),
      ],
      onAdd: () => _editColor(store, null),
      onEdit: (item) => _editColor(store, item),
      onDelete: (item) => store.deleteProductColor(item.id),
      onToggleActive: (item) =>
          store.saveProductColor(item.copyWith(isActive: !item.isActive)),
    );
  }

  Widget _buildUnits(AppStore store) {
    return MasterDataCrudView<UnitOfMeasure>(
      key: const ValueKey('master-view-units'),
      id: 'units',
      entityLabel: 'Unit',
      title: 'Units of Measure',
      description:
          'Units shown in item entry and quantity selection. Existing lines keep their saved unit symbols.',
      items: store.masterData.units,
      isActive: (item) => item.isActive,
      displayName: (item) => item.name,
      canManage: store.canManageMasterData,
      columns: const [
        AppTableColumn('Unit', flex: 1.4),
        AppTableColumn('Symbol', flex: 0.8),
        AppTableColumn('Description', flex: 2.0),
        AppTableColumn('Status', flex: 0.8),
      ],
      cells: (item) => [
        appCell(item.name, bold: true),
        appCell(item.symbol, bold: true),
        appCell(item.description.isEmpty ? '—' : item.description),
        _statusBadge(item.isActive),
      ],
      onAdd: () => _editUnit(store, null),
      onEdit: (item) => _editUnit(store, item),
      onDelete: (item) => store.deleteUnitOfMeasure(item.id),
      onToggleActive: (item) =>
          store.saveUnitOfMeasure(item.copyWith(isActive: !item.isActive)),
    );
  }

  Widget _buildPaymentMethods(AppStore store) {
    return MasterDataCrudView<PaymentMethod>(
      key: const ValueKey('master-view-payment-methods'),
      id: 'payment-methods',
      entityLabel: 'Payment Method',
      title: 'Payment Methods',
      description:
          'Tender types available at checkout. Existing invoices keep their saved payment labels.',
      items: store.masterData.paymentMethods,
      isActive: (item) => item.isActive,
      displayName: (item) => item.name,
      canManage: store.canManageMasterData,
      columns: const [
        AppTableColumn('Method', flex: 1.2),
        AppTableColumn('Code', flex: 0.6),
        AppTableColumn('Description', flex: 2.0),
        AppTableColumn('Status', flex: 0.8),
      ],
      cells: (item) => [
        appCell(item.name, bold: true),
        appCell(item.code, bold: true),
        appCell(
          item.description.trim().isEmpty
              ? (item.iconName.trim().isEmpty
                  ? '—'
                  : 'Icon: ${item.iconName}')
              : item.description,
        ),
        _statusBadge(item.isActive),
      ],
      onAdd: () => _editPaymentMethod(store, null),
      onEdit: (item) => _editPaymentMethod(store, item),
      onDelete: (item) => store.deletePaymentMethod(item.id),
      onToggleActive: (item) =>
          store.savePaymentMethod(item.copyWith(isActive: !item.isActive)),
    );
  }

  Widget _buildInvoiceTypes(AppStore store) {
    return MasterDataCrudView<InvoiceType>(
      key: const ValueKey('master-view-invoice-types'),
      id: 'invoice-types',
      entityLabel: 'Invoice Type',
      title: 'Invoice Types',
      description:
          'Receipt, sale and purchase document types available for new transactions.',
      items: store.masterData.invoiceTypes,
      isActive: (item) => item.isActive,
      displayName: (item) => item.name,
      canManage: store.canManageMasterData,
      columns: const [
        AppTableColumn('Type', flex: 1.3),
        AppTableColumn('Code', flex: 0.6),
        AppTableColumn('Description', flex: 2.0),
        AppTableColumn('Status', flex: 0.8),
      ],
      cells: (item) => [
        appCell(item.name, bold: true),
        appCell(item.code, bold: true),
        appCell(item.description.isEmpty ? '—' : item.description),
        _statusBadge(item.isActive),
      ],
      onAdd: () => _editInvoiceType(store, null),
      onEdit: (item) => _editInvoiceType(store, item),
      onDelete: (item) => store.deleteInvoiceType(item.id),
      onToggleActive: (item) =>
          store.saveInvoiceType(item.copyWith(isActive: !item.isActive)),
    );
  }

  Widget _buildCurrencies(AppStore store) {
    return MasterDataCrudView<Currency>(
      key: const ValueKey('master-view-currencies'),
      id: 'currencies',
      entityLabel: 'Currency',
      title: 'Currencies',
      description:
          'Symbols and decimal precision used when formatting monetary amounts.',
      items: store.masterData.currencies,
      isActive: (item) => item.isActive,
      displayName: (item) => item.name,
      canManage: store.canManageMasterData,
      columns: const [
        AppTableColumn('Currency', flex: 1.5),
        AppTableColumn('Code', flex: 0.7),
        AppTableColumn('Symbol', flex: 0.7),
        AppTableColumn('Decimals', flex: 0.7, numeric: true),
        AppTableColumn('Status', flex: 0.8),
      ],
      cells: (item) => [
        appCell(item.name, bold: true),
        appCell(item.code, bold: true),
        appCell(item.symbol, bold: true),
        appCell('${item.decimalPrecision}'),
        _statusBadge(item.isActive),
      ],
      onAdd: () => _editCurrency(store, null),
      onEdit: (item) => _editCurrency(store, item),
      onDelete: (item) => store.deleteCurrency(item.id),
      onToggleActive: (item) =>
          store.saveCurrency(item.copyWith(isActive: !item.isActive)),
    );
  }

  Widget _buildCustomerTypes(AppStore store) {
    return MasterDataCrudView<CustomerType>(
      key: const ValueKey('master-view-customer-types'),
      id: 'customer-types',
      entityLabel: 'Customer Type',
      title: 'Customer Types',
      description:
          'Groups available when creating or editing customers, such as retail or wholesale.',
      items: store.masterData.customerTypes,
      isActive: (item) => item.isActive,
      displayName: (item) => item.name,
      canManage: store.canManageMasterData,
      columns: const [
        AppTableColumn('Customer Type', flex: 1.4),
        AppTableColumn('Description', flex: 2.2),
        AppTableColumn('Status', flex: 0.8),
      ],
      cells: (item) => [
        appCell(item.name, bold: true),
        appCell(item.description.isEmpty ? '—' : item.description),
        _statusBadge(item.isActive),
      ],
      onAdd: () => _editCustomerType(store, null),
      onEdit: (item) => _editCustomerType(store, item),
      onDelete: (item) => store.deleteCustomerType(item.id),
      onToggleActive: (item) =>
          store.saveCustomerType(item.copyWith(isActive: !item.isActive)),
    );
  }

  Widget _buildTaxCategories(AppStore store) {
    return MasterDataCrudView<TaxCategory>(
      key: const ValueKey('master-view-tax-categories'),
      id: 'tax-categories',
      entityLabel: 'Tax Category',
      title: 'Tax Categories',
      description:
          'Tax codes and rates applied to products. Codes are limited to A, B, C and D.',
      items: store.masterData.taxCategories,
      isActive: (item) => item.isActive,
      displayName: (item) => item.name,
      canManage: store.canManageMasterData,
      columns: const [
        AppTableColumn('Code', flex: 0.55, numeric: true),
        AppTableColumn('Tax Name', flex: 1.25),
        AppTableColumn('Rate', flex: 0.65, numeric: true),
        AppTableColumn('Description', flex: 1.8),
        AppTableColumn('Status', flex: 0.8),
      ],
      cells: (item) => [
        appCell(item.taxCode, bold: true),
        appCell(item.name, bold: true),
        appCell('${_numberText(item.taxRate)}%'),
        appCell(item.description.isEmpty ? '—' : item.description),
        _statusBadge(item.isActive),
      ],
      onAdd: () => _editTaxCategory(store, null),
      onEdit: (item) => _editTaxCategory(store, item),
      onDelete: (item) => store.deleteTaxCategory(item.id),
      onToggleActive: (item) =>
          store.saveTaxCategory(item.copyWith(isActive: !item.isActive)),
    );
  }

  Widget _selectedView(AppStore store) {
    switch (_domainId) {
      case 'locations':
        return _buildLocations(store);
      case 'colors':
        return _buildColors(store);
      case 'units':
        return _buildUnits(store);
      case 'payment-methods':
        return _buildPaymentMethods(store);
      case 'invoice-types':
        return _buildInvoiceTypes(store);
      case 'currencies':
        return _buildCurrencies(store);
      case 'customer-types':
        return _buildCustomerTypes(store);
      case 'tax-categories':
        return _buildTaxCategories(store);
      case 'categories':
      default:
        return _buildCategories(store);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 720;
    final domains = <({String id, String label, IconData icon, int count})>[
      (
        id: 'categories',
        label: 'Product Categories',
        icon: Icons.category_outlined,
        count: store.masterData.categories.length,
      ),
      (
        id: 'locations',
        label: 'Product Locations',
        icon: Icons.warehouse_outlined,
        count: store.storageLocations.length,
      ),
      (
        id: 'colors',
        label: 'Product Colors',
        icon: Icons.palette_outlined,
        count: store.masterData.colors.length,
      ),
      (
        id: 'units',
        label: 'Units of Measure',
        icon: Icons.straighten_rounded,
        count: store.masterData.units.length,
      ),
      (
        id: 'payment-methods',
        label: 'Payment Methods',
        icon: Icons.payments_outlined,
        count: store.masterData.paymentMethods.length,
      ),
      (
        id: 'invoice-types',
        label: 'Invoice Types',
        icon: Icons.receipt_long_outlined,
        count: store.masterData.invoiceTypes.length,
      ),
      (
        id: 'currencies',
        label: 'Currencies',
        icon: Icons.currency_exchange_rounded,
        count: store.masterData.currencies.length,
      ),
      (
        id: 'customer-types',
        label: 'Customer Types',
        icon: Icons.groups_outlined,
        count: store.masterData.customerTypes.length,
      ),
      (
        id: 'tax-categories',
        label: 'Tax Categories',
        icon: Icons.account_balance_outlined,
        count: store.masterData.taxCategories.length,
      ),
    ];
    final totalCount = domains.fold<int>(0, (sum, item) => sum + item.count);
    final activeCount =
        store.masterData.categories.where((e) => e.isActive).length +
            store.storageLocations.where((e) => e.isActive).length +
            store.masterData.colors.where((e) => e.isActive).length +
            store.masterData.units.where((e) => e.isActive).length +
            store.masterData.paymentMethods.where((e) => e.isActive).length +
            store.masterData.invoiceTypes.where((e) => e.isActive).length +
            store.masterData.currencies.where((e) => e.isActive).length +
            store.masterData.customerTypes.where((e) => e.isActive).length +
            store.masterData.taxCategories.where((e) => e.isActive).length;

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    size: 23,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'POS Configuration',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Manage the master data that drives POS filters, item entry, checkout, customers and invoices. Deactivate an entry to hide it from new selections without losing historical records.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          PillBadge(
                            label: '$totalCount records',
                            tone: PillTone.info,
                            dense: true,
                          ),
                          PillBadge(
                            label: '$activeCount active',
                            tone: PillTone.success,
                            dense: true,
                          ),
                          PillBadge(
                            label: '9 POS domains',
                            tone: PillTone.neutral,
                            dense: true,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!store.canManageMasterData) ...[
            const SizedBox(height: 12),
            const InlineMessage(
              message:
                  'You can view POS configuration. Only administrators and managers can add, edit, deactivate or delete records.',
              isError: false,
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final domain in domains)
                _DomainTabButton(
                  id: domain.id,
                  label: domain.label,
                  icon: domain.icon,
                  count: domain.count,
                  selected: _domainId == domain.id,
                  onTap: () => setState(() => _domainId = domain.id),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _selectedView(store),
        ],
      ),
    );
  }
}

class _DomainTabButton extends StatelessWidget {
  const _DomainTabButton({
    required this.id,
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String id;
  final String label;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? Colors.white : AppColors.text;
    return Material(
      key: ValueKey('master-domain-$id'),
      color: selected ? AppColors.navy : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? AppColors.navy : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: foreground),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.18)
                      : AppColors.surfaceTint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
