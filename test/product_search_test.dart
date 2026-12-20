import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/data/demo_seed.dart';
import 'package:iebm/data/products/product_search.dart';
import 'package:iebm/models/models.dart';

void main() {
  final items = DemoSeed.items();

  test('ranks exact barcode and item code matches first', () {
    final oil = items.firstWhere((item) => item.itemCd == 'RW1010101000001');
    final enriched = Item(
      itemCd: oil.itemCd,
      itemNm: oil.itemNm,
      itemClsCd: oil.itemClsCd,
      pkgUnitCd: oil.pkgUnitCd,
      qtyUnitCd: oil.qtyUnitCd,
      taxTyCd: oil.taxTyCd,
      ttCatCd: oil.ttCatCd,
      bcd: '5901234123457',
      partNo: 'PN-10245',
      weight: '1 L',
      batchNo: 'LOT-24018',
      expiryDate: '12/2027',
      dftPrc: oil.dftPrc,
      rrp: oil.rrp,
      stock: oil.stock,
    );
    final catalog = [enriched, ...items.where((item) => item.itemCd != oil.itemCd)];

    final byBarcode = ProductSearchEngine.rank(catalog, '5901234123457');
    expect(byBarcode.first.item.itemCd, oil.itemCd);
    expect(byBarcode.first.matchedField, 'Barcode');

    final byPart = ProductSearchEngine.rank(catalog, 'PN-10245');
    expect(byPart.first.item.itemCd, oil.itemCd);
    expect(byPart.first.matchedField, 'Part number');

    final byBatch = ProductSearchEngine.rank(catalog, 'LOT-24018');
    expect(byBatch.first.item.itemCd, oil.itemCd);
  });

  test('matches multi-word product names and partial keywords', () {
    final results = ProductSearchEngine.rank(items, 'cooking oil');
    expect(results, isNotEmpty);
    expect(results.first.item.itemNm.toLowerCase(), contains('oil'));

    final partial = ProductSearchEngine.rank(items, 'drink water');
    expect(partial, isNotEmpty);
    expect(partial.first.item.itemNm.toLowerCase(), contains('water'));
  });

  test('returns no matches for unrelated queries', () {
    final results = ProductSearchEngine.rank(items, 'zzzz qqqq');
    expect(results, isEmpty);
  });

  test('finds products by alternate names and aliases', () {
    final water = items.firstWhere(
      (item) => item.itemCd == 'RW1010103000001',
    );
    final enriched = Item(
      itemCd: water.itemCd,
      itemNm: water.itemNm,
      itemClsCd: water.itemClsCd,
      dftPrc: water.dftPrc,
      aliases: const ['Amazi', 'Eau de table'],
    );
    final catalog = [
      enriched,
      ...items.where((item) => item.itemCd != water.itemCd),
    ];

    final exact = ProductSearchEngine.rank(catalog, 'Amazi');
    expect(exact.first.item.itemCd, water.itemCd);
    expect(exact.first.matchedField, 'Alias');

    final partial = ProductSearchEngine.rank(catalog, 'eau');
    expect(partial.first.item.itemCd, water.itemCd);
    expect(partial.first.matchedField, 'Alias');
  });
}
