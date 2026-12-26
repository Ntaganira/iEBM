import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';

const Color _kTableHeader = Color(0xFFF5F7FA);
const Color _kTableHover = Color(0xFFF7FAFD);
const Color _kFieldLabel = Color(0xFF44546A);
const Color _kSoftText = Color(0xFF5B6B82);

/// Single-line text cell used inside [AppTable].
Widget appCell(String text, {bool bold = false, Color? color}) {
  return Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: 13,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: color ?? AppColors.text,
    ),
  );
}

enum PillTone { success, warning, danger, info, purple, neutral }

class PillBadge extends StatelessWidget {
  const PillBadge({
    super.key,
    required this.label,
    this.tone = PillTone.neutral,
    this.dense = false,
  });

  final String label;
  final PillTone tone;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      PillTone.success => (AppColors.successBg, AppColors.success),
      PillTone.warning => (AppColors.warningBg, AppColors.warning),
      PillTone.danger => (AppColors.dangerBg, AppColors.danger),
      PillTone.info => (AppColors.infoBg, AppColors.info),
      PillTone.purple => (AppColors.purpleBg, AppColors.purple),
      PillTone.neutral => (AppColors.surfaceTint, AppColors.muted),
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 9 : 10,
        vertical: dense ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: foreground,
          fontSize: dense ? 11.5 : 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.clip = false,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool clip;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080B295B),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      child: Padding(padding: padding, child: child),
    );
  }
}

const double kpiCardHeight = 96;

/// Mockup-style KPI card: normal-case grey title, bold navy figure and a
/// tinted icon tile in the top-right corner.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.title,
    required this.value,
    this.currency,
    this.caption,
    this.captionLeading,
    this.icon,
    this.accent = AppColors.navy,
    this.height = kpiCardHeight,
  });

  final String title;
  final String value;
  final String? currency;
  final String? caption;
  final Widget? captionLeading;
  final IconData? icon;
  final Color accent;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF42526B),
                      height: 1.25,
                    ),
                  ),
                ),
                if (icon != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 15, color: accent),
                  ),
                ],
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                if (currency != null) ...[
                  Text(
                    currency!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _kSoftText,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                      letterSpacing: -0.5,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
            if (caption != null)
              Row(
                children: [
                  if (captionLeading != null) ...[
                    captionLeading!,
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      caption!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Compact summary card used above the invoices table (Sales Management).
class KpiCard extends StatelessWidget {
  const KpiCard({super.key, required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kpiCardHeight,
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: _kSoftText,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
                letterSpacing: -0.5,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.isRequired = false,
    this.badge,
  });

  final String label;
  final Widget child;
  final bool isRequired;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _kFieldLabel,
                ),
              ),
            ),
            if (isRequired)
              const Text(
                ' *',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.danger,
                ),
              ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              badge!,
            ],
          ],
        ),
        const SizedBox(height: 7),
        child,
      ],
    );
  }
}

class AppInput extends StatelessWidget {
  const AppInput({
    super.key,
    this.controller,
    this.focusNode,
    this.hint,
    this.prefixIcon,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.readOnly = false,
    this.keyboardType,
    this.textInputAction,
    this.autofocus = false,
    this.obscureText = false,
    this.maxLines = 1,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;
  final IconData? prefixIcon;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool readOnly;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final bool obscureText;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      readOnly: readOnly,
      obscureText: obscureText,
      autofocus: autofocus,
      maxLines: obscureText ? 1 : maxLines,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: readOnly ? AppColors.muted : AppColors.text,
      ),
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: readOnly ? const Color(0xFFEEF2F8) : Colors.white,
        prefixIcon: prefixIcon == null
            ? null
            : Icon(prefixIcon, size: 18, color: AppColors.muted),
        suffixIcon: suffix,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      ),
    );
  }
}

class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      alignment: Alignment.center,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(12),
          elevation: 8,
          menuMaxHeight: 320,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.muted,
            size: 20,
          ),
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.text,
            fontWeight: FontWeight.w500,
          ),
          items: items,
          onChanged: onChanged,
          hint: hint == null
              ? null
              : Text(
                  hint!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.muted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
        ),
      ),
    );
  }
}

class AppFilterSelect<T> extends StatelessWidget {
  const AppFilterSelect({
    super.key,
    required this.allLabel,
    required this.isAll,
    required this.onAll,
    required this.value,
    required this.items,
    required this.onChanged,
    this.hint,
    this.dropdownKey,
    this.allKey,
  });

