import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/tax_engine.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../customers/customer_picker.dart';
import '../invoices/invoice_preview_screen.dart';
import '../locations/location_common.dart';
import 'product_price_dialog.dart';

const _cartHeadStyle = TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w700,
  color: AppColors.muted,
);

IconData _paymentIcon(String iconName, String name) {
  final key = iconName.trim().toLowerCase();
  final label = name.trim().toLowerCase();
  if (key == 'payments' || key == 'cash' || label.contains('cash')) {
    return Icons.payments_outlined;
  }
  if (key == 'schedule' || key == 'credit' || label.contains('credit')) {
    return Icons.schedule_rounded;
  }
  if (key == 'account_balance' ||
      key == 'bank' ||
      label.contains('bank') ||
      label.contains('cheque')) {
    return Icons.account_balance_outlined;
  }
  if (key == 'phone_iphone' ||
      key == 'mobile' ||
      label.contains('mobile')) {
    return Icons.phone_iphone_rounded;
  }
  if (key == 'credit_card' || key == 'card' || label.contains('card')) {
    return Icons.credit_card_rounded;
  }
  return Icons.payments_outlined;
}

String _emojiFor(String name) {
  final n = name.toLowerCase();
  if (n.contains('oil')) return '🧴';
  if (n.contains('soap') || n.contains('detergent')) return '🧼';
  if (n.contains('water')) return '💧';
  if (n.contains('milk')) return '🥛';
  if (n.contains('coffee')) return '☕';
  if (n.contains('book')) return '📒';
  if (n.contains('flour')) return '🌾';
  if (n.contains('charger') || n.contains('phone') || n.contains('cable')) {
    return '🔌';
  }
  if (n.contains('sugar')) return '🍬';
  if (n.contains('rice')) return '🍚';
  if (n.contains('bread')) return '🍞';
  if (n.contains('banana')) return '🍌';
  if (n.contains('apple')) return '🍎';
  if (n.contains('tomato')) return '🍅';
  if (n.contains('onion')) return '🧅';
  if (n.contains('potato')) return '🥔';
  return '📦';
}

String _qtyText(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toString();
}

String _rateText(double rate) {
  final rounded = rate.roundToDouble();
  return (rate - rounded).abs() < 0.0001
      ? rounded.toInt().toString()
      : rate.toStringAsFixed(2);
}

String _money(num value, Currency currency, {bool withCurrency = false}) =>
    formatMoney(
      value,
      withCurrency: withCurrency,
      currencySymbol: currency.symbol,
      decimalDigits: currency.decimalPrecision,
    );

/// Touch-friendly counter screen: product browser on the left, current cart
/// and checkout on the right. Mirrors the Smart Invoice POS mockup.
class PosPage extends StatefulWidget {
  const PosPage({super.key, this.onScan});

  final VoidCallback? onScan;

  @override
  State<PosPage> createState() => PosPageState();
}

class PosPageState extends State<PosPage> {
  static const _pageSize = 15;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final List<SaleDraft> _drafts = [];

  String _custNo = '';
  String? _categoryId;
  String _query = '';
  String? _locationFilterId;
  String? _colorFilterHex;
  String _pmtTyCd = '01';
  Timer? _searchDebounce;
  List<Item>? _searchResults;
  int _searchSequence = 0;
  int _page = 0;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onProductSearchChanged(String value) {
    setState(() {
      _query = value;
      _searchResults = null;
      _page = 0;
    });
    _scheduleProductSearch();
  }

  void _scheduleProductSearch() {
    _searchDebounce?.cancel();
    final sequence = ++_searchSequence;
    final query = _query.trim();
    if (query.isEmpty) return;
    _searchDebounce = Timer(const Duration(milliseconds: 180), () async {
      if (!mounted || sequence != _searchSequence) return;
      final store = StoreScope.of(context);
      try {
        final matches = await store.searchProducts(
          query,
          limit: 60,
          locationId: _locationFilterId,
          colorHex: _colorFilterHex,
        );
        if (!mounted || sequence != _searchSequence) return;
        setState(() {
          _searchResults = matches.map((match) => match.item).toList();
        });
      } catch (_) {
        if (!mounted || sequence != _searchSequence) return;
        setState(() => _searchResults = null);
      }
    });
  }

