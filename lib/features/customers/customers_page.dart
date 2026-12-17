import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

/// Customer master: search, list, create, edit and delete buyers (including
/// the walk-in customer used for anonymous sales).
class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCustomerDialog(Customer? customer) async {
    final store = StoreScope.of(context);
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
      return customer.custNm.toLowerCase().contains(needle) ||
          customer.custTin.toLowerCase().contains(needle) ||
          customer.telNo.toLowerCase().contains(needle) ||
          customer.email.toLowerCase().contains(needle);
    }).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Customer Management',
            subtitle: 'Buyers that can be attached to EBM invoices and receipts',
            actions: [
              FilledButton.icon(
                onPressed: () => _openCustomerDialog(null),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('New Customer'),
              ),
            ],
          ),
          const SizedBox(height: 18),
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
                const SizedBox(width: 12),
                PillBadge(
                  label: '${filtered.length} of ${store.customers.length} customers',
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
                    icon: Icons.people_outline_rounded,
                    title: 'No customers found',
                    message: 'Adjust the search or register a new customer.',
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: appDataTable(
                      columns: const [
                        'No',
                        'Customer',
                        'TIN',
                        'Branch',
                        'Address',
                        'Phone',
                        'Email',
                        'Status',
                        '',
                      ],
                      rows: [
                        for (final customer in filtered)
                          DataRow(
                            key: ValueKey(customer.custNo),
                            cells: [
                              DataCell(
                                Text(
                                  customer.custNo,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              DataCell(
                                SizedBox(
                                  width: 190,
                                  child: Text(
                                    customer.custNm,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                              DataCell(Text(customer.custTin)),
                              DataCell(Text(customer.custBhfId)),
                              DataCell(
                                SizedBox(
                                  width: 190,
                                  child: Text(
                                    customer.adrs.isEmpty ? '—' : customer.adrs,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              DataCell(Text(customer.telNo.isEmpty ? '—' : customer.telNo)),
                              DataCell(Text(customer.email.isEmpty ? '—' : customer.email)),
                              DataCell(
                                PillBadge(
                                  label: customer.useYn ? 'Active' : 'Inactive',
                                  tone: customer.useYn ? PillTone.success : PillTone.neutral,
                                  dense: true,
                                ),
                              ),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Edit customer',
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                        color: AppColors.info,
                                      ),
                                      onPressed: () => _openCustomerDialog(customer),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete customer',
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: AppColors.danger,
                                      ),
                                      onPressed: () => _deleteCustomer(customer),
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
                      Row(
                        children: [
                          Expanded(
                            child: LabeledField(
                              label: 'Customer TIN',
                              isRequired: true,
                              child: AppInput(
                                controller: _tin,
                                hint: 'TIN or NA for walk-in',
                                prefixIcon: Icons.badge_outlined,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: LabeledField(
                              label: 'Customer Name',
                              isRequired: true,
                              child: AppInput(
                                controller: _name,
                                hint: 'Registered trading name',
                                prefixIcon: Icons.storefront_outlined,
                              ),
                            ),
                          ),
                        ],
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
                      Row(
                        children: [
                          Expanded(
                            child: LabeledField(
                              label: 'Phone',
                              child: AppInput(
                                controller: _tel,
                                hint: '+250 …',
                                prefixIcon: Icons.phone_outlined,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: LabeledField(
                              label: 'Email',
                              child: AppInput(
                                controller: _email,
                                hint: 'name@example.rw',
                                prefixIcon: Icons.mail_outline_rounded,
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
