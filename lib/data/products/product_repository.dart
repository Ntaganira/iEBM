import '../../models/models.dart';
import 'product_search.dart';

abstract class ProductRepository {
  Future<void> init();

  Future<void> close();

  Future<void> flush();

  Future<List<Item>> loadAll();

  Future<void> save(Item item, {String? previousItemCd});

  Future<void> delete(String itemCd);

  Future<void> replaceAll(List<Item> items);

  Future<List<ProductMatch>> search(String query, {int limit = 30});

  Future<List<ItemClassification>> loadClassifications();

  Future<List<StorageLocation>> loadLocations();

  Future<void> saveLocation(StorageLocation location);

  Future<void> deleteLocation(String locationId);

  Future<List<ProductImage>> loadImages();

  Future<void> saveImages(String itemCd, List<ProductImage> images);

  Future<List<ProductLocation>> loadProductLocations();

  Future<void> saveProductLocations(
    String itemCd,
    List<ProductLocation> locations,
  );
}