  void _setLocationFilter(String? locationId) {
    if (_locationFilterId == locationId) return;
    setState(() {
      _locationFilterId = locationId;
      _searchResults = null;
      _page = 0;
    });
    _scheduleProductSearch();
  }

  void _setColorFilter(String? hex) {
    final normalized = hex?.trim().toUpperCase();
    if (_colorFilterHex == normalized) return;
    setState(() {
      _colorFilterHex = normalized;
      _searchResults = null;
      _page = 0;
    });
    _scheduleProductSearch();
  }

  Customer? _selectedCustomer(AppStore store) {
    for (final customer in store.customers) {
      if (customer.custNo == _custNo) return customer;
    }
    return null;
  }

  String? _selectedCategoryId(AppStore store) {
    final id = _categoryId;
    if (id == null) return null;
    return store.activeProductCategories.any((category) => category.id == id)
        ? id
        : null;
  }

  String _selectedPaymentCode(AppStore store) {
    final methods = store.activePaymentMethods;
    if (methods.any((method) => method.code == _pmtTyCd)) return _pmtTyCd;
    return methods.isEmpty ? '' : methods.first.code;
  }

  List<Item> _visibleItems(AppStore store, List<Item> items) {
    final needle = _query.trim().toLowerCase();
    final categoryId = _selectedCategoryId(store);
    final byCode = <String, Item>{
      for (final item in items) item.itemCd.toLowerCase(): item,
    };
    final usingSearchResults = needle.isNotEmpty && _searchResults != null;
    final source = usingSearchResults
        ? [
            for (final result in _searchResults!)
              if (byCode.containsKey(result.itemCd.toLowerCase()))
                byCode[result.itemCd.toLowerCase()]!,
          ]
        : items;
    return source.where((item) {
      if (!item.useYn) return false;
      if (categoryId != null && item.categoryId != categoryId) {
        return false;
      }
      if (_locationFilterId != null &&
          !store.itemMatchesLocationFilter(item.itemCd, _locationFilterId)) {
        return false;
      }
      if (_colorFilterHex != null &&
          !store.itemMatchesColorFilter(item.itemCd, _colorFilterHex)) {
        return false;
      }
      if (needle.isEmpty || usingSearchResults) return true;
      return item.itemNm.toLowerCase().contains(needle) ||
          item.itemCd.toLowerCase().contains(needle) ||
          item.bcd.toLowerCase().contains(needle) ||
          item.partNo.toLowerCase().contains(needle) ||
          item.batchNo.toLowerCase().contains(needle) ||
          item.aliases.any((alias) => alias.toLowerCase().contains(needle));
    }).toList();
  }

  void addScannedItem(Item item) {
    if (!mounted) return;
    unawaited(_addScannedItem(item));
  }

  Future<void> _addScannedItem(Item item) async {
    final before = _drafts.fold<double>(
      0,
      (sum, draft) => sum + (draft.item.itemCd == item.itemCd ? draft.qty : 0),
    );
    await _addToCart(item);
    if (!mounted) return;
    final after = _drafts.fold<double>(
      0,
      (sum, draft) => sum + (draft.item.itemCd == item.itemCd ? draft.qty : 0),
    );
    if (after > before) {
      showAppSnack(
        context,
        'Added ${item.itemNm} to cart (qty ${_qtyText(after)}).',
      );
    }
  }

