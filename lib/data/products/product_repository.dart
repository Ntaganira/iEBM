import '../../models/models.dart';
import 'product_search.dart';

abstract class ProductRepository {
  Future<void> init();

  Future<void> close();

  Future<List<Item>> loadAll();

  Future<void> save(Item item, {String? previousItemCd});

  Future<void> delete(String itemCd);

  Future<void> replaceAll(List<Item> items);

  Future<List<ProductMatch>> search(String query, {int limit = 30});

  Future<List<ItemClassification>> loadClassifications();
}
