import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/core/utils/password_hasher.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/data/demo_seed.dart';
import 'package:iebm/data/store/app_data_repository_prefs.dart';
import 'package:iebm/models/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('migrates legacy plaintext preference users during startup', () async {
    final legacyUsers = [
      AppUser(
        userId: 'admin',
        userNm: 'Admin',
        pwd: 'legacy1234',
        role: 'Administrator',
      ),
      AppUser(
        userId: 'Cashier',
        userNm: 'Cashier',
        pwd: 'cash1234',
        role: 'Cashier',
      ),
    ];
    SharedPreferences.setMockInitialValues({
      'iebm.settings': jsonEncode(DemoSeed.settings().toJson()),
      'iebm.users': jsonEncode(
        legacyUsers.map((user) => user.toJson()).toList(),
      ),
    });
    final prefs = await SharedPreferences.getInstance();
    final store = await AppStore.bootstrap(
      dataRepository: PrefsAppDataRepository(prefs),
    );
    try {
      final persisted =
          jsonDecode(prefs.getString('iebm.users')!) as List<dynamic>;
      expect(persisted, hasLength(2));
      for (final entry in persisted) {
        final pwd = (entry as Map<String, dynamic>)['pwd'] as String;
        expect(PasswordHasher.isHashed(pwd), isTrue);
        expect(pwd, isNot(anyOf('legacy1234', 'cash1234')));
      }
      expect(
        store.users.every((user) => PasswordHasher.isHashed(user.pwd)),
        isTrue,
      );
      expect(store.login('ADMIN', 'legacy1234'), isNull);
      expect(store.login('cashier', 'cash1234'), isNull);
    } finally {
      await store.close();
    }
  });

  test('migrates a plaintext user on successful login and persists it', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = await AppStore.bootstrap(
      dataRepository: PrefsAppDataRepository(prefs),
    );
    try {
      final legacy = AppUser(
        userId: 'legacy',
        userNm: 'Legacy User',
        pwd: 'legacyPass',
        role: 'Cashier',
      );
      store.users.add(legacy);

      expect(store.login('legacy', 'wrong'), isNotNull);
      expect(PasswordHasher.isHashed(legacy.pwd), isFalse);
      expect(store.currentUser, isNull);

      expect(store.login('LEGACY', 'legacyPass'), isNull);
      expect(PasswordHasher.isHashed(legacy.pwd), isTrue);
      expect(PasswordHasher.verifyPassword('legacyPass', legacy.pwd), isTrue);
      await store.flush();
    } finally {
      await store.close();
    }

    final reopened = await AppStore.bootstrap(
      dataRepository: PrefsAppDataRepository(prefs),
    );
    try {
      expect(reopened.login('legacy', 'legacyPass'), isNull);
      final migrated = reopened.users.firstWhere(
        (user) => user.userId.toLowerCase() == 'legacy',
      );
      expect(PasswordHasher.isHashed(migrated.pwd), isTrue);
      expect(PasswordHasher.verifyPassword('legacyPass', migrated.pwd), isTrue);
    } finally {
      await reopened.close();
    }
  });

  test('never persists plaintext from create, update, or password change', ()
      async {
    final prefs = await SharedPreferences.getInstance();
    final store = await AppStore.bootstrap(
      dataRepository: PrefsAppDataRepository(prefs),
    );
    try {
      expect(store.login('admin', '1234'), isNull);
      final admin = store.currentUser!;
      expect(PasswordHasher.isHashed(admin.pwd), isTrue);
      expect(PasswordHasher.verifyPassword('1234', admin.pwd), isTrue);

      expect(
        store.addUser(
          AppUser(
            userId: 'auditor',
            userNm: 'Auditor',
            pwd: 'abcd',
            role: 'Manager',
          ),
        ),
        isNull,
      );
      final auditor = store.users.firstWhere(
        (user) => user.userId == 'auditor',
      );
      expect(PasswordHasher.isHashed(auditor.pwd), isTrue);
      expect(PasswordHasher.verifyPassword('abcd', auditor.pwd), isTrue);

      expect(
        store.addUser(
          AppUser(
            userId: 'short',
            userNm: 'Short Password',
            pwd: '123',
            role: 'Cashier',
          ),
        ),
        isNotNull,
      );

      expect(store.changePassword('1234', 'newpass'), isNull);
      expect(PasswordHasher.isHashed(admin.pwd), isTrue);
      expect(PasswordHasher.verifyPassword('newpass', admin.pwd), isTrue);
      expect(PasswordHasher.verifyPassword('1234', admin.pwd), isFalse);

      expect(
        store.updateUser(
          'auditor',
          AppUser(
            userId: 'AUDITOR',
            userNm: 'Auditor Renamed',
            pwd: auditor.pwd,
            role: 'Manager',
          ),
        ),
        isNull,
      );
      final renamed = store.users.firstWhere((user) => user.userId == 'AUDITOR');
      expect(PasswordHasher.isHashed(renamed.pwd), isTrue);
      expect(PasswordHasher.verifyPassword('abcd', renamed.pwd), isTrue);

      await store.flush();
      final persisted =
          jsonDecode(prefs.getString('iebm.users')!) as List<dynamic>;
      for (final entry in persisted) {
        final pwd = (entry as Map<String, dynamic>)['pwd'] as String;
        expect(PasswordHasher.isHashed(pwd), isTrue);
        expect(pwd, isNot('1234'));
      }

      store.logout();
      expect(store.login('admin', '1234'), isNotNull);
      expect(store.login('admin', 'newpass'), isNull);
      store.logout();
      expect(store.login('auditor', 'abcd'), isNull);
      expect(store.login('AUDITOR', 'abcd'), isNull);
    } finally {
      await store.close();
    }
  });
}
