/// Tax calculation rules ported from the WPF EBM 2.1 client
/// (`TransactionSalesModel.CalculateItem` / `TransactionSalesModel.CalculateTran`).
///
/// RRA EBM prices are VAT-inclusive. For a standard-rated (B) line the tax is
/// extracted from the gross amount: `tax = round(gross / 1.18 * 0.18, 2)`.
/// Buckets: A = exempt, B = standard 18%, C = zero-rated, D = special/other.
library;

class TaxLine {
  /// Gross amount before discount (`PRC * QTY`).
  final double splyAmt;

  /// Discount amount (`SPLY_AMT * DC_RT / 100`).
  final double dcAmt;

  /// VAT-inclusive amount after discount — EBM `TAXBL_AMT` semantics.
  final double taxblAmt;

  /// VAT portion of [taxblAmt].
  final double taxAmt;

  /// Total amount (`TOT_AMT`), equal to [taxblAmt] for exclusive-of-tax display.
  final double totAmt;

  /// Net-of-tax amount (`taxblAmt - taxAmt`).
  final double netAmt;

  const TaxLine({
    required this.splyAmt,
    required this.dcAmt,
    required this.taxblAmt,
    required this.taxAmt,
    required this.totAmt,
    required this.netAmt,
  });
}

class TaxBucketSummary {
  double taxable = 0;
  double tax = 0;
  int lines = 0;
}

class SaleTaxSummary {
  final Map<String, TaxBucketSummary> buckets;

  SaleTaxSummary(this.buckets);

  static const taxTypes = ['A', 'B', 'C', 'D'];

  double get totTaxblAmt =>
      buckets.values.fold(0, (sum, bucket) => sum + bucket.taxable);

  double get totTaxAmt =>
      buckets.values.fold(0, (sum, bucket) => sum + bucket.tax);

  double get totAmt => TaxEngine.round2(totTaxblAmt);

  double get totNetAmt => TaxEngine.round2(totTaxblAmt - totTaxAmt);

  String get rateLabel {
    final active = buckets.values.where((b) => b.lines > 0).toList();
    if (active.isEmpty) return '—';
    final hasStandard = (buckets['B']?.lines ?? 0) > 0;
    final hasOther = active.any((b) => !identical(b, buckets['B']));
    if (hasStandard && hasOther) return 'Mixed';
    if (hasStandard) return '18%';
    return '0%';
  }
}

abstract final class TaxEngine {
  static const double vatRate = 18;
  static const double tourismRate = 3;

  static double round2(num value) => (value * 100).round() / 100;

  static String normalizeTaxType(String? code) {
    final normalized = (code ?? 'B').trim().toUpperCase();
    return const ['A', 'B', 'C', 'D'].contains(normalized) ? normalized : 'B';
  }

  static TaxLine calculateLine({
    required double price,
    required double qty,
    double discountRate = 0,
    String taxType = 'B',
  }) {
    final splyAmt = round2(price * qty);
    final dcAmt = round2(splyAmt * discountRate / 100);
    final gross = round2(splyAmt - dcAmt);
    final type = normalizeTaxType(taxType);
    double taxAmt = 0;
    if (type == 'B') {
      taxAmt = round2((gross / (100 + vatRate)) * vatRate);
    }
    final netAmt = round2(gross - taxAmt);
    return TaxLine(
      splyAmt: splyAmt,
      dcAmt: dcAmt,
      taxblAmt: gross,
      taxAmt: taxAmt,
      totAmt: gross,
      netAmt: netAmt,
    );
  }

  static SaleTaxSummary summarize(
    Iterable<({String taxType, TaxLine line})> lines,
  ) {
    final buckets = {
      for (final type in SaleTaxSummary.taxTypes) type: TaxBucketSummary(),
    };
    for (final entry in lines) {
      final type = normalizeTaxType(entry.taxType);
      final bucket = buckets[type]!;
      bucket.taxable = round2(bucket.taxable + entry.line.taxblAmt);
      bucket.tax = round2(bucket.tax + entry.line.taxAmt);
      bucket.lines += 1;
    }
    return SaleTaxSummary(buckets);
  }
}