  Future<void> _addToCart(Item item) async {
    if (!item.useYn) {
      showAppSnack(context, '${item.itemNm} is inactive and cannot be sold.');
      return;
    }
    if (item.stock <= 0) {
      showAppSnack(context, '${item.itemNm} is out of stock.');
      return;
    }
    final index =
        _drafts.indexWhere((draft) => draft.item.itemCd == item.itemCd);
    final existing = index >= 0 ? _drafts[index] : null;
    final current = existing?.qty ?? 0.0;
    if (current + 1 > item.stock) {
      showAppSnack(
        context,
        'Only ${formatQty(item.stock)} ${item.itemNm} available in stock.',
      );
      return;
    }
    double? unitPrice;
    if (item.allowsPriceOverride) {
      unitPrice = await showProductPriceDialog(
        context,
        item: item,
        initialPrice: existing?.price,
      );
      if (!mounted || unitPrice == null) return;
    }
    setState(() {
      if (existing != null) {
        _drafts[index] = existing.copyWith(
          qty: current + 1,
          unitPrice: unitPrice,
        );
      } else {
        _drafts.add(SaleDraft(item: item, qty: 1, unitPrice: unitPrice));
      }
    });
  }

  Future<void> _editLinePrice(int index) async {
    if (index < 0 || index >= _drafts.length) return;
    final draft = _drafts[index];
    if (!draft.item.allowsPriceOverride) return;
    final picked = await showProductPriceDialog(
      context,
      item: draft.item,
      initialPrice: draft.price,
      confirmLabel: 'Update Price',
    );
    if (!mounted || picked == null) return;
    setState(() => _drafts[index] = draft.copyWith(unitPrice: picked));
  }

  void _decrementLine(int index) {
    final draft = _drafts[index];
    setState(() {
      if (draft.qty <= 1) {
        _drafts.removeAt(index);
      } else {
        _drafts[index] = draft.copyWith(qty: draft.qty - 1);
      }
    });
  }

  void _incrementLine(int index) {
    final draft = _drafts[index];
    if (draft.qty + 1 > draft.item.stock) {
      showAppSnack(
        context,
        'Only ${formatQty(draft.item.stock)} ${draft.item.itemNm} available in stock.',
      );
      return;
    }
    setState(() {
      _drafts[index] = draft.copyWith(qty: draft.qty + 1);
    });
  }

  Future<void> _clearCart() async {
    if (_drafts.isEmpty) return;
    final count = _drafts.length;
    final ok = await confirmDialog(
      context,
      title: 'Clear cart?',
      message:
          'All $count item${count == 1 ? '' : 's'} in the current cart will be removed. This cannot be undone.',
      confirmLabel: 'Clear Cart',
      destructive: true,
    );
    if (!mounted || !ok) return;
    setState(() => _drafts.clear());
    showAppSnack(context, 'Cart cleared.');
  }

  void _saveDraft() {
    if (_drafts.isEmpty) {
      showAppSnack(context, 'Add items before saving a draft.');
      return;
    }
    showAppSnack(
      context,
      'Draft kept on this screen — issue the invoice when the customer is ready.',
    );
  }

