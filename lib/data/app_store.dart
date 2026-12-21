import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/formatters.dart';
import '../core/utils/tax_engine.dart';
import '../models/models.dart';
import 'demo_seed.dart';
import 'products/product_repository.dart';
import 'products/product_repository_factory.dart';
import 'products/product_repository_prefs.dart';
import 'products/product_search.dart';

/// Application store: session, taxpayer settings, master data, sales ledger
/// and local persistence. The online VSDC upload queue lands behind the same
/// repository surface in the next phase.
class AppStore extends ChangeNotifier {
  AppStore._(this._prefs);

  final SharedPreferences _prefs;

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
  List<Item> items = [];
  List<ItemClassification> itemClassifications = [];
  List<StorageLocation> storageLocations = [];
  final Map<String, List<ProductImage>> _imagesByItem = {};
  final Map<String, List<ProductLocation>> _allocationsByItem = {};
  List<Customer> customers = [];
  List<Sale> sales = [];
  AppUser? currentUser;

  final List<Purchase> purchases = DemoSeed.purchases();
  final List<ImportItem> imports = DemoSeed.imports();
  final List<CodeEntry> codes = DemoSeed.codes();

  static Future<AppStore> bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    final store = AppStore._(prefs);
    await store._bootstrapProducts();
    store._load();
    return store;
  }

  Future<void> _bootstrapProducts() async {
    var repo = createProductRepository(_prefs);
    try {
      await repo.init();
      await _migrateAndLoadProducts(repo);
    } catch (error) {
      debugPrint('SQLite product storage unavailable, using local preferences: $error');
      repo = PrefsProductRepository(_prefs);
      await repo.init();
      await _migrateAndLoadProducts(repo);
    }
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

  void _load() {
    settings = _readMap(_kSettings, DeviceSettings.fromJson) ?? DemoSeed.settings();
    users = _readList(_kUsers, AppUser.fromJson) ?? DemoSeed.users();
    customers = _readList(_kCustomers, Customer.fromJson) ?? DemoSeed.customers();
    final storedSales = _readList(_kSales, Sale.fromJson);
    if (storedSales != null) {
      sales = storedSales;
    } else {
      _seedDemoSales();
    }
    final sessionId = _prefs.getString(_kSession);
    if (sessionId != null) {
      for (final user in users) {
        if (user.userId == sessionId) {
          currentUser = user;
          break;
        }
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
    _saveSettings();
    _saveSales();
  }

  // ---------------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------------

  void _saveSettings() => _prefs.setString(_kSettings, jsonEncode(settings.toJson()));
  void _saveUsers() =>
      _prefs.setString(_kUsers, jsonEncode(users.map((e) => e.toJson()).toList()));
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

  void _saveCustomers() => _prefs.setString(
      _kCustomers, jsonEncode(customers.map((e) => e.toJson()).toList()));
  void _saveSales() =>
      _prefs.setString(_kSales, jsonEncode(sales.map((e) => e.toJson()).toList()));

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
    if (match.pwd != password) return 'Incorrect password. Please try again.';
    currentUser = match;
    _prefs.setString(_kSession, match.userId);
    notifyListeners();
    return null;
  }

  void logout() {
    currentUser = null;
    _prefs.remove(_kSession);
    notifyListeners();
  }

  String? changePassword(String currentPwd, String newPwd) {
    final user = currentUser;
    if (user == null) return 'No signed-in user.';
    if (user.pwd != currentPwd) return 'Current password is incorrect.';
    if (newPwd.length < 4) return 'New password must be at least 4 characters.';
    if (newPwd == currentPwd) {
      return 'New password must be different from the current password.';
    }
    user.pwd = newPwd;
    _saveUsers();
    notifyListeners();
    return null;
  }

  void updateSettings(DeviceSettings updated) {
    settings = updated;
    _saveSettings();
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
    var seq = 0;
    for (final draft in drafts) {
      final line = draft.line;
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
        prc: draft.item.dftPrc,
        splyAmt: line.splyAmt,
        dcRt: draft.discountRate,
        dcAmt: line.dcAmt,
        taxTyCd: TaxEngine.normalizeTaxType(draft.item.taxTyCd),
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
      pmtTyCd: pmtTyCd,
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
    _saveSettings();
    _saveItems();
    _saveSales();
    notifyListeners();
    return sale;
  }

  /// Creates a refund credit note (`RCPT_TY_CD = R`) referencing [originalInvcNo].
  /// When [quantities] is null the whole invoice is credited; otherwise the map
  /// of `itemCd -> qty` selects a partial credit note.
  Sale? issueCreditNote(int originalInvcNo, {Map<String, double>? quantities}) {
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
      drafts.add(SaleDraft(item: source, qty: qty, discountRate: line.dcRt));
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
    _saveSettings();
    _saveItems();
    _saveSales();
    notifyListeners();
    return credit;
  }

  /// Simulates the VSDC submission of unsent receipts. Marks invoices as sent
  /// and moves pending sales to the approved (02) status.
  int sendToRra({int? invcNo}) {
    final stamp = nowStamp();
    var count = 0;
    for (final sale in sales) {
      if (invcNo != null && sale.invcNo != invcNo) continue;
      if (sale.sent) continue;
      sale.sent = true;
      sale.sentDt = stamp;
      if (sale.salesSttsCd == '01') sale.salesSttsCd = '02';
      count += 1;
    }
    if (count > 0) {
      _saveSales();
      notifyListeners();
    }
    return count;
  }

  bool modifySale(
    int invcNo, {
    required Customer customer,
    required String pmtTyCd,
    required String remark,
  }) {
    final sale = saleByInvc(invcNo);
    if (sale == null || sale.sent) return false;
    sale.custTin = customer.custTin;
    sale.custNm = customer.custNm;
    sale.custBhfId = customer.custBhfId;
    sale.pmtTyCd = pmtTyCd;
    sale.remark = remark;
    _saveSales();
    notifyListeners();
    return true;
  }

  String? deleteSale(int invcNo) {
    final sale = saleByInvc(invcNo);
    if (sale == null) return 'Invoice not found.';
    if (sale.sent) {
      return 'Sent invoices cannot be deleted. Issue a credit note or cancellation instead.';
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
    _saveItems();
    _saveSales();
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
  }) {
    if (name.trim().isEmpty) return 'Location name is required.';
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
    final error = _locationValidationError(
      name: location.name,
      parentId: location.parentId,
      levelType: location.levelType,
      colorHex: location.colorHex,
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
      levelType: location.levelType,
      colorHex: location.colorHex.trim().toUpperCase(),
      colorName: location.colorName.trim(),
      sortOrder: location.sortOrder > 0 ? location.sortOrder : nextOrder,
    );
    storageLocations.add(saved);
    _persistLocation(saved);
    notifyListeners();
    return null;
  }

  String? updateLocation(String originalId, StorageLocation updated) {
    final index = storageLocations.indexWhere((l) => l.id == originalId);
    if (index < 0) return 'Location was not found.';
    final error = _locationValidationError(
      name: updated.name,
      parentId: updated.parentId,
      levelType: updated.levelType,
      colorHex: updated.colorHex,
      editingId: originalId,
    );
    if (error != null) return error;
    final parentKey = updated.parentId?.trim() ?? '';
    final saved = StorageLocation(
      id: originalId,
      parentId: parentKey.isEmpty ? null : parentKey,
      name: updated.name.trim(),
      levelType: updated.levelType,
      colorHex: updated.colorHex.trim().toUpperCase(),
      colorName: updated.colorName.trim(),
      sortOrder: updated.sortOrder,
    );
    storageLocations[index] = saved;
    _persistLocation(saved);
    notifyListeners();
    return null;
  }

  String? deleteLocation(String locationId) {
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
    final item = items.where(
      (candidate) => candidate.itemCd.toLowerCase() == itemCd.trim().toLowerCase(),
    );
    if (item.isEmpty) return 'Item was not found.';
    final target = item.first;
    final key = _itemKey(target.itemCd);
    if (images != null) {
      final normalized = <ProductImage>[];
      for (var i = 0; i < images.length; i++) {
        final image = images[i];
        normalized.add(
          image.copyWith(
            itemCd: target.itemCd,
            sortOrder: i,
            isPrimary: image.isPrimary,
          ),
        );
      }
      if (normalized.isNotEmpty) {
        var primaryIndex = normalized.indexWhere((image) => image.isPrimary);
        if (primaryIndex < 0) primaryIndex = 0;
        for (var i = 0; i < normalized.length; i++) {
          normalized[i] = normalized[i].copyWith(isPrimary: i == primaryIndex);
        }
      }
      if (normalized.isEmpty) {
        _imagesByItem.remove(key);
      } else {
        _imagesByItem[key] = normalized;
      }
      _persistImages(target.itemCd, normalized);
    }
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
      final normalized = <ProductLocation>[
        for (final entry in aggregated.entries)
          ProductLocation(
            itemCd: target.itemCd,
            locationId: entry.key,
            quantity: ((entry.value * 100).round() / 100),
          ),
      ];
      final total = normalized.fold<double>(0, (sum, entry) => sum + entry.quantity);
      if (total > target.stock) {
        target.stock = total;
        _persistUpsert(target);
      }
      if (normalized.isEmpty) {
        _allocationsByItem.remove(key);
      } else {
        _allocationsByItem[key] = normalized;
      }
      _persistAllocations(target.itemCd, normalized);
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
    final code = item.itemCd.trim();
    if (code.isEmpty) return 'Item code is required.';
    if (item.itemNm.trim().isEmpty) return 'Item name is required.';
    if (items.any((i) => i.itemCd.trim().toLowerCase() == code.toLowerCase())) {
      return 'An item with this code already exists.';
    }
    final classError = _classificationError(item.itemClsCd);
    if (classError != null) return classError;
    final barcodeError = _barcodeConflict(item.bcd);
    if (barcodeError != null) return barcodeError;
    item.itemCd = code;
    item.itemNm = item.itemNm.trim();
    item.itemClsCd = item.itemClsCd.trim();
    item.bcd = item.bcd.trim();
    item.aliases = _cleanAliases(item.itemNm, item.aliases);
    items.insert(0, item);
    _persistUpsert(item);
    notifyListeners();
    return null;
  }

  String? updateItem(String originalCode, Item updated) {
    final index = items.indexWhere(
      (i) => i.itemCd.toLowerCase() == originalCode.toLowerCase(),
    );
    if (index < 0) return 'Item not found.';
    final previousCode = items[index].itemCd;
    final code = updated.itemCd.trim();
    if (code.isEmpty) return 'Item code is required.';
    if (updated.itemNm.trim().isEmpty) return 'Item name is required.';
    if (code.toLowerCase() != previousCode.toLowerCase() &&
        items.any((i) => i.itemCd.toLowerCase() == code.toLowerCase())) {
      return 'An item with this code already exists.';
    }
    final classError = _classificationError(updated.itemClsCd);
    if (classError != null) return classError;
    final barcodeError = _barcodeConflict(updated.bcd, excludeItemCd: previousCode);
    if (barcodeError != null) return barcodeError;
    updated.itemCd = code;
    updated.itemNm = updated.itemNm.trim();
    updated.itemClsCd = updated.itemClsCd.trim();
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
    if (customer.custNm.trim().isEmpty) return 'Customer name is required.';
    if (customer.custTin.trim().isEmpty) return 'Customer TIN is required (use NA for walk-in).';
    if (customers.any((c) => c.custTin.toLowerCase() == customer.custTin.trim().toLowerCase() &&
        customer.custTin.trim().toUpperCase() != 'NA')) {
      return 'A customer with this TIN already exists.';
    }
    customers.add(customer);
    _saveCustomers();
    notifyListeners();
    return null;
  }

  String? updateCustomer(String originalNo, Customer updated) {
    final index = customers.indexWhere((c) => c.custNo == originalNo);
    if (index < 0) return 'Customer not found.';
    if (updated.custNm.trim().isEmpty) return 'Customer name is required.';
    customers[index] = updated;
    _saveCustomers();
    notifyListeners();
    return null;
  }

  String? deleteCustomer(String custNo) {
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
    _saveCustomers();
    notifyListeners();
    return null;
  }

  // ---------------------------------------------------------------------------
  // Users
  // ---------------------------------------------------------------------------

  String? addUser(AppUser user) {
    if (user.userId.trim().isEmpty) return 'User ID is required.';
    if (user.userNm.trim().isEmpty) return 'Full name is required.';
    if (user.pwd.isEmpty) return 'Password is required.';
    if (users.any((u) => u.userId.toLowerCase() == user.userId.trim().toLowerCase())) {
      return 'This user ID already exists.';
    }
    users.add(user);
    _saveUsers();
    notifyListeners();
    return null;
  }

  String? updateUser(String originalId, AppUser updated) {
    final index = users.indexWhere((u) => u.userId == originalId);
    if (index < 0) return 'User not found.';
    if (updated.userId.trim().isEmpty) return 'User ID is required.';
    if (updated.userNm.trim().isEmpty) return 'Full name is required.';
    if (updated.pwd.isEmpty) return 'Password is required.';
    if (originalId != updated.userId &&
        users.any((u) => u.userId == updated.userId)) {
      return 'This user ID already exists.';
    }
    final previous = users[index];
    users[index] = updated;
    if (identical(currentUser, previous)) {
      currentUser = updated;
    }
    _saveUsers();
    notifyListeners();
    return null;
  }

  String? deleteUser(String userId) {
    if (currentUser?.userId == userId) {
      return 'You cannot delete the signed-in user.';
    }
    final target = users.where((u) => u.userId == userId).toList();
    if (target.isEmpty) return 'User not found.';
    if (target.first.role == 'Administrator' &&
        users.where((u) => u.role == 'Administrator' && u.useYn).length <= 1) {
      return 'At least one active administrator is required.';
    }
    users.removeWhere((u) => u.userId == userId);
    _saveUsers();
    notifyListeners();
    return null;
  }
}
