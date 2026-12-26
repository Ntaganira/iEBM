import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/rbac/app_permissions.dart';
import '../core/utils/formatters.dart';
import '../core/utils/password_hasher.dart';
import '../core/utils/tax_engine.dart';
import '../models/models.dart';
import 'demo_seed.dart';
import 'products/product_repository.dart';
import 'products/product_repository_factory.dart';
import 'products/product_repository_prefs.dart';
import 'products/product_search.dart';
import 'store/app_data_repository.dart';
import 'store/app_data_repository_factory.dart';
import 'store/app_data_repository_prefs.dart';
import 'vsdc/vsdc_client.dart';

/// Application store: session, taxpayer settings, master data, sales ledger
/// and local persistence. The online VSDC upload queue lands behind the same
/// repository surface in the next phase.
class AppStore extends ChangeNotifier {
  AppStore._(
    this._prefs,
    this._vsdcClient,
    this._vsdcRetryBaseDelay,
    this._vsdcClock,
  );

  final SharedPreferences _prefs;
  final VsdcClient _vsdcClient;
  final Duration _vsdcRetryBaseDelay;
  final DateTime Function() _vsdcClock;

  static const _kSession = 'iebm.session.userId';
  static const _kSettings = 'iebm.settings';
  static const _kUsers = 'iebm.users';
  static const _kItems = 'iebm.items';
  static const _kProductsMigrated = 'iebm.products.migrated';
  static const _kCustomers = 'iebm.customers';
  static const _kSales = 'iebm.sales';
  static const _kLocationsSeeded = 'iebm.locations.seeded';

  static const String defaultLocationColorHex = '#0B295B';
  static const String defaultLocationColorName = 'Navy';
  static const List<({String hex, String name})> locationPalette = [
    (hex: '#1E9E6A', name: 'Emerald'),
    (hex: '#6B46C1', name: 'Purple'),
    (hex: '#2563EB', name: 'Blue'),
    (hex: '#0B295B', name: 'Navy'),
    (hex: '#D97706', name: 'Amber'),
    (hex: '#DC2626', name: 'Red'),
    (hex: '#0D9488', name: 'Teal'),
    (hex: '#DB2777', name: 'Pink'),
    (hex: '#64748B', name: 'Slate'),
  ];

  ProductRepository? _productRepository;
  bool _productsReady = false;
  AppDataRepository? _dataRepository;

  static const Set<String> _classificationStopWords = {
    'the',
    'and',
    'for',
    'with',
    'pack',
    'pcs',
    'new',
    'fresh',
    'product',
    'item',
  };

  static const List<String> statusFilters = [
    'All',
    'Approved',
    'Pending',
    'Credit Note',
    'Canceled',
  ];

  DeviceSettings settings = DemoSeed.settings();
  List<AppUser> users = [];
  List<AppRole> roles = [];
  List<Item> items = [];
  List<ItemClassification> itemClassifications = [];
  List<StorageLocation> storageLocations = [];
  final Map<String, List<ProductImage>> _imagesByItem = {};
  final Map<String, List<ProductLocation>> _allocationsByItem = {};
  List<Customer> customers = [];
  List<Sale> sales = [];
  List<VsdcQueueEntry> vsdcQueue = [];
  MasterDataCatalog masterData = const MasterDataCatalog();
  bool _vsdcSyncing = false;
  bool _coreReady = false;
  bool _closing = false;
  Timer? _vsdcRetryTimer;
  Future<void> _vsdcTail = Future<void>.value();
  AppUser? currentUser;

  final List<Purchase> purchases = DemoSeed.purchases();
  final List<ImportItem> imports = DemoSeed.imports();
  final List<CodeEntry> codes = DemoSeed.codes();