  Future<void> _issueInvoice() async {
    final store = StoreScope.of(context);
    if (_drafts.isEmpty) {
      showAppSnack(context, 'Add at least one item before issuing an invoice.');
      return;
    }
    final customer = _selectedCustomer(store);
    if (customer == null) {
      showAppSnack(context, 'Add a customer before issuing an invoice.');
      return;
    }
    final paymentCode = _selectedPaymentCode(store);
    if (paymentCode.isEmpty) {
      showAppSnack(
        context,
        'No active payment method is available. Enable one in POS Configuration.',
      );
      return;
    }
    final sale = store.createSale(
      customer: customer,
      drafts: List<SaleDraft>.of(_drafts),
      pmtTyCd: paymentCode,
    );
    setState(() => _drafts.clear());
    await openInvoicePreview(context, sale);
    if (!mounted) return;
    showAppSnack(
      context,
      'Invoice #${sale.invcNo} issued — ${formatMoney(
        sale.totAmt,
        currencySymbol: sale.effectiveCurrencySymbol,
        decimalDigits: sale.effectiveCurrencyPrecision,
      )}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 700 ? 12.0 : 24.0;
    final summary = TaxEngine.summarize([
      for (final draft in _drafts)
        (taxType: draft.item.taxTyCd, line: draft.line),
    ]);
    final products = _buildProductsCard(store, store.items);
    final cart = _buildCartCard(summary);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(horizontal, 18, horizontal, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 1060) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    products,
                    const SizedBox(height: 16),
                    cart,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: products),
                  const SizedBox(width: 16),
                  SizedBox(width: 440, child: cart),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLocationFilter(AppStore store, bool shortHints) {
    final locations = [...store.storageLocations]
      ..sort(
        (a, b) => store
            .locationPathLabel(a.id)
            .toLowerCase()
            .compareTo(store.locationPathLabel(b.id).toLowerCase()),
      );
    final selectedLocationId = _locationFilterId != null &&
            locations.any((location) => location.id == _locationFilterId)
        ? _locationFilterId
        : null;
    return AppFilterSelect<String>(
      allLabel: 'All locations',
      isAll: _locationFilterId == null,
      onAll: () => _setLocationFilter(null),
      value: selectedLocationId,
      hint: shortHints ? 'Location' : 'Choose location...',
      dropdownKey: const ValueKey('pos-location-filter'),
      allKey: const ValueKey('pos-location-all'),
      items: [
        for (final location in locations)
          DropdownMenuItem<String?>(
            value: location.id,
            child: Text(
              store.locationPathLabel(location.id),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) => _setLocationFilter(value),
    );
  }

  Widget _buildColorFilter(AppStore store, bool shortHints) {
    final colors = store.availableLocationColors();
    String? selectedHex;
    for (final color in colors) {
      if (color.hex.toUpperCase() == _colorFilterHex) {
        selectedHex = color.hex.toUpperCase();
        break;
      }
    }
    return AppFilterSelect<String>(
      allLabel: 'All colors',
      isAll: _colorFilterHex == null,
      onAll: () => _setColorFilter(null),
      value: selectedHex,
      hint: shortHints ? 'Color' : 'Choose Color...',
      dropdownKey: const ValueKey('pos-color-filter'),
      allKey: const ValueKey('pos-color-all'),
      items: [
        for (final color in colors)
          DropdownMenuItem<String?>(
            value: color.hex.toUpperCase(),
            child: Row(
              children: [
                LocationColorDot(color: parseLocationColor(color.hex), size: 9),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    color.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
      onChanged: (value) => _setColorFilter(value),
    );
  }

  Widget _buildProductsCard(AppStore store, List<Item> items) {
    final filtered = _visibleItems(store, items);
    final pageCount =
        filtered.isEmpty ? 1 : (filtered.length + _pageSize - 1) ~/ _pageSize;
    final page = _page >= pageCount ? pageCount - 1 : _page;
    final pageItems = filtered.skip(page * _pageSize).take(_pageSize).toList();

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 420;
              return Row(
                children: [
                  Expanded(
                    child: AppInput(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      hint: 'Search by barcode, code, name or keywords...',
                      prefixIcon: Icons.search_rounded,
                      onChanged: _onProductSearchChanged,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Tooltip(
                    message: 'Scan barcode or label',
                    child: FilledButton.icon(
                      key: const ValueKey('pos-scan-search-button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 12 : 16,
                          vertical: 12,
                        ),
                      ),
                      onPressed: widget.onScan,
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text('Scan / Search'),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 640;
              final shortHints = constraints.maxWidth < 760;
              final categories = store.activeProductCategories;
              final selectedCategoryId = _selectedCategoryId(store);
              final categoryFilter = AppFilterSelect<String>(
                allLabel: 'All',
                isAll: selectedCategoryId == null,
                onAll: () => setState(() {
                  _categoryId = null;
                  _page = 0;
                }),
                value: selectedCategoryId,
                hint: shortHints ? 'Category' : 'Choose Category...',
                dropdownKey: const ValueKey('pos-category-filter'),
                allKey: const ValueKey('pos-category-all'),
                items: [
                  for (final category in categories)
                    DropdownMenuItem<String?>(
                      value: category.id,
                      child: Text(
                        category.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _categoryId = value;
                  _page = 0;
                }),
              );
              final locationFilter = _buildLocationFilter(
                store,
                shortHints,
              );
              final colorFilter = _buildColorFilter(store, shortHints);
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    categoryFilter,
                    const SizedBox(height: 8),
                    locationFilter,
                    const SizedBox(height: 8),
                    colorFilter,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: categoryFilter),
                  const SizedBox(width: 10),
                  Expanded(flex: 2, child: locationFilter),
                  const SizedBox(width: 10),
                  Expanded(flex: 2, child: colorFilter),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          if (pageItems.isEmpty)
            const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'No products found',
              message: 'Try a different search term or category.',
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final columns = width >= 900
                    ? 5
                    : width >= 720
                        ? 4
                        : width >= 540
                            ? 3
                            : width >= 360
                                ? 2
                                : 1;
                const spacing = 12.0;
                final itemWidth = (width - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final item in pageItems)
                      SizedBox(
                        width: itemWidth,
                        child: _ProductCard(
                          item: item,
                          onTap: () => _addToCart(item),
                        ),
                      ),
                  ],
                );
              },
            ),
          const SizedBox(height: 14),
          _buildPagination(page, pageCount),
        ],
      ),
    );
  }

  Widget _buildPagination(int page, int pageCount) {
    return Row(
      children: [
        _PageButton(
          icon: Icons.chevron_left_rounded,
          onTap: page > 0 ? () => setState(() => _page = page - 1) : null,
        ),
        for (var index = 0; index < pageCount; index++) ...[
          const SizedBox(width: 6),
          _PageButton(
            label: '${index + 1}',
            active: index == page,
            onTap: () => setState(() => _page = index),
          ),
        ],
        const SizedBox(width: 6),
        _PageButton(
          icon: Icons.chevron_right_rounded,
          onTap: page < pageCount - 1
              ? () => setState(() => _page = page + 1)
              : null,
        ),
      ],
    );
  }

  Widget _buildCartCard(SaleTaxSummary summary) {
    final store = StoreScope.of(context);
    final customer = _selectedCustomer(store);
    final currency = store.defaultCurrency;
    final paymentMethods = store.activePaymentMethods;
    final selectedPayment = _selectedPaymentCode(store);
    final itemCount = _drafts.fold<double>(0, (sum, draft) => sum + draft.qty);
    final countLabel = itemCount == 1 ? 'item' : 'items';

    return AppCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.shopping_cart_outlined,
                      size: 20,
                      color: AppColors.navy,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Items Cart (${_qtyText(itemCount)} $countLabel)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final customerField = LabeledField(
                      label: 'Customer',
                      isRequired: true,
                      child: CustomerPickerField(
                        customer: customer,
                        onChanged: (picked) =>
                            setState(() => _custNo = picked.custNo),
                      ),
                    );
                    final clearButton = OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        side: const BorderSide(color: Color(0xFFF0C2C2)),
                        textStyle: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: _clearCart,
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      label: const Text('Clear Cart'),
                    );
                    if (constraints.maxWidth < 300) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          customerField,
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: clearButton,
                          ),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(child: customerField),
                        const SizedBox(width: 8),
                        clearButton,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          if (_drafts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceTint,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.shopping_cart_outlined,
                      size: 24,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Cart is empty',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Tap a product to add it to the cart.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            )
          else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 400;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _cartHeaderRow(compact),
                    for (var index = 0; index < _drafts.length; index++)
                      _cartLine(index, compact),
                  ],
                );
              },
            ),
          ],
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _totals(summary, store, currency),
                const SizedBox(height: 14),
                const Text(
                  'Payment Method',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 8),
                if (paymentMethods.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceTint,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Text(
                      'No active payment methods. Enable one in POS Configuration before checkout.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth < 340 ? 2 : 4;
                      const spacing = 8.0;
                      final itemWidth =
                          (constraints.maxWidth - spacing * (columns - 1)) /
                              columns;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (final method in paymentMethods)
                            SizedBox(
                              width: itemWidth,
                              child: _paymentButton(method, selectedPayment),
                            ),
                        ],
                      );
                    },
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _drafts.isEmpty ? null : _saveDraft,
                        icon: const Icon(Icons.save_outlined, size: 17),
                        label: const Text('Save as Draft'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ).copyWith(
                          backgroundColor: WidgetStateProperty.resolveWith(
                            (states) => states.contains(WidgetState.disabled)
                                ? AppColors.success.withValues(alpha: 0.35)
                                : AppColors.success,
                          ),
                          foregroundColor:
                              const WidgetStatePropertyAll(Colors.white),
                        ),
                        onPressed: _drafts.isEmpty || paymentMethods.isEmpty
                            ? null
                            : _issueInvoice,
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                        ),
                        label: const Text('Issue Invoice'),
                      ),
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

  Widget _cartHeaderRow(bool compact) {
    return Container(
      color: const Color(0xFFF5F7FA),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          _cartHead('Item', flex: 32, style: _cartHeadStyle),
          _cartHead(
            'Qty',
            flex: 24,
            align: TextAlign.center,
            style: _cartHeadStyle,
          ),
          _cartHead(
            'Unit Price',
            flex: 15,
            align: TextAlign.right,
            style: _cartHeadStyle,
          ),
          if (!compact)
            _cartHead(
              'Disc.',
              flex: 11,
              align: TextAlign.right,
              style: _cartHeadStyle,
            ),
          _cartHead(
            'VAT',
            flex: 9,
            align: TextAlign.right,
            style: _cartHeadStyle,
          ),
          _cartHead(
            'Total',
            flex: 15,
            align: TextAlign.right,
            style: _cartHeadStyle,
          ),
          const SizedBox(width: 26),
        ],
      ),
    );
  }

  Widget _cartHead(
    String label, {
    required int flex,
    required TextStyle style,
    TextAlign align = TextAlign.left,
  }) {
    return Expanded(
      flex: flex,
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        style: style,
      ),
    );
  }

  Widget _cartCell(
    String text, {
    required int flex,
    TextStyle style = const TextStyle(fontSize: 12),
  }) {
    return Expanded(
      flex: flex,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.right,
        style: style,
      ),
    );
  }

  Widget _cartLine(int index, bool compact) {
    final store = StoreScope.of(context);
    final currency = store.defaultCurrency;
    final draft = _drafts[index];
    final line = draft.line;
    final normalTax = TaxEngine.normalizeTaxType(draft.item.taxTyCd);
    final taxCategory = store.taxCategoryByCode(normalTax);
    final rate = taxCategory?.taxRate ?? (normalTax == 'B' ? 18.0 : 0.0);
    final vatLabel = '${_rateText(rate)}%';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 32,
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F7FA),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _emojiFor(draft.item.itemNm),
                    style: const TextStyle(fontSize: 17),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    draft.item.itemNm,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 24,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _StepButton(
                  icon: Icons.remove_rounded,
                  onTap: () => _decrementLine(index),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    _qtyText(draft.qty),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ),
                _StepButton(
                  icon: Icons.add_rounded,
                  onTap: () => _incrementLine(index),
                ),
              ],
            ),
          ),
          if (draft.item.allowsPriceOverride)
            Expanded(
              flex: 15,
              child: Align(
                alignment: Alignment.centerRight,
                child: Tooltip(
                  message: 'Edit unit price',
                  child: InkWell(
                    key: ValueKey('cart-edit-price-$index'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _editLinePrice(index),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              _money(draft.price, currency),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 3),
                          const Icon(
                            Icons.edit_outlined,
                            size: 13,
                            color: AppColors.info,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )
          else
            _cartCell(
              _money(draft.price, currency),
              flex: 15,
            ),
          if (!compact)
            _cartCell(draft.discountRate.toStringAsFixed(2), flex: 11),
          _cartCell(vatLabel, flex: 9),
          _cartCell(
            _money(line.totAmt, currency),
            flex: 15,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          SizedBox(
            width: 26,
            child: IconButton(
              tooltip: 'Remove',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              icon: const Icon(
                Icons.close_rounded,
                size: 16,
                color: AppColors.danger,
              ),
              onPressed: () => setState(() => _drafts.removeAt(index)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _totals(SaleTaxSummary summary, AppStore store, Currency currency) {
    final standardTax = store.taxCategoryByCode('B');
    final vatLabel = standardTax == null
        ? 'VAT'
        : 'VAT (${_rateText(standardTax.taxRate)}%)';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF4FC),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          _totalRow(
            'Subtotal',
            _money(summary.totNetAmt, currency, withCurrency: true),
          ),
          const SizedBox(height: 6),
          _totalRow(
            vatLabel,
            _money(summary.totTaxAmt, currency, withCurrency: true),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Grand Total',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                Text(
                  _money(summary.totAmt, currency, withCurrency: true),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(String label, String value) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.text,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
        ),
      ],
    );
  }

  Widget _paymentButton(PaymentMethod method, String selectedCode) {
    final selected = selectedCode == method.code;
    return InkWell(
      key: ValueKey('pos-payment-${method.code}'),
      onTap: () => setState(() => _pmtTyCd = method.code),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 64,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.navy : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.navy : AppColors.border,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _paymentIcon(method.iconName, method.name),
              size: 20,
              color: selected ? Colors.white : AppColors.navy,
            ),
            const SizedBox(height: 4),
            Text(
              method.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : AppColors.navy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.item, required this.onTap});

  final Item item;
  final VoidCallback onTap;

  ({String name, Color color})? _warehouseBadge(
    AppStore store,
    List<({StorageLocation location, double quantity})> allocations,
  ) {
    if (allocations.isEmpty) return null;
    StorageLocation? zone;
    var top = allocations.first.location;
    final seen = <String>{};
    var current = allocations.first.location;
    while (seen.add(current.id)) {
      top = current;
      if (current.levelType == StorageLevel.zone) zone = current;
      final parentId = current.parentId;
      if (parentId == null) break;
      final parent = store.locationById(parentId);
      if (parent == null) break;
      current = parent;
    }
    final source = zone ?? top;
    return (
      name: source.name,
      color: parseLocationColor(store.effectiveColorHex(source.id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final image = store.primaryImageFor(item.itemCd);
    final imageBytes = image == null
        ? null
        : (image.thumbnailBytes.isNotEmpty
            ? image.thumbnailBytes
            : image.imageBytes);
    final allocations = store.allocationsFor(item.itemCd);
    final badge = _warehouseBadge(store, allocations);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 84,
                width: double.infinity,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F7FA),
                  borderRadius: BorderRadius.circular(9),
                ),
                clipBehavior: Clip.antiAlias,
                child: imageBytes != null && imageBytes.isNotEmpty
                    ? Image.memory(
                        imageBytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => Center(
                          child: Text(
                            _emojiFor(item.itemNm),
                            style: const TextStyle(fontSize: 40),
                          ),
                        ),
                      )
                    : Text(
                        _emojiFor(item.itemNm),
                        style: const TextStyle(fontSize: 40),
                      ),
              ),
              const SizedBox(height: 8),
              Text(
                item.itemNm,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _money(
                  item.dftPrc,
                  store.defaultCurrency,
                  withCurrency: true,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(height: 6),
                LocationTag(
                  label: badge.name,
                  color: badge.color,
                  icon: Icons.location_on_outlined,
                  maxWidth: 150,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(7),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 24,
          height: 24,
          child: Center(
            child: Icon(icon, size: 15, color: AppColors.navy),
          ),
        ),
      ),
    );
  }
}

class _PageButton extends StatelessWidget {
  const _PageButton({
    this.label,
    this.icon,
    this.active = false,
    this.onTap,
  });

  final String? label;
  final IconData? icon;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: active ? AppColors.navy : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: active ? AppColors.navy : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: icon != null
                ? Icon(
                    icon,
                    size: 18,
                    color: enabled
                        ? AppColors.navy
                        : AppColors.muted.withValues(alpha: 0.4),
                  )
                : Text(
                    label ?? '',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : AppColors.navy,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
