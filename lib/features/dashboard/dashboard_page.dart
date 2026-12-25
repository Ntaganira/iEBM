import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/app_store.dart';
import '../../data/store_scope.dart';
import '../../models/models.dart';
import '../../shared/widgets/ui.dart';
import '../sales/sale_status_badge.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _shortWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const _lowStockThreshold = 100.0;

String _fullDate(DateTime date) =>
    '${_weekdayNames[date.weekday - 1]}, ${date.day} ${_monthNames[date.month - 1]} ${date.year}';

String _greetingFor(int hour) {
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

String _headlineMoney(double value, {int decimalDigits = 2}) {
  if (value.abs() >= 1000000) {
    final scaled = value / 1000000;
    return '${scaled.toStringAsFixed(scaled.abs() >= 100 ? 0 : 2)}M';
  }
  return formatMoney(value, withCurrency: false, decimalDigits: decimalDigits);
}

String _currencyMoney(
  Currency currency,
  num value, {
  bool withCurrency = true,
}) =>
    formatMoney(
      value,
      withCurrency: withCurrency,
      currencySymbol: currency.symbol,
      decimalDigits: currency.decimalPrecision,
    );

String _compactChartValue(double value) {
  if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
  if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
  return value.round().toString();
}

String _qtyLabel(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toStringAsFixed(2);

Color _paymentColor(String code) => switch (code) {
      '01' => AppColors.success,
      '03' => AppColors.info,
      '04' => AppColors.gold,
      '05' => AppColors.purple,
      _ => AppColors.navy,
    };

DateTime? _latestSaleDate(List<Sale> sales) {
  DateTime? latest;
  for (final sale in sales) {
    final date = sale.salesDate;
    if (date != null && (latest == null || date.isAfter(latest))) {
      latest = date;
    }
  }
  return latest;
}

class _ProductSaleStat {
  const _ProductSaleStat({
    required this.name,
    required this.qty,
    required this.revenue,
  });

  final String name;
  final double qty;
  final double revenue;
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.onOpenSales,
    this.onOpenPos,
  });

  final VoidCallback onOpenSales;
  final VoidCallback? onOpenPos;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  String _taxType = 'All';
  String _preset = 'all';
  DateTime? _from;
  DateTime? _to;

  bool get _hasFilters =>
      _taxType != 'All' || _from != null || _to != null;

  void _applyPreset(String preset) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _preset = preset;
      switch (preset) {
        case 'today':
          _from = today;
          _to = today;
        case '7d':
          _from = today.subtract(const Duration(days: 6));
          _to = today;
        case '30d':
          _from = today.subtract(const Duration(days: 29));
          _to = today;
        default:
          _from = null;
          _to = null;
      }
    });
  }

  void _resetFilters() {
    setState(() {
      _taxType = 'All';
      _preset = 'all';
      _from = null;
      _to = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final currency = store.defaultCurrency;
    final digits = currency.decimalPrecision;
    final compact = MediaQuery.sizeOf(context).width < 700;
    final filtered = store.filterSales(
      from: _from,
      to: _to,
      taxType: _taxType,
    );
    final invoices =
        filtered.where((s) => !s.isCreditNote && !s.isCanceled).toList();
    final totalSales = invoices.fold<double>(0, (sum, s) => sum + s.totAmt);
    final taxableSales = invoices.fold<double>(
      0,
      (sum, s) => sum + s.totTaxblAmt,
    );
    final taxCollected = invoices.fold<double>(
      0,
      (sum, s) => sum + s.totTaxAmt,
    );
    final submitted = filtered.where((s) => s.sent).length;
    final pending = filtered.where((s) => !s.sent).length;
    final averageSale = invoices.isEmpty ? 0.0 : totalSales / invoices.length;

    final activeItems = store.items.where((item) => item.useYn).toList();
    final stockValue = activeItems.fold<double>(
      0,
      (sum, item) => sum + item.stock * item.dftPrc,
    );
    final lowStockCount = activeItems
        .where((item) => item.stock <= _lowStockThreshold)
        .length;
    final stockWatchItems = [...activeItems]
      ..sort((a, b) => a.stock.compareTo(b.stock));
    final topStockItems = stockWatchItems.take(4).toList();

    final recent = [...filtered]..sort((a, b) => b.invcNo.compareTo(a.invcNo));
    final recentTop = recent.take(5).toList();

    final anchorRaw = _to ?? _latestSaleDate(invoices) ?? DateTime.now();
    final anchor = DateTime(anchorRaw.year, anchorRaw.month, anchorRaw.day);
    final chartDates = List<DateTime>.generate(
      7,
      (index) => anchor.subtract(Duration(days: 6 - index)),
    );
    final chartTotals = List<double>.filled(7, 0);
    for (final sale in invoices) {
      final date = sale.salesDate;
      if (date == null) continue;
      final day = DateTime(date.year, date.month, date.day);
      final index = chartDates.indexWhere((candidate) => candidate == day);
      if (index >= 0) chartTotals[index] += sale.totAmt;
    }
    final chartDays = [
      for (var index = 0; index < chartDates.length; index++)
        (day: chartDates[index], total: chartTotals[index]),
    ];

    final paymentTotals = <String, double>{};
    for (final sale in invoices) {
      paymentTotals.update(
        sale.pmtTyCd,
        (value) => value + sale.totAmt,
        ifAbsent: () => sale.totAmt,
      );
    }
    final paymentEntries = paymentTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final paymentLabels = <String, String>{};
    for (final entry in paymentEntries) {
      final method = store.paymentMethodByCode(entry.key);
      var label = method?.name.trim() ?? '';
      if (label.isEmpty) {
        for (final sale in invoices) {
          if (sale.pmtTyCd == entry.key && sale.pmtTyNm.trim().isNotEmpty) {
            label = sale.pmtTyNm.trim();
            break;
          }
        }
      }
      paymentLabels[entry.key] =
          label.isEmpty ? paymentTypeLabel(entry.key) : label;
    }

    final productMap =
        <String, ({String name, double qty, double revenue})>{};
    for (final sale in invoices) {
      for (final line in sale.items) {
        final previous = productMap[line.itemCd];
        productMap[line.itemCd] = (
          name: line.itemNm,
          qty: (previous?.qty ?? 0) + line.qty,
          revenue: (previous?.revenue ?? 0) + line.totAmt,
        );
      }
    }
    final topProducts = productMap.values.toList()
      ..sort((a, b) => b.revenue.compareTo(a.revenue));
    final topProductStats = [
      for (final product in topProducts.take(4))
        _ProductSaleStat(
          name: product.name,
          qty: product.qty,
          revenue: product.revenue,
        ),
    ];

    final stats = [
      StatCard(
        title: 'Total Sales',
        currency: currency.code,
        value: _headlineMoney(totalSales, decimalDigits: digits),
        caption:
            '${formatNumber(invoices.length)} invoices · Avg ${_currencyMoney(currency, averageSale, withCurrency: false)}',
        icon: Icons.receipt_long_outlined,
        accent: AppColors.info,
        height: 150,
      ),
      StatCard(
        title: 'VAT Collected',
        currency: currency.code,
        value: _headlineMoney(taxCollected, decimalDigits: digits),
        caption:
            'Taxable base ${_currencyMoney(currency, taxableSales)}',
        icon: Icons.account_balance_outlined,
        accent: AppColors.gold,
        height: 150,
      ),
      StatCard(
        title: 'Pending VSDC',
        value: formatNumber(pending),
        caption:
            pending == 0 ? 'All receipts submitted' : 'Awaiting RRA submission',
        icon: Icons.cloud_upload_outlined,
        accent: pending == 0 ? AppColors.success : AppColors.warning,
        height: 150,
      ),
      StatCard(
        title: 'Stock Value',
        currency: currency.code,
        value: _headlineMoney(stockValue, decimalDigits: digits),
        caption:
            '${formatNumber(activeItems.length)} products · ${formatNumber(lowStockCount)} low stock',
        icon: Icons.inventory_2_outlined,
        accent: AppColors.success,
        height: 150,
      ),
    ];

    final chartSection = LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 940;
        final chart = _SalesChartCard(days: chartDays, currency: currency);
        final side = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PaymentMixCard(
              entries: paymentEntries,
              labels: paymentLabels,
              currency: currency,
            ),
            const SizedBox(height: 16),
            _VsdcStatusCard(submitted: submitted, pending: pending),
          ],
        );
        if (!wide) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              chart,
              const SizedBox(height: 16),
              side,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: chart),
            const SizedBox(width: 16),
            SizedBox(width: 320, child: side),
          ],
        );
      },
    );

    final activitySection = LayoutBuilder(
      builder: (context, constraints) {
        final recentCard = _RecentTransactionsCard(
          recent: recentTop,
          onViewAll: widget.onOpenSales,
          currency: currency,
        );
        final side = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopProductsCard(products: topProductStats, currency: currency),
            const SizedBox(height: 16),
            _StockWatchCard(store: store, items: topStockItems),
          ],
        );
        if (constraints.maxWidth < 940) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              recentCard,
              const SizedBox(height: 16),
              side,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: recentCard),
            const SizedBox(width: 16),
            SizedBox(width: 330, child: side),
          ],
        );
      },
    );

    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DashboardHero(
            store: store,
            onOpenSales: widget.onOpenSales,
            onOpenPos: widget.onOpenPos,
          ),
          const SizedBox(height: 16),
          _buildFilterCard(store),
          const SizedBox(height: 16),
          _KpiGrid(children: stats),
          const SizedBox(height: 16),
          chartSection,
          const SizedBox(height: 16),
          activitySection,
        ],
      ),
    );
  }

  Widget _buildFilterCard(AppStore store) {
    final taxTypes = <String>['All'];
    for (final category in store.activeTaxCategories) {
      if (!taxTypes.contains(category.taxCode)) taxTypes.add(category.taxCode);
    }
    if (_taxType != 'All' && !taxTypes.contains(_taxType)) {
      taxTypes.add(_taxType);
    }
    final presetChips = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _RangeChip(
          label: 'Today',
          selected: _preset == 'today',
          onTap: () => _applyPreset('today'),
        ),
        _RangeChip(
          label: '7 days',
          selected: _preset == '7d',
          onTap: () => _applyPreset('7d'),
        ),
        _RangeChip(
          label: '30 days',
          selected: _preset == '30d',
          onTap: () => _applyPreset('30d'),
        ),
        _RangeChip(
          label: 'All time',
          selected: _preset == 'all',
          onTap: () => _applyPreset('all'),
        ),
      ],
    );

    final taxField = LabeledField(
      label: 'Tax Type',
      child: AppDropdown<String>(
        value: _taxType,
        items: dropdownOptions([
          for (final type in taxTypes)
            (
              value: type,
              label: type == 'All'
                  ? 'All tax types'
                  : store.taxCategoryByCode(type) != null
                      ? store.taxCategoryLabel(type)
                      : taxTypeLabel(type),
            ),
        ]),
        onChanged: (value) => setState(() => _taxType = value ?? 'All'),
      ),
    );

    final fromField = LabeledField(
      label: 'From',
      child: AppDateField(
        value: _from,
        width: null,
        onChanged: (date) => setState(() {
          _from = date;
          _preset = 'custom';
        }),
      ),
    );

    final toField = LabeledField(
      label: 'To',
      child: AppDateField(
        value: _to,
        width: null,
        onChanged: (date) => setState(() {
          _to = date;
          _preset = 'custom';
        }),
      ),
    );

    final resetButton = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      onPressed: _hasFilters ? _resetFilters : null,
      icon: const Icon(Icons.restart_alt_rounded, size: 17),
      label: const Text('Reset'),
    );

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 880) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                presetChips,
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    SizedBox(width: 190, child: taxField),
                    SizedBox(width: 150, child: fromField),
                    SizedBox(width: 150, child: toField),
                    resetButton,
                  ],
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              presetChips,
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(flex: 2, child: taxField),
                    const SizedBox(width: 10),
                    Expanded(child: fromField),
                    const SizedBox(width: 10),
                    Expanded(child: toField),
                    const SizedBox(width: 10),
                    resetButton,
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DashboardHero extends StatelessWidget {
  const _DashboardHero({
    required this.store,
    required this.onOpenSales,
    required this.onOpenPos,
  });

  final AppStore store;
  final VoidCallback onOpenSales;
  final VoidCallback? onOpenPos;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final userName = store.currentUser?.userNm ?? 'there';
    final subtitle =
        '${store.settings.taxprNm} · ${store.settings.bhfNm} · TIN ${store.settings.tin}';

    final intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 7, color: AppColors.goldBright),
                  SizedBox(width: 6),
                  Text(
                    'LIVE OVERVIEW',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                _fullDate(now),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.68),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 11),
        Text(
          '${_greetingFor(now.hour)}, $userName',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha: 0.68),
          ),
        ),
      ],
    );

    final actions = Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.navy,
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ).copyWith(
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.disabled)) {
                return Colors.white.withValues(alpha: 0.55);
              }
              if (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.pressed)) {
                return const Color(0xFFF2F5FA);
              }
              return Colors.white;
            }),
          ),
          onPressed: onOpenPos,
          icon: const Icon(Icons.point_of_sale_rounded, size: 18),
          label: const Text('Open POS'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: Colors.white.withValues(alpha: 0.06),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.34)),
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ).copyWith(
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.pressed)) {
                return Colors.white.withValues(alpha: 0.14);
              }
              return Colors.white.withValues(alpha: 0.06);
            }),
          ),
          onPressed: onOpenSales,
          icon: const Icon(Icons.receipt_long_outlined, size: 18),
          label: const Text('Open Sales'),
        ),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.navy, AppColors.navySoft],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -46,
              top: -64,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),
            Positioned(
              right: 120,
              bottom: -86,
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.goldBright.withValues(alpha: 0.08),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 700) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        intro,
                        const SizedBox(height: 16),
                        actions,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: intro),
                      const SizedBox(width: 18),
                      actions,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RangeChip extends StatelessWidget {
  const _RangeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.navy : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: selected ? AppColors.navy : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 880
            ? 4
            : width >= 520
                ? 2
                : 1;
        const spacing = 14.0;
        final itemWidth = (width - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}

class _SalesChartCard extends StatelessWidget {
  const _SalesChartCard({required this.days, required this.currency});

  final List<({DateTime day, double total})> days;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final total = days.fold<double>(0, (sum, entry) => sum + entry.total);
    final maxTotal = days.fold<double>(
      0,
      (value, entry) => math.max(value, entry.total),
    );

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sales overview',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Daily invoiced value, last 7 days',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${currency.symbol} ${_headlineMoney(total, decimalDigits: currency.decimalPrecision)}'
                      .trim(),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.info,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 188,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var index = 0; index < 4; index++)
                        Container(
                          height: 1,
                          color: AppColors.border.withValues(alpha: 0.75),
                        ),
                    ],
                  ),
                ),
                Positioned.fill(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var index = 0; index < days.length; index++)
                        Expanded(
                          child: _ChartBar(
                            day: days[index].day,
                            total: days[index].total,
                            maxTotal: maxTotal,
                            highlight: index == days.length - 1,
                            currency: currency,
                          ),
                        ),
                    ],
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