  final String allLabel;
  final bool isAll;
  final VoidCallback onAll;
  final T? value;
  final List<DropdownMenuItem<T?>> items;
  final ValueChanged<T?> onChanged;
  final String? hint;
  final Key? dropdownKey;
  final Key? allKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Material(
          key: allKey,
          color: isAll ? AppColors.navy : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
            side: BorderSide(
              color: isAll ? AppColors.navy : AppColors.border,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 11,
                vertical: 8,
              ),
              child: Text(
                allLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isAll ? Colors.white : AppColors.text,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: AppDropdown<T?>(
            key: dropdownKey,
            value: value,
            items: items,
            onChanged: onChanged,
            hint: hint,
          ),
        ),
      ],
    );
  }
}

List<DropdownMenuItem<T>> dropdownOptions<T>(
  Iterable<({T value, String label})> options,
) {
  return options
      .map(
        (option) => DropdownMenuItem<T>(
          value: option.value,
          child: Text(option.label, overflow: TextOverflow.ellipsis),
        ),
      )
      .toList();
}

class AppDateField extends StatelessWidget {
  const AppDateField({
    super.key,
    required this.value,
    required this.onChanged,
    this.placeholder = 'Select date',
    this.width = 160,
  });

  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final String placeholder;

  /// Fixed width; pass `null` inside an [Expanded] to fill the available space.
  final double? width;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 48,
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value == null ? placeholder : formatDate(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: value == null ? AppColors.muted : AppColors.text,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Column definition for [AppTable]. Columns share the available width by
/// [flex]; set [numeric] to right-align figures.
class AppTableColumn {
  const AppTableColumn(this.label, {this.flex = 1, this.numeric = false});

  final String label;
  final double flex;
  final bool numeric;
}

int _flexInt(double flex) {
  final scaled = (flex * 100).round();
  return scaled < 1 ? 1 : scaled;
}

/// Row definition for [AppTable].
class AppTableRow {
  const AppTableRow({
    required this.cells,
    this.onTap,
    this.selected = false,
  });

  final List<Widget> cells;
  final VoidCallback? onTap;
  final bool selected;
}

/// Full-width table matching the Smart Invoice mockup: tinted header strip,
/// hairline row dividers, hover highlight, selected row accent, flexible
/// columns that stretch to fill the card (or scroll horizontally below
/// [minWidth]), and built-in pagination.
class AppTable extends StatefulWidget {
  const AppTable({
    super.key,
    required this.columns,
    required this.rows,
    this.minWidth = 0,
    this.headingHeight = 46,
    this.rowHeight = 56,
    this.horizontalPadding = 20,
    this.pageSize = 10,
    this.paginated = true,
    this.paginationResetKey,
  });

  final List<AppTableColumn> columns;
  final List<AppTableRow> rows;
  final double minWidth;
  final double headingHeight;
  final double rowHeight;
  final double horizontalPadding;
  final int pageSize;
  final bool paginated;
  final Object? paginationResetKey;

  @override
  State<AppTable> createState() => _AppTableState();
}

class _AppTableState extends State<AppTable> {
  int _page = 0;

  @override
  void didUpdateWidget(covariant AppTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pageSize = widget.pageSize < 1 ? 1 : widget.pageSize;
    final pageCount = widget.rows.isEmpty
        ? 1
        : (widget.rows.length + pageSize - 1) ~/ pageSize;
    if (oldWidget.paginationResetKey != widget.paginationResetKey ||
        oldWidget.pageSize != widget.pageSize) {
      _page = 0;
    } else if (_page >= pageCount) {
      _page = pageCount - 1;
    }
  }

  Widget _buildHeader() {
    return Container(
      height: widget.headingHeight,
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
      decoration: const BoxDecoration(
        color: _kTableHeader,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < widget.columns.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(
              flex: _flexInt(widget.columns[i].flex),
              child: Align(
                alignment: widget.columns[i].numeric
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Text(
                  widget.columns[i].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: widget.columns[i].numeric
                      ? TextAlign.right
                      : TextAlign.left,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _kSoftText,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pageSize = widget.pageSize < 1 ? 1 : widget.pageSize;
    final pageCount = widget.rows.isEmpty
        ? 1
        : (widget.rows.length + pageSize - 1) ~/ pageSize;
    final currentPage = _page.clamp(0, pageCount - 1);
    final paged = widget.paginated && widget.rows.isNotEmpty;
    final start = paged ? currentPage * pageSize : 0;
    final visibleRows = paged
        ? widget.rows.skip(start).take(pageSize).toList()
        : widget.rows;

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : widget.minWidth;
        final width =
            available > widget.minWidth ? available : widget.minWidth;
        final table = SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              for (final row in visibleRows)
                _AppTableRowView(
                  columns: widget.columns,
                  row: row,
                  rowHeight: widget.rowHeight,
                  horizontalPadding: widget.horizontalPadding,
                ),
            ],
          ),
        );
        final Widget tableView;
        if (constraints.maxWidth.isFinite &&
            width > constraints.maxWidth + 0.5) {
          tableView = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: table,
          );
        } else {
          tableView = table;
        }
        if (!paged) return tableView;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            tableView,
            _AppTablePagination(
              page: currentPage,
              pageCount: pageCount,
              start: start,
              end: start + visibleRows.length,
              total: widget.rows.length,
              onPrevious: currentPage > 0
                  ? () => setState(() => _page = currentPage - 1)
                  : null,
              onNext: currentPage + 1 < pageCount
                  ? () => setState(() => _page = currentPage + 1)
                  : null,
            ),
          ],
        );
      },
    );
  }
}

