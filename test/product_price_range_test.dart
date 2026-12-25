import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/core/theme/app_theme.dart';
import 'package:iebm/core/utils/tax_engine.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/data/products/product_repository_io.dart';
import 'package:iebm/data/store_scope.dart';
import 'package:iebm/data/vsdc/vsdc_client.dart';
import 'package:iebm/features/items/item_dialog.dart';
import 'package:iebm/features/pos/pos_page.dart';
import 'package:iebm/features/sales/sale_dialogs.dart';
import 'package:iebm/models/models.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('price range validation and JSON support fixed and ranged products', () {
    final legacy = Item.fromJson({
      'itemCd': 'LEGACY-1',
      'itemNm': 'Legacy Item',
      'itemClsCd': '5020230100',
      'dftPrc': 1200,
    });
    expect(legacy.minPrice, isNull);
    expect(legacy.maxPrice, isNull);
    expect(legacy.hasPriceRange, isFalse);
    expect(legacy.allowsPriceOverride, isFalse);
    expect(legacy.isPriceWithinRange(1200), isTrue);

    final oneSided = Item(
      itemCd: 'R-1',
      itemNm: 'One Sided',
      itemClsCd: '5020230100',
      dftPrc: 2500,
      minPrice: 2000,
    );
    expect(oneSided.priceRangeError, isNotNull);
    expect(oneSided.hasPriceRange, isFalse);

    final negative = Item(
      itemCd: 'R-2',
      itemNm: 'Negative',
      itemClsCd: '5020230100',
      dftPrc: 2500,
      minPrice: -1,
      maxPrice: 3000,
    );
    expect(negative.priceRangeError, isNotNull);
    expect(negative.hasPriceRange, isFalse);

    final inverted = Item(
      itemCd: 'R-3',
      itemNm: 'Inverted',
      itemClsCd: '5020230100',
      dftPrc: 2500,
      minPrice: 3000,
      maxPrice: 2000,
    );
    expect(inverted.priceRangeError, contains('Minimum'));
    expect(inverted.hasPriceRange, isFalse);

    final equalToBase = Item(
      itemCd: 'R-4',
      itemNm: 'Fixed At Base',
      itemClsCd: '5020230100',
      dftPrc: 2500,
      minPrice: 2500,
      maxPrice: 2500,
    );
    expect(equalToBase.priceRangeError, isNull);
    expect(equalToBase.hasPriceRange, isTrue);
    expect(equalToBase.allowsPriceOverride, isFalse);

    final equalOther = Item(
      itemCd: 'R-4B',
      itemNm: 'Fixed At Other Price',
      itemClsCd: '5020230100',
      dftPrc: 2500,
      minPrice: 2400,
      maxPrice: 2400,
    );
    expect(equalOther.priceRangeError, isNull);
    expect(equalOther.allowsPriceOverride, isTrue);

    final ranged = Item(
      itemCd: 'R-5',
      itemNm: 'Ranged Rice',
      itemClsCd: '5020230100',
      dftPrc: 2500,
      minPrice: 2000,
      maxPrice: 3000,
    );
    expect(ranged.priceRangeError, isNull);
    expect(ranged.hasPriceRange, isTrue);
    expect(ranged.allowsPriceOverride, isTrue);
    expect(ranged.isPriceWithinRange(2000), isTrue);
    expect(ranged.isPriceWithinRange(3000), isTrue);
    expect(ranged.isPriceWithinRange(1999.99), isFalse);
    expect(ranged.isPriceWithinRange(3000.01), isFalse);

    final roundTrip = Item.fromJson(ranged.toJson());
    expect(roundTrip.minPrice, 2000);
    expect(roundTrip.maxPrice, 3000);
    expect(ranged.toJson().containsKey('minPrice'), isTrue);
    expect(ranged.toJson().containsKey('maxPrice'), isTrue);
  });

  test('store validates and persists price ranges across bootstrap', () async {
    final store = await AppStore.bootstrap();
    expect(store.login('admin', '1234'), isNull);

    final invalid = Item(
      itemCd: store.nextItemCode(),
      itemNm: 'Broken Range',
      itemClsCd: '5020230100',
      dftPrc: 2500,
      minPrice: 3000,
      maxPrice: 2000,
      stock: 5,
    );
    expect(store.addItem(invalid), contains('Minimum'));
    expect(
      store.items.any((item) => item.itemNm == 'Broken Range'),
      isFalse,
    );

    final ranged = Item(
      itemCd: store.nextItemCode(),
      itemNm: 'Ranged Rice 5kg',
      itemClsCd: '5020230100',
      dftPrc: 2500,
      minPrice: 2000,
      maxPrice: 3000,
      stock: 10,
    );
    expect(store.addItem(ranged), isNull);
    await store.flush();

    final reopened = await AppStore.bootstrap();
    final saved = reopened.items.firstWhere(
      (item) => item.itemCd == ranged.itemCd,
    );
    expect(saved.dftPrc, 2500);
    expect(saved.minPrice, 2000);
    expect(saved.maxPrice, 3000);
    expect(saved.allowsPriceOverride, isTrue);

    final fixed = reopened.items.firstWhere(
      (item) => item.itemCd == 'RW1010101000001',
    );
    expect(fixed.minPrice, isNull);
    expect(fixed.maxPrice, isNull);
    expect(fixed.allowsPriceOverride, isFalse);
  });

  test('overridden unit price flows into VAT totals, credit notes and VSDC payload',
      () async {
    final store = await AppStore.bootstrap();
    expect(store.login('admin', '1234'), isNull);
    final ranged = Item(
      itemCd: store.nextItemCode(),
      itemNm: 'Ranged Rice 5kg',
      itemClsCd: '5020230100',
      bcd: '8990001112223',
      dftPrc: 2500,
      minPrice: 2000,
      maxPrice: 3000,
      stock: 10,
    );
    expect(store.addItem(ranged), isNull);
    final customer = store.customers.firstWhere((entry) => entry.custNo == '2');

    final draft = SaleDraft(item: ranged, qty: 2, unitPrice: 2800);
    expect(draft.price, 2800);
    final line = draft.line;
    expect(line.splyAmt, 5600);
    expect(line.taxblAmt, 5600);
    expect(line.taxAmt, 854.24);
    expect(line.totAmt, 5600);

    final sale = store.createSale(
      customer: customer,
      drafts: [draft],
      pmtTyCd: '01',
    );
    final item = sale.items.single;
    expect(item.itemCd, ranged.itemCd);
    expect(item.prc, 2800);
    expect(item.splyAmt, 5600);
    expect(item.taxblAmt, 5600);
    expect(item.taxAmt, 854.24);
    expect(item.totAmt, 5600);
    expect(sale.taxblAmtB, 5600);
    expect(sale.taxAmtB, 854.24);
    expect(sale.totTaxblAmt, 5600);
    expect(sale.totTaxAmt, 854.24);
    expect(sale.totAmt, 5600);

    final payload = buildVsdcSalePayload(sale: sale, settings: store.settings);
    final payloadItem = (payload['itemList'] as List).single as Map;
    expect((payloadItem['prc'] as num).toDouble(), 2800);
    expect((payloadItem['taxblAmt'] as num).toDouble(), 5600);
    expect((payloadItem['taxAmt'] as num).toDouble(), 854.24);
    expect((payloadItem['totAmt'] as num).toDouble(), 5600);
    expect((payload['taxblAmtB'] as num).toDouble(), 5600);
    expect((payload['taxAmtB'] as num).toDouble(), 854.24);
    expect((payload['totAmt'] as num).toDouble(), 5600);

    final credit = store.issueCreditNote(sale.invcNo)!;
    expect(credit.isCreditNote, isTrue);
    expect(credit.items.single.prc, 2800);
    expect(credit.items.single.taxAmt, 854.24);
    expect(credit.totAmt, 5600);

    final fixed = store.items.firstWhere(
      (entry) => entry.itemCd == 'RW1010101000001',
    );
    final fixedDraft = SaleDraft(item: fixed, qty: 1);
    expect(fixed.allowsPriceOverride, isFalse);
    expect(fixedDraft.price, fixed.dftPrc);
    expect(fixedDraft.line.taxAmt, TaxEngine.calculateLine(
      price: fixed.dftPrc,
      qty: 1,
      taxType: fixed.taxTyCd,
    ).taxAmt);
  });

  test('sqlite v5 migration preserves v4 products and stores price ranges',
      () async {
    final dir = await Directory.systemTemp.createTemp('iebm_price_db_');
    final dbPath = p.join(dir.path, 'iebm_products.db');
    final legacy = await ffi.databaseFactoryFfi.openDatabase(
      dbPath,
      options: ffi.OpenDatabaseOptions(version: 4),
    );
    await legacy.execute('''
      CREATE TABLE products (
        item_cd TEXT PRIMARY KEY COLLATE NOCASE,
        item_nm TEXT NOT NULL,
        item_cls_cd TEXT NOT NULL DEFAULT '',
        item_ty_cd TEXT NOT NULL DEFAULT '1',
        pkg_unit_cd TEXT NOT NULL DEFAULT 'NT',
        qty_unit_cd TEXT NOT NULL DEFAULT 'U',
        tax_ty_cd TEXT NOT NULL DEFAULT 'B',
        tt_cat_cd TEXT NOT NULL DEFAULT '',
        bcd TEXT NOT NULL DEFAULT '',
        part_no TEXT NOT NULL DEFAULT '',
        weight TEXT NOT NULL DEFAULT '',
        batch_no TEXT NOT NULL DEFAULT '',
        expiry_date TEXT NOT NULL DEFAULT '',
        aliases TEXT NOT NULL DEFAULT '[]',
        dft_prc REAL NOT NULL DEFAULT 0,
        rrp REAL NOT NULL DEFAULT 0,
        stock REAL NOT NULL DEFAULT 0,
        use_yn INTEGER NOT NULL DEFAULT 1,
        seq INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await legacy.execute('''
      CREATE TABLE product_tokens (
        item_cd TEXT NOT NULL COLLATE NOCASE,
        token TEXT NOT NULL,
        PRIMARY KEY (item_cd, token)
      )
    ''');
    await legacy.insert('products', {
      'item_cd': 'OLD-001',
      'item_nm': 'Legacy Fixed Item',
      'item_cls_cd': '5020230100',
      'bcd': '777666555',
      'dft_prc': 1000.0,
      'stock': 4.0,
      'use_yn': 1,
      'seq': 1,
    });
    await legacy.close();

    final repo = SqliteProductRepository(databasePath: dbPath);
    try {
      await repo.init();
      final loaded = await repo.loadAll();
      expect(loaded.length, 1);
      expect(loaded.single.minPrice, isNull);
      expect(loaded.single.maxPrice, isNull);

      final legacyRanged = Item(
        itemCd: 'OLD-001',
        itemNm: 'Legacy Fixed Item',
        itemClsCd: '5020230100',
        bcd: '777666555',
        dftPrc: 1000,
        minPrice: 900,
        maxPrice: 1200,
        stock: 4,
      );
      await repo.save(legacyRanged);
      final added = Item(
        itemCd: 'NEW-RANGE',
        itemNm: 'New Ranged Item',
        itemClsCd: '5020230100',
        dftPrc: 2500,
        minPrice: 2000,
        maxPrice: 3000,
        stock: 8,
      );
      await repo.save(added);
      final after = await repo.loadAll();
      final migrated = after.firstWhere((item) => item.itemCd == 'OLD-001');
      expect(migrated.dftPrc, 1000);
      expect(migrated.stock, 4);
      expect(migrated.minPrice, 900);
      expect(migrated.maxPrice, 1200);
      final inserted = after.firstWhere((item) => item.itemCd == 'NEW-RANGE');
      expect(inserted.minPrice, 2000);
      expect(inserted.maxPrice, 3000);
      await repo.close();

      final raw = await ffi.databaseFactoryFfi.openDatabase(dbPath);
      try {
        final version = await raw.rawQuery('PRAGMA user_version');
        expect(version.single.values.first, 6);
        final columns = await raw.rawQuery('PRAGMA table_info(products)');
        final names =
            columns.map((row) => row['name']?.toString() ?? '').toSet();
        expect(names, containsAll(['min_price', 'max_price']));
      } finally {
        await raw.close();
      }
    } finally {
      await repo.close();
      await ffi.databaseFactoryFfi.deleteDatabase(dbPath);
      await dir.delete(recursive: true);
    }
  });

  testWidgets('item dialog validates optional price range and saves it',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const ItemDialog(),
                  ),
                  child: const Text('Open Item Dialog'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Item Dialog'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'e.g. Drinking Water 1L',
      ),
      'Negotiated Rice 5kg',
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Use'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use'));
    await tester.pump();

    final priceField = find.byKey(const Key('item-default-price'));
    final minField = find.byKey(const Key('item-min-price'));
    final maxField = find.byKey(const Key('item-max-price'));
    await tester.ensureVisible(priceField);
    await tester.pumpAndSettle();
    await tester.enterText(priceField, '2500');
    await tester.ensureVisible(minField);
    await tester.pumpAndSettle();
    await tester.enterText(minField, '2000');
    await tester.tap(find.text('Create Item'));
    await tester.pump();
    expect(
      find.text('Enter both minimum and maximum prices, or leave both empty.'),
      findsWidgets,
    );
    expect(
      store.items.any((item) => item.itemNm == 'Negotiated Rice 5kg'),
      isFalse,
    );

    await tester.ensureVisible(maxField);
    await tester.pumpAndSettle();
    await tester.enterText(maxField, '2000');
    await tester.pump();
    await tester.ensureVisible(minField);
    await tester.pumpAndSettle();
    await tester.enterText(minField, '3000');
    await tester.pump();
    await tester.ensureVisible(find.text('Create Item'));
    await tester.tap(find.text('Create Item'));
    await tester.pump();
    expect(
      find.text('Minimum price cannot exceed maximum price.'),
      findsWidgets,
    );
    expect(
      store.items.any((item) => item.itemNm == 'Negotiated Rice 5kg'),
      isFalse,
    );

    await tester.ensureVisible(maxField);
    await tester.pumpAndSettle();
    await tester.enterText(maxField, '3000');
    await tester.pump();
    await tester.ensureVisible(minField);
    await tester.pumpAndSettle();
    await tester.enterText(minField, '2000');
    await tester.pump();
    await tester.ensureVisible(find.text('Create Item'));
    await tester.tap(find.text('Create Item'));
    await tester.pumpAndSettle();

    final created = store.items.firstWhere(
      (item) => item.itemNm == 'Negotiated Rice 5kg',
    );
    expect(created.dftPrc, 2500);
    expect(created.minPrice, 2000);
    expect(created.maxPrice, 3000);
    expect(store.findItemClassificationByCode(created.itemClsCd), isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('pos prompts for ranged prices, rejects out-of-range and bypasses fixed items',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);
    final ranged = Item(
      itemCd: store.nextItemCode(),
      itemNm: 'Negotiated Rice 5kg',
      itemClsCd: '5020230100',
      bcd: '8990001112223',
      dftPrc: 2500,
      minPrice: 2000,
      maxPrice: 3000,
      stock: 10,
    );
    expect(store.addItem(ranged), isNull);

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: PosPage(onScan: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Negotiated Rice 5kg'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-price-dialog')), findsOneWidget);
    expect(find.textContaining('RWF 2,000.00'), findsWidgets);
    expect(find.textContaining('RWF 3,000.00'), findsWidgets);
    expect(find.text('Items Cart (0 items)'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('product-price-input')),
      '3500',
    );
    await tester.tap(find.byKey(const Key('product-price-confirm')));
    await tester.pump();
    expect(find.byKey(const Key('product-price-error')), findsOneWidget);
    expect(find.textContaining('Enter a price between'), findsOneWidget);
    expect(find.byKey(const Key('product-price-dialog')), findsOneWidget);
    expect(find.text('Items Cart (0 items)'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('product-price-input')),
      '2000',
    );
    await tester.tap(find.byKey(const Key('product-price-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-price-dialog')), findsNothing);
    expect(find.text('Items Cart (1 item)'), findsOneWidget);
    expect(find.text('2,000.00'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('cart-edit-price-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-price-dialog')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('product-price-input')),
      '3000',
    );
    await tester.tap(find.byKey(const Key('product-price-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-price-dialog')), findsNothing);
    expect(find.text('3,000.00'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('cart-edit-price-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('product-price-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-price-dialog')), findsNothing);

    await tester.tap(find.text('Cooking Oil 1L'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-price-dialog')), findsNothing);
    expect(find.text('Items Cart (2 items)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('new sale dialog prompts for ranged unit price and updates line',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);
    final ranged = Item(
      itemCd: store.nextItemCode(),
      itemNm: 'Negotiated Rice 5kg',
      itemClsCd: '5020230100',
      bcd: '8990001112223',
      dftPrc: 2500,
      minPrice: 2000,
      maxPrice: 3000,
      stock: 10,
    );
    expect(store.addItem(ranged), isNull);

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const NewSaleDialog(),
                  ),
                  child: const Text('Open New Sale'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open New Sale'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) => widget is TextField && widget.decoration?.hintText == 'Qty',
      ),
      '2',
    );
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-price-dialog')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('product-price-input')),
      '2600',
    );
    await tester.tap(find.byKey(const Key('product-price-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-price-dialog')), findsNothing);
    expect(find.text('2,600.00'), findsOneWidget);
    expect(find.text('5,200.00'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sale-edit-price-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product-price-dialog')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('product-price-input')),
      '3000',
    );
    await tester.tap(find.byKey(const Key('product-price-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('3,000.00'), findsOneWidget);
    expect(find.text('6,000.00'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
