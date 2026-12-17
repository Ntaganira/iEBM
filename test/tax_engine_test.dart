import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/core/utils/tax_engine.dart';

void main() {
  group('TaxEngine.calculateLine', () {
    test('extracts 18% VAT from a VAT-inclusive price', () {
      final line = TaxEngine.calculateLine(price: 1000, qty: 1, taxType: 'B');
      expect(line.splyAmt, 1000);
      expect(line.dcAmt, 0);
      expect(line.taxblAmt, 1000);
      expect(line.taxAmt, 152.54);
      expect(line.netAmt, 847.46);
      expect(line.totAmt, 1000);
    });

    test('applies the discount before extracting VAT', () {
      final line = TaxEngine.calculateLine(
        price: 1000,
        qty: 2,
        discountRate: 10,
        taxType: 'B',
      );
      expect(line.splyAmt, 2000);
      expect(line.dcAmt, 200);
      expect(line.taxblAmt, 1800);
      expect(line.taxAmt, 274.58);
      expect(line.netAmt, 1525.42);
    });

    test('exempt and zero-rated lines carry no VAT', () {
      for (final type in ['A', 'C']) {
        final line = TaxEngine.calculateLine(price: 1500, qty: 3, taxType: type);
        expect(line.taxAmt, 0, reason: 'tax type $type');
        expect(line.taxblAmt, 4500, reason: 'tax type $type');
        expect(line.netAmt, 4500, reason: 'tax type $type');
      }
    });

    test('normalizes unknown tax type codes to standard rate B', () {
      expect(TaxEngine.normalizeTaxType('b'), 'B');
      expect(TaxEngine.normalizeTaxType(' a '), 'A');
      expect(TaxEngine.normalizeTaxType('Z'), 'B');
      expect(TaxEngine.normalizeTaxType(null), 'B');
    });
  });

  group('TaxEngine.summarize', () {
    test('aggregates buckets A/B/C/D and totals', () {
      final summary = TaxEngine.summarize([
        (taxType: 'B', line: TaxEngine.calculateLine(price: 3200, qty: 2)),
        (taxType: 'B', line: TaxEngine.calculateLine(price: 800, qty: 3)),
        (taxType: 'A', line: TaxEngine.calculateLine(price: 1500, qty: 1, taxType: 'A')),
        (taxType: 'C', line: TaxEngine.calculateLine(price: 1000, qty: 2, taxType: 'C')),
      ]);
      expect(summary.buckets['B']!.taxable, 8800);
      expect(summary.buckets['B']!.tax, 1342.37);
      expect(summary.buckets['B']!.lines, 2);
      expect(summary.buckets['A']!.taxable, 1500);
      expect(summary.buckets['A']!.tax, 0);
      expect(summary.buckets['C']!.taxable, 2000);
      expect(summary.buckets['D']!.taxable, 0);
      expect(summary.totTaxblAmt, 12300);
      expect(summary.totTaxAmt, 1342.37);
      expect(summary.totAmt, 12300);
      expect(summary.totNetAmt, 10957.63);
      expect(summary.rateLabel, 'Mixed');
    });

    test('reports the effective rate label', () {
      final standard = TaxEngine.summarize([
        (taxType: 'B', line: TaxEngine.calculateLine(price: 1180, qty: 1)),
      ]);
      expect(standard.rateLabel, '18%');

      final exempt = TaxEngine.summarize([
        (taxType: 'A', line: TaxEngine.calculateLine(price: 500, qty: 1, taxType: 'A')),
      ]);
      expect(exempt.rateLabel, '0%');

      final empty = TaxEngine.summarize(const []);
      expect(empty.rateLabel, '—');
    });
  });
}