class _AppTablePagination extends StatelessWidget {
  const _AppTablePagination({
    required this.page,
    required this.pageCount,
    required this.start,
    required this.end,
    required this.total,
    required this.onPrevious,
    required this.onNext,
  });

  final int page;
  final int pageCount;
  final int start;
  final int end;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Showing ${start + 1}-$end of $total',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Page ${page + 1} of $pageCount',
            maxLines: 1,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            key: const ValueKey('app-table-prev'),
            tooltip: 'Previous page',
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
            onPressed: onPrevious,
          ),
          IconButton(
            key: const ValueKey('app-table-next'),
            tooltip: 'Next page',
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _AppTableRowView extends StatefulWidget {
  const _AppTableRowView({
    required this.columns,
    required this.row,
    required this.rowHeight,
    required this.horizontalPadding,
  });

  final List<AppTableColumn> columns;
  final AppTableRow row;
  final double rowHeight;
  final double horizontalPadding;

  @override
  State<_AppTableRowView> createState() => _AppTableRowViewState();
}

class _AppTableRowViewState extends State<_AppTableRowView> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final background = row.selected
        ? AppColors.selectedRow
        : (_hovered && row.onTap != null
            ? _kTableHover
            : Colors.white);
    final leftPadding = row.selected
        ? widget.horizontalPadding - 3
        : widget.horizontalPadding;
    return MouseRegion(
      cursor: row.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: row.onTap,
        child: Container(
          height: widget.rowHeight,
          decoration: BoxDecoration(
            color: background,
            border: const Border(
              bottom: BorderSide(color: AppColors.border),
            ),
          ),
          child: Row(
            children: [
              if (row.selected)
                Container(width: 3, height: widget.rowHeight, color: AppColors.navy),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    leftPadding,
                    0,
                    widget.horizontalPadding,
                    0,
                  ),
                  child: Row(
                    children: [
                      for (var i = 0; i < widget.columns.length; i++) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Expanded(
                          flex: _flexInt(widget.columns[i].flex),
                          child: Align(
                            alignment: widget.columns[i].numeric
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: row.cells[i],
                          ),
                        ),
                      ],
                    ],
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

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
  });

  final IconData icon;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: AppColors.surfaceTint,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 26, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class InlineMessage extends StatelessWidget {
  const InlineMessage({super.key, required this.message, this.isError = true});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.danger : AppColors.info;
    final background = isError ? AppColors.dangerBg : AppColors.infoBg;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            size: 17,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

OverlayEntry? _activeAppSnack;

void _dismissActiveAppSnack() {
  final entry = _activeAppSnack;
  _activeAppSnack = null;
  if (entry != null && entry.mounted) entry.remove();
}

void showAppSnack(
  BuildContext context,
  String message, {
  bool isError = false,
  SnackBarAction? action,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    return;
  }
  _dismissActiveAppSnack();
  late final OverlayEntry entry;
  void dismiss() {
    if (identical(_activeAppSnack, entry)) _activeAppSnack = null;
    if (entry.mounted) entry.remove();
  }

  entry = OverlayEntry(
    builder: (_) => _AppSnackToast(
      message: message,
      isError: isError,
      action: action,
      onDismiss: dismiss,
    ),
  );
  _activeAppSnack = entry;
  overlay.insert(entry);
}

class _AppSnackToast extends StatefulWidget {
  const _AppSnackToast({
    required this.message,
    required this.isError,
    required this.action,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final SnackBarAction? action;
  final VoidCallback onDismiss;

  @override
  State<_AppSnackToast> createState() => _AppSnackToastState();
}

class _AppSnackToastState extends State<_AppSnackToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _timer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..forward();
    _timer = Timer(const Duration(seconds: 4), _dismiss);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    if (!mounted) return;
    await _controller.reverse();
    if (mounted) widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxWidth = media.size.width < 420 ? media.size.width - 32 : 380.0;
    final action = widget.action;
    final toast = Material(
      key: const ValueKey('app-snack-toast'),
      color: widget.isError ? AppColors.danger : AppColors.navy,
      elevation: 12,
      shadowColor: const Color(0x400B295B),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 18,
              color: Colors.white,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                widget.message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  action.onPressed();
                  unawaited(_dismiss());
                },
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: Text(action.label),
              ),
            ],
            IconButton(
              tooltip: 'Dismiss',
              onPressed: _dismiss,
              icon: const Icon(
                Icons.close_rounded,
                size: 17,
                color: Colors.white70,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
          ],
        ),
      ),
    );

    return Positioned(
      top: media.padding.top + 16,
      right: 16,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Semantics(
          liveRegion: true,
          container: true,
          child: FadeTransition(
            opacity: _controller,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.12, 0),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
              ),
              child: toast,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> copyText(
  BuildContext context,
  String text,
  String successMessage,
) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showAppSnack(context, successMessage);
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        title,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(
          message,
          style: const TextStyle(fontSize: 13.5, color: AppColors.muted, height: 1.45),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Standard dialog title row: tinted icon tile, title, optional subtitle and
/// a close button.
class DialogHeader extends StatelessWidget {
  const DialogHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.onClose,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.navy.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: AppColors.navy),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    subtitle!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          onPressed: onClose,
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.muted),
        ),
      ],
    );
  }
}

