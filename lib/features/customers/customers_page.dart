import 'package:flutter/material.dart';

import '../../core/rbac/app_permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

/// Customer master: search, list, create, edit and delete buyers (including
/// the walk-in customer used for anonymous sales).
class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});

  @override
  State<CustomersPage> createState() => CustomersPageState();
}

class CustomersPageState extends State<CustomersPage> {
  final TextEditingController _searchController = TextEditingController();

  Future<void> openNewCustomer() => _openCustomerDialog(null);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCustomerDialog(Customer? customer) async {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.customersManage)) {
      showAppSnack(context, 'You do not have permission to manage customers.');
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CustomerDialog(
        customer: customer,
        suggestedNo: store.nextCustomerNo(),
      ),
    );
    if (!mounted || saved != true) return;
    showAppSnack(
      context,
      customer == null ? 'Customer added to the customer master.' : 'Customer ${customer.custNm} updated.',
    );
  }

  Future<void> _deleteCustomer(Customer customer) async {
    final store = StoreScope.of(context);
    if (!store.hasPermission(AppPermission.customersManage)) {
      showAppSnack(context, 'You do not have permission to manage customers.');
      return;
    }
    final ok = await confirmDialog(
      context,
      title: 'Delete customer?',
      message:
          '${customer.custNm} (${customer.custTin}) will be removed. Customers referenced by existing invoices cannot be deleted.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!mounted || !ok) return;
    final error = store.deleteCustomer(customer.custNo);
    if (!mounted) return;
    if (error != null) {
      showAppSnack(context, error);
      return;
    }
    showAppSnack(context, 'Customer ${customer.custNm} deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final needle = _searchController.text.trim().toLowerCase();
    final filtered = store.customers.where((customer) {
      if (needle.isEmpty) return true;
      final typeName =
          store.customerTypeById(customer.custTypeId)?.name.toLowerCase() ?? '';
      return customer.custNm.toLowerCase().contains(needle) ||
          customer.custTin.toLowerCase().contains(needle) ||
          customer.telNo.toLowerCase().contains(needle) ||
          customer.email.toLowerCase().contains(needle) ||
          typeName.contains(needle);
    }).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: AppInput(
                    controller: _searchController,
                    hint: 'Search by name, TIN, phone or email',
                    prefixIcon: Icons.search_rounded,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(width: 12),
                  PillBadge(
                    label: '${filtered.length} of ${store.customers.length} customers',
                    tone: PillTone.neutral,
                    dense: true,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: filtered.isEmpty
                ? const EmptyState(
                    icon: Icons.people_outline_rounded,
                    title: 'No customers found',
                    message: 'Adjust the search or register a new customer.',
                  )
                : AppTable(
                    minWidth: 1360,
                    paginationResetKey:
                        _searchController.text.trim().toLowerCase(),
                    columns: const [
                      AppTableColumn('No', flex: 0.9),
                      AppTableColumn('Customer', flex: 2.2),
                      AppTableColumn('Customer Type', flex: 1.35),
                      AppTableColumn('TIN', flex: 1.25),
                      AppTableColumn('Branch', flex: 0.85),
                      AppTableColumn('Address', flex: 2.0),
                      AppTableColumn('Phone', flex: 1.2),
                      AppTableColumn('Email', flex: 1.7),
                      AppTableColumn('Status', flex: 0.95),
                      AppTableColumn('', flex: 1.0),
                    ],
                    rows: [
                      for (final customer in filtered)
                        AppTableRow(
                          cells: [
                            appCell(customer.custNo, bold: true),
                            appCell(customer.custNm),
                            appCell(
                              store.customerTypeById(customer.custTypeId)?.name ??
                                  '—',
                              color: AppColors.muted,
                            ),
                            appCell(customer.custTin),
                            appCell(customer.custBhfId),
                            appCell(customer.adrs.isEmpty ? '—' : customer.adrs),
                            appCell(customer.telNo.isEmpty ? '—' : customer.telNo),
                            appCell(customer.email.isEmpty ? '—' : customer.email),
                            PillBadge(
                              label: customer.useYn ? 'Active' : 'Inactive',
                              tone: customer.useYn ? PillTone.success : PillTone.neutral,
                              dense: true,
                            ),
                            if (store.hasPermission(
                                AppPermission.customersManage))
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Edit customer',
                                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: AppColors.info,
                                    ),
                                    onPressed: () => _openCustomerDialog(customer),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete customer',
                                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: AppColors.danger,
                                    ),
                                    onPressed: () => _deleteCustomer(customer),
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

class _CustomerDialog extends StatefulWidget {
  const _CustomerDialog({this.customer, required this.suggestedNo});

  final Customer? customer;
  final String suggestedNo;

  @override
  State<_CustomerDialog> createState() => _CustomerDialogState();
}

class _CustomerDialogState extends State<_CustomerDialog> {
  late final TextEditingController _tin;
  late final TextEditingController _name;
  late final TextEditingController _adrs;
  late final TextEditingController _tel;
  late final TextEditingController _email;
  late String _custTypeId;
  late bool _useYn;
  String? _error;

  @override
  void initState() {
    super.initState();
    final customer = widget.customer;
    _tin = TextEditingController(text: customer?.custTin ?? '');
    _name = TextEditingController(text: customer?.custNm ?? '');
    _adrs = TextEditingController(text: customer?.adrs ?? '');
    _tel = TextEditingController(text: customer?.telNo ?? '');
    _email = TextEditingController(text: customer?.email ?? '');
    _custTypeId = customer?.custTypeId ?? '';
    _useYn = customer?.useYn ?? true;
  }

  @override
  void dispose() {
    _tin.dispose();
    _name.dispose();
    _adrs.dispose();
    _tel.dispose();
    _email.dispose();
    super.dispose();
  }

  void _save() {
    final store = StoreScope.of(context);
    final rawTin = _tin.text.trim();
    final tin = rawTin.toUpperCase() == 'NA' ? 'NA' : rawTin;
    final customer = Customer(
      custNo: widget.customer?.custNo ?? widget.suggestedNo,
      custTin: tin,
      custNm: _name.text.trim(),
      custBhfId: widget.customer?.custBhfId ?? '00',
      custTypeId: _custTypeId,
      adrs: _adrs.text.trim(),
      telNo: _tel.text.trim(),
      email: _email.text.trim(),
      useYn: _useYn,
    );
    final error = widget.customer == null
        ? store.addCustomer(customer)
        : store.updateCustomer(widget.customer!.custNo, customer);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final currentType = store.customerTypeById(_custTypeId);
    final customerTypes = [
      for (final type in store.activeCustomerTypes) type,
      if (currentType != null && !currentType.isActive) currentType,
    ];
    final selectedTypeId =
        customerTypes.any((type) => type.id == _custTypeId) ? _custTypeId : '';
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.person_outline_rounded,
                title: widget.customer == null ? 'New Customer' : 'Edit Customer',
                subtitle:
                    'Registered buyers receive EBM receipts showing their TIN. Use NA for walk-in customers.',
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
                        flex: const [1, 2],
                        children: [
                          LabeledField(
                            label: 'Customer TIN',
                            isRequired: true,
                            child: AppInput(
                              controller: _tin,
                              hint: 'TIN or NA for walk-in',
                              prefixIcon: Icons.badge_outlined,
                            ),
                          ),
                          LabeledField(
                            label: 'Customer Name',
                            isRequired: true,
                            child: AppInput(
                              controller: _name,
                              hint: 'Registered trading name',
                              prefixIcon: Icons.storefront_outlined,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LabeledField(
                        label: 'Customer Type',
                        child: AppDropdown<String>(
                          key: const ValueKey('customer-type-field'),
                          value: selectedTypeId,
                          items: dropdownOptions([
                            (value: '', label: 'Not assigned'),
                            for (final type in customerTypes)
                              (
                                value: type.id,
                                label: type.isActive
                                    ? type.name
                                    : '${type.name} (inactive)',
                              ),
                          ]),
                          onChanged: (value) =>
                              setState(() => _custTypeId = value ?? ''),
                        ),
                      ),
                      const SizedBox(height: 12),
                      LabeledField(
                        label: 'Address',
                        child: AppInput(
                          controller: _adrs,
                          hint: 'Street, sector, district',
                          prefixIcon: Icons.location_on_outlined,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FormRow(
                        children: [
                          LabeledField(
                            label: 'Phone',
                            child: AppInput(
                              controller: _tel,
                              hint: '+250 …',
                              prefixIcon: Icons.phone_outlined,
                            ),
                          ),
                          LabeledField(
                            label: 'Email',
                            child: AppInput(
                              controller: _email,
                              hint: 'name@example.rw',
                              prefixIcon: Icons.mail_outline_rounded,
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
                                'Active customer (available for sale)',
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
                    label: Text(
                      widget.customer == null ? 'Create Customer' : 'Save Changes',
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
