import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/services/label_parser.dart';

void main() {
  test('parses a typical printed product label', () {
    const raw = '''
SMART INVOICE LTD
Product Name: Fresh Whole Milk 1L
Item Code: RW1010102000001
Barcode: 5901234123457
Part No: PN-10245
Net Weight: 1 L
Batch No: LOT-24018
Exp: 12/2027
''';
    final parsed = LabelParser.parse(raw);

    expect(parsed.productName, 'Fresh Whole Milk 1L');
    expect(parsed.itemCode, 'RW1010102000001');
    expect(parsed.barcode, '5901234123457');
    expect(parsed.partNumber, 'PN-10245');
    expect(parsed.weight, '1 L');
    expect(parsed.batchNo, 'LOT-24018');
    expect(parsed.expiryDate, '12/2027');
    expect(
      parsed.searchQueries,
      containsAll(['5901234123457', 'RW1010102000001', 'PN-10245', 'Fresh Whole Milk 1L']),
    );
  });

  test('infers product name, barcode and weight without explicit name label', () {
    const raw = '''
Rwanda Tea Premium Black Tea
5901234123457
Net Content 500 g
Best before 05/2028
''';
    final parsed = LabelParser.parse(raw);

    expect(parsed.productName, 'Rwanda Tea Premium Black Tea');
    expect(parsed.barcode, '5901234123457');
    expect(parsed.weight, '500 g');
    expect(parsed.expiryDate, '05/2028');
  });

  test('normalizes weight units and ignores empty text', () {
    final kg = LabelParser.parse('Product: Sugar\nNet weight 2.5 kgs');
    expect(kg.weight, '2.5 kg');

    final ml = LabelParser.parse('DISINFECTANT\n500ml');
    expect(ml.weight, '500 mL');

    expect(LabelParser.parse('   \n  ').isEmpty, isTrue);
  });

  test('keeps structured OCR keywords for fallback searching', () {
    final parsed = LabelParser.parse('''
Product Name: Solar Charger Kit
Manufacturer: Kigali Green Energy
Model: SC-40W
SKU: 400220
''');
    expect(parsed.productName, 'Solar Charger Kit');
    expect(parsed.partNumber, '400220');
    expect(parsed.itemCode, isEmpty);
    expect(parsed.keywords, isNotEmpty);
  });

  test('extracts alternate names from slash names and alias labels', () {
    final parsed = LabelParser.parse('''
Product Name: Bottled Water / Eau
Also known as: Amazi, Drinking Water
Barcode: 5901234123457
''');
    expect(parsed.productName, 'Bottled Water');
    expect(parsed.alternateNames, containsAll(['Eau', 'Amazi', 'Drinking Water']));
    expect(parsed.alternateNames, isNot(contains('Bottled Water')));
    expect(parsed.barcode, '5901234123457');
    expect(parsed.searchQueries, contains('Amazi'));
  });
}
