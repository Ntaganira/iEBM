import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'invoice_paper_format.dart';

class InvoiceFormatSelector extends StatelessWidget {
  const InvoiceFormatSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.dense = false,
  });

  final InvoicePaperFormat value;
  final ValueChanged<InvoicePaperFormat>? onChanged;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final format in InvoicePaperFormat.values)
          _FormatChip(
            format: format,
            selected: format == value,
            enabled: onChanged != null,
            dense: dense,
            onTap: onChanged == null ? null : () => onChanged!(format),
          ),
      ],
    );
  }
}

class _FormatChip extends StatelessWidget {
  const _FormatChip({
    required this.format,
    required this.selected,
    required this.enabled,
    required this.dense,
    required this.onTap,
  });

  final InvoicePaperFormat format;
  final bool selected;
  final bool enabled;
  final bool dense;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected
        ? Colors.white
        : (enabled ? AppColors.text : AppColors.muted.withValues(alpha: 0.6));
    final borderColor = selected ? AppColors.navy : AppColors.border;
    final description = format.isThermal
        ? '${format.description} · thermal receipt'
        : '${format.description} · full page invoice';
    return Tooltip(
      message: description,
      child: Semantics(
        button: true,
        selected: selected,
        enabled: enabled,
        label: 'Invoice format ${format.label}',
        child: Material(
          color: selected ? AppColors.navy : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9),
            side: BorderSide(color: borderColor),
          ),
          child: InkWell(
            key: ValueKey('invoice-format-${format.name}'),
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(9),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: dense ? 9 : 11,
                vertical: dense ? 7 : 9,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    format.isThermal
                        ? Icons.receipt_long_outlined
                        : Icons.description_outlined,
                    size: dense ? 14 : 16,
                    color: foreground,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    format.label,
                    style: TextStyle(
                      fontSize: dense ? 11.5 : 12.5,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