  static Future<AppStore> bootstrap({
    ProductRepository? productRepository,
    AppDataRepository? dataRepository,
    VsdcClient? vsdcClient,
    Duration vsdcRetryBaseDelay = const Duration(minutes: 1),
    DateTime Function()? vsdcClock,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore._(
      prefs,
      vsdcClient ?? VsdcClient(),
      vsdcRetryBaseDelay,
      vsdcClock ?? DateTime.now,
    );
    await store._bootstrapProducts(productRepository);
    await store._bootstrapCoreData(dataRepository);
    return store;
  }

  Future<void> flush() async {
    await _vsdcTail;
    await _dataRepository?.flush();
    await _productRepository?.flush();
  }

  Future<void> close() async {
    _closing = true;
    _coreReady = false;
    _cancelVsdcTimer();
    await flush();
    _cancelVsdcTimer();
    await _dataRepository?.close();
    await _productRepository?.close();
  }

  Future<void> _bootstrapProducts(ProductRepository? injected) async {
    ProductRepository repo;
    if (injected != null) {
      await injected.init();
      repo = injected;
    } else {
      repo = createProductRepository(_prefs);
      try {
        await repo.init();
      } catch (error) {
        debugPrint(
          'SQLite product storage unavailable, using local preferences: $error',
        );
        repo = PrefsProductRepository(_prefs);
        await repo.init();
      }
    }
    await _migrateAndLoadProducts(repo);
    _productRepository = repo;
    _productsReady = true;
    try {
      final loaded = await repo.loadClassifications();
      itemClassifications = loaded.isEmpty
          ? DemoSeed.itemClassifications()
          : loaded;
    } catch (error) {
      debugPrint('Item classifications unavailable, using built-in catalog: $error');
      itemClassifications = DemoSeed.itemClassifications();
    }
    await _loadCatalogExtras(repo);
  }

  Future<void> _loadCatalogExtras(ProductRepository repo) async {
    storageLocations = [];
    _imagesByItem.clear();
    _allocationsByItem.clear();
    var seedAllocations = false;
    try {
      final storedLocations = await repo.loadLocations();
      if (storedLocations.isNotEmpty) {
        storageLocations = storedLocations;
        if (_prefs.getBool(_kLocationsSeeded) != true) {
          await _prefs.setBool(_kLocationsSeeded, true);
          seedAllocations = true;
        }
      } else if (_prefs.getBool(_kLocationsSeeded) != true) {
        storageLocations = List<StorageLocation>.of(DemoSeed.storageLocations());
        for (final location in storageLocations) {
          await repo.saveLocation(location);
        }
        await _prefs.setBool(_kLocationsSeeded, true);
        seedAllocations = true;
      }
    } catch (error) {
      debugPrint('Storage locations unavailable, using built-in demo tree: $error');
      if (storageLocations.isEmpty) {
        storageLocations = List<StorageLocation>.of(DemoSeed.storageLocations());
        seedAllocations = true;
      }
    }
    try {
      final images = await repo.loadImages();
      for (final image in images) {
        final key = _itemKey(image.itemCd);
        if (key.isEmpty) continue;
        (_imagesByItem[key] ??= []).add(image);
      }
      for (final entry in _imagesByItem.entries) {
        entry.value.sort((a, b) {
          final byOrder = a.sortOrder.compareTo(b.sortOrder);
          if (byOrder != 0) return byOrder;
          return a.id.compareTo(b.id);
        });
      }
    } catch (error) {
      debugPrint('Product images unavailable: $error');
    }
    try {
      final allocations = await repo.loadProductLocations();
      for (final allocation in allocations) {
        final key = _itemKey(allocation.itemCd);
        if (key.isEmpty) continue;
        (_allocationsByItem[key] ??= []).add(allocation);
      }
      if (_allocationsByItem.isEmpty && seedAllocations) {
        await _seedDemoAllocations(repo);
      }
    } catch (error) {
      debugPrint('Product location allocations unavailable: $error');
    }
  }

  Future<void> _seedDemoAllocations(ProductRepository repo) async {
    final locationIds = storageLocations.map((location) => location.id).toSet();
    if (locationIds.isEmpty) return;
    final demo = DemoSeed.productLocationQuantities();
    for (final item in items) {
      final weights = demo[item.itemCd];
      if (weights == null) continue;
      final filtered = <MapEntry<String, double>>[
        for (final entry in weights.entries)
          if (locationIds.contains(entry.key) && entry.value > 0) entry,
      ];
      if (filtered.isEmpty) continue;
      final totalWeight = filtered.fold<double>(0, (sum, e) => sum + e.value);
      if (totalWeight <= 0 || item.stock <= 0) continue;
      final allocations = <ProductLocation>[];
      var remaining = item.stock;
      for (var i = 0; i < filtered.length; i++) {
        final entry = filtered[i];
        final isLast = i == filtered.length - 1;
        final raw = item.stock * entry.value / totalWeight;
        final qty = isLast
            ? ((remaining * 100).round() / 100)
            : ((raw * 100).round() / 100);
        remaining = ((remaining - qty) * 100).round() / 100;
        if (qty <= 0) continue;
        allocations.add(
          ProductLocation(
            itemCd: item.itemCd,
            locationId: entry.key,
            quantity: qty,
          ),
        );
      }
      if (allocations.isEmpty) continue;
      _allocationsByItem[_itemKey(item.itemCd)] = allocations;
      try {
        await repo.saveProductLocations(item.itemCd, allocations);
      } catch (error) {
        debugPrint('Failed to seed demo allocations for ${item.itemCd}: $error');
      }
    }
  }

  Future<void> _migrateAndLoadProducts(ProductRepository repo) async {
    final stored = await repo.loadAll();
    if (stored.isNotEmpty) {
      items = stored;
      if (_prefs.getBool(_kProductsMigrated) != true) {
        await _prefs.setBool(_kProductsMigrated, true);
      }
      return;
    }
    if (_prefs.getBool(_kProductsMigrated) == true) {
      items = [];
      return;
    }
    final legacy = _readList(_kItems, Item.fromJson) ?? DemoSeed.items();
    items = legacy;
    await repo.replaceAll(items);
    await _prefs.setBool(_kProductsMigrated, true);
    await _prefs.remove(_kItems);
  }

  Future<void> _bootstrapCoreData(AppDataRepository? injected) async {
    AppDataRepository repo;
    if (injected != null) {
      await injected.init();
      repo = injected;
    } else {
      repo = createAppDataRepository(_prefs);
      try {
        await repo.init();
      } catch (error) {
        debugPrint(
          'SQLite application storage unavailable, using local preferences: $error',
        );
        repo = PrefsAppDataRepository(_prefs);
        await repo.init();
      }
    }
    _dataRepository = repo;
    await _loadCoreData(repo);
  }

  Future<void> _loadCoreData(AppDataRepository repo) async {
    final stored = await repo.load();
    if (stored != null) {
      settings = stored.settings;
      users = stored.users;
      customers = stored.customers;
      sales = stored.sales;
      masterData = stored.masterData;
      roles = stored.roles;
      if (roles.isEmpty) {
        roles = DemoSeed.roles();
        await repo.saveRoles(roles);
      }
      if (!masterData.seeded) {
        masterData = DemoSeed.masterData();
        await repo.saveMasterData(masterData);
      }
      vsdcQueue = stored.queue
          .map((entry) => VsdcQueueEntry.fromJson(entry.toJson()))
          .toList();
      await _migrateLegacyPasswords(persist: repo);
      _restoreSession();
      await _reconcileVsdcQueue();
      _coreReady = true;
      _startVsdcSyncIfNeeded();
      return;
    }
    final legacySettings = _readMap(_kSettings, DeviceSettings.fromJson);
    final legacyUsers = _readList(_kUsers, AppUser.fromJson);
    final legacyCustomers = _readList(_kCustomers, Customer.fromJson);
    final legacySales = _readList(_kSales, Sale.fromJson);
    final hasLegacy = legacySettings != null ||
        legacyUsers != null ||
        legacyCustomers != null ||
        legacySales != null;
    settings = legacySettings ?? DemoSeed.settings();
    users = legacyUsers ?? DemoSeed.users();
    customers = legacyCustomers ?? DemoSeed.customers();
    sales = legacySales ?? [];
    masterData = DemoSeed.masterData();
    roles = DemoSeed.roles();
    if (!hasLegacy || legacySales == null) {
      _seedDemoSales();
    }
    await _migrateLegacyPasswords();
    _restoreSession();
    await _reconcileVsdcQueue(persist: false);
    await repo.replaceAll(
      AppDataSnapshot(
        settings: settings,
        users: users,
        customers: customers,
        sales: sales,
        queue: vsdcQueue,
        masterData: masterData,
        roles: roles,
      ),
    );
    await repo.flush();
    _coreReady = true;
    _startVsdcSyncIfNeeded();
  }

  Future<void> _migrateLegacyPasswords({AppDataRepository? persist}) async {
    for (final user in users) {
      if (PasswordHasher.isHashed(user.pwd)) continue;
      user.pwd = PasswordHasher.hashPassword(user.pwd);
      if (persist != null) {
        await persist.saveUser(user);
      }
    }
  }

  void _restoreSession() {
    currentUser = null;
    final sessionId = _prefs.getString(_kSession);
    if (sessionId == null) return;
    for (final user in users) {
      if (user.userId.toLowerCase() == sessionId.toLowerCase()) {
        currentUser = user;
        break;
      }
    }
  }

  void _seedDemoSales() {
    if (customers.isEmpty || items.isEmpty) return;
    Customer customer(String custNo) => customers.firstWhere(
          (c) => c.custNo == custNo,
          orElse: () => customers.first,
        );
    Item item(String code) => items.firstWhere(
          (i) => i.itemCd == code,
          orElse: () => items.first,
        );

    final first = createSale(
      customer: customer('2'),
      drafts: [
        SaleDraft(item: item('RW1010101000001'), qty: 2),
        SaleDraft(item: item('RW1010102000001'), qty: 3),
      ],
      pmtTyCd: '01',
      remark: 'Counter sale',
    );
    first.sent = true;
    first.sentDt = nowStamp();
    first.salesSttsCd = '02';
    first.cfmDt = first.regDt;

    createSale(
      customer: customer('1'),
      drafts: [
        SaleDraft(item: item('RW1010105000001'), qty: 1),
        SaleDraft(item: item('RW1010104000001'), qty: 2),
      ],
      pmtTyCd: '01',
      remark: 'Pending VSDC submission',
    );

    settings = settings.copyWith(lastRcptNo: sales.length);
    _persistSettings();
    for (final sale in sales) {
      _persistSale(sale);
    }
  }

  // ---------------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------------

  void _persistSettings() {
    final repo = _dataRepository;
    if (repo == null) return;
    final snapshot = DeviceSettings.fromJson(settings.toJson());
    unawaited(
      repo.saveSettings(snapshot).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist settings: $error');
            },
          ),
    );
  }

  void _persistUser(AppUser user, {String? previousUserId}) {
    final repo = _dataRepository;
    if (repo == null) return;
    if (!PasswordHasher.isHashed(user.pwd)) {
      user.pwd = PasswordHasher.hashPassword(user.pwd);
    }
    final snapshot = AppUser.fromJson(user.toJson());
    unawaited(
      repo
          .saveUser(snapshot, previousUserId: previousUserId)
          .then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist user ${snapshot.userId}: $error');
            },
          ),
    );
  }

  void _persistDeleteUser(String userId) {
    final repo = _dataRepository;
    if (repo == null) return;
    unawaited(
      repo.deleteUser(userId).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to delete user $userId: $error');
            },
          ),
    );
  }

  void _persistRoles() {
    final repo = _dataRepository;
    if (repo == null) return;
    final snapshot = roles
        .map((role) => AppRole.fromJson(role.toJson()))
        .toList();
    unawaited(
      repo.saveRoles(snapshot).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist roles: $error');
            },
          ),
    );
  }

  void _persistCustomer(Customer customer, {String? previousCustNo}) {
    final repo = _dataRepository;
    if (repo == null) return;
    final snapshot = Customer.fromJson(customer.toJson());
    unawaited(
      repo
          .saveCustomer(snapshot, previousCustNo: previousCustNo)
          .then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist customer ${snapshot.custNo}: $error');
            },
          ),
    );
  }

  void _persistDeleteCustomer(String custNo) {
    final repo = _dataRepository;
    if (repo == null) return;
    unawaited(
      repo.deleteCustomer(custNo).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to delete customer $custNo: $error');
            },
          ),
    );
  }

  void _persistSale(Sale sale) {
    final repo = _dataRepository;
    if (repo == null) return;
    final snapshot = Sale.fromJson(sale.toJson());
    unawaited(
      repo.saveSale(snapshot).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist invoice ${snapshot.invcNo}: $error');
            },
          ),
    );
  }

  void _persistDeleteSale(int invcNo) {
    final repo = _dataRepository;
    if (repo == null) return;
    unawaited(
      repo.deleteSale(invcNo).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to delete invoice $invcNo: $error');
            },
          ),
    );
  }

  void _persistQueueEntry(VsdcQueueEntry entry) {
    final repo = _dataRepository;
    if (repo == null) return;
    final snapshot = VsdcQueueEntry.fromJson(entry.toJson());
    unawaited(
      repo.saveVsdcQueueEntry(snapshot).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint(
                'Failed to persist VSDC queue entry ${snapshot.invcNo}: $error',
              );
            },
          ),
    );
  }

  void _persistDeleteQueueEntry(int id) {
    final repo = _dataRepository;
    if (repo == null) return;
    unawaited(
      repo.deleteVsdcQueueEntry(id).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to delete VSDC queue entry $id: $error');
            },
          ),
    );
  }

  void _persistMasterData() {
    final repo = _dataRepository;
    if (repo == null) return;
    final snapshot = MasterDataCatalog.fromJson(masterData.toJson());
    unawaited(
      repo.saveMasterData(snapshot).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist master data: $error');
            },
          ),
    );
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');

  static String _formatWireStamp(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}'
      '${_twoDigits(value.month)}'
      '${_twoDigits(value.day)}'
      '${_twoDigits(value.hour)}'
      '${_twoDigits(value.minute)}'
      '${_twoDigits(value.second)}';

  String _stampNow() => _formatWireStamp(_vsdcClock());

  Duration _retryDelay(int retryCount) {
    if (retryCount <= 0) return Duration.zero;
    final exponent = (retryCount - 1).clamp(0, 10);
    final scaled = _vsdcRetryBaseDelay.inMilliseconds * (1 << exponent);
    const cap = 30 * 60 * 1000;
    return Duration(milliseconds: scaled > cap ? cap : scaled);
  }

  bool _isQueueEntryDue(VsdcQueueEntry entry) {
    final delay = _retryDelay(entry.retryCount);
    if (delay <= Duration.zero) return true;
    final updated = parseStamp(entry.updatedAt);
    if (updated == null) return true;
    return !_vsdcClock().isBefore(updated.add(delay));
  }

  VsdcQueueEntry _createQueueEntry(Sale sale) {
    final stamp = _stampNow();
    return VsdcQueueEntry(
      id: sale.invcNo,
      invcNo: sale.invcNo,
      endpoint: vsdcSalesEndpoint,
      payloadJson: jsonEncode(
        buildVsdcSalePayload(
          sale: sale,
          settings: settings,
          user: currentUser,
        ),
      ),
      createdAt: stamp,
      updatedAt: stamp,
    );
  }

  VsdcQueueEntry? queueEntryForSale(int invcNo) {
    for (final entry in vsdcQueue) {
      if (entry.invcNo == invcNo) return entry;
    }
    return null;
  }

  VsdcQueueEntry _ensureQueueEntry(Sale sale) {
    final existing = queueEntryForSale(sale.invcNo);
    if (existing != null) return existing;
    final entry = _createQueueEntry(sale);
    vsdcQueue.add(entry);
    _sortQueue();
    return entry;
  }

  void _enqueueSaleForVsdc(Sale sale) {
    final entry = _ensureQueueEntry(sale);
    _persistQueueEntry(entry);
  }

  void _sortQueue() {
    vsdcQueue.sort((a, b) {
      final byCreated = a.createdAt.compareTo(b.createdAt);
      if (byCreated != 0) return byCreated;
      return a.id.compareTo(b.id);
    });
  }

  Future<void> _reconcileVsdcQueue({bool persist = true}) async {
    final now = _stampNow();
    final existing = <int, VsdcQueueEntry>{
      for (final entry in vsdcQueue) entry.invcNo: entry,
    };
    final orderedSales = sales.reversed.toList();
    final next = <VsdcQueueEntry>[];
    for (final sale in orderedSales) {
      final entry = existing.remove(sale.invcNo);
      if (entry == null) {
        if (sale.sent) continue;
        final created = _createQueueEntry(sale);
        next.add(created);
        if (persist) _persistQueueEntry(created);
        continue;
      }
      var changed = false;
      if (sale.sent) {
        if (entry.status != VsdcQueueStatus.synced ||
            entry.retryCount != 0 ||
            entry.lastError.isNotEmpty) {
          entry.status = VsdcQueueStatus.synced;
          entry.retryCount = 0;
          entry.lastError = '';
          changed = true;
        }
      } else {
        final previousStatus = entry.status;
        if (previousStatus == VsdcQueueStatus.synced ||
            previousStatus == VsdcQueueStatus.inFlight) {
          entry.status = VsdcQueueStatus.pending;
          if (previousStatus == VsdcQueueStatus.synced) entry.retryCount = 0;
          changed = true;
        }
        if (entry.payloadJson.trim().isEmpty) {
          entry.payloadJson = jsonEncode(
            buildVsdcSalePayload(
              sale: sale,
              settings: settings,
              user: currentUser,
            ),
          );
          changed = true;
        }
      }
      if (changed) {
        entry.updatedAt = now;
        if (persist) _persistQueueEntry(entry);
      }
      next.add(entry);
    }
    for (final orphan in existing.values) {
      if (persist) _persistDeleteQueueEntry(orphan.id);
    }
    vsdcQueue = next;
    _sortQueue();
  }

  bool _refreshQueuePayload(Sale sale, {bool resetFailed = false}) {
    final entry = _ensureQueueEntry(sale);
    if (entry.status == VsdcQueueStatus.inFlight) return false;
    var changed = false;
    final payload = jsonEncode(
      buildVsdcSalePayload(
        sale: sale,
        settings: settings,
        user: currentUser,
      ),
    );
    if (entry.payloadJson != payload) {
      entry.payloadJson = payload;
      changed = true;
    }
    if (resetFailed && entry.status == VsdcQueueStatus.failed) {
      entry.status = VsdcQueueStatus.pending;
      entry.retryCount = 0;
      entry.lastError = '';
      changed = true;
    }
    if (changed) {
      entry.updatedAt = _stampNow();
      _persistQueueEntry(entry);
    }
    return true;
  }

  void _refreshQueueForSettings() {
    for (final entry in vsdcQueue) {
      final sale = saleByInvc(entry.invcNo);
      if (sale == null || sale.sent) continue;
      _refreshQueuePayload(sale, resetFailed: true);
    }
  }

  String? _vsdcConfigError() {
    final url = settings.serverUrl.trim();
    if (url.isEmpty) return 'VSDC server URL is not configured.';
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return 'Enter a valid VSDC server URL.';
    }
    if (settings.tin.trim().isEmpty) return 'Taxpayer TIN is not configured.';
    if (settings.cmcKey.trim().isEmpty) return 'CMC key is not configured.';
    return null;
  }

  bool _settingsRequireVsdcRetry(DeviceSettings previous, DeviceSettings next) =>
      previous.tin.trim() != next.tin.trim() ||
      previous.bhfId.trim() != next.bhfId.trim() ||
      previous.deviceSerial.trim() != next.deviceSerial.trim() ||
      previous.serverUrl.trim() != next.serverUrl.trim() ||
      previous.cmcKey.trim() != next.cmcKey.trim() ||
      previous.demoMode != next.demoMode;

  void _cancelVsdcTimer() {
    _vsdcRetryTimer?.cancel();
    _vsdcRetryTimer = null;
  }

  void _scheduleVsdcRetry() {
    _cancelVsdcTimer();
    if (settings.demoMode || _closing || !_coreReady) return;
    final now = _vsdcClock();
    DateTime? earliest;
    for (final entry in vsdcQueue) {
      if (entry.status != VsdcQueueStatus.pending) continue;
      final updated = parseStamp(entry.updatedAt) ?? now;
      final due = updated.add(_retryDelay(entry.retryCount));
      if (earliest == null || due.isBefore(earliest)) earliest = due;
    }
    if (earliest == null) return;
    final diff = earliest.difference(now);
    final wait = diff.isNegative ? Duration.zero : diff;
    _vsdcRetryTimer = Timer(wait, () {
      _vsdcRetryTimer = null;
      unawaited(_runAutoVsdcSync());
    });
  }

  void _startVsdcSyncIfNeeded() {
    if (!_coreReady || _closing || settings.demoMode) return;
    unawaited(_runAutoVsdcSync());
  }

  Future<VsdcSyncSummary> _runAutoVsdcSync() =>
      syncPendingVsdc(includeFailed: false, force: false);

  Future<T> _enqueueVsdc<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    final next = _vsdcTail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    _vsdcTail = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return completer.future;
  }

  void _saveItems() {
    final repo = _productRepository;
    if (!_productsReady || repo == null) return;
    final snapshot = items.map((item) => Item.fromJson(item.toJson())).toList();
    unawaited(
      repo.replaceAll(snapshot).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist product stock changes: $error');
            },
          ),
    );
  }

  void _persistUpsert(Item item, {String? previousItemCd}) {
    final repo = _productRepository;
    if (!_productsReady || repo == null) return;
    final snapshot = Item.fromJson(item.toJson());
    unawaited(
      repo.save(snapshot, previousItemCd: previousItemCd).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist product ${snapshot.itemCd}: $error');
            },
          ),
    );
  }

  void _persistDelete(String itemCd) {
    final repo = _productRepository;
    if (!_productsReady || repo == null) return;
    unawaited(
      repo.delete(itemCd).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to delete product $itemCd: $error');
            },
          ),
    );
  }

  void _persistLocation(StorageLocation location, {bool delete = false}) {
    final repo = _productRepository;
    if (!_productsReady || repo == null) return;
    final action = delete
        ? repo.deleteLocation(location.id)
        : repo.saveLocation(StorageLocation.fromJson(location.toJson()));
    unawaited(
      action.then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist location ${location.id}: $error');
            },
          ),
    );
  }

  void _persistImages(String itemCd, List<ProductImage> images) {
    final repo = _productRepository;
    if (!_productsReady || repo == null) return;
    final snapshot =
        images.map((image) => ProductImage.fromJson(image.toJson())).toList();
    unawaited(
      repo.saveImages(itemCd, snapshot).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist images for $itemCd: $error');
            },
          ),
    );
  }

  void _persistAllocations(String itemCd, List<ProductLocation> allocations) {
    final repo = _productRepository;
    if (!_productsReady || repo == null) return;
    final snapshot = allocations
        .map((allocation) => ProductLocation.fromJson(allocation.toJson()))
        .toList();
    unawaited(
      repo.saveProductLocations(itemCd, snapshot).then<void>(
            (_) {},
            onError: (Object error, StackTrace stack) {
              debugPrint('Failed to persist allocations for $itemCd: $error');
            },
          ),
    );
  }

  static String _itemKey(String itemCd) => itemCd.trim().toLowerCase();

  Map<String, dynamic>? _readRawMap(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  T? _readMap<T>(String key, T Function(Map<String, dynamic>) fromJson) {
    final raw = _readRawMap(key);
    return raw == null ? null : fromJson(raw);
  }

  List<T>? _readList<T>(String key, T Function(Map<String, dynamic>) fromJson) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((e) => fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Session
  // ---------------------------------------------------------------------------

  String? login(String userId, String password) {
    final id = userId.trim();
    if (id.isEmpty) return 'Please enter your User ID.';
    if (password.isEmpty) return 'Please enter your password.';
    AppUser? match;
    for (final user in users) {
      if (user.userId.toLowerCase() == id.toLowerCase()) {
        match = user;
        break;
      }
    }
    if (match == null) return 'Unknown user ID. Check your credentials and try again.';
    if (!match.useYn) return 'This user is disabled. Contact the administrator.';
    final storedPassword = match.pwd;
    if (!PasswordHasher.verifyPassword(password, storedPassword)) {
      return 'Incorrect password. Please try again.';
    }
    if (!PasswordHasher.isHashed(storedPassword)) {
      match.pwd = PasswordHasher.hashPassword(password);
      _persistUser(match);
    }
    currentUser = match;
    _prefs.setString(_kSession, match.userId);
    notifyListeners();
    _startVsdcSyncIfNeeded();
    return null;
  }

  void logout() {
    currentUser = null;
    _prefs.remove(_kSession);
    _cancelVsdcTimer();
    notifyListeners();
  }

  String? changePassword(String currentPwd, String newPwd) {
    final user = currentUser;
    if (user == null) return 'No signed-in user.';
    if (!PasswordHasher.verifyPassword(currentPwd, user.pwd)) {
      return 'Current password is incorrect.';
    }
    if (newPwd.length < 4) return 'New password must be at least 4 characters.';
    if (newPwd == currentPwd) {
      return 'New password must be different from the current password.';
    }
    user.pwd = PasswordHasher.hashPassword(newPwd);
    _persistUser(user);
    notifyListeners();
    return null;
  }

  void updateSettings(DeviceSettings updated) {
    if (!hasPermission(AppPermission.settingsManage)) return;
    final previous = settings;
    settings = updated;
    _persistSettings();
    if (_settingsRequireVsdcRetry(previous, updated)) {
      _refreshQueueForSettings();
      if (updated.demoMode) {
        _cancelVsdcTimer();
      } else {
        unawaited(syncPendingVsdc(includeFailed: true, force: true));
      }
    } else if (updated.demoMode) {
      _cancelVsdcTimer();
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Sales
  // ---------------------------------------------------------------------------

  Sale? saleByInvc(int? invcNo) {
    if (invcNo == null) return null;
    for (final sale in sales) {
      if (sale.invcNo == invcNo) return sale;
    }
    return null;
  }

  /// Finds the customer record behind an invoice so documents can include
  /// contact details captured at sale time.
  Customer? customerForSale(Sale sale) {
    for (final customer in customers) {
      if (customer.custTin == sale.custTin && customer.custNm == sale.custNm) {
        return customer;
      }
    }
    if (sale.custTin.isNotEmpty) {
      for (final customer in customers) {
        if (customer.custTin == sale.custTin) return customer;
      }
    }
    return null;
  }

  Sale _buildSale({
    required Customer customer,
    required List<SaleDraft> drafts,
    required String pmtTyCd,
    required int invcNo,
    String remark = '',
    String rcptTyCd = 'S',
    int orgInvcNo = 0,
  }) {
    final now = nowStamp();
    final taxLines = <({String taxType, TaxLine line})>[];
    final saleItems = <SaleItem>[];
    final payment = paymentMethodByCode(pmtTyCd);
    final invoiceType = invoiceTypeByCode(rcptTyCd);
    final currency = activeCurrencies.firstWhere(
      (entry) => entry.code.toUpperCase() == 'RWF',
      orElse: () => activeCurrencies.isEmpty
          ? const Currency(
              id: 'cur-rwf',
              name: 'Rwandan Franc',
              code: 'RWF',
              symbol: 'RWF',
            )
          : activeCurrencies.first,
    );
    var seq = 0;
    for (final draft in drafts) {
      final line = draft.line;
      final normalizedTax = TaxEngine.normalizeTaxType(draft.item.taxTyCd);
      final taxCategory = taxCategoryByCode(normalizedTax);
      final fallbackRate = normalizedTax == 'B' ? 18.0 : 0.0;
      seq += 1;
      saleItems.add(SaleItem(
        itemSeq: seq,
        itemCd: draft.item.itemCd,
        itemNm: draft.item.itemNm,
        itemClsCd: draft.item.itemClsCd,
        bcd: draft.item.bcd,
        pkgUnitCd: draft.item.pkgUnitCd,
        pkg: 0,
        qtyUnitCd: draft.item.qtyUnitCd,
        qty: draft.qty,
        prc: draft.price,
        splyAmt: line.splyAmt,
        dcRt: draft.discountRate,
        dcAmt: line.dcAmt,
        taxTyCd: normalizedTax,
        taxTyNm: taxCategory?.name ?? '',
        taxRt: taxCategory?.taxRate ?? fallbackRate,
        ttCatCd: draft.item.ttCatCd,
        taxblAmt: line.taxblAmt,
        taxAmt: line.taxAmt,
        totAmt: line.totAmt,
      ));
      taxLines.add((taxType: draft.item.taxTyCd, line: line));
    }
    final summary = TaxEngine.summarize(taxLines);
    return Sale(
      tin: settings.tin,
      bhfId: settings.bhfId,
      invcNo: invcNo,
      orgInvcNo: orgInvcNo,
      custTin: customer.custTin,
      custNm: customer.custNm,
      custBhfId: customer.custBhfId,
      salesTyCd: 'N',
      rcptTyCd: rcptTyCd,
      rcptTyNm: invoiceType?.name ?? '',
      pmtTyCd: pmtTyCd,
      pmtTyNm: payment?.name ?? '',
      currencyCd: currency.code,
      currencyNm: currency.name,
      currencySymbol: currency.symbol,
      currencyPrecision: currency.decimalPrecision,
      salesSttsCd: '01',
      salesDt: todayStamp(),
      cfmDt: now,
      regDt: now,
      remark: remark,
      totItemCnt: saleItems.length,
      taxblAmtA: summary.buckets['A']!.taxable,
      taxblAmtB: summary.buckets['B']!.taxable,
      taxblAmtC: summary.buckets['C']!.taxable,
      taxblAmtD: summary.buckets['D']!.taxable,
      taxAmtA: summary.buckets['A']!.tax,
      taxAmtB: summary.buckets['B']!.tax,
      taxAmtC: summary.buckets['C']!.tax,
      taxAmtD: summary.buckets['D']!.tax,
      totTaxblAmt: summary.totTaxblAmt,
      totTaxAmt: summary.totTaxAmt,
      totAmt: summary.totAmt,
      sent: false,
      items: saleItems,
    );
  }

  void _adjustStock(String itemCd, double delta) {
    for (final item in items) {
      if (item.itemCd == itemCd) {
        final next = item.stock + delta;
        item.stock = next < 0 ? 0 : next;
        return;
      }
    }
  }

  Sale createSale({
    required Customer customer,
    required List<SaleDraft> drafts,
    String pmtTyCd = '01',
    String remark = '',
  }) {
    final invcNo = settings.lastSaleInvcNo + 1;
    settings = settings.copyWith(lastSaleInvcNo: invcNo);
    final sale = _buildSale(
      customer: customer,
      drafts: drafts,
      pmtTyCd: pmtTyCd,
      remark: remark,
      invcNo: invcNo,
    );
    for (final draft in drafts) {
      _adjustStock(draft.item.itemCd, -draft.qty);
    }
    sales.insert(0, sale);
    _persistSettings();
    _saveItems();
    _persistSale(sale);
    _enqueueSaleForVsdc(sale);
    notifyListeners();
    _startVsdcSyncIfNeeded();
    return sale;
  }

  /// Creates a refund credit note (`RCPT_TY_CD = R`) referencing [originalInvcNo].
  /// When [quantities] is null the whole invoice is credited; otherwise the map
  /// of `itemCd -> qty` selects a partial credit note.
  Sale? issueCreditNote(int originalInvcNo, {Map<String, double>? quantities}) {
    if (!hasPermission(AppPermission.salesManage)) return null;
    final original = saleByInvc(originalInvcNo);
    if (original == null || original.isCreditNote || original.isCanceled) return null;
    final drafts = <SaleDraft>[];
    for (final line in original.items) {
      final requested = quantities == null
          ? line.qty
          : (quantities[line.itemCd] ?? 0);
      final qty = requested.clamp(0.0, line.qty).toDouble();
      if (qty <= 0) continue;
      Item source;
      try {
        source = items.firstWhere((i) => i.itemCd == line.itemCd);
      } catch (_) {
        source = Item(
          itemCd: line.itemCd,
          itemNm: line.itemNm,
          itemClsCd: line.itemClsCd,
          taxTyCd: line.taxTyCd,
          dftPrc: line.prc,
        );
      }
      drafts.add(SaleDraft(
        item: source,
        qty: qty,
        discountRate: line.dcRt,
        unitPrice: line.prc,
      ));
    }
    if (drafts.isEmpty) return null;

    final isFull = drafts.length == original.items.length &&
        drafts.every((d) {
          for (final line in original.items) {
            if (line.itemCd == d.item.itemCd && (line.qty - d.qty).abs() < 0.0001) {
              return true;
            }
          }
          return false;
        });

    final invcNo = settings.lastSaleInvcNo + 1;
    settings = settings.copyWith(lastSaleInvcNo: invcNo);
    final customer = Customer(
      custNo: '0',
      custTin: original.custTin,
      custNm: original.custNm,
    );
    final credit = _buildSale(
      customer: customer,
      drafts: drafts,
      pmtTyCd: original.pmtTyCd,
      remark: 'Credit note for invoice #$originalInvcNo',
      invcNo: invcNo,
      rcptTyCd: 'R',
      orgInvcNo: originalInvcNo,
    );
    credit.salesSttsCd = '05';
    credit.rfdDt = nowStamp();
    if (isFull) original.salesSttsCd = '05';
    for (final draft in drafts) {
      _adjustStock(draft.item.itemCd, draft.qty);
    }
    sales.insert(0, credit);
    _persistSettings();
    _saveItems();
    _persistSale(credit);
    _enqueueSaleForVsdc(credit);
    if (isFull) {
      _persistSale(original);
      if (!original.sent) _refreshQueuePayload(original);
    }
    notifyListeners();
    _startVsdcSyncIfNeeded();
    return credit;
  }

  bool get isVsdcSyncing => _vsdcSyncing;

  int get pendingVsdcCount => sales.where((sale) => !sale.sent).length;

  int get pendingQueueCount => vsdcQueue
      .where(
        (entry) =>
            entry.status == VsdcQueueStatus.pending ||
            entry.status == VsdcQueueStatus.inFlight,
      )
      .length;

  int get failedVsdcCount => vsdcQueue
      .where((entry) => entry.status == VsdcQueueStatus.failed)
      .length;

  String? get vsdcLastError {
    String? pendingError;
    for (final entry in vsdcQueue.reversed) {
      final error = entry.lastError.trim();
      if (error.isEmpty) continue;
      if (entry.status == VsdcQueueStatus.failed) return error;
      pendingError ??= error;
    }
    return pendingError;
  }

  Future<void> waitForVsdc() => _vsdcTail;

  Future<VsdcSyncSummary> syncPendingVsdc({
    int? invcNo,
    bool includeFailed = true,
    bool force = true,
  }) =>
      _enqueueVsdc(
        () => _syncPendingVsdcLocked(
          invcNo: invcNo,
          includeFailed: includeFailed,
          force: force,
        ),
      );

  Future<VsdcSyncSummary> _syncPendingVsdcLocked({
    int? invcNo,
    required bool includeFailed,
    required bool force,
  }) async {
    if (settings.demoMode) {
      return _simulatePendingVsdc(
        invcNo: invcNo,
        includeFailed: includeFailed,
      );
    }
    final candidates = vsdcQueue.where((entry) {
      if (invcNo != null && entry.invcNo != invcNo) return false;
      final sale = saleByInvc(entry.invcNo);
      if (sale == null) return true;
      if (sale.sent) return true;
      if (entry.status == VsdcQueueStatus.synced ||
          entry.status == VsdcQueueStatus.inFlight) {
        return false;
      }
      if (entry.status == VsdcQueueStatus.failed && !includeFailed) {
        return false;
      }
      if (!force &&
          entry.status == VsdcQueueStatus.pending &&
          !_isQueueEntryDue(entry)) {
        return false;
      }
      return true;
    }).toList();
    if (candidates.isEmpty) {
      _scheduleVsdcRetry();
      return VsdcSyncSummary(pending: pendingQueueCount);
    }
    _vsdcSyncing = true;
    notifyListeners();
    var attempted = 0;
    var submitted = 0;
    var failed = 0;
    final configError = _vsdcConfigError();
    for (final entry in candidates) {
      final sale = saleByInvc(entry.invcNo);
      if (sale == null) {
        vsdcQueue.removeWhere((item) => item.id == entry.id);
        _persistDeleteQueueEntry(entry.id);
        continue;
      }
      if (sale.sent) {
        _markQueueSynced(entry);
        continue;
      }
      attempted += 1;
      if (configError != null) {
        entry.status = VsdcQueueStatus.failed;
        entry.lastError = configError;
        entry.updatedAt = _stampNow();
        _persistQueueEntry(entry);
        failed += 1;
        continue;
      }
      final payload = buildVsdcSalePayload(
        sale: sale,
        settings: settings,
        user: currentUser,
      );
      entry.payloadJson = jsonEncode(payload);
      entry.status = VsdcQueueStatus.inFlight;
      entry.lastError = '';
      entry.updatedAt = _stampNow();
      _persistQueueEntry(entry);
      final requestSettings = DeviceSettings.fromJson(settings.toJson());
      try {
        final result = await _vsdcClient.saveSales(
          settings: requestSettings,
          payload: payload,
        );
        if (result.success) {
          _applyVsdcSuccess(sale, result);
          _persistSale(sale);
          _markQueueSynced(entry);
          _raiseLastRcptNo(result.rcptNo);
          _raiseLastRcptNo(result.totRcptNo);
          submitted += 1;
        } else {
          entry.status = VsdcQueueStatus.failed;
          entry.lastError = result.resultMsg.trim().isNotEmpty
              ? result.resultMsg.trim()
              : 'VSDC rejected receipt (${result.resultCd}).';
          entry.updatedAt = _stampNow();
          sale.vsdcResultCd = result.resultCd;
          sale.vsdcResultMsg = entry.lastError;
          sale.vsdcResultDt = result.resultDt.trim().isNotEmpty
              ? result.resultDt.trim()
              : entry.updatedAt;
          _persistSale(sale);
          _persistQueueEntry(entry);
          failed += 1;
        }
      } on VsdcRequestException catch (error) {
        entry.updatedAt = _stampNow();
        if (error.retryable) {
          entry.status = VsdcQueueStatus.pending;
          entry.retryCount += 1;
        } else {
          entry.status = VsdcQueueStatus.failed;
        }
        entry.lastError = error.message;
        _persistQueueEntry(entry);
        failed += 1;
      } catch (error) {
        entry.status = VsdcQueueStatus.pending;
        entry.retryCount += 1;
        entry.lastError = 'VSDC submission failed. Receipt queued for retry.';
        entry.updatedAt = _stampNow();
        _persistQueueEntry(entry);
        failed += 1;
        debugPrint('Unexpected VSDC submission error: $error');
      }
    }
    _vsdcSyncing = false;
    _scheduleVsdcRetry();
    notifyListeners();
    return VsdcSyncSummary(
      attempted: attempted,
      submitted: submitted,
      failed: failed,
      pending: pendingQueueCount,
    );
  }

  VsdcSyncSummary _simulatePendingVsdc({
    int? invcNo,
    bool includeFailed = true,
  }) {
    final stamp = _stampNow();
    var nextRcpt = settings.lastRcptNo;
    var submitted = 0;
    for (final sale in sales.reversed.toList()) {
      if (invcNo != null && sale.invcNo != invcNo) continue;
      if (sale.sent) continue;
      final entry = _ensureQueueEntry(sale);
      if (!includeFailed && entry.status == VsdcQueueStatus.failed) continue;
      nextRcpt += 1;
      final result = VsdcSaveResult(
        resultCd: '000',
        resultMsg: 'Demo submission accepted.',
        resultDt: stamp,
        rcptNo: nextRcpt,
        totRcptNo: nextRcpt,
        intrlData: 'DEMO${sale.invcNo.toString().padLeft(8, '0')}',
        rcptSign: 'DEMO-SIGN-${sale.invcNo}',
        vsdcRcptPbctDate: stamp,
        sdcId: 'DEMO-SDC',
        mrcNo: 'DEMO-MRC',
      );
      _applyVsdcSuccess(sale, result);
      _persistSale(sale);
      _markQueueSynced(entry);
      submitted += 1;
    }
    if (nextRcpt != settings.lastRcptNo) {
      settings = settings.copyWith(lastRcptNo: nextRcpt);
      _persistSettings();
    }
    if (submitted > 0) notifyListeners();
    return VsdcSyncSummary(
      attempted: submitted,
      submitted: submitted,
      pending: pendingQueueCount,
    );
  }

  void _applyVsdcSuccess(Sale sale, VsdcSaveResult result) {
    final fallback = _stampNow();
    final stamp = result.resultDt.trim().isNotEmpty
        ? result.resultDt.trim()
        : fallback;
    sale.sent = true;
    sale.sentDt = stamp;
    if (sale.salesSttsCd == '01') sale.salesSttsCd = '02';
    sale.rcptNo = result.rcptNo;
    sale.totRcptNo = result.totRcptNo;
    sale.intrlData = result.intrlData;
    sale.rcptSign = result.rcptSign;
    sale.vsdcRcptPbctDate = result.vsdcRcptPbctDate;
    sale.sdcId = result.sdcId;
    sale.mrcNo = result.mrcNo;
    sale.vsdcResultCd = result.resultCd;
    sale.vsdcResultMsg = result.resultMsg;
    sale.vsdcResultDt = result.resultDt.trim().isNotEmpty
        ? result.resultDt.trim()
        : stamp;
  }

  void _markQueueSynced(VsdcQueueEntry entry) {
    entry.status = VsdcQueueStatus.synced;
    entry.retryCount = 0;
    entry.lastError = '';
    entry.updatedAt = _stampNow();
    _persistQueueEntry(entry);
  }

  void _raiseLastRcptNo(int value) {
    if (value <= settings.lastRcptNo) return;
    settings = settings.copyWith(lastRcptNo: value);
    _persistSettings();
  }

  int sendToRra({int? invcNo}) {
    if (!hasPermission(AppPermission.salesSubmit)) return 0;
    if (!settings.demoMode) {
      unawaited(syncPendingVsdc(invcNo: invcNo, includeFailed: true));
      return 0;
    }
    return _simulatePendingVsdc(invcNo: invcNo).submitted;
  }

  bool modifySale(
    int invcNo, {
    required Customer customer,
    required String pmtTyCd,
    required String remark,
  }) {
    if (!hasPermission(AppPermission.salesManage)) return false;
    final sale = saleByInvc(invcNo);
    if (sale == null || sale.sent) return false;
    final entry = queueEntryForSale(invcNo);
    if (entry?.status == VsdcQueueStatus.inFlight) return false;
    sale.custTin = customer.custTin;
    sale.custNm = customer.custNm;
    sale.custBhfId = customer.custBhfId;
    sale.pmtTyCd = pmtTyCd;
    sale.pmtTyNm = paymentMethodByCode(pmtTyCd)?.name ?? '';
    sale.remark = remark;
    _persistSale(sale);
    _refreshQueuePayload(sale, resetFailed: true);
    notifyListeners();
    _startVsdcSyncIfNeeded();
    return true;
  }

  String? deleteSale(int invcNo) {
    if (!hasPermission(AppPermission.salesManage)) {
      return 'You do not have permission to manage sales.';
    }
    final sale = saleByInvc(invcNo);
    if (sale == null) return 'Invoice not found.';
    if (sale.sent) {
      return 'Sent invoices cannot be deleted. Issue a credit note or cancellation instead.';
    }
    final entry = queueEntryForSale(invcNo);
    if (entry?.status == VsdcQueueStatus.inFlight) {
      return 'This invoice is being submitted to VSDC. Wait before deleting it.';
    }
    for (final line in sale.items) {
      _adjustStock(line.itemCd, sale.isCreditNote ? -line.qty : line.qty);
    }
    if (sale.isCreditNote && sale.orgInvcNo > 0) {
      final original = saleByInvc(sale.orgInvcNo);
      if (original != null && original.salesSttsCd == '05') {
        original.salesSttsCd = original.sent ? '02' : '01';
      }
    }
    sales.removeWhere((s) => s.invcNo == invcNo);
    vsdcQueue.removeWhere((item) => item.invcNo == invcNo);
    _saveItems();
    _persistDeleteSale(invcNo);
    if (sale.isCreditNote && sale.orgInvcNo > 0) {
      final original = saleByInvc(sale.orgInvcNo);
      if (original != null) {
        _persistSale(original);
        if (!original.sent) _refreshQueuePayload(original);
      }
    }
    notifyListeners();
    return null;
  }

  bool saleInDateRange(Sale sale, DateTime? from, DateTime? to) {
    final date = sale.salesDate;
    if (date == null) return true;
    final day = DateTime(date.year, date.month, date.day);
    if (from != null) {
      final start = DateTime(from.year, from.month, from.day);
      if (day.isBefore(start)) return false;
    }
    if (to != null) {
      final end = DateTime(to.year, to.month, to.day);
      if (day.isAfter(end)) return false;
    }
    return true;
  }

  bool saleMatchesStatus(Sale sale, String status) => switch (status) {
        'Approved' => !sale.isCreditNote && sale.salesSttsCd == '02',
        'Pending' => !sale.isCreditNote && sale.salesSttsCd == '01',
        'Credit Note' => sale.isCreditNote,
        'Canceled' => sale.salesSttsCd == '04',
        _ => true,
      };

  List<Sale> filterSales({
    DateTime? from,
    DateTime? to,
    String status = 'All',
    String query = '',
    String taxType = 'All',
  }) {
    final needle = query.trim().toLowerCase();
    return sales.where((sale) {
      if (!saleInDateRange(sale, from, to)) return false;
      if (!saleMatchesStatus(sale, status)) return false;
      if (needle.isNotEmpty) {
        final haystack = '${sale.invcNo} ${sale.custNm} ${sale.custTin} ${sale.orgInvcNo}'.toLowerCase();
        if (!haystack.contains(needle)) return false;
      }
      if (taxType != 'All') {
        final hasType = sale.items.any(
          (item) => TaxEngine.normalizeTaxType(item.taxTyCd) == taxType,
        );
        if (!hasType) return false;
      }
      return true;
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // RBAC
  // ---------------------------------------------------------------------------

  AppRole? roleByIdentifier(String? value) {
    final key = value?.trim().toLowerCase() ?? '';
    if (key.isEmpty) return null;
    for (final role in roles) {
      if (role.id.toLowerCase() == key || role.name.toLowerCase() == key) {
        return role;
      }
    }
    if (key == 'it admin') return roleByIdentifier(AppRole.managerId);
    if (key == 'admin') return roleByIdentifier(AppRole.administratorId);
    return null;
  }

  AppRole? roleForUser(AppUser user) => roleByIdentifier(user.role);

  String roleNameForUser(AppUser user) =>
      roleForUser(user)?.name ?? user.role;

  AppRole? get currentRole =>
      currentUser == null ? null : roleForUser(currentUser!);

  bool hasPermission(AppPermission permission) {
    final user = currentUser;
    if (user == null) return true;
    final role = roleForUser(user);
    return role != null && role.hasPermission(permission.key);
  }

  bool get canManageMasterData =>
      hasPermission(AppPermission.posConfigManage);

  String? _masterPermissionError() => canManageMasterData
      ? null
      : 'You do not have permission to change POS configuration.';

  static List<String> _sanitizePermissions(Iterable<String> permissions) {
    final selected = permissions.toSet();
    return [
      for (final permission in AppPermission.values)
        if (selected.contains(permission.key)) permission.key,
    ];
  }

  int _countActivePermission(
    Iterable<AppUser> source,
    AppPermission permission,
  ) =>
      source.where((user) {
        if (!user.useYn) return false;
        final role = roleForUser(user);
        return role != null && role.hasPermission(permission.key);
      }).length;

  int _activePermissionCount(AppPermission permission) =>
      _countActivePermission(users, permission);

  int _activePermissionCountExcludingRole(
    AppRole role,
    AppPermission permission,
  ) =>
      users.where((user) {
        if (!user.useYn) return false;
        final assigned = roleForUser(user);
        if (assigned == null || assigned.id == role.id) return false;
        return assigned.hasPermission(permission.key);
      }).length;

  // ---------------------------------------------------------------------------
  // Master data
  // ---------------------------------------------------------------------------

  static String _nameKey(String value) => value.trim().toLowerCase();

  static String? _requiredText(String value, String label) =>
      value.trim().isEmpty ? '$label is required.' : null;

  static List<T> _sortedByName<T>(
    Iterable<T> values,
    String Function(T) nameOf,
  ) {
    final result = values.toList();
    result.sort(
      (a, b) => nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase()),
    );
    return result;
  }

  List<ProductCategory> get activeProductCategories {
    final result = masterData.categories.where((entry) => entry.isActive).toList();
    result.sort((a, b) {
      final order = a.displayOrder.compareTo(b.displayOrder);
      if (order != 0) return order;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return result;
  }

  List<ProductColor> get activeProductColors =>
      _sortedByName(masterData.colors.where((entry) => entry.isActive), (e) => e.name);

  List<UnitOfMeasure> get activeUnits => _sortedByName(
        masterData.units.where((entry) => entry.isActive),
        (e) => e.name,
      );

  List<PaymentMethod> get activePaymentMethods => _sortedByName(
        masterData.paymentMethods.where((entry) => entry.isActive),
        (e) => e.name,
      );

  List<InvoiceType> get activeInvoiceTypes => _sortedByName(
        masterData.invoiceTypes.where((entry) => entry.isActive),
        (e) => e.name,
      );

  List<Currency> get activeCurrencies => _sortedByName(
        masterData.currencies.where((entry) => entry.isActive),
        (e) => e.name,
      );

  Currency get defaultCurrency {
    final currencies = activeCurrencies;
    for (final entry in currencies) {
      if (entry.code.trim().toUpperCase() == 'RWF') return entry;
    }
    if (currencies.isNotEmpty) return currencies.first;
    return const Currency(
      id: 'cur-rwf',
      name: 'Rwandan Franc',
      code: 'RWF',
      symbol: 'RWF',
    );
  }

  List<CustomerType> get activeCustomerTypes => _sortedByName(
        masterData.customerTypes.where((entry) => entry.isActive),
        (e) => e.name,
      );

  List<TaxCategory> get activeTaxCategories {
    final result = masterData.taxCategories.where((entry) => entry.isActive).toList();
    result.sort((a, b) => a.taxCode.compareTo(b.taxCode));
    return result;
  }

  List<StorageLocation> get activeLocations =>
      storageLocations.where((entry) => entry.isActive).toList();

  ProductCategory? productCategoryById(String? id) {
    final key = id?.trim() ?? '';
    if (key.isEmpty) return null;
    for (final entry in masterData.categories) {
      if (entry.id == key) return entry;
    }
    return null;
  }

  ProductCategory? productCategoryByName(String? name) {
    final key = _nameKey(name ?? '');
    if (key.isEmpty) return null;
    for (final entry in masterData.categories) {
      if (_nameKey(entry.name) == key) return entry;
    }
    return null;
  }

  ProductColor? productColorById(String? id) {
    final key = id?.trim() ?? '';
    if (key.isEmpty) return null;
    for (final entry in masterData.colors) {
      if (entry.id == key) return entry;
    }
    return null;
  }

  ProductColor? productColorByHex(String? hex) {
    final key = (hex ?? '').trim().toUpperCase();
    if (key.isEmpty) return null;
    for (final entry in masterData.colors) {
      if (entry.hexCode.trim().toUpperCase() == key) return entry;
    }
    return null;
  }

  UnitOfMeasure? unitBySymbol(String? symbol) {
    final key = (symbol ?? '').trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final entry in masterData.units) {
      if (entry.symbol.trim().toLowerCase() == key) return entry;
    }
    return null;
  }

  PaymentMethod? paymentMethodByCode(String? code) {
    final key = (code ?? '').trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final entry in masterData.paymentMethods) {
      if (entry.code.trim().toLowerCase() == key) return entry;
    }
    return null;
  }

  InvoiceType? invoiceTypeByCode(String? code) {
    final key = (code ?? '').trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final entry in masterData.invoiceTypes) {
      if (entry.code.trim().toLowerCase() == key) return entry;
    }
    return null;
  }

  Currency? currencyByCode(String? code) {
    final key = (code ?? '').trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final entry in masterData.currencies) {
      if (entry.code.trim().toLowerCase() == key) return entry;
    }
    return null;
  }

  CustomerType? customerTypeById(String? id) {
    final key = id?.trim() ?? '';
    if (key.isEmpty) return null;
    for (final entry in masterData.customerTypes) {
      if (entry.id == key) return entry;
    }
    return null;
  }

  TaxCategory? taxCategoryByCode(String? code) {
    final key = TaxEngine.normalizeTaxType((code ?? '').trim());
    for (final entry in masterData.taxCategories) {
      if (entry.taxCode.trim().toUpperCase() == key) return entry;
    }
    return null;
  }

  String productCategoryLabel(String? categoryId) =>
      productCategoryById(categoryId)?.name ?? '';

  String taxCategoryLabel(String code) {
    final category = taxCategoryByCode(code);
    if (category == null) return code;
    return '${category.taxCode} - ${category.name}';
  }

  String taxCategoryShortLabel(String code) {
    final category = taxCategoryByCode(code);
    if (category == null) return code;
    final rate = category.taxRate;
    final rateText = rate == rate.roundToDouble()
        ? rate.toInt().toString()
        : rate.toStringAsFixed(1);
    return '${category.taxCode} ${category.name} ($rateText%)';
  }

  void _applyMasterData({
    List<ProductCategory>? categories,
    List<ProductColor>? colors,
    List<UnitOfMeasure>? units,
    List<PaymentMethod>? paymentMethods,
    List<InvoiceType>? invoiceTypes,
    List<Currency>? currencies,
    List<CustomerType>? customerTypes,
    List<TaxCategory>? taxCategories,
  }) {
    masterData = MasterDataCatalog(
      seeded: true,
      categories: categories ?? masterData.categories,
      colors: colors ?? masterData.colors,
      units: units ?? masterData.units,
      paymentMethods: paymentMethods ?? masterData.paymentMethods,
      invoiceTypes: invoiceTypes ?? masterData.invoiceTypes,
      currencies: currencies ?? masterData.currencies,
      customerTypes: customerTypes ?? masterData.customerTypes,
      taxCategories: taxCategories ?? masterData.taxCategories,
    );
    _persistMasterData();
    notifyListeners();
  }

  String? saveProductCategory(ProductCategory category) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final name = category.name.trim();
    final nameError = _requiredText(name, 'Category name');
    if (nameError != null) return nameError;
    final id = category.id.trim().isEmpty ? const Uuid().v4() : category.id.trim();
    for (final existing in masterData.categories) {
      if (existing.id == id) continue;
      if (_nameKey(existing.name) == _nameKey(name)) {
        return 'A category with this name already exists.';
      }
    }
    final saved = category.copyWith(
      id: id,
      name: name,
      description: category.description.trim(),
      iconName: category.iconName.trim(),
    );
    final next = [...masterData.categories];
    final index = next.indexWhere((entry) => entry.id == id);
    if (index >= 0) {
      next[index] = saved;
    } else {
      next.add(saved);
    }
    _applyMasterData(categories: next);
    return null;
  }

  String? deleteProductCategory(String id) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final category = productCategoryById(id);
    if (category == null) return 'Category was not found.';
    if (items.any((item) => item.categoryId == id)) {
      return '${category.name} is assigned to products. Reassign them or deactivate this category instead.';
    }
    _applyMasterData(
      categories: masterData.categories.where((entry) => entry.id != id).toList(),
    );
    return null;
  }

  String? saveProductColor(ProductColor color) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final name = color.name.trim();
    final nameError = _requiredText(name, 'Color name');
    if (nameError != null) return nameError;
    final hex = color.hexCode.trim().toUpperCase();
    if (!RegExp(r'^#[0-9A-F]{6}$').hasMatch(hex)) {
      return 'Enter a valid hex color such as #1E9E6A.';
    }
    final id = color.id.trim().isEmpty ? const Uuid().v4() : color.id.trim();
    for (final existing in masterData.colors) {
      if (existing.id == id) continue;
      if (_nameKey(existing.name) == _nameKey(name)) {
        return 'A color with this name already exists.';
      }
      if (existing.hexCode.trim().toUpperCase() == hex) {
        return 'A color with this hex code already exists.';
      }
    }
    final saved = color.copyWith(id: id, name: name, hexCode: hex);
    final next = [...masterData.colors];
    final index = next.indexWhere((entry) => entry.id == id);
    if (index >= 0) {
      next[index] = saved;
    } else {
      next.add(saved);
    }
    _applyMasterData(colors: next);
    return null;
  }

  String? deleteProductColor(String id) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final color = productColorById(id);
    if (color == null) return 'Color was not found.';
    final inUse = storageLocations.any(
      (location) =>
          location.colorHex.trim().toUpperCase() == color.hexCode.trim().toUpperCase(),
    );
    if (inUse) {
      return '${color.name} is used by storage locations. Recolor them or deactivate this color instead.';
    }
    _applyMasterData(
      colors: masterData.colors.where((entry) => entry.id != id).toList(),
    );
    return null;
  }

  String? saveUnitOfMeasure(UnitOfMeasure unit) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final name = unit.name.trim();
    final nameError = _requiredText(name, 'Unit name');
    if (nameError != null) return nameError;
    final symbol = unit.symbol.trim().toUpperCase();
    if (symbol.isEmpty) return 'Unit symbol is required.';
    if (!RegExp(r'^[A-Z0-9_-]+$').hasMatch(symbol)) {
      return 'Unit symbol may only contain letters, numbers, dashes and underscores.';
    }
    final id = unit.id.trim().isEmpty ? const Uuid().v4() : unit.id.trim();
    for (final existing in masterData.units) {
      if (existing.id == id) continue;
      if (_nameKey(existing.name) == _nameKey(name)) {
        return 'A unit with this name already exists.';
      }
      if (existing.symbol.trim().toUpperCase() == symbol) {
        return 'A unit with this symbol already exists.';
      }
    }
    final saved = unit.copyWith(
      id: id,
      name: name,
      symbol: symbol,
      description: unit.description.trim(),
    );
    final next = [...masterData.units];
    final index = next.indexWhere((entry) => entry.id == id);
    if (index >= 0) {
      next[index] = saved;
    } else {
      next.add(saved);
    }
    _applyMasterData(units: next);
    return null;
  }

  String? deleteUnitOfMeasure(String id) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    UnitOfMeasure? unit;
    for (final entry in masterData.units) {
      if (entry.id == id) unit = entry;
    }
    if (unit == null) return 'Unit was not found.';
    final symbolKey = unit.symbol.trim().toLowerCase();
    bool matches(String code) => code.trim().toLowerCase() == symbolKey;
    final usedByItem = items.any(
      (item) => matches(item.pkgUnitCd) || matches(item.qtyUnitCd),
    );
    final usedBySale = sales.any(
      (sale) => sale.items.any(
        (item) => matches(item.pkgUnitCd) || matches(item.qtyUnitCd),
      ),
    );
    if (usedByItem || usedBySale) {
      return '${unit.symbol} is referenced by products or invoices. Deactivate this unit instead.';
    }
    _applyMasterData(
      units: masterData.units.where((entry) => entry.id != id).toList(),
    );
    return null;
  }

  String? savePaymentMethod(PaymentMethod method) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final name = method.name.trim();
    final nameError = _requiredText(name, 'Payment method name');
    if (nameError != null) return nameError;
    final code = method.code.trim();
    if (code.isEmpty) return 'Payment method code is required.';
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(code)) {
      return 'Payment code may only contain letters, numbers, dashes and underscores.';
    }
    final id = method.id.trim().isEmpty ? const Uuid().v4() : method.id.trim();
    for (final existing in masterData.paymentMethods) {
      if (existing.id == id) continue;
      if (_nameKey(existing.name) == _nameKey(name)) {
        return 'A payment method with this name already exists.';
      }
      if (existing.code.trim().toLowerCase() == code.toLowerCase()) {
        return 'A payment method with this code already exists.';
      }
    }
    final saved = method.copyWith(
      id: id,
      name: name,
      code: code,
      iconName: method.iconName.trim(),
      description: method.description.trim(),
    );
    final next = [...masterData.paymentMethods];
    final index = next.indexWhere((entry) => entry.id == id);
    if (index >= 0) {
      next[index] = saved;
    } else {
      next.add(saved);
    }
    _applyMasterData(paymentMethods: next);
    return null;
  }

  String? deletePaymentMethod(String id) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    PaymentMethod? method;
    for (final entry in masterData.paymentMethods) {
      if (entry.id == id) method = entry;
    }
    if (method == null) return 'Payment method was not found.';
    if (sales.any((sale) => sale.pmtTyCd.trim().toLowerCase() == method!.code.trim().toLowerCase())) {
      return '${method.name} is referenced by invoices. Deactivate it instead.';
    }
    _applyMasterData(
      paymentMethods:
          masterData.paymentMethods.where((entry) => entry.id != id).toList(),
    );
    return null;
  }

  String? saveInvoiceType(InvoiceType type) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final name = type.name.trim();
    final nameError = _requiredText(name, 'Invoice type name');
    if (nameError != null) return nameError;
    final code = type.code.trim().toUpperCase();
    if (code.isEmpty) return 'Invoice type code is required.';
    if (!RegExp(r'^[A-Z0-9_-]+$').hasMatch(code)) {
      return 'Invoice type code may only contain letters, numbers, dashes and underscores.';
    }
    final id = type.id.trim().isEmpty ? const Uuid().v4() : type.id.trim();
    for (final existing in masterData.invoiceTypes) {
      if (existing.id == id) continue;
      if (_nameKey(existing.name) == _nameKey(name)) {
        return 'An invoice type with this name already exists.';
      }
      if (existing.code.trim().toUpperCase() == code) {
        return 'An invoice type with this code already exists.';
      }
    }
    final saved = type.copyWith(
      id: id,
      name: name,
      code: code,
      description: type.description.trim(),
    );
    final next = [...masterData.invoiceTypes];
    final index = next.indexWhere((entry) => entry.id == id);
    if (index >= 0) {
      next[index] = saved;
    } else {
      next.add(saved);
    }
    _applyMasterData(invoiceTypes: next);
    return null;
  }

  String? deleteInvoiceType(String id) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    InvoiceType? type;
    for (final entry in masterData.invoiceTypes) {
      if (entry.id == id) type = entry;
    }
    if (type == null) return 'Invoice type was not found.';
    if (sales.any((sale) => sale.rcptTyCd.trim().toUpperCase() == type!.code.trim().toUpperCase())) {
      return '${type.name} is referenced by invoices. Deactivate it instead.';
    }
    _applyMasterData(
      invoiceTypes:
          masterData.invoiceTypes.where((entry) => entry.id != id).toList(),
    );
    return null;
  }

  String? saveCurrency(Currency currency) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final name = currency.name.trim();
    final nameError = _requiredText(name, 'Currency name');
    if (nameError != null) return nameError;
    final code = currency.code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(code)) {
      return 'Currency code must be a 3-letter ISO code such as RWF.';
    }
    final symbol = currency.symbol.trim();
    if (symbol.isEmpty) return 'Currency symbol is required.';
    if (currency.decimalPrecision < 0 || currency.decimalPrecision > 4) {
      return 'Decimal precision must be between 0 and 4.';
    }
    final id = currency.id.trim().isEmpty ? const Uuid().v4() : currency.id.trim();
    for (final existing in masterData.currencies) {
      if (existing.id == id) continue;
      if (_nameKey(existing.name) == _nameKey(name)) {
        return 'A currency with this name already exists.';
      }
      if (existing.code.trim().toUpperCase() == code) {
        return 'A currency with this code already exists.';
      }
    }
    final saved = currency.copyWith(id: id, name: name, code: code, symbol: symbol);
    final next = [...masterData.currencies];
    final index = next.indexWhere((entry) => entry.id == id);
    if (index >= 0) {
      next[index] = saved;
    } else {
      next.add(saved);
    }
    _applyMasterData(currencies: next);
    return null;
  }

  String? deleteCurrency(String id) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    Currency? currency;
    for (final entry in masterData.currencies) {
      if (entry.id == id) currency = entry;
    }
    if (currency == null) return 'Currency was not found.';
    final codeKey = currency.code.trim().toUpperCase();
    if (sales.any((sale) => sale.effectiveCurrencyCode == codeKey)) {
      return '${currency.code} is referenced by invoices. Deactivate it instead.';
    }
    _applyMasterData(
      currencies: masterData.currencies.where((entry) => entry.id != id).toList(),
    );
    return null;
  }

  String? saveCustomerType(CustomerType type) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final name = type.name.trim();
    final nameError = _requiredText(name, 'Customer type name');
    if (nameError != null) return nameError;
    final id = type.id.trim().isEmpty ? const Uuid().v4() : type.id.trim();
    for (final existing in masterData.customerTypes) {
      if (existing.id == id) continue;
      if (_nameKey(existing.name) == _nameKey(name)) {
        return 'A customer type with this name already exists.';
      }
    }
    final saved = type.copyWith(
      id: id,
      name: name,
      description: type.description.trim(),
    );
    final next = [...masterData.customerTypes];
    final index = next.indexWhere((entry) => entry.id == id);
    if (index >= 0) {
      next[index] = saved;
    } else {
      next.add(saved);
    }
    _applyMasterData(customerTypes: next);
    return null;
  }

  String? deleteCustomerType(String id) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    CustomerType? type;
    for (final entry in masterData.customerTypes) {
      if (entry.id == id) type = entry;
    }
    if (type == null) return 'Customer type was not found.';
    if (customers.any((customer) => customer.custTypeId == id)) {
      return '${type.name} is assigned to customers. Reassign them or deactivate it instead.';
    }
    _applyMasterData(
      customerTypes:
          masterData.customerTypes.where((entry) => entry.id != id).toList(),
    );
    return null;
  }

  String? saveTaxCategory(TaxCategory category) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    final name = category.name.trim();
    final nameError = _requiredText(name, 'Tax category name');
    if (nameError != null) return nameError;
    final taxCode = category.taxCode.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]$').hasMatch(taxCode)) {
      return 'Tax code must be a single letter (A, B, C or D).';
    }
    if (!category.taxRate.isFinite || category.taxRate < 0 || category.taxRate > 100) {
      return 'Tax rate must be between 0 and 100.';
    }
    final id = category.id.trim().isEmpty ? const Uuid().v4() : category.id.trim();
    for (final existing in masterData.taxCategories) {
      if (existing.id == id) continue;
      if (_nameKey(existing.name) == _nameKey(name)) {
        return 'A tax category with this name already exists.';
      }
      if (existing.taxCode.trim().toUpperCase() == taxCode) {
        return 'A tax category with this code already exists.';
      }
    }
    final saved = category.copyWith(
      id: id,
      name: name,
      taxCode: taxCode,
      description: category.description.trim(),
    );
    final next = [...masterData.taxCategories];
    final index = next.indexWhere((entry) => entry.id == id);
    if (index >= 0) {
      next[index] = saved;
    } else {
      next.add(saved);
    }
    _applyMasterData(taxCategories: next);
    return null;
  }

  String? deleteTaxCategory(String id) {
    final permission = _masterPermissionError();
    if (permission != null) return permission;
    TaxCategory? category;
    for (final entry in masterData.taxCategories) {
      if (entry.id == id) category = entry;
    }
    if (category == null) return 'Tax category was not found.';
    final codeKey = category.taxCode.trim().toUpperCase();
    final usedByItem = items.any(
      (item) => TaxEngine.normalizeTaxType(item.taxTyCd) == codeKey,
    );
    final usedBySale = sales.any(
      (sale) =>
          sale.items.any(
            (item) =>
                TaxEngine.normalizeTaxType(item.taxTyCd) == codeKey,
          ) ||
          (codeKey == 'A' && (sale.taxblAmtA != 0 || sale.taxAmtA != 0)) ||
          (codeKey == 'B' && (sale.taxblAmtB != 0 || sale.taxAmtB != 0)) ||
          (codeKey == 'C' && (sale.taxblAmtC != 0 || sale.taxAmtC != 0)) ||
          (codeKey == 'D' && (sale.taxblAmtD != 0 || sale.taxAmtD != 0)),
    );
    if (usedByItem || usedBySale) {
      return '${category.taxCode} is referenced by products or invoices. Deactivate it instead.';
    }
    _applyMasterData(
      taxCategories:
          masterData.taxCategories.where((entry) => entry.id != id).toList(),
    );
    return null;
  }

  // ---------------------------------------------------------------------------
  // Storage locations & product media
  // ---------------------------------------------------------------------------

  String newLocationId() => const Uuid().v4();

  StorageLocation? locationById(String? id) {
    final needle = id?.trim() ?? '';
    if (needle.isEmpty) return null;
    for (final location in storageLocations) {
      if (location.id == needle) return location;
    }
    return null;
  }

  List<StorageLocation> childrenOf(String? parentId) {
    final needle = parentId?.trim() ?? '';
    final result = storageLocations
        .where((location) => (location.parentId ?? '') == needle)
        .toList();
    result.sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      if (byOrder != 0) return byOrder;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return result;
  }

  List<StorageLocation> locationPath(String? locationId) {
    final path = <StorageLocation>[];
    final seen = <String>{};
    var current = locationById(locationId);
    while (current != null && seen.add(current.id)) {
      path.insert(0, current);
      current = current.parentId == null ? null : locationById(current.parentId);
    }
    return path;
  }

  String locationPathLabel(String? locationId, {String separator = ' > '}) {
    final path = locationPath(locationId);
    if (path.isEmpty) return '';
    return path.map((location) => location.name).join(separator);
  }

  String effectiveColorHex(String? locationId) {
    final seen = <String>{};
    var current = locationById(locationId);
    while (current != null && seen.add(current.id)) {
      final hex = current.colorHex.trim();
      if (hex.isNotEmpty) return hex.toUpperCase();
      current = current.parentId == null ? null : locationById(current.parentId);
    }
    return defaultLocationColorHex;
  }

  String effectiveColorName(String? locationId) {
    final seen = <String>{};
    var current = locationById(locationId);
    while (current != null && seen.add(current.id)) {
      final hex = current.colorHex.trim();
      if (hex.isNotEmpty) {
        final name = current.colorName.trim();
        if (name.isNotEmpty) return name;
        for (final entry in locationPalette) {
          if (entry.hex.toUpperCase() == hex.toUpperCase()) return entry.name;
        }
        return 'Custom';
      }
      current = current.parentId == null ? null : locationById(current.parentId);
    }
    return defaultLocationColorName;
  }

  List<({String hex, String name})> availableLocationColors() {
    final result = <({String hex, String name})>[];
    final seen = <String>{};
    for (final location in storageLocations) {
      final hex = effectiveColorHex(location.id);
      if (seen.add(hex)) {
        result.add((hex: hex, name: effectiveColorName(location.id)));
      }
    }
    if (result.isEmpty) {
      result.add((hex: defaultLocationColorHex, name: defaultLocationColorName));
    }
    return result;
  }

  Set<String> locationSubtreeIds(String? locationId) {
    final root = locationById(locationId);
    if (root == null) return const {};
    final result = <String>{};
    final queue = <StorageLocation>[root];
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      if (!result.add(current.id)) continue;
      queue.addAll(childrenOf(current.id));
    }
    return result;
  }

  String? _locationValidationError({
    required String name,
    required String? parentId,
    required StorageLevel levelType,
    required String colorHex,
    String? editingId,
    String code = '',
  }) {
    if (name.trim().isEmpty) return 'Location name is required.';
    final trimmedCode = code.trim();
    if (trimmedCode.isNotEmpty &&
        !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(trimmedCode)) {
      return 'Location code may only contain letters, numbers, dots, dashes and underscores.';
    }
    if (trimmedCode.isNotEmpty) {
      final codeKey = trimmedCode.toLowerCase();
      for (final existing in storageLocations) {
        if (editingId != null && existing.id == editingId) continue;
        if (existing.code.trim().toLowerCase() == codeKey) {
          return 'A location with this code already exists.';
        }
      }
    }
    final trimmedParent = parentId?.trim() ?? '';
    StorageLocation? parent;
    if (trimmedParent.isNotEmpty) {
      parent = locationById(trimmedParent);
      if (parent == null) return 'Parent location was not found.';
      if (editingId != null && parent.id == editingId) {
        return 'A location cannot be placed inside itself.';
      }
      if (editingId != null &&
          locationSubtreeIds(editingId).contains(parent.id)) {
        return 'A location cannot be placed inside one of its children.';
      }
      if (levelType.index <= parent.levelType.index) {
        return 'Choose a level below ${parent.levelType.label}.';
      }
    } else if (levelType != StorageLevel.store) {
      return 'Top-level locations must use the Store / Branch level.';
    }
    final hex = colorHex.trim();
    if (hex.isNotEmpty && !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) {
      return 'Enter a valid color hex code such as #1E9E6A.';
    }
    final parentKey = parent?.id ?? '';
    final nameKey = name.trim().toLowerCase();
    for (final existing in storageLocations) {
      if (editingId != null && existing.id == editingId) continue;
      if ((existing.parentId ?? '') == parentKey &&
          existing.name.trim().toLowerCase() == nameKey) {
        return 'A sibling location with this name already exists.';
      }
    }
    if (editingId != null) {
      for (final child in childrenOf(editingId)) {
        if (child.levelType.index <= levelType.index) {
          return 'Children must use a level below ${levelType.label}.';
        }
      }
    }
    return null;
  }

  String? addLocation(StorageLocation location) {
    if (!hasPermission(AppPermission.locationsManage)) {
      return 'You do not have permission to manage storage locations.';
    }
    final error = _locationValidationError(
      name: location.name,
      parentId: location.parentId,
      levelType: location.levelType,
      colorHex: location.colorHex,
      code: location.code,
    );
    if (error != null) return error;
    final id = location.id.trim().isEmpty ? newLocationId() : location.id.trim();
    if (locationById(id) != null) return 'A location with this ID already exists.';
    final parentKey = location.parentId?.trim() ?? '';
    final siblings = childrenOf(parentKey.isEmpty ? null : parentKey);
    final nextOrder = siblings.isEmpty
        ? 1
        : siblings.fold<int>(0, (max, e) => e.sortOrder > max ? e.sortOrder : max) + 1;
    final saved = StorageLocation(
      id: id,
      parentId: parentKey.isEmpty ? null : parentKey,
      name: location.name.trim(),
      code: location.code.trim(),
      description: location.description.trim(),
      address: location.address.trim(),
      levelType: location.levelType,
      colorHex: location.colorHex.trim().toUpperCase(),
      colorName: location.colorName.trim(),
      sortOrder: location.sortOrder > 0 ? location.sortOrder : nextOrder,
      isActive: location.isActive,
    );
    storageLocations.add(saved);
    _persistLocation(saved);
    notifyListeners();
    return null;
  }

  String? updateLocation(String originalId, StorageLocation updated) {
    if (!hasPermission(AppPermission.locationsManage)) {
      return 'You do not have permission to manage storage locations.';
    }
    final index = storageLocations.indexWhere((l) => l.id == originalId);
    if (index < 0) return 'Location was not found.';
    final error = _locationValidationError(
      name: updated.name,
      parentId: updated.parentId,
      levelType: updated.levelType,
      colorHex: updated.colorHex,
      editingId: originalId,
      code: updated.code,
    );
    if (error != null) return error;
    final parentKey = updated.parentId?.trim() ?? '';
    final saved = StorageLocation(
      id: originalId,
      parentId: parentKey.isEmpty ? null : parentKey,
      name: updated.name.trim(),
      code: updated.code.trim(),
      description: updated.description.trim(),
      address: updated.address.trim(),
      levelType: updated.levelType,
      colorHex: updated.colorHex.trim().toUpperCase(),
      colorName: updated.colorName.trim(),
      sortOrder: updated.sortOrder,
      isActive: updated.isActive,
    );
    storageLocations[index] = saved;
    _persistLocation(saved);
    notifyListeners();
    return null;
  }

  String? deleteLocation(String locationId) {
    if (!hasPermission(AppPermission.locationsManage)) {
      return 'You do not have permission to manage storage locations.';
    }
    final location = locationById(locationId);
    if (location == null) return 'Location was not found.';
    if (childrenOf(locationId).isNotEmpty) {
      return 'Remove child locations before deleting ${location.name}.';
    }
    final assigned = _allocationsByItem.values.any(
      (entries) => entries.any((entry) => entry.locationId == locationId),
    );
    if (assigned) {
      return '${location.name} is assigned to stocked products. Reassign those items first.';
    }
    storageLocations.removeWhere((entry) => entry.id == locationId);
    _persistLocation(location, delete: true);
    notifyListeners();
    return null;
  }

  List<ProductImage> imagesFor(String itemCd) {
    final entries = _imagesByItem[_itemKey(itemCd)];
    if (entries == null || entries.isEmpty) return const [];
    return List<ProductImage>.unmodifiable(entries);
  }

  ProductImage? primaryImageFor(String itemCd) {
    final images = imagesFor(itemCd);
    if (images.isEmpty) return null;
    for (final image in images) {
      if (image.isPrimary) return image;
    }
    return images.first;
  }

  List<({StorageLocation location, double quantity})> allocationsFor(String itemCd) {
    final entries = _allocationsByItem[_itemKey(itemCd)] ?? const [];
    final result = <({StorageLocation location, double quantity})>[];
    for (final entry in entries) {
      if (entry.quantity <= 0) continue;
      final location = locationById(entry.locationId);
      if (location == null) continue;
      result.add((location: location, quantity: entry.quantity));
    }
    result.sort((a, b) {
      final byPath = locationPathLabel(a.location.id)
          .toLowerCase()
          .compareTo(locationPathLabel(b.location.id).toLowerCase());
      if (byPath != 0) return byPath;
      return a.location.id.compareTo(b.location.id);
    });
    return result;
  }

  double allocatedQuantity(String itemCd) {
    final entries = _allocationsByItem[_itemKey(itemCd)] ?? const [];
    return entries
        .where((entry) => entry.quantity > 0 && locationById(entry.locationId) != null)
        .fold<double>(0, (sum, entry) => sum + entry.quantity);
  }

  String? saveProductDetails(
    String itemCd, {
    List<ProductImage>? images,
    List<ProductLocation>? allocations,
  }) {
    if (!hasPermission(AppPermission.itemsManage)) {
      return 'You do not have permission to manage items.';
    }
    final item = items.where(
      (candidate) => candidate.itemCd.toLowerCase() == itemCd.trim().toLowerCase(),
    );
    if (item.isEmpty) return 'Item was not found.';
    final target = item.first;
    final key = _itemKey(target.itemCd);
    List<ProductImage>? normalizedImages;
    if (images != null) {
      normalizedImages = <ProductImage>[];
      for (var i = 0; i < images.length; i++) {
        final image = images[i];
        normalizedImages.add(
          image.copyWith(
            itemCd: target.itemCd,
            sortOrder: i,
            isPrimary: image.isPrimary,
          ),
        );
      }
      if (normalizedImages.isNotEmpty) {
        var primaryIndex =
            normalizedImages.indexWhere((image) => image.isPrimary);
        if (primaryIndex < 0) primaryIndex = 0;
        for (var i = 0; i < normalizedImages.length; i++) {
          normalizedImages[i] =
              normalizedImages[i].copyWith(isPrimary: i == primaryIndex);
        }
      }
    }
    List<ProductLocation>? normalizedAllocations;
    if (allocations != null) {
      final aggregated = <String, double>{};
      for (final allocation in allocations) {
        if (allocation.quantity < 0) {
          return 'Location quantities cannot be negative.';
        }
        if (allocation.quantity == 0) continue;
        if (locationById(allocation.locationId) == null) {
          return 'Select a valid storage location.';
        }
        aggregated[allocation.locationId] =
            (aggregated[allocation.locationId] ?? 0) + allocation.quantity;
      }
      normalizedAllocations = <ProductLocation>[
        for (final entry in aggregated.entries)
          ProductLocation(
            itemCd: target.itemCd,
            locationId: entry.key,
            quantity: ((entry.value * 100).round() / 100),
          ),
      ];
    }
    if (normalizedImages != null) {
      if (normalizedImages.isEmpty) {
        _imagesByItem.remove(key);
      } else {
        _imagesByItem[key] = normalizedImages;
      }
      _persistImages(target.itemCd, normalizedImages);
    }
    if (normalizedAllocations != null) {
      final total = normalizedAllocations.fold<double>(
        0,
        (sum, entry) => sum + entry.quantity,
      );
      if (total > target.stock) {
        target.stock = total;
        _persistUpsert(target);
      }
      if (normalizedAllocations.isEmpty) {
        _allocationsByItem.remove(key);
      } else {
        _allocationsByItem[key] = normalizedAllocations;
      }
      _persistAllocations(target.itemCd, normalizedAllocations);
    }
    notifyListeners();
    return null;
  }

  bool itemMatchesLocationFilter(String itemCd, String? locationId) {
    final needle = locationId?.trim() ?? '';
    if (needle.isEmpty) return true;
    final subtree = locationSubtreeIds(needle);
    if (subtree.isEmpty) return false;
    final entries = _allocationsByItem[_itemKey(itemCd)] ?? const [];
    return entries.any(
      (entry) => entry.quantity > 0 && subtree.contains(entry.locationId),
    );
  }

  bool itemMatchesColorFilter(String itemCd, String? colorHex) {
    final needle = colorHex?.trim().toUpperCase() ?? '';
    if (needle.isEmpty) return true;
    final entries = _allocationsByItem[_itemKey(itemCd)] ?? const [];
    return entries.any(
      (entry) =>
          entry.quantity > 0 &&
          locationById(entry.locationId) != null &&
          effectiveColorHex(entry.locationId) == needle,
    );
  }

  bool itemMatchesLocationText(String itemCd, String query) {
    final needle = ProductSearchEngine.normalize(query);
    if (needle.isEmpty) return true;
    final entries = _allocationsByItem[_itemKey(itemCd)] ?? const [];
    final buffer = StringBuffer();
    for (final entry in entries) {
      if (entry.quantity <= 0) continue;
      final path = locationPath(entry.locationId);
      for (final location in path) {
        buffer
          ..write(' ')
          ..write(location.name)
          ..write(' ')
          ..write(location.levelType.label)
          ..write(' ')
          ..write(effectiveColorName(location.id));
      }
    }
    final haystack = ProductSearchEngine.normalize(buffer.toString());
    if (haystack.isEmpty) return false;
    if (haystack.contains(needle)) return true;
    final tokens = ProductSearchEngine.tokenize(query);
    if (tokens.isEmpty) return false;
    final hayTokens = ProductSearchEngine.tokenize(haystack);
    for (final token in tokens) {
      final matched = hayTokens.any(
        (candidate) =>
            candidate == token ||
            (token.length >= 2 && candidate.startsWith(token)) ||
            (token.length >= 4 && candidate.contains(token)),
      );
      if (!matched) return false;
    }
    return true;
  }

  Set<String> _locationQueryVocabulary() {
    final vocab = <String>{};
    for (final level in StorageLevel.values) {
      vocab.addAll(ProductSearchEngine.tokenize(level.label));
    }
    for (final location in storageLocations) {
      vocab.addAll(ProductSearchEngine.tokenize(location.name));
    }
    return vocab;
  }

  Set<String> _locationPathTokens(String locationId) {
    final tokens = <String>{};
    for (final location in locationPath(locationId)) {
      tokens.addAll(ProductSearchEngine.tokenize(location.name));
      tokens.addAll(ProductSearchEngine.tokenize(location.levelType.label));
    }
    return tokens;
  }

  bool _pathMatchesLocationTokens(Set<String> pathTokens, List<String> tokens) {
    for (final token in tokens) {
      final matched = pathTokens.any(
        (candidate) =>
            candidate == token ||
            (token.length >= 2 && candidate.startsWith(token)),
      );
      if (!matched) return false;
    }
    return true;
  }

  bool _itemMatchesLocationTokens(String itemCd, List<String> tokens) {
    if (tokens.isEmpty) return true;
    final entries = _allocationsByItem[_itemKey(itemCd)] ?? const [];
    for (final entry in entries) {
      if (entry.quantity <= 0) continue;
      if (locationById(entry.locationId) == null) continue;
      if (_pathMatchesLocationTokens(
        _locationPathTokens(entry.locationId),
        tokens,
      )) {
        return true;
      }
    }
    return false;
  }

  Future<List<ProductMatch>> _directSearch(
    String query, {
    required int limit,
  }) async {
    final repo = _productRepository;
    if (_productsReady && repo != null) {
      try {
        return await repo.search(query, limit: limit);
      } catch (error) {
        debugPrint('Product search fell back to in-memory scan: $error');
      }
    }
    return ProductSearchEngine.rank(items, query, limit: limit);
  }

  // ---------------------------------------------------------------------------
  // Items
  // ---------------------------------------------------------------------------

  List<String> _cleanAliases(String name, Iterable<String> aliases) {
    final seen = <String>{};
    final result = <String>[];
    final nameKey = name.trim().toLowerCase();
    for (final raw in aliases) {
      final value = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (value.isEmpty) continue;
      final key = value.toLowerCase();
      if (key == nameKey) continue;
      if (seen.add(key)) result.add(value);
    }
    return result;
  }

  String? _classificationError(String code) {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return 'Item class is required.';
    if (itemClassifications.isNotEmpty &&
        findItemClassificationByCode(trimmed) == null) {
      return 'Select a valid item class from the catalog.';
    }
    return null;
  }

  ItemClassification? findItemClassificationByCode(String code) {
    final needle = code.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final entry in itemClassifications) {
      if (entry.code.toLowerCase() == needle) return entry;
    }
    return null;
  }

  List<ItemClassification> searchItemClassifications(
    String query, {
    int limit = 8,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return itemClassifications.take(limit).toList();
    final qTokens = ProductSearchEngine.tokenize(q);
    final scored = <({ItemClassification item, double score})>[];
    for (final entry in itemClassifications) {
      final code = entry.code.toLowerCase();
      final desc = entry.description.toLowerCase();
      final descWords = desc.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty);
      final keywords = ProductSearchEngine.tokenize(entry.keywords);
      var score = 0.0;
      if (code == q) {
        score = 200;
      } else if (code.startsWith(q)) {
        score = 160 - (code.length - q.length) * 0.5;
      } else if (code.contains(q)) {
        score = 140;
      }
      if (desc == q) {
        if (score < 130) score = 130;
      } else if (desc.startsWith(q)) {
        if (score < 120) score = 120;
      } else if (desc.contains(q)) {
        if (score < 110) score = 110;
      }
      if (qTokens.isNotEmpty) {
        var matched = 0.0;
        for (final token in qTokens) {
          var best = 0.0;
          for (final word in [code, ...descWords, ...keywords]) {
            if (word.isEmpty) continue;
            if (word == token) {
              best = 1;
              break;
            }
            if (token.length >= 2 && word.startsWith(token)) {
              if (0.9 > best) best = 0.9;
            } else if (token.length >= 4 && word.contains(token)) {
              if (0.75 > best) best = 0.75;
            }
          }
          matched += best;
        }
        final coverage = matched / qTokens.length;
        if (coverage > 0) {
          final tokenScore = 40 + coverage * 70;
          if (tokenScore > score) score = tokenScore;
        }
      }
      if (score > 0) scored.add((item: entry, score: score));
    }
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.item.code.compareTo(b.item.code);
    });
    return scored.take(limit).map((entry) => entry.item).toList();
  }

  ItemClassification? suggestItemClassification(String text) {
    final query = text.trim();
    if (query.isEmpty) return null;
    final compactQuery = ProductSearchEngine.compact(query);
    if (compactQuery.isEmpty) return null;
    final tokens = ProductSearchEngine.tokenize(query)
        .where(
          (token) =>
              token.length >= 3 && !_classificationStopWords.contains(token),
        )
        .toList();
    ItemClassification? best;
    var bestScore = 0.0;
    for (final entry in itemClassifications) {
      final descCompact = ProductSearchEngine.compact(entry.description);
      final descTokens = ProductSearchEngine.tokenize(entry.description);
      final keywordTokens = ProductSearchEngine.tokenize(entry.keywords);
      var score = 0.0;
      if (descCompact.length >= 4) {
        if (descCompact == compactQuery) {
          score += 90;
        } else if (descCompact.contains(compactQuery) ||
            (compactQuery.contains(descCompact) &&
                compactQuery.length <= descCompact.length + 12)) {
          score += 72;
        }
      }
      for (final token in tokens) {
        if (descTokens.any(
          (word) =>
              word == token ||
              (word.length >= 4 && token.length >= 4 && word.startsWith(token)),
        )) {
          score += 18;
        } else if (keywordTokens.any(
          (word) =>
              word == token ||
              (word.length >= 4 &&
                  token.length >= 4 &&
                  (word.startsWith(token) || token.startsWith(word))),
        )) {
          score += 13;
        }
      }
      if (tokens.isEmpty && score == 0) continue;
      if (score > bestScore) {
        bestScore = score;
        best = entry;
      }
    }
    return bestScore >= 13 ? best : null;
  }

  String nextItemCode() {
    const prefix = 'RW1010111';
    final pattern = RegExp('^$prefix(\\d{6})\$');
    final used = <String>{};
    var maxSeq = 0;
    for (final item in items) {
      final code = item.itemCd.trim();
      used.add(code.toLowerCase());
      final match = pattern.firstMatch(code);
      if (match != null) {
        final seq = int.tryParse(match.group(1) ?? '') ?? 0;
        if (seq > maxSeq) maxSeq = seq;
      }
    }
    var next = maxSeq + 1;
    while (true) {
      final candidate = '$prefix${next.toString().padLeft(6, '0')}';
      if (!used.contains(candidate.toLowerCase())) return candidate;
      next += 1;
    }
  }

  String? _barcodeConflict(String barcode, {String? excludeItemCd}) {
    final needle = barcode.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final existing in items) {
      if (excludeItemCd != null &&
          existing.itemCd.toLowerCase() == excludeItemCd.toLowerCase()) {
        continue;
      }
      if (existing.bcd.trim().toLowerCase() == needle) {
        return 'Barcode ${barcode.trim()} is already assigned to ${existing.itemCd}.';
      }
    }
    return null;
  }

  String? addItem(Item item) {
    if (!hasPermission(AppPermission.itemsManage)) {
      return 'You do not have permission to manage items.';
    }
    final code = item.itemCd.trim();
    if (code.isEmpty) return 'Item code is required.';
    if (item.itemNm.trim().isEmpty) return 'Item name is required.';
    final rangeError = item.priceRangeError;
    if (rangeError != null) return rangeError;
    if (items.any((i) => i.itemCd.trim().toLowerCase() == code.toLowerCase())) {
      return 'An item with this code already exists.';
    }
    final classError = _classificationError(item.itemClsCd);
    if (classError != null) return classError;
    final categoryKey = item.categoryId.trim();
    if (categoryKey.isNotEmpty && productCategoryById(categoryKey) == null) {
      return 'Select a valid product category.';
    }
    final normalizedTax = TaxEngine.normalizeTaxType(item.taxTyCd);
    if (taxCategoryByCode(normalizedTax) == null) {
      return 'Select a valid tax category.';
    }
    final barcodeError = _barcodeConflict(item.bcd);
    if (barcodeError != null) return barcodeError;
    item.itemCd = code;
    item.itemNm = item.itemNm.trim();
    item.itemClsCd = item.itemClsCd.trim();
    item.categoryId = categoryKey;
    item.taxTyCd = normalizedTax;
    item.bcd = item.bcd.trim();
    item.aliases = _cleanAliases(item.itemNm, item.aliases);
    items.insert(0, item);
    _persistUpsert(item);
    notifyListeners();
    return null;
  }

  String? updateItem(String originalCode, Item updated) {
    if (!hasPermission(AppPermission.itemsManage)) {
      return 'You do not have permission to manage items.';
    }
    final index = items.indexWhere(
      (i) => i.itemCd.toLowerCase() == originalCode.toLowerCase(),
    );
    if (index < 0) return 'Item not found.';
    final previousCode = items[index].itemCd;
    final code = updated.itemCd.trim();
    if (code.isEmpty) return 'Item code is required.';
    if (updated.itemNm.trim().isEmpty) return 'Item name is required.';
    final rangeError = updated.priceRangeError;
    if (rangeError != null) return rangeError;
    if (code.toLowerCase() != previousCode.toLowerCase() &&
        items.any((i) => i.itemCd.toLowerCase() == code.toLowerCase())) {
      return 'An item with this code already exists.';
    }
    final classError = _classificationError(updated.itemClsCd);
    if (classError != null) return classError;
    final categoryKey = updated.categoryId.trim();
    if (categoryKey.isNotEmpty && productCategoryById(categoryKey) == null) {
      return 'Select a valid product category.';
    }
    final normalizedTax = TaxEngine.normalizeTaxType(updated.taxTyCd);
    if (taxCategoryByCode(normalizedTax) == null) {
      return 'Select a valid tax category.';
    }
    final barcodeError = _barcodeConflict(updated.bcd, excludeItemCd: previousCode);
    if (barcodeError != null) return barcodeError;
    updated.itemCd = code;
    updated.itemNm = updated.itemNm.trim();
    updated.itemClsCd = updated.itemClsCd.trim();
    updated.categoryId = categoryKey;
    updated.taxTyCd = normalizedTax;
    updated.bcd = updated.bcd.trim();
    updated.aliases = _cleanAliases(updated.itemNm, updated.aliases);
    items[index] = updated;
    final oldKey = _itemKey(previousCode);
    final newKey = _itemKey(updated.itemCd);
    final images = _imagesByItem.remove(oldKey);
    if (images != null) {
      _imagesByItem[newKey] = [
        for (final image in images) image.copyWith(itemCd: updated.itemCd),
      ];
    }
    final allocations = _allocationsByItem.remove(oldKey);
    if (allocations != null) {
      _allocationsByItem[newKey] = [
        for (final allocation in allocations)
          allocation.copyWith(itemCd: updated.itemCd),
      ];
    }
    _persistUpsert(updated, previousItemCd: previousCode);
    notifyListeners();
    return null;
  }

  void deleteItem(String itemCd) {
    if (!hasPermission(AppPermission.itemsManage)) return;
    items.removeWhere(
      (i) => i.itemCd.toLowerCase() == itemCd.toLowerCase(),
    );
    final key = _itemKey(itemCd);
    _imagesByItem.remove(key);
    _allocationsByItem.remove(key);
    _persistDelete(itemCd);
    notifyListeners();
  }

  Future<List<ProductMatch>> searchProducts(
    String query, {
    int limit = 30,
    String? locationId,
    String? colorHex,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final tokens = ProductSearchEngine.tokenize(trimmed);
    if (tokens.isEmpty) return const [];
    final vocab = _locationQueryVocabulary();
    final locationTokens = <String>[];
    final productTokens = <String>[];
    for (final token in tokens) {
      if (vocab.contains(token)) {
        locationTokens.add(token);
      } else {
        productTokens.add(token);
      }
    }
    final locationFilter = locationId?.trim() ?? '';
    final colorFilter = colorHex?.trim().toUpperCase() ?? '';
    bool passesFilters(String itemCd) =>
        itemMatchesLocationFilter(
          itemCd,
          locationFilter.isEmpty ? null : locationFilter,
        ) &&
        itemMatchesColorFilter(
          itemCd,
          colorFilter.isEmpty ? null : colorFilter,
        );

    if (locationTokens.isNotEmpty && productTokens.isEmpty) {
      final qNorm = ProductSearchEngine.normalize(trimmed);
      final results = <ProductMatch>[];
      for (final item in items) {
        if (!passesFilters(item.itemCd)) continue;
        if (!_itemMatchesLocationTokens(item.itemCd, locationTokens)) continue;
        var exactPath = false;
        for (final entry in allocationsFor(item.itemCd)) {
          if (ProductSearchEngine.normalize(
                locationPathLabel(entry.location.id),
              ) ==
              qNorm) {
            exactPath = true;
            break;
          }
        }
        results.add(
          ProductMatch(
            item: item,
            score: exactPath ? 1000 : 980,
            matchedField: 'Location',
          ),
        );
      }
      results.sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        return a.item.itemNm.toLowerCase().compareTo(b.item.itemNm.toLowerCase());
      });
      return results.length <= limit ? results : results.sublist(0, limit);
    }

    final hasFilters = locationFilter.isNotEmpty || colorFilter.isNotEmpty;
    final searchLimit = hasFilters || locationTokens.isNotEmpty ? 1000 : limit;
    List<ProductMatch> matches;
    if (locationTokens.isNotEmpty) {
      matches = await _directSearch(
        productTokens.join(' '),
        limit: searchLimit,
      );
      matches = matches
          .where(
            (match) =>
                passesFilters(match.item.itemCd) &&
                _itemMatchesLocationTokens(match.item.itemCd, locationTokens),
          )
          .toList();
    } else {
      matches = await _directSearch(trimmed, limit: searchLimit);
      if (hasFilters) {
        matches = matches
            .where((match) => passesFilters(match.item.itemCd))
            .toList();
      }
    }
    return matches.length <= limit ? matches : matches.sublist(0, limit);
  }

  Future<ProductMatch?> findProduct(String query) async {
    final matches = await searchProducts(query, limit: 5);
    if (matches.isEmpty) return null;
    return matches.first;
  }

  // ---------------------------------------------------------------------------
  // Customers
  // ---------------------------------------------------------------------------

  String nextCustomerNo() {
    var max = 0;
    for (final customer in customers) {
      final value = int.tryParse(customer.custNo) ?? 0;
      if (value > max) max = value;
    }
    return '${max + 1}';
  }

  String? addCustomer(Customer customer) {
    if (!hasPermission(AppPermission.customersManage)) {
      return 'You do not have permission to manage customers.';
    }
    final trimNo = customer.custNo.trim();
    final trimTin = customer.custTin.trim();
    final trimNm = customer.custNm.trim();
    if (trimNm.isEmpty) return 'Customer name is required.';
    if (trimTin.isEmpty) return 'Customer TIN is required (use NA for walk-in).';
    if (trimNo.isEmpty) return 'Customer number is required.';
    if (customers.any((c) => c.custNo == trimNo)) {
      return 'Customer number already exists.';
    }
    final isWalkIn = trimTin.toUpperCase() == 'NA';
    if (customer.custTypeId.trim().isNotEmpty &&
        customerTypeById(customer.custTypeId.trim()) == null) {
      return 'Select a valid customer type.';
    }
    if (!isWalkIn &&
        customers.any(
          (c) => c.custTin.trim().toLowerCase() == trimTin.toLowerCase(),
        )) {
      return 'A customer with this TIN already exists.';
    }
    final normalized = Customer(
      custNo: trimNo,
      custTin: isWalkIn ? 'NA' : trimTin,
      custNm: trimNm,
      custBhfId: customer.custBhfId,
      custTypeId: customer.custTypeId.trim(),
      adrs: customer.adrs.trim(),
      telNo: customer.telNo.trim(),
      email: customer.email.trim(),
      useYn: customer.useYn,
    );
    customers.add(normalized);
    _persistCustomer(normalized);
    notifyListeners();
    return null;
  }

  String? updateCustomer(String originalNo, Customer updated) {
    if (!hasPermission(AppPermission.customersManage)) {
      return 'You do not have permission to manage customers.';
    }
    final index = customers.indexWhere((c) => c.custNo == originalNo);
    if (index < 0) return 'Customer not found.';
    final trimNo = updated.custNo.trim();
    final trimTin = updated.custTin.trim();
    final trimNm = updated.custNm.trim();
    if (trimNm.isEmpty) return 'Customer name is required.';
    if (trimTin.isEmpty) return 'Customer TIN is required (use NA for walk-in).';
    if (trimNo.isEmpty) return 'Customer number is required.';
    if (trimNo != originalNo &&
        customers.any((c) => c.custNo == trimNo)) {
      return 'Customer number already exists.';
    }
    final isWalkIn = trimTin.toUpperCase() == 'NA';
    if (updated.custTypeId.trim().isNotEmpty &&
        customerTypeById(updated.custTypeId.trim()) == null) {
      return 'Select a valid customer type.';
    }
    if (!isWalkIn &&
        customers.any(
          (c) =>
              c.custNo != originalNo &&
              c.custTin.trim().toLowerCase() == trimTin.toLowerCase(),
        )) {
      return 'A customer with this TIN already exists.';
    }
    final normalized = Customer(
      custNo: trimNo,
      custTin: isWalkIn ? 'NA' : trimTin,
      custNm: trimNm,
      custBhfId: updated.custBhfId,
      custTypeId: updated.custTypeId.trim(),
      adrs: updated.adrs.trim(),
      telNo: updated.telNo.trim(),
      email: updated.email.trim(),
      useYn: updated.useYn,
    );
    customers[index] = normalized;
    _persistCustomer(normalized, previousCustNo: originalNo);
    notifyListeners();
    return null;
  }

  String? deleteCustomer(String custNo) {
    if (!hasPermission(AppPermission.customersManage)) {
      return 'You do not have permission to manage customers.';
    }
    final customer = customers.firstWhere(
      (c) => c.custNo == custNo,
      orElse: () => Customer(custNo: '', custTin: '', custNm: ''),
    );
    if (customer.custNo.isEmpty) return 'Customer not found.';
    if (customer.custNo == '1') return 'The walk-in customer cannot be deleted.';
    if (sales.any((s) => s.custTin == customer.custTin)) {
      return 'This customer is referenced by existing invoices.';
    }
    customers.removeWhere((c) => c.custNo == custNo);
    _persistDeleteCustomer(custNo);
    notifyListeners();
    return null;
  }

  // ---------------------------------------------------------------------------
  // Roles
  // ---------------------------------------------------------------------------

  String? addRole(AppRole role) {
    if (!hasPermission(AppPermission.rolesManage)) {
      return 'You do not have permission to manage roles.';
    }
    final name = role.name.trim();
    if (name.isEmpty) return 'Role name is required.';
    if (roles.any((entry) => entry.name.toLowerCase() == name.toLowerCase())) {
      return 'A role with this name already exists.';
    }
    final rawId = role.id.trim();
    final id = rawId.isEmpty ? 'role-${const Uuid().v4()}' : rawId;
    if (roles.any((entry) => entry.id.toLowerCase() == id.toLowerCase())) {
      return 'A role with this ID already exists.';
    }
    final normalized = AppRole(
      id: id,
      name: name,
      description: role.description.trim(),
      permissions: _sanitizePermissions(role.permissions),
      isSystem: false,
    );
    roles.add(normalized);
    _persistRoles();
    notifyListeners();
    return null;
  }

  String? updateRole(String roleId, AppRole updated) {
    if (!hasPermission(AppPermission.rolesManage)) {
      return 'You do not have permission to manage roles.';
    }
    final index = roles.indexWhere(
      (entry) => entry.id.toLowerCase() == roleId.toLowerCase(),
    );
    if (index < 0) return 'Role not found.';
    final existing = roles[index];
    if (existing.isAdministrator) {
      return 'The Administrator role always has full access and cannot be changed.';
    }
    final name = updated.name.trim();
    if (name.isEmpty) return 'Role name is required.';
    if (existing.isSystem && name != existing.name) {
      return 'System role names cannot be changed.';
    }
    if (roles.any(
      (entry) =>
          entry.id.toLowerCase() != existing.id.toLowerCase() &&
          entry.name.toLowerCase() == name.toLowerCase(),
    )) {
      return 'A role with this name already exists.';
    }
    final permissions = _sanitizePermissions(updated.permissions);
    if (!permissions.contains(AppPermission.rolesManage.key) &&
        _activePermissionCount(AppPermission.rolesManage) > 0 &&
        _activePermissionCountExcludingRole(
              existing,
              AppPermission.rolesManage,
            ) ==
            0) {
      return 'At least one active user must keep role management access.';
    }
    roles[index] = AppRole(
      id: existing.id,
      name: name,
      description: updated.description.trim(),
      permissions: permissions,
      isSystem: existing.isSystem,
    );
    _persistRoles();
    notifyListeners();
    return null;
  }

  String? deleteRole(String roleId) {
    if (!hasPermission(AppPermission.rolesManage)) {
      return 'You do not have permission to manage roles.';
    }
    final index = roles.indexWhere(
      (entry) => entry.id.toLowerCase() == roleId.toLowerCase(),
    );
    if (index < 0) return 'Role not found.';
    final existing = roles[index];
    if (existing.isSystem) return 'System roles cannot be deleted.';
    if (users.any((user) => roleForUser(user)?.id == existing.id)) {
      return 'This role is assigned to one or more users.';
    }
    if (existing.hasPermission(AppPermission.rolesManage.key) &&
        _activePermissionCount(AppPermission.rolesManage) > 0 &&
        _activePermissionCountExcludingRole(
              existing,
              AppPermission.rolesManage,
            ) ==
            0) {
      return 'At least one active user must keep role management access.';
    }
    roles.removeAt(index);
    _persistRoles();
    notifyListeners();
    return null;
  }

  // ---------------------------------------------------------------------------
  // Users
  // ---------------------------------------------------------------------------

  String? addUser(AppUser user) {
    if (!hasPermission(AppPermission.usersManage)) {
      return 'You do not have permission to manage users.';
    }
    final userId = user.userId.trim();
    final userNm = user.userNm.trim();
    final rawPwd = user.pwd;
    if (userId.isEmpty) return 'User ID is required.';
    if (userNm.isEmpty) return 'Full name is required.';
    if (rawPwd.isEmpty) return 'Password is required.';
    if (!PasswordHasher.isHashed(rawPwd) && rawPwd.length < 4) {
      return 'Password must be at least 4 characters.';
    }
    if (users.any((u) => u.userId.toLowerCase() == userId.toLowerCase())) {
      return 'This user ID already exists.';
    }
    final role = roleByIdentifier(user.role);
    if (role == null) return 'Select a valid role.';
    final normalized = AppUser(
      userId: userId,
      userNm: userNm,
      pwd: PasswordHasher.isHashed(rawPwd)
          ? rawPwd
          : PasswordHasher.hashPassword(rawPwd),
      role: role.id,
      useYn: user.useYn,
    );
    users.add(normalized);
    _persistUser(normalized);
    notifyListeners();
    return null;
  }

  String? updateUser(String originalId, AppUser updated) {
    if (!hasPermission(AppPermission.usersManage)) {
      return 'You do not have permission to manage users.';
    }
    final index = users.indexWhere(
      (u) => u.userId.toLowerCase() == originalId.toLowerCase(),
    );
    if (index < 0) return 'User not found.';
    final userId = updated.userId.trim();
    final userNm = updated.userNm.trim();
    final rawPwd = updated.pwd;
    if (userId.isEmpty) return 'User ID is required.';
    if (userNm.isEmpty) return 'Full name is required.';
    if (rawPwd.isEmpty) return 'Password is required.';
    if (!PasswordHasher.isHashed(rawPwd) && rawPwd.length < 4) {
      return 'Password must be at least 4 characters.';
    }
    if (originalId.toLowerCase() != userId.toLowerCase() &&
        users.any(
          (u) => u.userId.toLowerCase() == userId.toLowerCase(),
        )) {
      return 'This user ID already exists.';
    }
    final role = roleByIdentifier(updated.role);
    if (role == null) return 'Select a valid role.';
    final previous = users[index];
    final isCurrent = currentUser?.userId.toLowerCase() ==
        previous.userId.toLowerCase();
    if (isCurrent && !updated.useYn) {
      return 'You cannot disable the signed-in user.';
    }
    final normalized = AppUser(
      userId: userId,
      userNm: userNm,
      pwd: PasswordHasher.isHashed(rawPwd)
          ? rawPwd
          : PasswordHasher.hashPassword(rawPwd),
      role: role.id,
      useYn: updated.useYn,
    );
    final nextUsers = [
      for (final entry in users)
        if (entry.userId.toLowerCase() == previous.userId.toLowerCase())
          normalized
        else
          entry,
    ];
    if (_activePermissionCount(AppPermission.rolesManage) > 0 &&
        _countActivePermission(nextUsers, AppPermission.rolesManage) == 0) {
      return 'At least one active user must keep role management access.';
    }
    users[index] = normalized;
    if (isCurrent) {
      currentUser = normalized;
      if (previous.userId != userId) {
        unawaited(_prefs.setString(_kSession, userId));
      }
    }
    _persistUser(normalized, previousUserId: originalId);
    notifyListeners();
    return null;
  }

  String? deleteUser(String userId) {
    if (!hasPermission(AppPermission.usersManage)) {
      return 'You do not have permission to manage users.';
    }
    if (currentUser?.userId.toLowerCase() == userId.toLowerCase()) {
      return 'You cannot delete the signed-in user.';
    }
    final target = users
        .where((u) => u.userId.toLowerCase() == userId.toLowerCase())
        .toList();
    if (target.isEmpty) return 'User not found.';
    final targetRole = roleForUser(target.first);
    if (targetRole?.isAdministrator == true &&
        _countActivePermission(users, AppPermission.rolesManage) <= 1) {
      return 'At least one active administrator is required.';
    }
    final nextUsers = users
        .where((u) => u.userId.toLowerCase() != userId.toLowerCase())
        .toList();
    if (_activePermissionCount(AppPermission.rolesManage) > 0 &&
        _countActivePermission(nextUsers, AppPermission.rolesManage) == 0) {
      return 'At least one active user must keep role management access.';
    }
    users.removeWhere((u) => u.userId.toLowerCase() == userId.toLowerCase());
    _persistDeleteUser(target.first.userId);
    notifyListeners();
    return null;
  }
}
