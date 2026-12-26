import '../../models/models.dart';

class AppDataSnapshot {
  const AppDataSnapshot({
    required this.settings,
    required this.users,
    required this.customers,
    required this.sales,
    this.queue = const [],
    this.masterData = const MasterDataCatalog(),
    this.roles = const [],
  });

  final DeviceSettings settings;
  final List<AppUser> users;
  final List<Customer> customers;
  final List<Sale> sales;
  final List<VsdcQueueEntry> queue;
  final MasterDataCatalog masterData;
  final List<AppRole> roles;
}

abstract class AppDataRepository {
  Future<void> init();

  Future<void> close();

  Future<AppDataSnapshot?> load();

  Future<void> saveSettings(DeviceSettings settings);

  Future<void> saveUser(AppUser user, {String? previousUserId});

  Future<void> deleteUser(String userId);

  Future<void> saveCustomer(Customer customer, {String? previousCustNo});

  Future<void> deleteCustomer(String custNo);

  Future<void> saveSale(Sale sale);

  Future<void> deleteSale(int invcNo);

  Future<void> saveVsdcQueueEntry(VsdcQueueEntry entry);

  Future<void> deleteVsdcQueueEntry(int id);

  Future<void> saveMasterData(MasterDataCatalog catalog);

  Future<void> saveRoles(List<AppRole> roles);

  Future<void> replaceAll(AppDataSnapshot snapshot);

  Future<void> flush();
}
