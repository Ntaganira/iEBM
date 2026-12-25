import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

/// Opens the searchable customer picker modal. Resolves with the selected or
/// newly registered [Customer], or `null` when dismissed.
Future<Customer?> pickCustomer(
  BuildContext context, {
  String? selectedCustNo,
}) {
  return showDialog<Customer>(
    context: context,
    builder: (_) => CustomerPickerDialog(selectedCustNo: selectedCustNo),
  );
}

/// Dropdown-look trigger that opens [CustomerPickerDialog] and reports the
/// picked customer back to the caller.
class CustomerPickerField extends StatelessWidget {
  const CustomerPickerField({
    super.key,
    this.customer,
    required this.onChanged,
    this.hint = 'Select customer',
  });

  final Customer? customer;
  final ValueChanged<Customer> onChanged;
  final String hint;

  Future<void> _open(BuildContext context) async {
    final picked = await pickCustomer(
      context,
      selectedCustNo: customer?.custNo,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final selected = customer;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 18,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    selected == null
                        ? hint
                        : '${selected.custNm} · ${selected.custTin}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color:
                          selected == null ? AppColors.muted : AppColors.text,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: AppColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Modal with a live search list (name, TIN, phone) and an inline registration
/// form so a missing customer can be added without leaving the sale screen.
class CustomerPickerDialog extends StatefulWidget {
  const CustomerPickerDialog({super.key, this.selectedCustNo});

  final String? selectedCustNo;

  @override
  State<CustomerPickerDialog> createState() => _CustomerPickerDialogState();
}

class _CustomerPickerDialogState extends State<CustomerPickerDialog> {
  final TextEditingController _search = TextEditingController();
  final TextEditingController _tin = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _tel = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _adrs = TextEditingController();
  String _custTypeId = '';
  bool _creating = false;
  String? _formError;

  @override
  void dispose() {
    _search.dispose();
    _tin.dispose();
    _name.dispose();
    _tel.dispose();
    _email.dispose();
    _adrs.dispose();
    super.dispose();
  }

  bool _matches(Customer customer, String query, String digits) {
    if (query.isEmpty) return true;
    if (customer.custNm.toLowerCase().contains(query) ||
        customer.custTin.toLowerCase().contains(query) ||
        customer.telNo.toLowerCase().contains(query) ||
        customer.email.toLowerCase().contains(query)) {
      return true;
    }
    if (digits.isEmpty) return false;
    final telDigits = customer.telNo.replaceAll(RegExp(r'[^0-9]'), '');
    final tinDigits = customer.custTin.replaceAll(RegExp(r'[^0-9]'), '');
    return telDigits.contains(digits) || tinDigits.contains(digits);
  }

  void _startCreate(String query) {
    final store = StoreScope.of(context);
    final trimmed = query.trim();
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    final clean = trimmed.replaceAll(RegExp(r'[\s-]'), '');
    _tin.text = '';
    _name.text = '';
    _tel.text = '';
    _email.text = '';
    _adrs.text = '';
    final activeTypes = store.activeCustomerTypes;
    _custTypeId = activeTypes.isEmpty ? '' : activeTypes.first.id;
    if (trimmed.isNotEmpty) {
      final looksPhone = trimmed.startsWith('+') ||
          (clean.startsWith('0') && clean.length >= 9) ||
          (clean.startsWith('250') && clean.length >= 12);
      if (looksPhone) {
        _tel.text = trimmed;
      } else if (digits.isNotEmpty && digits == clean && digits.length == 9) {
        _tin.text = trimmed;
      } else {
        _name.text = trimmed;
      }
    }
    setState(() {
      _creating = true;
      _formError = null;
    });
  }

  void _saveNew() {
    final store = StoreScope.of(context);
    final rawTin = _tin.text.trim();
    final tin = rawTin.toUpperCase() == 'NA' ? 'NA' : rawTin;
    final customer = Customer(
      custNo: store.nextCustomerNo(),
      custTin: tin,
      custNm: _name.text.trim(),
      custTypeId: _custTypeId,
      adrs: _adrs.text.trim(),
      telNo: _tel.text.trim(),
      email: _email.text.trim(),
    );
    final error = store.addCustomer(customer);
    if (error != null) {
      setState(() => _formError = error);
      return;
    }
    Navigator.of(context).pop(customer);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final query = _search.text.trim().toLowerCase();
    final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
    final filtered = store.customers
        .where(
          (customer) =>
              customer.useYn && _matches(customer, query, digits),
        )
        .toList();

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: _creating ? _buildForm() : _buildList(store, filtered, query),
        ),
      ),
    );
  }

