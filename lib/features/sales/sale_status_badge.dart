import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../shared/widgets/ui.dart';

PillTone pillToneForSale(Sale sale) {
  if (sale.isCreditNote) return PillTone.purple;
  return switch (sale.salesSttsCd) {
    '02' => PillTone.success,
    '03' => PillTone.warning,
    '04' => PillTone.danger,
    '05' => PillTone.info,
    _ => PillTone.warning,
  };
}

/// Pill showing the EBM status of a sale, credit note or cancellation.
class SaleStatusBadge extends StatelessWidget {
  const SaleStatusBadge({super.key, required this.sale});

  final Sale sale;

  @override
  Widget build(BuildContext context) {
    return PillBadge(label: sale.statusLabel, tone: pillToneForSale(sale), dense: true);
  }
}
