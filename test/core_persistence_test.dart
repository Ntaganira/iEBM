import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/core/utils/password_hasher.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/data/demo_seed.dart';
import 'package:iebm/data/store/app_data_repository.dart';
import 'package:iebm/data/store/app_data_repository_io.dart';
import 'package:iebm/models/models.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('iebm_core_test_');
    dbPath = p.join(tempDir.path, 'iebm_core.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('SQLite core repository supports CRUD, renames and replaceAll', () async {
    final repo = SqliteAppDataRepository(databasePath: dbPath);
    try {
      await repo.init();
      expect(await repo.load(), isNull);

      final settings = DemoSeed.settings()..tin = '111222333';
      await repo.replaceAll(
        AppDataSnapshot(
          settings: settings,
          users: [
            AppUser(
              userId: 'owner',
              userNm: 'Owner',
              pwd: '1234',
              role: 'Administrator',
            ),
          ],
          customers: [
            Customer(custNo: '1', custTin: 'NA', custNm: 'Walk-in'),
          ],
          sales: const [],
        ),
      );

      await repo.saveUser(
        AppUser(userId: 'auditor', userNm: 'Auditor', pwd: 'abcd', role: 'Manager'),
      );
      await repo.saveUser(
        AppUser(userId: 'auditor.main', userNm: 'Auditor', pwd: 'abcd', role: 'Manager'),
        previousUserId: 'auditor',
      );
      await repo.saveUser(
        AppUser(userId: 'MixedCase', userNm: 'Mixed', pwd: 'abcd', role: 'Cashier'),
      );
      await repo.deleteUser('mixedcase');

      await repo.saveCustomer(
        Customer(custNo: '90', custTin: '900900900', custNm: 'Temp Buyer'),
      );
      await repo.saveCustomer(
        Customer(custNo: '91', custTin: '901901901', custNm: 'Renamed Buyer'),
        previousCustNo: '90',
      );

      final loaded = await repo.load();
      expect(loaded, isNotNull);
      expect(loaded!.settings.tin, '111222333');
      expect(loaded.users.map((u) => u.userId), ['owner', 'auditor.main']);
      expect(loaded.customers.map((c) => c.custNo), ['1', '91']);

      await repo.replaceAll(
        AppDataSnapshot(
          settings: DemoSeed.settings()..tin = '444555666',
          users: const [],
          customers: const [],
          sales: const [],
        ),
      );
      final replaced = await repo.load();
      expect(replaced!.settings.tin, '444555666');
      expect(replaced.users, isEmpty);
      expect(replaced.customers, isEmpty);
      expect(replaced.sales, isEmpty);
    } finally {
      await repo.close();
    }
  });

  test('SQLite-backed store persists settings, users, customers and sales CRUD', () async {
    final repo = SqliteAppDataRepository(databasePath: dbPath);
    final store = await AppStore.bootstrap(dataRepository: repo);
    expect(store.sales.length, 2);
    expect(store.login('admin', '1234'), isNull);

    store.updateSettings(
      store.settings.copyWith(tin: '999888777', bhfNm: 'Kigali Branch'),
    );

    expect(
      store.addUser(
        AppUser(userId: 'auditor', userNm: 'Auditor', pwd: 'abcd', role: 'Manager'),
      ),
      isNull,
    );
    expect(
      store.updateUser(
        'auditor',
        AppUser(userId: 'AUDITOR', userNm: 'Auditor Renamed', pwd: 'abcd', role: 'Manager'),
      ),
      isNull,
    );
    expect(
      store.addUser(
        AppUser(userId: 'short', userNm: 'Short Password', pwd: '123', role: 'Cashier'),
      ),
      isNotNull,
    );
    expect(
      store.updateUser(
        'admin',
        AppUser(userId: 'admin2', userNm: 'Administrator', pwd: '1234', role: 'Administrator'),
      ),
      isNull,
    );
    expect(store.currentUser?.userId, 'admin2');
    expect(
      store.updateUser(
        'admin2',
        AppUser(
          userId: 'admin2',
          userNm: 'Administrator',
          pwd: '1234',
          role: 'Administrator',
          useYn: false,
        ),
      ),
      isNotNull,
    );

    expect(
      store.addCustomer(
        Customer(custNo: '9', custTin: '123123123', custNm: 'SQLite Buyer'),
      ),
      isNull,
    );
    expect(
      store.updateCustomer(
        '9',
        Customer(custNo: '9', custTin: '123123123', custNm: 'Updated Buyer'),
      ),
      isNull,
    );
    expect(
      store.addCustomer(
        Customer(custNo: '10', custTin: '456456456', custNm: 'Delete Me'),
      ),
      isNull,
    );
    expect(store.deleteCustomer('10'), isNull);

    final oil = store.items.firstWhere((i) => i.itemCd == 'RW1010101000001');
    final buyer = store.customers.firstWhere((c) => c.custNo == '2');
    final original = store.createSale(
      customer: buyer,
      drafts: [SaleDraft(item: oil, qty: 2)],
      pmtTyCd: '01',
      remark: 'SQLite sale',
    );
    expect(
      store.modifySale(
        original.invcNo,
        customer: buyer,
        pmtTyCd: '02',
        remark: 'Updated SQLite sale',
      ),
      isTrue,
    );
    expect(store.sendToRra(invcNo: original.invcNo), 1);
    final credit = store.issueCreditNote(original.invcNo);
    expect(credit, isNotNull);
    expect(store.deleteSale(credit!.invcNo), isNull);
    final pending = store.createSale(
      customer: buyer,
      drafts: [SaleDraft(item: oil, qty: 1)],
      pmtTyCd: '01',
      remark: 'Deleted pending sale',
    );
    expect(store.deleteSale(pending.invcNo), isNull);

    await store.flush();
    await store.close();

    final reopenedRepo = SqliteAppDataRepository(databasePath: dbPath);
    final reopened = await AppStore.bootstrap(dataRepository: reopenedRepo);
    try {
      expect(reopened.currentUser?.userId, 'admin2');
      expect(reopened.login('admin', '1234'), isNotNull);
      expect(reopened.login('admin2', '1234'), isNull);
      expect(reopened.settings.tin, '999888777');
      expect(reopened.settings.bhfNm, 'Kigali Branch');
      expect(reopened.users.map((u) => u.userId), contains('AUDITOR'));
      expect(reopened.users.map((u) => u.userId), isNot(contains('auditor')));
      expect(
        reopened.customers.firstWhere((c) => c.custNo == '9').custNm,
        'Updated Buyer',
      );
      expect(reopened.customers.any((c) => c.custNo == '10'), isFalse);
      expect(reopened.saleByInvc(credit.invcNo), isNull);
      expect(reopened.saleByInvc(pending.invcNo), isNull);
      expect(reopened.sales.length, 3);

      final persisted = reopened.saleByInvc(original.invcNo);
      expect(persisted, isNotNull);
      expect(persisted!.sent, isTrue);
      expect(persisted.sentDt, isNotEmpty);
      expect(persisted.cfmDt, isNotEmpty);
      expect(persisted.salesSttsCd, '02');
      expect(persisted.pmtTyCd, '02');
      expect(persisted.remark, 'Updated SQLite sale');
      expect(persisted.custTin, buyer.custTin);
      expect(persisted.items.single.itemCd, oil.itemCd);
      expect(persisted.items.single.qty, 2);
      expect(persisted.totAmt, original.totAmt);
    } finally {
      await reopened.close();
    }
  });

  test('migrates legacy preference data into SQLite on first run', () async {
    final legacy = await AppStore.bootstrap();
    expect(legacy.login('admin', '1234'), isNull);
    legacy.updateSettings(legacy.settings.copyWith(tin: '777888999'));
    expect(
      legacy.addCustomer(
        Customer(custNo: '77', custTin: '777000111', custNm: 'Legacy Buyer'),
      ),
      isNull,
    );
    await legacy.flush();
    final legacySales = legacy.sales.length;
    final legacyUsers = legacy.users.length;
    await legacy.close();

    final migrated = await AppStore.bootstrap(
      dataRepository: SqliteAppDataRepository(databasePath: dbPath),
    );
    try {
      expect(migrated.settings.tin, '777888999');
      expect(
        migrated.customers.any(
          (c) => c.custNo == '77' && c.custNm == 'Legacy Buyer',
        ),
        isTrue,
      );
      expect(migrated.users.length, legacyUsers);
      expect(migrated.sales.length, legacySales);
      expect(migrated.currentUser?.userId, 'admin');
    } finally {
      await migrated.close();
    }

    final verifyRepo = SqliteAppDataRepository(databasePath: dbPath);
    try {
      await verifyRepo.init();
      final stored = await verifyRepo.load();
      expect(stored, isNotNull);
      expect(stored!.settings.tin, '777888999');
      expect(stored.customers.any((c) => c.custNo == '77'), isTrue);
      expect(stored.sales.length, legacySales);
    } finally {
      await verifyRepo.close();
    }
  });

  test('SQLite repository hashes users and migrates legacy plaintext on init', () async {
    final repo = SqliteAppDataRepository(databasePath: dbPath);
    try {
      await repo.init();
      await repo.replaceAll(
        AppDataSnapshot(
          settings: DemoSeed.settings(),
          users: [
            AppUser(
              userId: 'legacy',
              userNm: 'Legacy User',
              pwd: 'legacy123',
              role: 'Administrator',
            ),
          ],
          customers: const [],
          sales: const [],
        ),
      );
      final saved = await repo.load();
      expect(saved, isNotNull);
      expect(PasswordHasher.isHashed(saved!.users.single.pwd), isTrue);
      expect(
        PasswordHasher.verifyPassword('legacy123', saved.users.single.pwd),
        isTrue,
      );
    } finally {
      await repo.close();
    }

    ffi.sqfliteFfiInit();
    final raw = await ffi.databaseFactoryFfi.openDatabase(dbPath);
    await raw.update(
      'users',
      {'pwd': 'plain123'},
      where: 'user_id = ?',
      whereArgs: ['legacy'],
    );
    await raw.close();

    final reopened = SqliteAppDataRepository(databasePath: dbPath);
    try {
      await reopened.init();
      final migrated = await reopened.load();
      expect(migrated, isNotNull);
      expect(PasswordHasher.isHashed(migrated!.users.single.pwd), isTrue);
      expect(
        PasswordHasher.verifyPassword('plain123', migrated.users.single.pwd),
        isTrue,
      );
      expect(
        PasswordHasher.verifyPassword('legacy123', migrated.users.single.pwd),
        isFalse,
      );
    } finally {
      await reopened.close();
    }
  });
}
