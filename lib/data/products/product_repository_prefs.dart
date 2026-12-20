import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/models.dart';
import '../demo_seed.dart';
import 'product_repository.dart';
import 'product_search.dart';

class PrefsProductRepository implements ProductRepository {
  PrefsProductRepository(this._prefs);

  static const _kProducts = 'iebm.products.v2';

  final SharedPreferences _prefs;
  final List<Item> _items = [];
  Future<void> _tail = Future<void>.value();

  @override
  Future<void> init() async {
    _items.clear();
    final raw = _prefs.getString(_kProducts);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final entry in decoded.whereType<Map>()) {
        _items.add(Item.fromJson(Map<String, dynamic>.from(entry)));
      }
    } catch (_) {
      _items.clear();
    }
  }

  @override
  Future<void> close() async {
    await _tail;
  }

  @override
  Future<List<Item>> loadAll() async {
    await _tail;
    return _items.map((item) => Item.fromJson(item.toJson())).toList();
  }

  @override
  Future<void> save(Item item, {String? previousItemCd}) {
    return _enqueue(() async {
      final copy = Item.fromJson(item.toJson());
      if (previousItemCd != null && previousItemCd != copy.itemCd) {
        _items.removeWhere(
          (existing) => existing.itemCd.toLowerCase() == previousItemCd.toLowerCase(),
        );
      }
      final index = _items.indexWhere(
        (existing) => existing.itemCd.toLowerCase() == copy.itemCd.toLowerCase(),
      );
      if (index >= 0) {
        _items[index] = copy;
      } else {
        _items.insert(0, copy);
      }
      await _persist();
    });
  }

  @override
  Future<void> delete(String itemCd) {
    return _enqueue(() async {
      _items.removeWhere(
        (existing) => existing.itemCd.toLowerCase() == itemCd.toLowerCase(),
      );
      await _persist();
    });
  }

  @override
  Future<void> replaceAll(List<Item> items) {
    final snapshot = items.map((item) => Item.fromJson(item.toJson())).toList();
    return _enqueue(() async {
      _items
        ..clear()
        ..addAll(snapshot);
      await _persist();
    });
  }

  @override
  Future<List<ProductMatch>> search(String query, {int limit = 30}) async {
    await _tail;
    return ProductSearchEngine.rank(_items.toList(), query, limit: limit);
  }

  @override
  Future<List<ItemClassification>> loadClassifications() async =>
      DemoSeed.itemClassifications();

  Future<void> _persist() async {
    await _prefs.setString(
      _kProducts,
      jsonEncode(_items.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.catchError((Object _) {});
    return next;
  }
}