  Widget _buildList(AppStore store, List<Customer> filtered, String query) {
    final activeCount = store.customers.where((customer) => customer.useYn).length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DialogHeader(
          icon: Icons.person_search_rounded,
          title: 'Select Customer',
          subtitle:
              'Search by phone, TIN or name, then pick a match — or register a new customer without leaving this screen.',
          onClose: () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: 14),
        AppInput(
          controller: _search,
          autofocus: true,
          hint: 'Search by phone, TIN or name...',
          prefixIcon: Icons.search_rounded,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: filtered.isEmpty
                ? _emptyResults(query)
                : ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: filtered.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final customer = filtered[index];
                      return _CustomerRow(
                        customer: customer,
                        selected: customer.custNo == widget.selectedCustNo,
                        onTap: () => Navigator.of(context).pop(customer),
                      );
                    },
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                query.isEmpty
                    ? '$activeCount customers'
                    : '${filtered.length} of $activeCount match',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.muted,
                ),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: () => _startCreate(_search.text),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
              label: const Text('New Customer'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _emptyResults(String query) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: AppColors.surfaceTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_search_rounded,
              size: 24,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'No matching customer',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            query.isEmpty
                ? 'No customers registered yet. Tap New Customer to add the first one.'
                : 'Nothing matches "$query". Use New Customer to register them and keep this sale open.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.muted,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    final store = StoreScope.of(context);
    final customerTypes = store.activeCustomerTypes;
    final selectedTypeId =
        customerTypes.any((type) => type.id == _custTypeId) ? _custTypeId : '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DialogHeader(
          icon: Icons.person_add_alt_1_rounded,
          title: 'Register Customer',
          subtitle:
              'Saved to the customer master and selected for the current sale.',
          onClose: () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: 16),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                LabeledField(
                  label: 'Customer Type',
                  child: AppDropdown<String>(
                    key: const ValueKey('customer-picker-type-field'),
                    value: selectedTypeId,
                    items: dropdownOptions([
                      (value: '', label: 'Not assigned'),
                      for (final type in customerTypes)
                        (value: type.id, label: type.name),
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
                if (_formError != null) ...[
                  const SizedBox(height: 12),
                  InlineMessage(message: _formError!),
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
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _creating = false;
                _formError = null;
              }),
              icon: const Icon(Icons.search_rounded, size: 17),
              label: const Text('Back to search'),
            ),
            FilledButton.icon(
              onPressed: _saveNew,
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Save & Select'),
            ),
          ],
        ),
      ],
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow({
    required this.customer,
    required this.selected,
    required this.onTap,
  });

  final Customer customer;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final initial =
        customer.custNm.trim().isEmpty ? '?' : customer.custNm.trim().substring(0, 1).toUpperCase();
    final details = [
      'TIN ${customer.custTin}',
      if (customer.telNo.isNotEmpty) customer.telNo,
    ].join(' · ');

    return Material(
      color: selected ? AppColors.selectedRow : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? AppColors.navy : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? AppColors.navy : const Color(0xFFEEF3FA),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  initial,
                  style: TextStyle(
                    color: selected ? Colors.white : AppColors.navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            customer.custNm,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                        if (customer.custTin.toUpperCase() == 'NA') ...[
                          const SizedBox(width: 6),
                          const PillBadge(
                            label: 'Walk-in',
                            tone: PillTone.neutral,
                            dense: true,
                          ),
                        ],
                        if (!customer.useYn) ...[
                          const SizedBox(width: 6),
                          const PillBadge(
                            label: 'Inactive',
                            tone: PillTone.neutral,
                            dense: true,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.chevron_right_rounded,
                size: 20,
                color: selected ? AppColors.navy : AppColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