class _ChartBar extends StatelessWidget {
  const _ChartBar({
    required this.day,
    required this.total,
    required this.maxTotal,
    required this.highlight,
    required this.currency,
  });

  final DateTime day;
  final double total;
  final double maxTotal;
  final bool highlight;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final hasValue = total > 0;
    final ratio = maxTotal <= 0 ? 0.0 : total / maxTotal;
    final barHeight = hasValue ? math.max(7.0, ratio * 112) : 4.0;
    final barColor = !hasValue
        ? AppColors.border
        : highlight
            ? AppColors.gold
            : AppColors.navy;

    return Tooltip(
      message:
          '${day.day} ${_monthNames[day.month - 1]}: ${_currencyMoney(currency, total)}',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 14,
              child: hasValue
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _compactChartValue(total),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.muted,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 4),
            Container(
              height: barHeight,
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(7),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _shortWeekdays[day.weekday - 1],
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                color: highlight ? AppColors.navy : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentMixCard extends StatelessWidget {
  const _PaymentMixCard({
    required this.entries,
    required this.labels,
    required this.currency,
  });

  final List<MapEntry<String, double>> entries;
  final Map<String, String> labels;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final total = entries.fold<double>(0, (sum, entry) => sum + entry.value);
    final visibleEntries = entries.take(4).toList();

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.payments_outlined,
                  size: 18,
                  color: AppColors.info,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payment mix',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        letterSpacing: -0.1,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Share of invoiced value',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (visibleEntries.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.pie_chart_outline_rounded,
                    size: 20,
                    color: AppColors.muted,
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'No payments in this view.',
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final entry in visibleEntries) ...[
              _PaymentRow(
                entry: entry,
                total: total,
                label: labels[entry.key] ?? paymentTypeLabel(entry.key),
                currency: currency,
              ),
              if (entry != visibleEntries.last) const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({
    required this.entry,
    required this.total,
    required this.label,
    required this.currency,
  });

  final MapEntry<String, double> entry;
  final double total;
  final String label;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final color = _paymentColor(entry.key);
    final ratio = total <= 0 ? 0.0 : (entry.value / total).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              _currencyMoney(currency, entry.value, withCurrency: false),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 34,
              child: Text(
                '${(ratio * 100).round()}%',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: AppColors.surfaceTint,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class _VsdcStatusCard extends StatelessWidget {
  const _VsdcStatusCard({required this.submitted, required this.pending});

  final int submitted;
  final int pending;

  @override
  Widget build(BuildContext context) {
    final total = submitted + pending;
    final ratio = total <= 0 ? 0.0 : submitted / total;
    final allSent = total > 0 && pending == 0;
    final accent = pending == 0 ? AppColors.success : AppColors.warning;
    final background = pending == 0 ? AppColors.successBg : AppColors.warningBg;

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  pending == 0
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_upload_outlined,
                  size: 18,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Submission status',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        letterSpacing: -0.1,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'RRA VSDC receipts',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PillBadge(
                label: allSent ? 'All sent' : '$pending pending',
                tone: pending == 0 ? PillTone.success : PillTone.warning,
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: AppColors.surfaceTint,
              valueColor: AlwaysStoppedAnimation(accent),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '$submitted submitted',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              const Spacer(),
              Text(
                '$total receipts',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TopProductsCard extends StatelessWidget {
  const _TopProductsCard({required this.products, required this.currency});

  final List<_ProductSaleStat> products;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final maxRevenue = products.fold<double>(
      0,
      (value, product) => math.max(value, product.revenue),
    );

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Top products',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        letterSpacing: -0.1,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Best sellers by invoiced value',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (products.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.trending_up_rounded,
                    size: 20,
                    color: AppColors.muted,
                  ),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'No product sales in this view.',
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
            )
          else
            for (var index = 0; index < products.length; index++) ...[
              _ProductRankRow(
                index: index,
                product: products[index],
                maxRevenue: maxRevenue,
                currency: currency,
              ),
              if (index < products.length - 1) const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _ProductRankRow extends StatelessWidget {
  const _ProductRankRow({
    required this.index,
    required this.product,
    required this.maxRevenue,
    required this.currency,
  });

  final int index;
  final _ProductSaleStat product;
  final double maxRevenue;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final ratio =
        maxRevenue <= 0 ? 0.0 : (product.revenue / maxRevenue).clamp(0.0, 1.0);
    final top = index == 0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: top ? const Color(0xFFFBF3E3) : AppColors.surfaceTint,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            '${index + 1}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: top ? AppColors.gold : AppColors.muted,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _currencyMoney(currency, product.revenue, withCurrency: false),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 5,
                        backgroundColor: AppColors.surfaceTint,
                        valueColor: AlwaysStoppedAnimation(
                          top ? AppColors.gold : AppColors.info,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_qtyLabel(product.qty)} sold',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StockWatchCard extends StatelessWidget {
  const _StockWatchCard({required this.store, required this.items});

  final AppStore store;
  final List<Item> items;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stock watch',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        letterSpacing: -0.1,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Lowest stock on hand',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No active products found.',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            )
          else
            for (var index = 0; index < items.length; index++) ...[
              _StockWatchRow(store: store, item: items[index]),
              if (index < items.length - 1)
                const Divider(height: 16, thickness: 1),
            ],
        ],
      ),
    );
  }
}

class _StockWatchRow extends StatelessWidget {
  const _StockWatchRow({required this.store, required this.item});

  final AppStore store;
  final Item item;

  @override
  Widget build(BuildContext context) {
    final allocations = store.allocationsFor(item.itemCd);
    final locationLabel = allocations.isEmpty
        ? 'No location assigned'
        : '${allocations.length} ${allocations.length == 1 ? 'location' : 'locations'}';
    final out = item.stock <= 0;
    final low = item.stock <= _lowStockThreshold;
    final tone = out
        ? PillTone.danger
        : low
            ? PillTone.warning
            : PillTone.success;
    final badge = out ? 'Out' : (low ? 'Low' : 'OK');

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.itemNm,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                locationLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${_qtyLabel(item.stock)} ${item.qtyUnitCd}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 3),
            PillBadge(label: badge, tone: tone, dense: true),
          ],
        ),
      ],
    );
  }
}

