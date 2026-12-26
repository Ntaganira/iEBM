import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import '../../core/utils/password_hasher.dart';
import '../../models/models.dart';
import 'app_data_repository.dart';

AppDataRepository createAppDataRepository(SharedPreferences prefs) =>
    SqliteAppDataRepository();

AppUser _securedUser(AppUser user) {
  final copy = AppUser.fromJson(user.toJson());
  if (!PasswordHasher.isHashed(copy.pwd)) {
    copy.pwd = PasswordHasher.hashPassword(copy.pwd);
  }
  return copy;
}

String _str(dynamic value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

double _double(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

int _int(dynamic value) =>
    value is int ? value : value is num ? value.toInt() : int.tryParse('$value') ?? 0;

bool _bool(dynamic value) => value == 1 || value == true;

class SqliteAppDataRepository implements AppDataRepository {
  SqliteAppDataRepository({this.databasePath});

  final String? databasePath;
  sqflite.Database? _db;
  Future<void> _tail = Future<void>.value();

  @override
  Future<void> init() async {
    if (_db != null) return;
    final factory = _factory();
    final String path;
    if (databasePath != null) {
      path = databasePath!;
    } else {
      final dir = await getApplicationSupportDirectory();
      await dir.create(recursive: true);
      path = p.join(dir.path, 'iebm_core.db');
    }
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
          await _upgradeSchema(db, oldVersion);
        },
      ),
    );
    _db = db;
    await _createSchema(db);
    await _migrateLegacyPasswords(db);
  }

  Future<void> _migrateLegacyPasswords(sqflite.Database db) async {
    final rows = await db.query('users', columns: ['user_id', 'pwd']);
    for (final row in rows) {
      final stored = _str(row['pwd']);
      if (PasswordHasher.isHashed(stored)) continue;
      await db.update(
        'users',
        {'pwd': PasswordHasher.hashPassword(stored)},
        where: 'user_id = ? COLLATE NOCASE',
        whereArgs: [_str(row['user_id'])],
      );
    }
  }

  sqflite.DatabaseFactory _factory() {
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
      return sqflite.databaseFactory;
    }
    ffi.sqfliteFfiInit();
    return ffi.databaseFactoryFfi;
  }

  Future<void> _upgradeSchema(sqflite.Database db, int oldVersion) async {
    if (oldVersion < 2) await _createSchema(db);
  }

  Future<void> _createSchema(sqflite.Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS device_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        tin TEXT NOT NULL,
        bhf_id TEXT NOT NULL DEFAULT '00',
        taxpr_nm TEXT NOT NULL DEFAULT '',
        bhf_nm TEXT NOT NULL DEFAULT '',
        device_serial TEXT NOT NULL DEFAULT '',
        server_url TEXT NOT NULL DEFAULT '',
        cmc_key TEXT NOT NULL DEFAULT '',
        demo_mode INTEGER NOT NULL DEFAULT 1,
        contact_adrs TEXT NOT NULL DEFAULT '',
        contact_tel TEXT NOT NULL DEFAULT '',
        contact_email TEXT NOT NULL DEFAULT '',
        website TEXT NOT NULL DEFAULT '',
        logo_base64 TEXT NOT NULL DEFAULT '',
        last_sale_invc_no INTEGER NOT NULL DEFAULT 0,
        last_pchs_invc_no INTEGER NOT NULL DEFAULT 0,
        last_rcpt_no INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        user_id TEXT PRIMARY KEY COLLATE NOCASE,
        user_nm TEXT NOT NULL,
        pwd TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'Cashier',
        use_yn INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS customers (
        cust_no TEXT PRIMARY KEY,
        cust_tin TEXT NOT NULL,
        cust_nm TEXT NOT NULL,
        cust_bhf_id TEXT NOT NULL DEFAULT '00',
        adrs TEXT NOT NULL DEFAULT '',
        tel_no TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        use_yn INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales (
        invc_no INTEGER PRIMARY KEY,
        tin TEXT NOT NULL,
        bhf_id TEXT NOT NULL DEFAULT '00',
        org_invc_no INTEGER NOT NULL DEFAULT 0,
        cust_tin TEXT NOT NULL DEFAULT '',
        cust_nm TEXT NOT NULL DEFAULT '',
        cust_bhf_id TEXT NOT NULL DEFAULT '00',
        sales_ty_cd TEXT NOT NULL DEFAULT 'N',
        rcpt_ty_cd TEXT NOT NULL DEFAULT 'S',
        pmt_ty_cd TEXT NOT NULL DEFAULT '01',
        sales_stts_cd TEXT NOT NULL DEFAULT '01',
        sales_dt TEXT NOT NULL DEFAULT '',
        cfm_dt TEXT NOT NULL DEFAULT '',
        reg_dt TEXT NOT NULL DEFAULT '',
        rfd_dt TEXT NOT NULL DEFAULT '',
        cncl_dt TEXT NOT NULL DEFAULT '',
        remark TEXT NOT NULL DEFAULT '',
        tot_item_cnt INTEGER NOT NULL DEFAULT 0,
        taxbl_amt_a REAL NOT NULL DEFAULT 0,
        taxbl_amt_b REAL NOT NULL DEFAULT 0,
        taxbl_amt_c REAL NOT NULL DEFAULT 0,
        taxbl_amt_d REAL NOT NULL DEFAULT 0,
        tax_amt_a REAL NOT NULL DEFAULT 0,
        tax_amt_b REAL NOT NULL DEFAULT 0,
        tax_amt_c REAL NOT NULL DEFAULT 0,
        tax_amt_d REAL NOT NULL DEFAULT 0,
        tot_taxbl_amt REAL NOT NULL DEFAULT 0,
        tot_tax_amt REAL NOT NULL DEFAULT 0,
        tot_amt REAL NOT NULL DEFAULT 0,
        sent INTEGER NOT NULL DEFAULT 0,
        sent_dt TEXT NOT NULL DEFAULT '',
        rcpt_no INTEGER NOT NULL DEFAULT 0,
        tot_rcpt_no INTEGER NOT NULL DEFAULT 0,
        intrl_data TEXT NOT NULL DEFAULT '',
        rcpt_sign TEXT NOT NULL DEFAULT '',
        vsdc_rcpt_pbct_date TEXT NOT NULL DEFAULT '',
        sdc_id TEXT NOT NULL DEFAULT '',
        mrc_no TEXT NOT NULL DEFAULT '',
        vsdc_result_cd TEXT NOT NULL DEFAULT '',
        vsdc_result_msg TEXT NOT NULL DEFAULT '',
        vsdc_result_dt TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sale_items (
        invc_no INTEGER NOT NULL,
        item_seq INTEGER NOT NULL,
        item_cd TEXT NOT NULL,
        item_nm TEXT NOT NULL,
        item_cls_cd TEXT NOT NULL DEFAULT '',
        bcd TEXT NOT NULL DEFAULT '',
        pkg_unit_cd TEXT NOT NULL DEFAULT 'NT',
        pkg REAL NOT NULL DEFAULT 0,
        qty_unit_cd TEXT NOT NULL DEFAULT 'U',
        qty REAL NOT NULL DEFAULT 0,
        prc REAL NOT NULL DEFAULT 0,
        sply_amt REAL NOT NULL DEFAULT 0,
        dc_rt REAL NOT NULL DEFAULT 0,
        dc_amt REAL NOT NULL DEFAULT 0,
        tax_ty_cd TEXT NOT NULL DEFAULT 'B',
        tt_cat_cd TEXT NOT NULL DEFAULT '',
        taxbl_amt REAL NOT NULL DEFAULT 0,
        tax_amt REAL NOT NULL DEFAULT 0,
        tot_amt REAL NOT NULL DEFAULT 0,
        PRIMARY KEY (invc_no, item_seq),
        FOREIGN KEY (invc_no) REFERENCES sales(invc_no)
          ON UPDATE CASCADE ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vsdc_sync_queue (
        id INTEGER PRIMARY KEY,
        invc_no INTEGER NOT NULL,
        endpoint TEXT NOT NULL DEFAULT '/trnsSales/saveSales',
        payload_json TEXT NOT NULL DEFAULT '{}',
        status TEXT NOT NULL DEFAULT 'PENDING',
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (invc_no) REFERENCES sales(invc_no)
          ON UPDATE CASCADE ON DELETE CASCADE
      )
    ''');
    await _ensureColumn(
      db,
      'device_settings',
      'cmc_key',
      "TEXT NOT NULL DEFAULT ''",
    );
    await _ensureColumn(
      db,
      'device_settings',
      'demo_mode',
      'INTEGER NOT NULL DEFAULT 1',
    );
    const saleColumns = <String, String>{
      'rcpt_no': 'INTEGER NOT NULL DEFAULT 0',
      'tot_rcpt_no': 'INTEGER NOT NULL DEFAULT 0',
      'intrl_data': "TEXT NOT NULL DEFAULT ''",
      'rcpt_sign': "TEXT NOT NULL DEFAULT ''",
      'vsdc_rcpt_pbct_date': "TEXT NOT NULL DEFAULT ''",
      'sdc_id': "TEXT NOT NULL DEFAULT ''",
      'mrc_no': "TEXT NOT NULL DEFAULT ''",
      'vsdc_result_cd': "TEXT NOT NULL DEFAULT ''",
      'vsdc_result_msg': "TEXT NOT NULL DEFAULT ''",
      'vsdc_result_dt': "TEXT NOT NULL DEFAULT ''",
      'rcpt_ty_nm': "TEXT NOT NULL DEFAULT ''",
      'pmt_ty_nm': "TEXT NOT NULL DEFAULT ''",
      'currency_cd': "TEXT NOT NULL DEFAULT 'RWF'",
      'currency_nm': "TEXT NOT NULL DEFAULT ''",
      'currency_symbol': "TEXT NOT NULL DEFAULT 'RWF'",
      'currency_precision': 'INTEGER NOT NULL DEFAULT 2',
    };
    const itemColumns = <String, String>{
      'tax_ty_nm': "TEXT NOT NULL DEFAULT ''",
      'tax_rt': 'REAL NOT NULL DEFAULT 0',
    };
    await db.execute('''
      CREATE TABLE IF NOT EXISTS master_data (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        payload_json TEXT NOT NULL DEFAULT '{}'
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS roles (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        payload_json TEXT NOT NULL DEFAULT '[]'
      )
    ''');
    await _ensureColumn(
      db,
      'customers',
      'cust_type_id',
      "TEXT NOT NULL DEFAULT ''",
    );
    for (final column in itemColumns.entries) {
      await _ensureColumn(db, 'sale_items', column.key, column.value);
    }
    for (final column in saleColumns.entries) {
      await _ensureColumn(db, 'sales', column.key, column.value);
    }
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sales_sales_dt ON sales(sales_dt)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sales_cust_tin ON sales(cust_tin)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sale_items_item_cd ON sale_items(item_cd)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_vsdc_queue_status '
      'ON vsdc_sync_queue(status, updated_at)',
    );
  }

  Future<void> _ensureColumn(
    sqflite.Database db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    final exists = columns.any((row) => _str(row['name']) == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  sqflite.Database get _database {
    final db = _db;
    if (db == null) {
      throw StateError('Application data repository has not been initialized.');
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
  Future<AppDataSnapshot?> load() async {
    await _tail;
    final db = _database;
    final settingsRows = await db.query('device_settings', limit: 1);
    if (settingsRows.isEmpty) return null;
    final users = await db.query('users');
    final customers = await db.query('customers');
    final saleRows = await db.query('sales', orderBy: 'invc_no DESC');
    final itemRows = await db.query(
      'sale_items',
      orderBy: 'invc_no ASC, item_seq ASC',
    );
    final queueRows = await db.query(
      'vsdc_sync_queue',
      orderBy: 'created_at ASC, id ASC',
    );
    final masterRows = await db.query('master_data', limit: 1);
    var masterData = const MasterDataCatalog();
    if (masterRows.isNotEmpty) {
      try {
        final decoded = jsonDecode(_str(masterRows.first['payload_json'], '{}'));
        if (decoded is Map) {
          masterData = MasterDataCatalog.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (_) {
        masterData = const MasterDataCatalog();
      }
    }
    final roleRows = await db.query('roles', limit: 1);
    var roles = <AppRole>[];
    if (roleRows.isNotEmpty) {
      try {
        final decoded = jsonDecode(_str(roleRows.first['payload_json'], '[]'));
        if (decoded is List) {
          roles = decoded
              .whereType<Map>()
              .map((entry) => AppRole.fromJson(Map<String, dynamic>.from(entry)))
              .toList();
        }
      } catch (_) {
        roles = <AppRole>[];
      }
    }
    final itemsBySale = <int, List<SaleItem>>{};
    for (final row in itemRows) {
      final invcNo = _int(row['invc_no']);
      (itemsBySale[invcNo] ??= []).add(_saleItemFromRow(row));
    }
    return AppDataSnapshot(
      settings: _settingsFromRow(settingsRows.first),
      users: users.map(_userFromRow).toList(),
      customers: customers.map(_customerFromRow).toList(),
      sales: [
        for (final row in saleRows)
          _saleFromRow(row, itemsBySale[_int(row['invc_no'])] ?? []),
      ],
      queue: queueRows.map(_queueFromRow).toList(),
      masterData: masterData,
      roles: roles,
    );
  }

  @override
  Future<void> saveSettings(DeviceSettings settings) => _enqueue(() async {
        await _database.insert(
          'device_settings',
          _settingsToRow(settings),
          conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
        );
      });

  @override
  Future<void> saveUser(AppUser user, {String? previousUserId}) =>
      _enqueue(() async {
        await _database.transaction((txn) async {
          final row = _userToRow(_securedUser(user));
          final whereId = previousUserId ?? user.userId;
          final updated = await txn.update(
            'users',
            row,
            where: 'user_id = ? COLLATE NOCASE',
            whereArgs: [whereId],
          );
          if (updated == 0) {
            await txn.insert('users', row);
          }
        });
      });

  @override
  Future<void> deleteUser(String userId) => _enqueue(() async {
        await _database.delete(
          'users',
          where: 'user_id = ? COLLATE NOCASE',
          whereArgs: [userId],
        );
      });

  @override
  Future<void> saveCustomer(Customer customer, {String? previousCustNo}) =>
      _enqueue(() async {
        await _database.transaction((txn) async {
          final row = _customerToRow(customer);
          final whereNo = previousCustNo ?? customer.custNo;
          final updated = await txn.update(
            'customers',
            row,
            where: 'cust_no = ?',
            whereArgs: [whereNo],
          );
          if (updated == 0) {
            await txn.insert('customers', row);
          }
        });
      });

  @override
  Future<void> deleteCustomer(String custNo) => _enqueue(() async {
        await _database.delete(
          'customers',
          where: 'cust_no = ?',
          whereArgs: [custNo],
        );
      });

  @override
  Future<void> saveSale(Sale sale) => _enqueue(() async {
        await _database.transaction((txn) async {
          final row = _saleToRow(sale);
          final updated = await txn.update(
            'sales',
            row,
            where: 'invc_no = ?',
            whereArgs: [sale.invcNo],
          );
          if (updated == 0) await txn.insert('sales', row);
          await txn.delete(
            'sale_items',
            where: 'invc_no = ?',
            whereArgs: [sale.invcNo],
          );
          final batch = txn.batch();
          for (final item in sale.items) {
            batch.insert(
              'sale_items',
              _saleItemToRow(sale.invcNo, item),
              conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
            );
          }
          await batch.commit(noResult: true);
        });
      });

  @override
  Future<void> deleteSale(int invcNo) => _enqueue(() async {
        await _database.delete(
          'sales',
          where: 'invc_no = ?',
          whereArgs: [invcNo],
        );
      });

  @override
  Future<void> saveVsdcQueueEntry(VsdcQueueEntry entry) => _enqueue(() async {
        await _database.transaction((txn) async {
          final row = _queueToRow(entry);
          final updated = await txn.update(
            'vsdc_sync_queue',
            row,
            where: 'id = ?',
            whereArgs: [entry.id],
          );
          if (updated == 0) {
            await txn.insert(
              'vsdc_sync_queue',
              row,
              conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
            );
          }
        });
      });

  @override
  Future<void> deleteVsdcQueueEntry(int id) => _enqueue(() async {
        await _database.delete(
          'vsdc_sync_queue',
          where: 'id = ? OR invc_no = ?',
          whereArgs: [id, id],
        );
      });

  @override
  Future<void> saveMasterData(MasterDataCatalog catalog) => _enqueue(() async {
        await _database.insert(
          'master_data',
          {
            'id': 1,
            'payload_json': jsonEncode(catalog.toJson()),
          },
          conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
        );
      });

  @override
  Future<void> saveRoles(List<AppRole> roles) => _enqueue(() async {
        await _database.insert(
          'roles',
          {
            'id': 1,
            'payload_json': jsonEncode(
              roles.map((role) => role.toJson()).toList(),
            ),
          },
          conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
        );
      });

  @override
  Future<void> replaceAll(AppDataSnapshot snapshot) => _enqueue(() async {
        await _database.transaction((txn) async {
          await txn.delete('vsdc_sync_queue');
          await txn.delete('sale_items');
          await txn.delete('sales');
          await txn.delete('customers');
          await txn.delete('users');
          await txn.delete('device_settings');
          await txn.delete('master_data');
          await txn.delete('roles');
          await txn.insert(
            'master_data',
            {
              'id': 1,
              'payload_json': jsonEncode(snapshot.masterData.toJson()),
            },
          );
          if (snapshot.roles.isNotEmpty) {
            await txn.insert(
              'roles',
              {
                'id': 1,
                'payload_json': jsonEncode(
                  snapshot.roles.map((role) => role.toJson()).toList(),
                ),
              },
            );
          }
          await txn.insert(
            'device_settings',
            _settingsToRow(snapshot.settings),
          );
          final batch = txn.batch();
          for (final user in snapshot.users) {
            batch.insert('users', _userToRow(_securedUser(user)));
          }
          for (final customer in snapshot.customers) {
            batch.insert('customers', _customerToRow(customer));
          }
          final saleIds = <int>{};
          for (final sale in snapshot.sales) {
            saleIds.add(sale.invcNo);
            batch.insert('sales', _saleToRow(sale));
            for (final item in sale.items) {
              batch.insert('sale_items', _saleItemToRow(sale.invcNo, item));
            }
          }
          for (final entry in snapshot.queue) {
            if (saleIds.contains(entry.invcNo)) {
              batch.insert('vsdc_sync_queue', _queueToRow(entry));
            }
          }
          await batch.commit(noResult: true);
        });
      });

  @override
  Future<void> flush() => _tail;

  Future<void> _enqueue(Future<void> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return next;
  }

  Map<String, Object?> _settingsToRow(DeviceSettings settings) => {
        'id': 1,
        'tin': settings.tin,
        'bhf_id': settings.bhfId,
        'taxpr_nm': settings.taxprNm,
        'bhf_nm': settings.bhfNm,
        'device_serial': settings.deviceSerial,
        'server_url': settings.serverUrl,
        'cmc_key': settings.cmcKey,
        'demo_mode': settings.demoMode ? 1 : 0,
        'contact_adrs': settings.contactAdrs,
        'contact_tel': settings.contactTel,
        'contact_email': settings.contactEmail,
        'website': settings.website,
        'logo_base64': settings.logoBase64,
        'last_sale_invc_no': settings.lastSaleInvcNo,
        'last_pchs_invc_no': settings.lastPchsInvcNo,
        'last_rcpt_no': settings.lastRcptNo,
      };

  DeviceSettings _settingsFromRow(Map<String, Object?> row) => DeviceSettings(
        tin: _str(row['tin']),
        bhfId: _str(row['bhf_id'], '00'),
        taxprNm: _str(row['taxpr_nm']),
        bhfNm: _str(row['bhf_nm']),
        deviceSerial: _str(row['device_serial']),
        serverUrl: _str(row['server_url']),
        cmcKey: _str(row['cmc_key']),
        demoMode: row.containsKey('demo_mode') ? _bool(row['demo_mode']) : true,
        contactAdrs: _str(row['contact_adrs']),
        contactTel: _str(row['contact_tel']),
        contactEmail: _str(row['contact_email']),
        website: _str(row['website']),
        logoBase64: _str(row['logo_base64']),
        lastSaleInvcNo: _int(row['last_sale_invc_no']),
        lastPchsInvcNo: _int(row['last_pchs_invc_no']),
        lastRcptNo: _int(row['last_rcpt_no']),
      );

  Map<String, Object?> _userToRow(AppUser user) => {
        'user_id': user.userId,
        'user_nm': user.userNm,
        'pwd': user.pwd,
        'role': user.role,
        'use_yn': user.useYn ? 1 : 0,
      };

  AppUser _userFromRow(Map<String, Object?> row) => AppUser(
        userId: _str(row['user_id']),
        userNm: _str(row['user_nm']),
        pwd: _str(row['pwd']),
        role: _str(row['role'], 'Cashier'),
        useYn: _bool(row['use_yn']),
      );

  Map<String, Object?> _customerToRow(Customer customer) => {
        'cust_no': customer.custNo,
        'cust_tin': customer.custTin,
        'cust_nm': customer.custNm,
        'cust_bhf_id': customer.custBhfId,
        'cust_type_id': customer.custTypeId,
        'adrs': customer.adrs,
        'tel_no': customer.telNo,
        'email': customer.email,
        'use_yn': customer.useYn ? 1 : 0,
      };

  Customer _customerFromRow(Map<String, Object?> row) => Customer(
        custNo: _str(row['cust_no']),
        custTin: _str(row['cust_tin']),
        custNm: _str(row['cust_nm']),
        custBhfId: _str(row['cust_bhf_id'], '00'),
        custTypeId: _str(row['cust_type_id']),
        adrs: _str(row['adrs']),
        telNo: _str(row['tel_no']),
        email: _str(row['email']),
        useYn: _bool(row['use_yn']),
      );

  Map<String, Object?> _saleToRow(Sale sale) => {
        'invc_no': sale.invcNo,
        'tin': sale.tin,
        'bhf_id': sale.bhfId,
        'org_invc_no': sale.orgInvcNo,
        'cust_tin': sale.custTin,
        'cust_nm': sale.custNm,
        'cust_bhf_id': sale.custBhfId,
        'sales_ty_cd': sale.salesTyCd,
        'rcpt_ty_cd': sale.rcptTyCd,
        'rcpt_ty_nm': sale.rcptTyNm,
        'pmt_ty_cd': sale.pmtTyCd,
        'pmt_ty_nm': sale.pmtTyNm,
        'currency_cd': sale.currencyCd,
        'currency_nm': sale.currencyNm,
        'currency_symbol': sale.currencySymbol,
        'currency_precision': sale.currencyPrecision,
        'sales_stts_cd': sale.salesSttsCd,
        'sales_dt': sale.salesDt,
        'cfm_dt': sale.cfmDt,
        'reg_dt': sale.regDt,
        'rfd_dt': sale.rfdDt,
        'cncl_dt': sale.cnclDt,
        'remark': sale.remark,
        'tot_item_cnt': sale.totItemCnt,
        'taxbl_amt_a': sale.taxblAmtA,
        'taxbl_amt_b': sale.taxblAmtB,
        'taxbl_amt_c': sale.taxblAmtC,
        'taxbl_amt_d': sale.taxblAmtD,
        'tax_amt_a': sale.taxAmtA,
        'tax_amt_b': sale.taxAmtB,
        'tax_amt_c': sale.taxAmtC,
        'tax_amt_d': sale.taxAmtD,
        'tot_taxbl_amt': sale.totTaxblAmt,
        'tot_tax_amt': sale.totTaxAmt,
        'tot_amt': sale.totAmt,
        'sent': sale.sent ? 1 : 0,
        'sent_dt': sale.sentDt,
        'rcpt_no': sale.rcptNo,
        'tot_rcpt_no': sale.totRcptNo,
        'intrl_data': sale.intrlData,
        'rcpt_sign': sale.rcptSign,
        'vsdc_rcpt_pbct_date': sale.vsdcRcptPbctDate,
        'sdc_id': sale.sdcId,
        'mrc_no': sale.mrcNo,
        'vsdc_result_cd': sale.vsdcResultCd,
        'vsdc_result_msg': sale.vsdcResultMsg,
        'vsdc_result_dt': sale.vsdcResultDt,
      };

  Sale _saleFromRow(Map<String, Object?> row, List<SaleItem> items) => Sale(
        tin: _str(row['tin']),
        bhfId: _str(row['bhf_id'], '00'),
        invcNo: _int(row['invc_no']),
        orgInvcNo: _int(row['org_invc_no']),
        custTin: _str(row['cust_tin']),
        custNm: _str(row['cust_nm']),
        custBhfId: _str(row['cust_bhf_id'], '00'),
        salesTyCd: _str(row['sales_ty_cd'], 'N'),
        rcptTyCd: _str(row['rcpt_ty_cd'], 'S'),
        rcptTyNm: _str(row['rcpt_ty_nm']),
        pmtTyCd: _str(row['pmt_ty_cd'], '01'),
        pmtTyNm: _str(row['pmt_ty_nm']),
        currencyCd: _str(row['currency_cd'], 'RWF'),
        currencyNm: _str(row['currency_nm']),
        currencySymbol: _str(row['currency_symbol'], 'RWF'),
        currencyPrecision: row.containsKey('currency_precision')
            ? _int(row['currency_precision'])
            : 2,
        salesSttsCd: _str(row['sales_stts_cd'], '01'),
        salesDt: _str(row['sales_dt']),
        cfmDt: _str(row['cfm_dt']),
        regDt: _str(row['reg_dt']),
        rfdDt: _str(row['rfd_dt']),
        cnclDt: _str(row['cncl_dt']),
        remark: _str(row['remark']),
        totItemCnt: _int(row['tot_item_cnt']),
        taxblAmtA: _double(row['taxbl_amt_a']),
        taxblAmtB: _double(row['taxbl_amt_b']),
        taxblAmtC: _double(row['taxbl_amt_c']),
        taxblAmtD: _double(row['taxbl_amt_d']),
        taxAmtA: _double(row['tax_amt_a']),
        taxAmtB: _double(row['tax_amt_b']),
        taxAmtC: _double(row['tax_amt_c']),
        taxAmtD: _double(row['tax_amt_d']),
        totTaxblAmt: _double(row['tot_taxbl_amt']),
        totTaxAmt: _double(row['tot_tax_amt']),
        totAmt: _double(row['tot_amt']),
        sent: _bool(row['sent']),
        sentDt: _str(row['sent_dt']),
        rcptNo: _int(row['rcpt_no']),
        totRcptNo: _int(row['tot_rcpt_no']),
        intrlData: _str(row['intrl_data']),
        rcptSign: _str(row['rcpt_sign']),
        vsdcRcptPbctDate: _str(row['vsdc_rcpt_pbct_date']),
        sdcId: _str(row['sdc_id']),
        mrcNo: _str(row['mrc_no']),
        vsdcResultCd: _str(row['vsdc_result_cd']),
        vsdcResultMsg: _str(row['vsdc_result_msg']),
        vsdcResultDt: _str(row['vsdc_result_dt']),
        items: items,
      );

  Map<String, Object?> _queueToRow(VsdcQueueEntry entry) => {
        'id': entry.id,
        'invc_no': entry.invcNo,
        'endpoint': entry.endpoint,
        'payload_json': entry.payloadJson,
        'status': entry.status.code,
        'retry_count': entry.retryCount,
        'last_error': entry.lastError,
        'created_at': entry.createdAt,
        'updated_at': entry.updatedAt,
      };

  VsdcQueueEntry _queueFromRow(Map<String, Object?> row) => VsdcQueueEntry(
        id: _int(row['id']),
        invcNo: _int(row['invc_no']),
        endpoint: _str(row['endpoint'], '/trnsSales/saveSales'),
        payloadJson: _str(row['payload_json'], '{}'),
        status: VsdcQueueStatusInfo.parse(row['status']),
        retryCount: _int(row['retry_count']),
        lastError: _str(row['last_error']),
        createdAt: _str(row['created_at']),
        updatedAt: _str(row['updated_at']),
      );

  Map<String, Object?> _saleItemToRow(int invcNo, SaleItem item) => {
        'invc_no': invcNo,
        'item_seq': item.itemSeq,
        'item_cd': item.itemCd,
        'item_nm': item.itemNm,
        'item_cls_cd': item.itemClsCd,
        'bcd': item.bcd,
        'pkg_unit_cd': item.pkgUnitCd,
        'pkg': item.pkg,
        'qty_unit_cd': item.qtyUnitCd,
        'qty': item.qty,
        'prc': item.prc,
        'sply_amt': item.splyAmt,
        'dc_rt': item.dcRt,
        'dc_amt': item.dcAmt,
        'tax_ty_cd': item.taxTyCd,
        'tax_ty_nm': item.taxTyNm,
        'tax_rt': item.taxRt,
        'tt_cat_cd': item.ttCatCd,
        'taxbl_amt': item.taxblAmt,
        'tax_amt': item.taxAmt,
        'tot_amt': item.totAmt,
      };

  SaleItem _saleItemFromRow(Map<String, Object?> row) => SaleItem(
        itemSeq: _int(row['item_seq']),
        itemCd: _str(row['item_cd']),
        itemNm: _str(row['item_nm']),
        itemClsCd: _str(row['item_cls_cd']),
        bcd: _str(row['bcd']),
        pkgUnitCd: _str(row['pkg_unit_cd'], 'NT'),
        pkg: _double(row['pkg']),
        qtyUnitCd: _str(row['qty_unit_cd'], 'U'),
        qty: _double(row['qty']),
        prc: _double(row['prc']),
        splyAmt: _double(row['sply_amt']),
        dcRt: _double(row['dc_rt']),
        dcAmt: _double(row['dc_amt']),
        taxTyCd: _str(row['tax_ty_cd'], 'B'),
        taxTyNm: _str(row['tax_ty_nm']),
        taxRt: _double(row['tax_rt']),
        ttCatCd: _str(row['tt_cat_cd']),
        taxblAmt: _double(row['taxbl_amt']),
        taxAmt: _double(row['tax_amt']),
        totAmt: _double(row['tot_amt']),
      );
}
