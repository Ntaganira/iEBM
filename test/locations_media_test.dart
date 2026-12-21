import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/data/demo_seed.dart';
import 'package:iebm/data/products/product_repository_io.dart';
import 'package:iebm/models/models.dart';
import 'package:iebm/services/image_optimizer.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

Future<Uint8List> _pngBytes({int width = 16, int height = 12}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF2563EB),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

ProductImage _image(String id, Uint8List bytes, {bool primary = false}) =>
    ProductImage(
      id: id,
      itemCd: 'RW1010106000001',
      fileName: '$id.png',
      mimeType: 'image/png',
      thumbnailBytes: bytes,
      imageBytes: bytes,
      width: 16,
      height: 12,
      isPrimary: primary,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('seeds the demo location tree with inherited colors', () async {
    final store = await AppStore.bootstrap();

    expect(store.storageLocations.length, 9);
    expect(
      store.locationPathLabel(DemoSeed.row1Id),
      'Main Store > Kalisimbi > Block A > Rack 3 > Row 1',
    );
    expect(
      store.locationPath(DemoSeed.row1Id).map((entry) => entry.levelType),
      [
        StorageLevel.store,
        StorageLevel.zone,
        StorageLevel.block,
        StorageLevel.rack,
        StorageLevel.bin,
      ],
    );
    expect(store.effectiveColorHex(DemoSeed.row1Id), '#1E9E6A');
    expect(store.effectiveColorName(DemoSeed.row1Id), 'Emerald');
    expect(store.effectiveColorHex(DemoSeed.coldRoomAId), '#2563EB');
    expect(store.effectiveColorName(DemoSeed.coldRoomAId), 'Blue');
    expect(
      store.effectiveColorHex(DemoSeed.mainStoreId),
      AppStore.defaultLocationColorHex,
    );
    expect(
      store.effectiveColorName(DemoSeed.mainStoreId),
      AppStore.defaultLocationColorName,
    );
    expect(
      store.availableLocationColors().map((entry) => entry.hex),
      containsAll(['#1E9E6A', '#6B46C1', '#2563EB', '#0B295B']),
    );
  });

  test('validates hierarchy, duplicate siblings, colors and deletion', () async {
    final store = await AppStore.bootstrap();
    expect(store.storageLocations, isNotEmpty);

    expect(
      store.addLocation(
        const StorageLocation(
          id: 'bad-root',
          name: 'Bad Root',
          levelType: StorageLevel.zone,
        ),
      ),
      'Top-level locations must use the Store / Branch level.',
    );
    expect(
      store.addLocation(
        const StorageLocation(
          id: 'missing-parent',
          parentId: 'does-not-exist',
          name: 'Orphan',
          levelType: StorageLevel.zone,
        ),
      ),
      'Parent location was not found.',
    );
    expect(
      store.addLocation(
        const StorageLocation(
          id: 'bad-level',
          parentId: DemoSeed.kalisimbiId,
          name: 'Nested Zone',
          levelType: StorageLevel.zone,
        ),
      ),
      'Choose a level below Room / Zone.',
    );
    expect(
      store.addLocation(
        const StorageLocation(
          id: 'duplicate-sibling',
          parentId: DemoSeed.kalisimbiId,
          name: '  block a ',
          levelType: StorageLevel.block,
        ),
      ),
      'A sibling location with this name already exists.',
    );
    expect(
      store.addLocation(
        const StorageLocation(
          id: 'bad-color',
          parentId: DemoSeed.kalisimbiId,
          name: 'Bad Color',
          levelType: StorageLevel.block,
          colorHex: '#12345',
        ),
      ),
      'Enter a valid color hex code such as #1E9E6A.',
    );

    expect(
      store.addLocation(
        const StorageLocation(
          id: 'test-bin',
          parentId: DemoSeed.kalisimbiId,
          name: 'Direct Bin',
          levelType: StorageLevel.bin,
        ),
      ),
      isNull,
    );
    expect(store.effectiveColorHex('test-bin'), '#1E9E6A');

    expect(
      store.addLocation(
        const StorageLocation(
          id: 'test-amber',
          parentId: DemoSeed.kalisimbiId,
          name: 'Amber Shelf',
          levelType: StorageLevel.rack,
          colorHex: '#d97706',
          colorName: 'Amber',
        ),
      ),
      isNull,
    );
    expect(store.locationById('test-amber')?.colorHex, '#D97706');
    expect(
      store.addLocation(
        const StorageLocation(
          id: 'test-red-child',
          parentId: 'test-amber',
          name: 'Red Row',
          levelType: StorageLevel.bin,
          colorHex: '#DC2626',
          colorName: 'Red',
        ),
      ),
      isNull,
    );
    expect(store.effectiveColorHex('test-red-child'), '#DC2626');
    expect(store.effectiveColorName('test-red-child'), 'Red');

    final amber = store.locationById('test-amber')!;
    expect(
      store.updateLocation('test-amber', amber.copyWith(colorHex: '', colorName: '')),
      isNull,
    );
    expect(store.effectiveColorHex('test-amber'), '#1E9E6A');
    expect(store.effectiveColorHex('test-red-child'), '#DC2626');

    final kalisimbi = store.locationById(DemoSeed.kalisimbiId)!;
    expect(
      store.updateLocation(
        DemoSeed.kalisimbiId,
        kalisimbi.copyWith(parentId: DemoSeed.row1Id),
      ),
      'A location cannot be placed inside one of its children.',
    );
    expect(store.locationById(DemoSeed.kalisimbiId)?.parentId, DemoSeed.mainStoreId);

    expect(
      store.deleteLocation(DemoSeed.kalisimbiId),
      contains('Remove child locations'),
    );
    expect(
      store.deleteLocation(DemoSeed.row1Id),
      contains('assigned to stocked products'),
    );
    expect(store.deleteLocation('test-red-child'), isNull);
    expect(store.locationById('test-red-child'), isNull);
  });

  test('rejects self-parenting and descendant cycles', () async {
    final store = await AppStore.bootstrap();
    final original = store.locationById(DemoSeed.kalisimbiId)!;
    expect(
      store.updateLocation(
        DemoSeed.kalisimbiId,
        original.copyWith(parentId: DemoSeed.row1Id),
      ),
      'A location cannot be placed inside one of its children.',
    );
    expect(
      store.updateLocation(
        DemoSeed.kalisimbiId,
        original.copyWith(parentId: DemoSeed.kalisimbiId),
      ),
      'A location cannot be placed inside itself.',
    );
    expect(store.locationById(DemoSeed.kalisimbiId)?.parentId, DemoSeed.mainStoreId);
  });

  test('saves product photos and allocations, raises stock and filters search',
      () async {
    final store = await AppStore.bootstrap();
    const code = 'TEST-LOC-001';
    final item = Item(
      itemCd: code,
      itemNm: 'Test Location Water',
      itemClsCd: '5020230100',
      dftPrc: 500,
      stock: 5,
    );
    expect(store.addItem(item), isNull);

    final bytes = await _pngBytes();
    final images = [
      _image('img-a', bytes),
      _image('img-b', bytes, primary: true),
    ];
    expect(
      store.saveProductDetails(
        code,
        images: images,
        allocations: const [
          ProductLocation(
            itemCd: code,
            locationId: DemoSeed.blockAId,
            quantity: 4,
          ),
          ProductLocation(
            itemCd: code,
            locationId: DemoSeed.coldRoomAId,
            quantity: 4,
          ),
        ],
      ),
      isNull,
    );

    final savedItem = store.items.firstWhere((entry) => entry.itemCd == code);
    expect(savedItem.stock, 8);
    expect(store.allocatedQuantity(code), 8);
    expect(
      store.allocationsFor(code).map((entry) => entry.location.id),
      [DemoSeed.coldRoomAId, DemoSeed.blockAId],
    );
    expect(store.imagesFor(code).length, 2);
    expect(store.imagesFor(code)[0].isPrimary, isFalse);
    expect(store.imagesFor(code)[1].isPrimary, isTrue);
    expect(store.primaryImageFor(code)?.id, 'img-b');

    expect(
      store.saveProductDetails(
        code,
        images: [images[0].copyWith(isPrimary: false), images[1].copyWith(isPrimary: false)],
      ),
      isNull,
    );
    expect(store.primaryImageFor(code)?.id, 'img-a');

    expect(
      store.saveProductDetails(
        code,
        allocations: const [
          ProductLocation(
            itemCd: code,
            locationId: 'missing-location',
            quantity: 1,
          ),
        ],
      ),
      'Select a valid storage location.',
    );
    expect(store.allocationsFor(code).length, 2);

    expect(store.itemMatchesLocationFilter(code, DemoSeed.mainStoreId), isTrue);
    expect(store.itemMatchesLocationFilter(code, DemoSeed.blockAId), isTrue);
    expect(store.itemMatchesLocationFilter(code, DemoSeed.coldRoomAId), isTrue);
    expect(store.itemMatchesLocationFilter(code, DemoSeed.muhaburaId), isFalse);
    expect(store.itemMatchesColorFilter(code, '#1E9E6A'), isTrue);
    expect(store.itemMatchesColorFilter(code, '#2563EB'), isTrue);
    expect(store.itemMatchesColorFilter(code, '#6B46C1'), isFalse);
    expect(store.itemMatchesLocationText(code, 'Kalisimbi'), isTrue);
    expect(store.itemMatchesLocationText(code, 'Cold Room A'), isTrue);
    expect(store.itemMatchesLocationText(code, 'Muhabura'), isFalse);

    final pureLocation = await store.searchProducts('Cold Room A');
    final match = pureLocation.firstWhere((entry) => entry.item.itemCd == code);
    expect(match.matchedField, 'Location');
    expect(match.score, 980);

    final exactPath = await store.searchProducts('Main Store Cold Room A');
    final exactMatch = exactPath.firstWhere((entry) => entry.item.itemCd == code);
    expect(exactMatch.score, 1000);
    expect(exactMatch.matchedField, 'Location');

    final colorFiltered = await store.searchProducts(
      'Cold Room A',
      colorHex: '#6B46C1',
    );
    expect(colorFiltered.any((entry) => entry.item.itemCd == code), isFalse);
    final combined = await store.searchProducts(
      'Cold Room A',
      locationId: DemoSeed.muhaburaId,
      colorHex: '#2563EB',
    );
    expect(combined.any((entry) => entry.item.itemCd == code), isFalse);

    expect(
      store.saveProductDetails(
        code,
        allocations: const [
          ProductLocation(
            itemCd: code,
            locationId: DemoSeed.blockAId,
            quantity: -1,
          ),
        ],
      ),
      'Location quantities cannot be negative.',
    );
    expect(
      store.saveProductDetails(
        code,
        allocations: const [
          ProductLocation(
            itemCd: code,
            locationId: DemoSeed.blockAId,
            quantity: 0,
          ),
        ],
      ),
      isNull,
    );
    expect(store.allocationsFor(code), isEmpty);
    expect(store.allocatedQuantity(code), 0);
  });

  test('image optimizer validates, rotates and resizes product images', () async {
    final bytes = await _pngBytes(width: 40, height: 20);
    expect(ImageOptimizer.validate('photo.png', bytes), isNull);
    expect(
      ImageOptimizer.validate('photo.gif', bytes),
      'Only JPG, PNG or WebP images are supported.',
    );
    expect(ImageOptimizer.validate('photo.png', Uint8List(0)), isNotEmpty);
    expect(
      ImageOptimizer.validate(
        'photo.png',
        Uint8List(ImageOptimizer.maxSourceBytes + 1),
      ),
      contains('5 MB'),
    );
    expect(ImageOptimizer.mimeTypeFor('photo.JPG'), 'image/jpeg');
    expect(ImageOptimizer.mimeTypeFor('photo.webp'), 'image/webp');

    final optimized = await ImageOptimizer.process(bytes, fileName: 'photo.png');
    expect(optimized.mimeType, 'image/png');
    expect(optimized.width, 40);
    expect(optimized.height, 20);
    expect(optimized.imageBytes.isNotEmpty, isTrue);
    expect(optimized.thumbnailBytes.isNotEmpty, isTrue);

    final rotated = await ImageOptimizer.process(
      bytes,
      fileName: 'photo.png',
      quarterTurns: 1,
    );
    expect(rotated.width, 20);
    expect(rotated.height, 40);

    await expectLater(
      ImageOptimizer.process(Uint8List.fromList([1, 2, 3]), fileName: 'bad.png'),
      throwsA(isA<ImageOptimizerException>()),
    );
  });

  test('sqlite v4 upgrades v3 data and preserves child rows across renames',
      () async {
    final dir = await Directory.systemTemp.createTemp('iebm_sqlite_test_');
    final dbPath = p.join(dir.path, 'iebm_products.db');
    final legacy = await ffi.databaseFactoryFfi.openDatabase(
      dbPath,
      options: ffi.OpenDatabaseOptions(version: 3),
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
      'item_nm': 'Legacy Cooking Oil',
      'item_cls_cd': '5020230100',
      'bcd': '111222333',
      'dft_prc': 1000.0,
      'stock': 5.0,
      'use_yn': 1,
      'seq': 1,
    });
    await legacy.close();

    final repo = SqliteProductRepository(databasePath: dbPath);
    try {
      await repo.init();
      final loaded = await repo.loadAll();
      expect(loaded.length, 1);
      expect(loaded.single.itemCd, 'OLD-001');
      expect(loaded.single.partNo, '');
      expect(loaded.single.aliases, isEmpty);

      final root = StorageLocation(
        id: 'test-root',
        name: 'Test Root',
        levelType: StorageLevel.store,
      );
      final zone = StorageLocation(
        id: 'test-zone',
        parentId: root.id,
        name: 'Test Zone',
        levelType: StorageLevel.zone,
        colorHex: '#1E9E6A',
      );
      await repo.saveLocation(root);
      await repo.saveLocation(zone);
      final bytes = await _pngBytes();
      await repo.saveImages('OLD-001', [_image('legacy-image', bytes, primary: true)]);
      await repo.saveProductLocations(
        'OLD-001',
        const [
          ProductLocation(
            itemCd: 'OLD-001',
            locationId: 'test-zone',
            quantity: 2,
          ),
        ],
      );

      final renamed = Item(
        itemCd: 'NEW-001',
        itemNm: 'Renamed Cooking Oil',
        itemClsCd: '5020230100',
        bcd: '111222333',
        dftPrc: 1000,
        stock: 5,
      );
      await repo.save(renamed, previousItemCd: 'OLD-001');

      final after = await repo.loadAll();
      expect(after.length, 1);
      expect(after.single.itemCd, 'NEW-001');
      expect(after.single.itemNm, 'Renamed Cooking Oil');

      final images = await repo.loadImages();
      expect(images.length, 1);
      expect(images.single.itemCd, 'NEW-001');

      final allocations = await repo.loadProductLocations();
      expect(allocations.length, 1);
      expect(allocations.single.itemCd, 'NEW-001');
      expect(allocations.single.locationId, 'test-zone');

      expect((await repo.loadLocations()).length, 2);
      final matches = await repo.search('Renamed Cooking Oil');
      expect(matches.map((entry) => entry.item.itemCd), contains('NEW-001'));
      final stale = await repo.search('Legacy');
      expect(stale.any((entry) => entry.item.itemCd == 'NEW-001'), isFalse);
    } finally {
      await repo.close();
      await ffi.databaseFactoryFfi.deleteDatabase(dbPath);
      await dir.delete(recursive: true);
    }
  });
}
