import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import '../../models/models.dart';
import '../demo_seed.dart';
import 'product_repository.dart';
import 'product_search.dart';

ProductRepository createProductRepository(SharedPreferences prefs) =>
    SqliteProductRepository();

class SqliteProductRepository implements ProductRepository {
  sqflite.Database? _db;
  Future<void> _tail = Future<void>.value();

  @override
  Future<void> init() async {
    if (_db != null) return;
    final factory = _factory();
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final path = p.join(dir.path, 'iebm_products.db');
    final db = await factory.openDatabase(
      path,
      options: sqflite.OpenDatabaseOptions(
        version: 3,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await _migrateSchema(db);
        },
      ),
    );
    _db = db;
    await _createSchema(db);
    await _migrateSchema(db);
  }

  sqflite.DatabaseFactory _factory() {
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      return sqflite.databaseFactory;
    }
    ffi.sqfliteFfiInit();
    return ffi.databaseFactoryFfi;
  }

  Future<void> _createSchema(sqflite.Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS products (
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
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_products_bcd ON products(bcd)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_products_item_nm ON products(item_nm COLLATE NOCASE)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS product_tokens (
        item_cd TEXT NOT NULL COLLATE NOCASE,
        token TEXT NOT NULL,
        PRIMARY KEY (item_cd, token),
        FOREIGN KEY (item_cd) REFERENCES products(item_cd) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_product_tokens_token ON product_tokens(token)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS item_classifications (
        cls_cd TEXT PRIMARY KEY,
        cls_nm TEXT NOT NULL,
        keywords TEXT NOT NULL DEFAULT ''
      )
    ''');
  }

  Future<void> _migrateSchema(sqflite.Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(products)');
    final existing = columns
        .map((row) => row['name']?.toString() ?? '')
        .toSet();
    const additions = <String, String>{
      'part_no': "TEXT NOT NULL DEFAULT ''",
      'weight': "TEXT NOT NULL DEFAULT ''",
      'batch_no': "TEXT NOT NULL DEFAULT ''",
      'expiry_date': "TEXT NOT NULL DEFAULT ''",
      'aliases': "TEXT NOT NULL DEFAULT '[]'",
    };
    for (final entry in additions.entries) {
      if (!existing.contains(entry.key)) {
        await db.execute(
          'ALTER TABLE products ADD COLUMN ${entry.key} ${entry.value}',
        );
      }
    }
    await db.execute('''
      CREATE TABLE IF NOT EXISTS item_classifications (
        cls_cd TEXT PRIMARY KEY,
        cls_nm TEXT NOT NULL,
        keywords TEXT NOT NULL DEFAULT ''
      )
    ''');
    final batch = db.batch();
    for (final classification in DemoSeed.itemClassifications()) {
      batch.insert(
        'item_classifications',
        {
          'cls_cd': classification.code,
          'cls_nm': classification.description,
          'keywords': classification.keywords,
        },
        conflictAlgorithm: sqflite.ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  sqflite.Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('Product repository has not been initialized.');
    }
    return db;
  }

  @override
  Future<void> close() async {
    await _tail;
    final db = _db;
    _db = null;
    if (db != null) await db.close();
  }

  @override
  Future<List<Item>> loadAll() async {
    await _tail;
    final rows = await _database.query(
      'products',
      orderBy: 'seq DESC, item_nm COLLATE NOCASE',
    );
    return rows.map(_fromRow).toList();
  }

  @override
  Future<void> save(Item item, {String? previousItemCd}) {
    final snapshot = Item.fromJson(item.toJson());
    final previous = previousItemCd;
    return _enqueue(() async {
      final db = _database;
      await db.transaction((txn) async {
        int? seq;
        if (previous != null) {
          final oldRows = await txn.query(
            'products',
            columns: ['seq'],
            where: 'item_cd = ? COLLATE NOCASE',
            whereArgs: [previous],
            limit: 1,
          );
          if (oldRows.isNotEmpty) seq = _intOf(oldRows.first['seq']);
          if (previous.toLowerCase() != snapshot.itemCd.toLowerCase()) {
            await txn.delete(
              'product_tokens',
              where: 'item_cd = ? COLLATE NOCASE',
              whereArgs: [previous],
            );
            await txn.delete(
              'products',
              where: 'item_cd = ? COLLATE NOCASE',
              whereArgs: [previous],
            );
          }
        }
        if (seq == null) {
          final existingRows = await txn.query(
            'products',
            columns: ['seq'],
            where: 'item_cd = ? COLLATE NOCASE',
            whereArgs: [snapshot.itemCd],
            limit: 1,
          );
          if (existingRows.isNotEmpty) seq = _intOf(existingRows.first['seq']);
        }
        if (seq == null) {
          final maxRows = await txn.rawQuery(
            'SELECT COALESCE(MAX(seq), 0) AS max_seq FROM products',
          );
          seq = _intOf(maxRows.first['max_seq']) + 1;
        }
        final row = _toRow(snapshot)..['seq'] = seq;
        await txn.insert(
          'products',
          row,
          conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
        );
        await txn.delete(
          'product_tokens',
          where: 'item_cd = ? COLLATE NOCASE',
          whereArgs: [snapshot.itemCd],
        );
        final batch = txn.batch();
        for (final token in ProductSearchEngine.tokensForItem(snapshot)) {
          batch.insert(
            'product_tokens',
            {'item_cd': snapshot.itemCd, 'token': token},
            conflictAlgorithm: sqflite.ConflictAlgorithm.ignore,
          );
        }
        await batch.commit(noResult: true);
      });
    });
  }

  @override
  Future<void> delete(String itemCd) {
    return _enqueue(() async {
      final db = _database;
      await db.transaction((txn) async {
        await txn.delete(
          'product_tokens',
          where: 'item_cd = ? COLLATE NOCASE',
          whereArgs: [itemCd],
        );
        await txn.delete(
          'products',
          where: 'item_cd = ? COLLATE NOCASE',
          whereArgs: [itemCd],
        );
      });
    });
  }

  @override
  Future<void> replaceAll(List<Item> items) {
    final snapshot = items.map((item) => Item.fromJson(item.toJson())).toList();
    return _enqueue(() async {
      final db = _database;
      await db.transaction((txn) async {
        await txn.delete('product_tokens');
        await txn.delete('products');
        final batch = txn.batch();
        var seq = snapshot.length;
        for (final item in snapshot) {
          batch.insert(
            'products',
            _toRow(item)..['seq'] = seq,
            conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
          );
          for (final token in ProductSearchEngine.tokensForItem(item)) {
            batch.insert(
              'product_tokens',
              {'item_cd': item.itemCd, 'token': token},
              conflictAlgorithm: sqflite.ConflictAlgorithm.ignore,
            );
          }
          seq -= 1;
        }
        await batch.commit(noResult: true, continueOnError: false);
      });
    });
  }

  @override
  Future<List<ProductMatch>> search(String query, {int limit = 30}) async {
    await _tail;
    final normalized = ProductSearchEngine.normalize(query);
    final compact = ProductSearchEngine.compact(query);
    if (normalized.isEmpty && compact.isEmpty) return const [];
    final db = _database;
    final clauses = <String>[];
    final args = <Object?>[];
    void addLike(String column, String value) {
      clauses.add("lower($column) LIKE ? ESCAPE '\\'");
      args.add('%${_escapeLike(value)}%');
    }

    final lowerRaw = query.trim().toLowerCase();
    addLike('item_cd', lowerRaw);
    addLike('bcd', lowerRaw);
    addLike('item_nm', lowerRaw);
    addLike('aliases', lowerRaw);
    if (compact.isNotEmpty) {
      addLike('item_cd', compact);
      addLike('bcd', compact);
    }
    final tokens = ProductSearchEngine.tokenize(query);
    for (final token in tokens.take(8)) {
      clauses.add(
        "EXISTS (SELECT 1 FROM product_tokens t WHERE t.item_cd = products.item_cd AND t.token LIKE ? ESCAPE '\\')",
      );
      args.add('%${_escapeLike(token)}%');
    }
    final rows = await db.query(
      'products',
      where: clauses.isEmpty ? null : clauses.join(' OR '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'seq DESC, item_nm COLLATE NOCASE',
      limit: 400,
    );
    var matches = ProductSearchEngine.rank(
      rows.map(_fromRow),
      query,
      limit: limit,
    );
    if (matches.isEmpty) {
      final allRows = await db.query(
        'products',
        orderBy: 'seq DESC, item_nm COLLATE NOCASE',
        limit: 2000,
      );
      matches = ProductSearchEngine.rank(
        allRows.map(_fromRow),
        query,
        limit: limit,
      );
    }
    return matches;
  }

  @override
  Future<List<ItemClassification>> loadClassifications() async {
    await _tail;
    final rows = await _database.query(
      'item_classifications',
      orderBy: 'cls_cd ASC',
    );
    return rows
        .map(
          (row) => ItemClassification(
            code: row['cls_cd']?.toString() ?? '',
            description: row['cls_nm']?.toString() ?? '',
            keywords: row['keywords']?.toString() ?? '',
          ),
        )
        .where((entry) => entry.code.isNotEmpty)
        .toList();
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  static String _escapeLike(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');

  static int _intOf(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  Map<String, Object?> _toRow(Item item) => {
        'item_cd': item.itemCd,
        'item_nm': item.itemNm,
        'item_cls_cd': item.itemClsCd,
        'item_ty_cd': item.itemTyCd,
        'pkg_unit_cd': item.pkgUnitCd,
        'qty_unit_cd': item.qtyUnitCd,
        'tax_ty_cd': item.taxTyCd,
        'tt_cat_cd': item.ttCatCd,
        'bcd': item.bcd,
        'part_no': item.partNo,
        'weight': item.weight,
        'batch_no': item.batchNo,
        'expiry_date': item.expiryDate,
        'aliases': jsonEncode(item.aliases),
        'dft_prc': item.dftPrc,
        'rrp': item.rrp,
        'stock': item.stock,
        'use_yn': item.useYn ? 1 : 0,
      };

  Item _fromRow(Map<String, Object?> row) => Item.fromJson({
        'itemCd': row['item_cd'],
        'itemNm': row['item_nm'],
        'itemClsCd': row['item_cls_cd'],
        'itemTyCd': row['item_ty_cd'],
        'pkgUnitCd': row['pkg_unit_cd'],
        'qtyUnitCd': row['qty_unit_cd'],
        'taxTyCd': row['tax_ty_cd'],
        'ttCatCd': row['tt_cat_cd'],
        'bcd': row['bcd'],
        'partNo': row['part_no'],
        'weight': row['weight'],
        'batchNo': row['batch_no'],
        'expiryDate': row['expiry_date'],
        'aliases': row['aliases'],
        'dftPrc': row['dft_prc'],
        'rrp': row['rrp'],
        'stock': row['stock'],
        'useYn': row['use_yn'] == 1,
      });
}
