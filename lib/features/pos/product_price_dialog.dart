import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

Future<double?> showProductPriceDialog(
  BuildContext context, {
  required Item item,
  double? initialPrice,
  String confirmLabel = 'Use Price',
}) {
  if (!item.allowsPriceOverride) {
    return Future<double?>.value(initialPrice ?? item.dftPrc);
  }
  return showDialog<double>(
    context: context,
    builder: (_) => ProductPriceDialog(
      item: item,
      initialPrice: initialPrice,
      confirmLabel: confirmLabel,
    ),
  );
}

class ProductPriceDialog extends StatefulWidget {
  const ProductPriceDialog({
    super.key,
    required this.item,
    this.initialPrice,
    this.confirmLabel = 'Use Price',
  });

  final Item item;
  final double? initialPrice;
  final String confirmLabel;

  @override
  State<ProductPriceDialog> createState() => _ProductPriceDialogState();
}

class _ProductPriceDialogState extends State<ProductPriceDialog> {
  late final TextEditingController _price;
  String? _error;

  double get _min => widget.item.minPrice!;
  double get _max => widget.item.maxPrice!;

  @override
  void initState() {
    super.initState();
    var start = widget.initialPrice ?? widget.item.dftPrc;
    if (!start.isFinite) start = widget.item.dftPrc;
    if (start < _min) start = _min;
    if (start > _max) start = _max;
    _price = TextEditingController(text: _priceText(start));
  }

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  String _priceText(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toString();

  void _setPrice(double value) {
    _price.text = _priceText(value);
    setState(() => _error = null);
  }

  void _submit() {
    final raw = _price.text.trim().replaceAll(',', '.');
    final value = double.tryParse(raw);
    if (value == null || !value.isFinite) {
      setState(() => _error = 'Enter a valid unit price.');
      return;
    }
    if (value < _min || value > _max) {
      final currency = StoreScope.of(context).defaultCurrency;
      String money(num amount) => formatMoney(
            amount,
            currencySymbol: currency.symbol,
            decimalDigits: currency.decimalPrecision,
          );
      setState(() {
        _error = 'Enter a price between ${money(_min)} and ${money(_max)}.';
      });
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final currency = StoreScope.of(context).defaultCurrency;
    String money(num amount) => formatMoney(
          amount,
          currencySymbol: currency.symbol,
          decimalDigits: currency.decimalPrecision,
        );
    final defaultPrice = widget.item.dftPrc;
    final showDefault =
        defaultPrice >= _min && defaultPrice <= _max && defaultPrice != _min;
    return Dialog(
      key: const Key('product-price-dialog'),
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DialogHeader(
                icon: Icons.sell_outlined,
                title: 'Set Unit Price',
                subtitle: widget.item.itemNm,
                onClose: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Allowed price range',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${money(_min)} – ${money(_max)}',
                      key: const Key('product-price-range'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ActionChip(
                    key: const Key('price-chip-min'),
                    label: Text('Min ${money(_min)}'),
                    onPressed: () => _setPrice(_min),
                  ),
                  if (showDefault)
                    ActionChip(
                      key: const Key('price-chip-default'),
                      label: Text('Default ${money(defaultPrice)}'),
                      onPressed: () => _setPrice(defaultPrice),
                    ),
                  ActionChip(
                    key: const Key('price-chip-max'),
                    label: Text('Max ${money(_max)}'),
                    onPressed: () => _setPrice(_max),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LabeledField(
                label: 'Unit Price (${currency.code})',
                isRequired: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppInput(
                      key: const Key('product-price-input'),
                      controller: _price,
                      autofocus: true,
                      hint: '0',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.done,
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                      onSubmitted: (_) => _submit(),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _error!,
                          key: const Key('product-price-error'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.danger,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    key: const Key('product-price-confirm'),
                    onPressed: _submit,
                    child: Text(widget.confirmLabel),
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
