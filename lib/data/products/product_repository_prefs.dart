import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/models.dart';
import '../demo_seed.dart';
import 'product_repository.dart';
import 'product_search.dart';

class PrefsProductRepository implements ProductRepository {
  PrefsProductRepository(this._prefs);

  static const _kProducts = 'iebm.products.v2';
  static const _kLocations = 'iebm.locations.v1';
  static const _kImages = 'iebm.product_images.v1';
  static const _kProductLocations = 'iebm.product_locations.v1';

  final SharedPreferences _prefs;
  final List<Item> _items = [];
  final List<StorageLocation> _locations = [];
  final List<ProductImage> _images = [];
  final List<ProductLocation> _productLocations = [];
  Future<void> _tail = Future<void>.value();

  @override
  Future<void> init() async {
    _items.clear();
    _locations.clear();
    _images.clear();
    _productLocations.clear();
    _loadList(_kProducts, Item.fromJson, _items);
    _loadList(_kLocations, StorageLocation.fromJson, _locations);
    _loadList(_kImages, ProductImage.fromJson, _images);
    _loadList(_kProductLocations, ProductLocation.fromJson, _productLocations);
  }

  void _loadList<T>(
    String key,
    T Function(Map<String, dynamic>) fromJson,
    List<T> target,
  ) {
    final raw = _prefs.getString(key);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final entry in decoded.whereType<Map>()) {
        target.add(fromJson(Map<String, dynamic>.from(entry)));
      }
    } catch (_) {
      target.clear();
    }
  }

  @override
  Future<void> close() async {
    await _tail;
  }

  @override
  Future<void> flush() => _tail;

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
        for (var i = 0; i < _images.length; i++) {
          if (_images[i].itemCd.toLowerCase() == previousItemCd.toLowerCase()) {
            _images[i] = _images[i].copyWith(itemCd: copy.itemCd);
          }
        }
        for (var i = 0; i < _productLocations.length; i++) {
          if (_productLocations[i].itemCd.toLowerCase() ==
              previousItemCd.toLowerCase()) {
            _productLocations[i] =
                _productLocations[i].copyWith(itemCd: copy.itemCd);
          }
        }
        await _persistImages();
        await _persistProductLocations();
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
      _images.removeWhere(
        (existing) => existing.itemCd.toLowerCase() == itemCd.toLowerCase(),
      );
      _productLocations.removeWhere(
        (existing) => existing.itemCd.toLowerCase() == itemCd.toLowerCase(),
      );
      await _persist();
      await _persistImages();
      await _persistProductLocations();
    });
  }

  @override
  Future<void> replaceAll(List<Item> items) {
    final snapshot = items.map((item) => Item.fromJson(item.toJson())).toList();
    return _enqueue(() async {
      final incoming = snapshot
          .map((item) => item.itemCd.trim().toLowerCase())
          .toSet();
      _items
        ..clear()
        ..addAll(snapshot);
      _images.removeWhere(
        (image) => !incoming.contains(image.itemCd.toLowerCase()),
      );
      _productLocations.removeWhere(
        (location) => !incoming.contains(location.itemCd.toLowerCase()),
      );
      await _persist();
      await _persistImages();
      await _persistProductLocations();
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

  @override
  Future<List<StorageLocation>> loadLocations() async {
    await _tail;
    return _locations
        .map((location) => StorageLocation.fromJson(location.toJson()))
        .toList();
  }

  @override
  Future<void> saveLocation(StorageLocation location) {
    return _enqueue(() async {
      final copy = StorageLocation.fromJson(location.toJson());
      final index = _locations.indexWhere((existing) => existing.id == copy.id);
      if (index >= 0) {
        _locations[index] = copy;
      } else {
        _locations.add(copy);
      }
      await _persistLocations();
    });
  }

  @override
  Future<void> deleteLocation(String locationId) {
    return _enqueue(() async {
      _locations.removeWhere((existing) => existing.id == locationId);
      _productLocations.removeWhere(
        (existing) => existing.locationId == locationId,
      );
      await _persistLocations();
      await _persistProductLocations();
    });
  }

  @override
  Future<List<ProductImage>> loadImages() async {
    await _tail;
    return _images
        .map((image) => ProductImage.fromJson(image.toJson()))
        .toList();
  }

  @override
  Future<void> saveImages(String itemCd, List<ProductImage> images) {
    final snapshot = images
        .map((image) => ProductImage.fromJson(image.toJson()))
        .toList();
    return _enqueue(() async {
      _images.removeWhere(
        (existing) => existing.itemCd.toLowerCase() == itemCd.toLowerCase(),
      );
      _images.addAll(snapshot);
      await _persistImages();
    });
  }

  @override
  Future<List<ProductLocation>> loadProductLocations() async {
    await _tail;
    return _productLocations
        .map((location) => ProductLocation.fromJson(location.toJson()))
        .toList();
  }

  @override
  Future<void> saveProductLocations(
    String itemCd,
    List<ProductLocation> locations,
  ) {
    final snapshot = locations
        .map((location) => ProductLocation.fromJson(location.toJson()))
        .toList();
    return _enqueue(() async {
      _productLocations.removeWhere(
        (existing) => existing.itemCd.toLowerCase() == itemCd.toLowerCase(),
      );
      _productLocations.addAll(snapshot);
      await _persistProductLocations();
    });
  }

  Future<void> _persist() async {
    await _prefs.setString(
      _kProducts,
      jsonEncode(_items.map((item) => item.toJson()).toList()),
    );
  }

  Future<void> _persistLocations() async {
    await _prefs.setString(
      _kLocations,
      jsonEncode(_locations.map((location) => location.toJson()).toList()),
    );
  }

  Future<void> _persistImages() async {
    await _prefs.setString(
      _kImages,
      jsonEncode(_images.map((image) => image.toJson()).toList()),
    );
  }

  Future<void> _persistProductLocations() async {
    await _prefs.setString(
      _kProductLocations,
      jsonEncode(_productLocations.map((location) => location.toJson()).toList()),
    );
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.catchError((Object _) {});
    return next;
  }
}
