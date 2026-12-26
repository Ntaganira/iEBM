import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/password_hasher.dart';
import '../../models/models.dart';
import 'app_data_repository.dart';

AppUser _securedUser(AppUser user) {
  final copy = AppUser.fromJson(user.toJson());
  if (!PasswordHasher.isHashed(copy.pwd)) {
    copy.pwd = PasswordHasher.hashPassword(copy.pwd);
  }
  return copy;
}

class PrefsAppDataRepository implements AppDataRepository {
  PrefsAppDataRepository(this._prefs);

  static const _kSettings = 'iebm.settings';
  static const _kUsers = 'iebm.users';
  static const _kCustomers = 'iebm.customers';
  static const _kSales = 'iebm.sales';
  static const _kQueue = 'iebm.vsdcQueue';
  static const _kMasterData = 'iebm.masterData.v1';
  static const _kRoles = 'iebm.roles.v1';

  final SharedPreferences _prefs;
  DeviceSettings? _settings;
  List<AppUser> _users = [];
  List<Customer> _customers = [];
  List<Sale> _sales = [];
  List<VsdcQueueEntry> _queue = [];
  MasterDataCatalog _masterData = const MasterDataCatalog();
  List<AppRole> _roles = [];
  Future<void> _tail = Future<void>.value();

  @override
  Future<void> init() async {
    _loadFromPrefs();
    var migrated = false;
    for (var i = 0; i < _users.length; i++) {
      if (!PasswordHasher.isHashed(_users[i].pwd)) {
        _users[i] = _securedUser(_users[i]);
        migrated = true;
      }
    }
    if (migrated) await _persistUsers();
  }

  void _loadFromPrefs() {
    _settings = _readMap(_kSettings, DeviceSettings.fromJson);
    _users = _readList(_kUsers, AppUser.fromJson) ?? [];
    _customers = _readList(_kCustomers, Customer.fromJson) ?? [];
    _sales = _readList(_kSales, Sale.fromJson) ?? [];
    _queue = _readList(_kQueue, VsdcQueueEntry.fromJson) ?? [];
    _masterData = _readMap(_kMasterData, MasterDataCatalog.fromJson) ??
        const MasterDataCatalog();
    _roles = _readList(_kRoles, AppRole.fromJson) ?? [];
  }