/// Labelled value block used in detail panels and dialogs.
class InfoTile extends StatelessWidget {
  const InfoTile({
    super.key,
    required this.label,
    required this.value,
    this.width,
  });

  final String label;
  final String value;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: _kSoftText,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value.isEmpty ? '—' : value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.navy,
          ),
        ),
      ],
    );
    if (width == null) return content;
    return SizedBox(width: width, child: content);
  }
}

/// Tinted strip of totals (taxable, VAT, total…).
class SummaryStrip extends StatelessWidget {
  const SummaryStrip({super.key, required this.items});

  final List<({String label, String value, bool emphasize})> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Wrap(
        spacing: 36,
        runSpacing: 10,
        children: [
          for (final item in items)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: _kSoftText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.value,
                  style: TextStyle(
                    fontSize: item.emphasize ? 16.5 : 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Responsive grid for [StatCard]s: up to [maxColumns] per row depending on
/// the available width.
class StatsGrid extends StatelessWidget {
  const StatsGrid({
    super.key,
    required this.children,
    this.spacing = 16,
    this.maxColumns = 6,
  });

  final List<Widget> children;
  final double spacing;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final natural = width >= 1180
            ? 6
            : width >= 860
                ? 3
                : width >= 560
                    ? 2
                    : 1;
        final columns = natural > maxColumns ? maxColumns : natural;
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

/// Lays form fields out side by side on wide layouts and stacks them on
/// narrow ones, so dialogs and settings forms stay usable on phones.
class FormRow extends StatelessWidget {
  const FormRow({
    super.key,
    required this.children,
    this.flex = const [],
    this.spacing = 12,
    this.breakpoint = 520,
  });

  final List<Widget> children;
  final List<int> flex;
  final double spacing;
  final double breakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: spacing),
                children[i],
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(width: spacing),
              Expanded(
                flex: i < flex.length ? flex[i] : 1,
                child: children[i],
              ),
            ],
          ],
        );
      },
    );
  }
}
