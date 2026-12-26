import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/app.dart';
import 'package:iebm/core/rbac/app_permissions.dart';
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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<AppStore> adminStore() async {
    final store = await AppStore.bootstrap();
    expect(store.login('admin', '1234'), isNull);
    return store;
  }

  test('bootstrap seeds built-in roles with scoped permissions', () async {
    final store = await AppStore.bootstrap();

    expect(store.roles.map((role) => role.id), [
      AppRole.administratorId,
      AppRole.managerId,
      AppRole.cashierId,
    ]);
    expect(store.roles.first.permissions, AppPermission.values.map((p) => p.key));
    expect(
      store.roleByIdentifier(AppRole.administratorId)!.hasPermission('roles.manage'),
      isTrue,
    );
    expect(
      store.roleByIdentifier(AppRole.managerId)!
          .hasPermission(AppPermission.usersManage.key),
      isFalse,
    );
    expect(
      store.roleByIdentifier(AppRole.cashierId)!
          .hasPermission(AppPermission.posUse.key),
      isTrue,
    );
    expect(store.roleByIdentifier('legacy-unknown'), isNull);
    expect(store.roleByIdentifier('admin')!.id, AppRole.administratorId);
    expect(store.roleByIdentifier('IT Admin')!.id, AppRole.managerId);

    expect(store.hasPermission(AppPermission.rolesManage), isTrue);
    expect(store.login('cashier', '1234'), isNull);
    expect(store.currentRole?.id, AppRole.cashierId);
    expect(store.hasPermission(AppPermission.posUse), isTrue);
    expect(store.hasPermission(AppPermission.settingsManage), isFalse);
    expect(store.hasPermission(AppPermission.itemsManage), isFalse);
  });

  test('role CRUD validates locks, uniqueness and persistence', () async {
    final store = await adminStore();

    expect(
      store.addRole(
        AppRole(
          id: '',
          name: 'Supervisor',
          description: 'Floor supervisor',
          permissions: [
            AppPermission.salesView.key,
            AppPermission.salesManage.key,
            AppPermission.salesView.key,
            'unknown.permission',
          ],
        ),
      ),
      isNull,
    );
    final supervisor = store.roles.firstWhere((role) => role.name == 'Supervisor');
    expect(supervisor.id, startsWith('role-'));
    expect(supervisor.permissions, [
      AppPermission.salesView.key,
      AppPermission.salesManage.key,
    ]);
    expect(
      store.addRole(AppRole(id: 'dup', name: 'supervisor')),
      'A role with this name already exists.',
    );

    expect(
      store.updateRole(
        supervisor.id,
        supervisor.copyWith(
          description: 'Lead',
          permissions: [AppPermission.salesView.key],
        ),
      ),
      isNull,
    );
    expect(
      store.roleByIdentifier(supervisor.id)!.permissions,
      [AppPermission.salesView.key],
    );

    expect(
      store.updateRole(
        AppRole.administratorId,
        AppRole(id: AppRole.administratorId, name: 'Admin', permissions: const []),
      ),
      contains('cannot be changed'),
    );
    expect(
      store.updateRole(
        AppRole.cashierId,
        AppRole(id: AppRole.cashierId, name: 'Till', permissions: const []),
      ),
      'System role names cannot be changed.',
    );
    expect(
      store.deleteRole(AppRole.cashierId),
      'System roles cannot be deleted.',
    );

    expect(
      store.addUser(
        AppUser(
          userId: 'lead',
          userNm: 'Lead',
          pwd: 'abcd',
          role: supervisor.id,
        ),
      ),
      isNull,
    );
    expect(store.users.firstWhere((u) => u.userId == 'lead').role, supervisor.id);
    expect(
      store.deleteRole(supervisor.id),
      'This role is assigned to one or more users.',
    );
    expect(store.deleteUser('lead'), isNull);
    expect(store.deleteRole(supervisor.id), isNull);
    expect(
      store.addRole(
        AppRole(
          id: 'role-auditor',
          name: 'Auditor',
          permissions: [AppPermission.salesView.key],
        ),
      ),
      isNull,
    );

    final restarted = await AppStore.bootstrap();
    expect(restarted.roleByIdentifier('supervisor'), isNull);
    expect(restarted.roleByIdentifier('role-auditor')!.name, 'Auditor');
    expect(
      restarted.roleByIdentifier('role-auditor')!.permissions,
      [AppPermission.salesView.key],
    );
    expect(restarted.roleByIdentifier(AppRole.cashierId), isNotNull);
  });

  test('role assignments enforce permissions and preserve the last role manager',
      () async {
    final store = await adminStore();

    expect(
      store.addRole(
        AppRole(
          id: 'role-super',
          name: 'Super',
          permissions: [
            AppPermission.rolesView.key,
            AppPermission.rolesManage.key,
            AppPermission.usersView.key,
            AppPermission.usersManage.key,
          ],
        ),
      ),
      isNull,
    );
    expect(
      store.addUser(
        AppUser(
          userId: 'root2',
          userNm: 'Second Admin',
          pwd: 'abcd',
          role: AppRole.administratorId,
        ),
      ),
      isNull,
    );

    expect(store.updateRole('role-super', AppRole(
      id: 'role-super',
      name: 'Super',
      permissions: [AppPermission.rolesView.key],
    )), isNull);

    expect(
      store.updateUser(
        'root2',
        AppUser(
          userId: 'root2',
          userNm: 'Second Admin',
          pwd: 'abcd',
          role: AppRole.cashierId,
        ),
      ),
      isNull,
    );
    expect(store.deleteUser('root2'), isNull);

    final limited = store.roles.firstWhere((role) => role.id == AppRole.cashierId);
    expect(
      store.updateRole(
        limited.id,
        limited.copyWith(permissions: [AppPermission.salesManage.key]),
      ),
      isNull,
    );
    expect(
      store.roleByIdentifier(AppRole.cashierId)!.permissions,
      [AppPermission.salesManage.key],
    );
  });

  test('signed-in cashier is blocked from privileged stores and management',
      () async {
    final store = await AppStore.bootstrap();
    expect(store.login('cashier', '1234'), isNull);

    final settingsBefore = store.settings.tin;
    store.updateSettings(store.settings.copyWith(tin: '000111222'));
    expect(store.settings.tin, settingsBefore);
    expect(store.addRole(AppRole(id: 'x', name: 'X')), isNotNull);
    expect(
      store.updateRole(
        AppRole.cashierId,
        AppRole(id: AppRole.cashierId, name: 'Cashier', permissions: const []),
      ),
      isNotNull,
    );
    expect(
      store.addUser(
        AppUser(userId: 'x', userNm: 'X', pwd: '1234', role: AppRole.cashierId),
      ),
      isNotNull,
    );
    expect(
      store.addCustomer(Customer(custNo: '99', custTin: '999', custNm: 'Blocked')),
      isNotNull,
    );
    expect(
      store.addItem(
        Item(
          itemCd: 'BLOCKED1',
          itemNm: 'Blocked',
          itemClsCd: '5020230601',
          dftPrc: 100,
        ),
      ),
      isNotNull,
    );
    expect(store.issueCreditNote(store.sales.first.invcNo), isNull);
    expect(store.sendToRra(), 0);
    expect(store.deleteSale(store.sales.last.invcNo), isNotNull);
    expect(store.modifySale(
      store.sales.last.invcNo,
      customer: store.customers.first,
      pmtTyCd: '01',
      remark: '',
    ), isFalse);
  });

  test('SQLite repository persists roles across replaceAll and saveRoles', () async {
    ffi.sqfliteFfiInit();
    final tempDir = await Directory.systemTemp.createTemp('iebm_rbac_test_');
    final repo = SqliteAppDataRepository(
      databasePath: p.join(tempDir.path, 'rbac.db'),
    );
    try {
      await repo.init();
      final custom = AppRole(
        id: 'role-auditor',
        name: 'Auditor',
        permissions: [AppPermission.salesView.key],
      );
      await repo.replaceAll(
        AppDataSnapshot(
          settings: DemoSeed.settings(),
          users: const [],
          customers: const [],
          sales: const [],
          roles: DemoSeed.roles(),
        ),
      );
      final seeded = await repo.load();
      expect(
        seeded!.roles.map((role) => role.id),
        [AppRole.administratorId, AppRole.managerId, AppRole.cashierId],
      );

      await repo.saveRoles([...DemoSeed.roles(), custom]);
      final updated = await repo.load();
      expect(updated!.roles.map((role) => role.id), contains('role-auditor'));
      expect(
        updated.roles.firstWhere((role) => role.id == 'role-auditor').permissions,
        [AppPermission.salesView.key],
      );
    } finally {
      await repo.close();
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('admin creates a role from the Roles & Permissions page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('admin', '1234'), isNull);

    await tester.pumpWidget(IebmApp(store: store));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Roles & Permissions'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('User Management'), findsOneWidget);
    expect(find.text('Administrator'), findsOneWidget);
    expect(find.text('Cashier'), findsOneWidget);

    await tester.tap(find.text('New Role'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('New Role'), findsWidgets);
    await tester.enterText(
      find.byKey(const ValueKey('role-name-input')),
      'Floor Lead',
    );
    await tester.tap(find.byKey(const ValueKey('role-permission-sales.view')));
    await tester.tap(find.byKey(const ValueKey('role-permission-sales.manage')));
    await tester.pump();
    await tester.tap(find.text('Create Role'));
    await tester.pump(const Duration(milliseconds: 300));

    final role = store.roleByIdentifier('floor lead');
    expect(role, isNotNull);
    expect(role!.permissions, [
      AppPermission.salesView.key,
      AppPermission.salesManage.key,
    ]);
    expect(find.text('Floor Lead'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('cashier shell hides administration navigation', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await tester.runAsync(AppStore.bootstrap);
    expect(store, isNotNull);
    expect(store!.login('cashier', '1234'), isNull);

    await tester.pumpWidget(IebmApp(store: store));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Environment'), findsOneWidget);
    expect(find.text('User Management'), findsNothing);
    expect(find.text('Roles & Permissions'), findsNothing);
    expect(find.text('System Setting'), findsNothing);
    expect(find.text('POS Configuration'), findsNothing);
    expect(find.text('Currency Management'), findsNothing);
    expect(find.text('Change Password'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