  T? _readMap<T>(String key, T Function(Map<String, dynamic>) fromJson) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  List<T>? _readList<T>(String key, T Function(Map<String, dynamic>) fromJson) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((entry) => fromJson(Map<String, dynamic>.from(entry)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> close() async {
    await _tail;
  }

  @override
  Future<AppDataSnapshot?> load() async {
    await _tail;
    final settings = _settings;
    if (settings == null) return null;
    return AppDataSnapshot(
      settings: DeviceSettings.fromJson(settings.toJson()),
      users: _users.map((user) => AppUser.fromJson(user.toJson())).toList(),
      customers: _customers
          .map((customer) => Customer.fromJson(customer.toJson()))
          .toList(),
      sales: _sales.map((sale) => Sale.fromJson(sale.toJson())).toList(),
      queue: _queue
          .map((entry) => VsdcQueueEntry.fromJson(entry.toJson()))
          .toList(),
      masterData: MasterDataCatalog.fromJson(_masterData.toJson()),
      roles: _roles.map((role) => AppRole.fromJson(role.toJson())).toList(),
    );
  }

  Future<void> _persistSettings() async {
    final settings = _settings;
    if (settings == null) return;
    await _prefs.setString(_kSettings, jsonEncode(settings.toJson()));
  }

  Future<void> _persistUsers() async {
    for (var i = 0; i < _users.length; i++) {
      _users[i] = _securedUser(_users[i]);
    }
    await _prefs.setString(
      _kUsers,
      jsonEncode(_users.map((user) => user.toJson()).toList()),
    );
  }

  Future<void> _persistCustomers() async {
    await _prefs.setString(
      _kCustomers,
      jsonEncode(_customers.map((customer) => customer.toJson()).toList()),
    );
  }

  Future<void> _persistSales() async {
    await _prefs.setString(
      _kSales,
      jsonEncode(_sales.map((sale) => sale.toJson()).toList()),
    );
  }

  Future<void> _persistQueue() async {
    await _prefs.setString(
      _kQueue,
      jsonEncode(_queue.map((entry) => entry.toJson()).toList()),
    );
  }

  Future<void> _persistMasterData() async {
    await _prefs.setString(_kMasterData, jsonEncode(_masterData.toJson()));
  }

  Future<void> _persistRoles() async {
    await _prefs.setString(
      _kRoles,
      jsonEncode(_roles.map((role) => role.toJson()).toList()),
    );
  }

  @override
  Future<void> saveSettings(DeviceSettings settings) => _enqueue(() async {
        _settings = DeviceSettings.fromJson(settings.toJson());
        await _persistSettings();
      });

  @override
  Future<void> saveUser(AppUser user, {String? previousUserId}) =>
      _enqueue(() async {
        final copy = _securedUser(user);
        final previous = (previousUserId ?? copy.userId).toLowerCase();
        _users.removeWhere(
          (existing) => existing.userId.toLowerCase() == previous,
        );
        final index = _users.indexWhere(
          (existing) => existing.userId.toLowerCase() == copy.userId.toLowerCase(),
        );
        if (index >= 0) {
          _users[index] = copy;
        } else {
          _users.add(copy);
        }
        await _persistUsers();
      });

  @override
  Future<void> deleteUser(String userId) => _enqueue(() async {
        final target = userId.toLowerCase();
        _users.removeWhere(
          (existing) => existing.userId.toLowerCase() == target,
        );
        await _persistUsers();
      });

  @override
  Future<void> saveCustomer(Customer customer, {String? previousCustNo}) =>
      _enqueue(() async {
        final copy = Customer.fromJson(customer.toJson());
        _customers.removeWhere(
          (existing) => existing.custNo == (previousCustNo ?? copy.custNo),
        );
        final index = _customers.indexWhere(
          (existing) => existing.custNo == copy.custNo,
        );
        if (index >= 0) {
          _customers[index] = copy;
        } else {
          _customers.add(copy);
        }
        await _persistCustomers();
      });

  @override
  Future<void> deleteCustomer(String custNo) => _enqueue(() async {
        _customers.removeWhere((existing) => existing.custNo == custNo);
        await _persistCustomers();
      });

  @override
  Future<void> saveSale(Sale sale) => _enqueue(() async {
        final copy = Sale.fromJson(sale.toJson());
        final index = _sales.indexWhere(
          (existing) => existing.invcNo == copy.invcNo,
        );
        if (index >= 0) {
          _sales[index] = copy;
        } else {
          _sales.add(copy);
        }
        await _persistSales();
      });

  @override
  Future<void> deleteSale(int invcNo) => _enqueue(() async {
        _sales.removeWhere((existing) => existing.invcNo == invcNo);
        _queue.removeWhere((existing) => existing.invcNo == invcNo);
        await _persistSales();
        await _persistQueue();
      });

  @override
  Future<void> saveVsdcQueueEntry(VsdcQueueEntry entry) => _enqueue(() async {
        final copy = VsdcQueueEntry.fromJson(entry.toJson());
        _queue.removeWhere(
          (existing) => existing.id == copy.id || existing.invcNo == copy.invcNo,
        );
        _queue.add(copy);
        _queue.sort((a, b) {
          final byCreated = a.createdAt.compareTo(b.createdAt);
          return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
        });
        await _persistQueue();
      });

  @override
  Future<void> deleteVsdcQueueEntry(int id) => _enqueue(() async {
        _queue.removeWhere(
          (existing) => existing.id == id || existing.invcNo == id,
        );
        await _persistQueue();
      });

  @override
  Future<void> saveMasterData(MasterDataCatalog catalog) => _enqueue(() async {
        _masterData = MasterDataCatalog.fromJson(catalog.toJson());
        await _persistMasterData();
      });

  @override
  Future<void> saveRoles(List<AppRole> roles) => _enqueue(() async {
        _roles = roles.map((role) => AppRole.fromJson(role.toJson())).toList();
        await _persistRoles();
      });

  @override
  Future<void> replaceAll(AppDataSnapshot snapshot) => _enqueue(() async {
        _settings = DeviceSettings.fromJson(snapshot.settings.toJson());
        _users = snapshot.users.map(_securedUser).toList();
        _customers = snapshot.customers
            .map((customer) => Customer.fromJson(customer.toJson()))
            .toList();
        _sales =
            snapshot.sales.map((sale) => Sale.fromJson(sale.toJson())).toList();
        final saleIds = _sales.map((sale) => sale.invcNo).toSet();
        _queue = snapshot.queue
            .map((entry) => VsdcQueueEntry.fromJson(entry.toJson()))
            .where((entry) => saleIds.contains(entry.invcNo))
            .toList();
        _masterData = MasterDataCatalog.fromJson(snapshot.masterData.toJson());
        _roles = snapshot.roles
            .map((role) => AppRole.fromJson(role.toJson()))
            .toList();
        await _persistSettings();
        await _persistUsers();
        await _persistCustomers();
        await _persistSales();
        await _persistQueue();
        await _persistMasterData();
        await _persistRoles();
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
}