class _RecentTransactionsCard extends StatelessWidget {
  const _RecentTransactionsCard({
    required this.recent,
    required this.onViewAll,
    required this.currency,
  });

  final List<Sale> recent;
  final VoidCallback onViewAll;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Recent transactions',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                          letterSpacing: -0.2,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Latest invoices and receipts',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: onViewAll,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('View all'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (recent.isEmpty)
            const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No transactions found',
              message:
                  'Adjust the filters or open Sales Management to create an invoice.',
            )
          else
            AppTable(
              minWidth: 600,
              headingHeight: 42,
              rowHeight: 52,
              horizontalPadding: 18,
              columns: [
                const AppTableColumn('Invoice', flex: 1.0),
                const AppTableColumn('Customer', flex: 1.9),
                const AppTableColumn('Date', flex: 1.0),
                AppTableColumn(
                  'Total (${currency.code})',
                  flex: 1.2,
                  numeric: true,
                ),
                const AppTableColumn('Status', flex: 1.12),
                const AppTableColumn('RRA', flex: 0.82),
              ],
              rows: [
                for (final sale in recent)
                  AppTableRow(
                    onTap: onViewAll,
                    cells: [
                      appCell('#${sale.invcNo}', bold: true),
                      appCell(sale.custNm),
                      appCell(formatStamp(sale.salesDt)),
                      appCell(
                        formatMoney(
                          sale.totAmt,
                          withCurrency: false,
                          currencySymbol: sale.effectiveCurrencySymbol,
                          decimalDigits: sale.effectiveCurrencyPrecision,
                        ),
                        bold: true,
                      ),
                      SaleStatusBadge(sale: sale),
                      PillBadge(
                        label: sale.sent ? 'Sent' : 'Pending',
                        tone: sale.sent ? PillTone.success : PillTone.warning,
                        dense: true,
                      ),
                    ],
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
