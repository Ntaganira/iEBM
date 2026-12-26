import '../core/rbac/app_permissions.dart';
import '../models/models.dart';

/// Demo data shaped after the RRA EBM 2.1 reference lists and the Smart
/// Invoice mockup. Replaced at runtime by `selectInitInfo`, `selectCodeList`,
/// `selectItemList`, `selectCustomerList`, etc. once VSDC sync is connected.
abstract final class DemoSeed {
  static DeviceSettings settings() => DeviceSettings(
        tin: '102345678',
        bhfId: '00',
        taxprNm: 'Demo Taxpayer Ltd',
        bhfNm: 'Head Office',
        deviceSerial: 'POS-001',
        serverUrl: 'https://sdcsandbox.rra.gov.rw',
        contactAdrs: 'KG 11 Ave, Kigali, Rwanda',
        contactTel: '+250 788 000 000',
        contactEmail: 'billing@demo-taxpayer.rw',
        website: 'www.demo-taxpayer.rw',
        lastSaleInvcNo: 0,
        lastPchsInvcNo: 2,
        lastRcptNo: 0,
      );

  static List<AppRole> roles() => [
        AppRole(
          id: AppRole.administratorId,
          name: 'Administrator',
          description: 'Full access to every module, user account and system setting.',
          permissions: allPermissionKeys,
          isSystem: true,
        ),
        AppRole(
          id: AppRole.managerId,
          name: 'Manager',
          description: 'Runs daily sales, inventory, purchasing and POS configuration.',
          permissions: const [
            'dashboard.view',
            'pos.use',
            'sales.view',
            'sales.manage',
            'sales.submit',
            'sales.export',
            'customers.view',
            'customers.manage',
            'items.view',
            'items.manage',
            'locations.view',
            'locations.manage',
            'purchases.view',
            'purchases.sync',
            'imports.view',
            'stock.view',
            'users.view',
            'roles.view',
            'settings.view',
            'posConfig.view',
            'posConfig.manage',
            'codes.view',
            'codes.sync',
          ],
          isSystem: true,
        ),
        AppRole(
          id: AppRole.cashierId,
          name: 'Cashier',
          description: 'Processes sales at the POS and looks up customers, items and stock.',
          permissions: const [
            'dashboard.view',
            'pos.use',
            'sales.view',
            'customers.view',
            'items.view',
            'locations.view',
            'stock.view',
          ],
          isSystem: true,
        ),
      ];

  static List<AppUser> users() => [
        AppUser(
          userId: 'admin',
          userNm: 'Admin',
          pwd: '1234',
          role: AppRole.administratorId,
        ),
        AppUser(
          userId: 'cashier',
          userNm: 'Cashier',
          pwd: '1234',
          role: AppRole.cashierId,
        ),
      ];

  static MasterDataCatalog masterData() => const MasterDataCatalog(
        seeded: true,
        categories: [
          ProductCategory(
            id: 'cat-food',
            name: 'Food & Beverage',
            description: 'Food, drinks and grocery staples.',
            iconName: 'restaurant',
            displayOrder: 1,
          ),
          ProductCategory(
            id: 'cat-electronics',
            name: 'Electronics',
            description: 'Phones, chargers and accessories.',
            iconName: 'devices',
            displayOrder: 2,
          ),
          ProductCategory(
            id: 'cat-household',
            name: 'Household',
            description: 'Cleaning and home essentials.',
            iconName: 'home',
            displayOrder: 3,
          ),
          ProductCategory(
            id: 'cat-others',
            name: 'Others',
            description: 'General merchandise.',
            iconName: 'category',
            displayOrder: 4,
          ),
        ],
        colors: [
          ProductColor(
            id: 'color-emerald',
            name: 'Emerald',
            hexCode: '#1E9E6A',
          ),
          ProductColor(
            id: 'color-purple',
            name: 'Purple',
            hexCode: '#6B46C1',
          ),
          ProductColor(
            id: 'color-blue',
            name: 'Blue',
            hexCode: '#2563EB',
          ),
          ProductColor(
            id: 'color-navy',
            name: 'Navy',
            hexCode: '#0B295B',
          ),
          ProductColor(
            id: 'color-amber',
            name: 'Amber',
            hexCode: '#D97706',
          ),
          ProductColor(
            id: 'color-red',
            name: 'Red',
            hexCode: '#DC2626',
          ),
          ProductColor(
            id: 'color-teal',
            name: 'Teal',
            hexCode: '#0D9488',
          ),
          ProductColor(
            id: 'color-pink',
            name: 'Pink',
            hexCode: '#DB2777',
          ),
          ProductColor(
            id: 'color-slate',
            name: 'Slate',
            hexCode: '#64748B',
          ),
        ],
        units: [
          UnitOfMeasure(id: 'unit-u', name: 'Unit', symbol: 'U'),
          UnitOfMeasure(id: 'unit-kgm', name: 'Kilogram', symbol: 'KGM'),
          UnitOfMeasure(id: 'unit-ltr', name: 'Litre', symbol: 'LTR'),
          UnitOfMeasure(id: 'unit-mtr', name: 'Metre', symbol: 'MTR'),
          UnitOfMeasure(id: 'unit-pcs', name: 'Piece', symbol: 'PCS'),
          UnitOfMeasure(id: 'unit-bx', name: 'Box', symbol: 'BX'),
          UnitOfMeasure(id: 'unit-pk', name: 'Pack', symbol: 'PK'),
          UnitOfMeasure(id: 'unit-nt', name: 'Net', symbol: 'NT'),
          UnitOfMeasure(id: 'unit-ctn', name: 'Carton', symbol: 'CTN'),
          UnitOfMeasure(id: 'unit-bg', name: 'Bag', symbol: 'BG'),
        ],
        paymentMethods: [
          PaymentMethod(
            id: 'pmt-cash',
            name: 'Cash',
            code: '01',
            iconName: 'payments',
          ),
          PaymentMethod(
            id: 'pmt-credit',
            name: 'Credit',
            code: '02',
            iconName: 'schedule',
          ),
          PaymentMethod(
            id: 'pmt-bank',
            name: 'Bank Transfer',
            code: '03',
            iconName: 'account_balance',
          ),
          PaymentMethod(
            id: 'pmt-mobile',
            name: 'Mobile Money',
            code: '04',
            iconName: 'phone_iphone',
          ),
          PaymentMethod(
            id: 'pmt-card',
            name: 'Bank Card',
            code: '05',
            iconName: 'credit_card',
          ),
        ],
        invoiceTypes: [
          InvoiceType(
            id: 'inv-sale',
            name: 'Sale',
            code: 'S',
            description: 'Normal sales invoice.',
          ),
          InvoiceType(
            id: 'inv-refund',
            name: 'Refund / Credit Note',
            code: 'R',
            description: 'Credit note issued against a previous sale.',
          ),
          InvoiceType(
            id: 'inv-purchase',
            name: 'Purchase',
            code: 'P',
            description: 'Purchase receipt.',
          ),
        ],
        currencies: [
          Currency(
            id: 'cur-rwf',
            name: 'Rwandan Franc',
            code: 'RWF',
            symbol: 'RWF',
            decimalPrecision: 2,
          ),
          Currency(
            id: 'cur-usd',
            name: 'US Dollar',
            code: 'USD',
            symbol: 'USD',
            decimalPrecision: 2,
          ),
          Currency(
            id: 'cur-eur',
            name: 'Euro',
            code: 'EUR',
            symbol: 'EUR',
            decimalPrecision: 2,
          ),
        ],
        customerTypes: [
          CustomerType(
            id: 'ctype-individual',
            name: 'Individual',
            description: 'Walk-in and private customers.',
          ),
          CustomerType(
            id: 'ctype-business',
            name: 'Business',
            description: 'Registered companies and shops.',
          ),
          CustomerType(
            id: 'ctype-government',
            name: 'Government',
            description: 'Public institutions.',
          ),
          CustomerType(
            id: 'ctype-ngo',
            name: 'NGO / Organisation',
            description: 'Non-profit and civil society organisations.',
          ),
        ],
        taxCategories: [
          TaxCategory(
            id: 'tax-a',
            name: 'Exempt',
            taxCode: 'A',
            taxRate: 0,
            description: 'Exempt supplies (0%).',
          ),
          TaxCategory(
            id: 'tax-b',
            name: 'Standard',
            taxCode: 'B',
            taxRate: 18,
            description: 'Standard rated supplies (18%).',
          ),
          TaxCategory(
            id: 'tax-c',
            name: 'Zero-rated',
            taxCode: 'C',
            taxRate: 0,
            description: 'Zero-rated supplies (0%).',
          ),
          TaxCategory(
            id: 'tax-d',
            name: 'Special',
            taxCode: 'D',
            taxRate: 0,
            description: 'Special rated supplies.',
          ),
        ],
      );

  static List<ItemClassification> itemClassifications() => const [
        ItemClassification(
          code: '5020230100',
          description: 'Bottled water',
          keywords: 'water drinking mineral bottled bottle eau amazi',
        ),
        ItemClassification(
          code: '5020230200',
          description: 'Soap and cleansing bars',
          keywords: 'soap bar bath cleansing detergent savon',
        ),
        ItemClassification(
          code: '5020230300',
          description: 'Soft drinks and beverages',
          keywords: 'drink beverage soda juice water soft drink',
        ),
        ItemClassification(
          code: '5010160100',
          description: 'Dairy and milk products',
          keywords: 'milk dairy fresh yogurt cheese lait',
        ),
        ItemClassification(
          code: '5020230400',
          description: 'Coffee and tea',
          keywords: 'coffee tea ground beans cafe the',
        ),
        ItemClassification(
          code: '5030110100',
          description: 'Stationery and exercise books',
          keywords: 'book exercise notebook stationery paper cahier',
        ),
        ItemClassification(
          code: '5010160200',
          description: 'Cereals and flours',
          keywords: 'flour maize cereal rice grain meal farine',
        ),
        ItemClassification(
          code: '5030210100',
          description: 'Electronics and phone accessories',
          keywords: 'electronics phone charger cable adapter accessory',
        ),
        ItemClassification(
          code: '5010160300',
          description: 'Sugar and sweeteners',
          keywords: 'sugar sweetener honey sucre',
        ),
        ItemClassification(
          code: '5020230500',
          description: 'Household laundry and cleaning',
          keywords: 'detergent laundry cleaning soap household wash',
        ),
      ];

  static List<Item> items() => [
        Item(
          itemCd: 'RW1010101000001',
          itemNm: 'Cooking Oil 1L',
          itemClsCd: '5020230100',
          categoryId: 'cat-food',
          taxTyCd: 'B',
          dftPrc: 3200,
          rrp: 3500,
          stock: 120,
        ),
        Item(
          itemCd: 'RW1010102000001',
          itemNm: 'Bar Soap 250g',
          itemClsCd: '5020230200',
          categoryId: 'cat-household',
          taxTyCd: 'B',
          dftPrc: 800,
          rrp: 900,
          stock: 400,
        ),
        Item(
          itemCd: 'RW1010103000001',
          itemNm: 'Mineral Water 500ml',
          itemClsCd: '5020230300',
          categoryId: 'cat-food',
          taxTyCd: 'B',
          dftPrc: 500,
          rrp: 600,
          stock: 600,
        ),
        Item(
          itemCd: 'RW1010104000001',
          itemNm: 'Fresh Milk 1L',
          itemClsCd: '5010160100',
          categoryId: 'cat-food',
          taxTyCd: 'A',
          dftPrc: 1500,
          rrp: 1600,
          stock: 150,
        ),
        Item(
          itemCd: 'RW1010105000001',
          itemNm: 'Ground Coffee 250g',
          itemClsCd: '5020230400',
          categoryId: 'cat-food',
          taxTyCd: 'B',
          dftPrc: 4500,
          rrp: 5000,
          stock: 80,
        ),
        Item(
          itemCd: 'RW1010106000001',
          itemNm: 'Exercise Book A4',
          itemClsCd: '5030110100',
          categoryId: 'cat-others',
          taxTyCd: 'C',
          dftPrc: 1000,
          rrp: 1200,
          stock: 300,
        ),
        Item(
          itemCd: 'RW1010107000001',
          itemNm: 'Maize Flour 1kg',
          itemClsCd: '5010160200',
          categoryId: 'cat-food',
          taxTyCd: 'A',
          dftPrc: 900,
          rrp: 1000,
          stock: 200,
        ),
        Item(
          itemCd: 'RW1010108000001',
          itemNm: 'Mobile Charger',
          itemClsCd: '5030210100',
          categoryId: 'cat-electronics',
          taxTyCd: 'B',
          dftPrc: 7500,
          rrp: 8500,
          stock: 40,
        ),
        Item(
          itemCd: 'RW1010109000001',
          itemNm: 'Sugar 1kg',
          itemClsCd: '5010160300',
          categoryId: 'cat-food',
          taxTyCd: 'B',
          dftPrc: 1400,
          rrp: 1500,
          stock: 250,
        ),
        Item(
          itemCd: 'RW1010110000001',
          itemNm: 'Laundry Detergent 1kg',
          itemClsCd: '5020230500',
          categoryId: 'cat-household',
          taxTyCd: 'B',
          dftPrc: 2800,
          rrp: 3000,
          stock: 90,
        ),
      ];

  static const String mainStoreId = 'loc-main-store';
  static const String kalisimbiId = 'loc-kalisimbi';
  static const String blockAId = 'loc-block-a';
  static const String rack3Id = 'loc-rack-3';
  static const String row1Id = 'loc-row-1';
  static const String muhaburaId = 'loc-muhabura';
  static const String blockBId = 'loc-block-b';
  static const String coldRoomAId = 'loc-cold-room-a';
  static const String rack1Id = 'loc-rack-1';

  static List<StorageLocation> storageLocations() => const [
        StorageLocation(
          id: mainStoreId,
          code: 'LOC-MAIN',
          name: 'Main Store',
          levelType: StorageLevel.store,
          sortOrder: 0,
        ),
        StorageLocation(
          id: kalisimbiId,
          parentId: mainStoreId,
          code: 'LOC-Z-KALISIMBI',
          name: 'Kalisimbi',
          levelType: StorageLevel.zone,
          colorHex: '#1E9E6A',
          colorName: 'Emerald',
          sortOrder: 1,
        ),
        StorageLocation(
          id: blockAId,
          parentId: kalisimbiId,
          code: 'LOC-B-KAL-A',
          name: 'Block A',
          levelType: StorageLevel.block,
          sortOrder: 1,
        ),
        StorageLocation(
          id: rack3Id,
          parentId: blockAId,
          code: 'LOC-R-KAL-A3',
          name: 'Rack 3',
          levelType: StorageLevel.rack,
          sortOrder: 1,
        ),
        StorageLocation(
          id: row1Id,
          parentId: rack3Id,
          code: 'LOC-BIN-KAL-A3-01',
          name: 'Row 1',
          levelType: StorageLevel.bin,
          sortOrder: 1,
        ),
        StorageLocation(
          id: muhaburaId,
          parentId: mainStoreId,
          code: 'LOC-Z-MUHABURA',
          name: 'Muhabura',
          levelType: StorageLevel.zone,
          colorHex: '#6B46C1',
          colorName: 'Purple',
          sortOrder: 2,
        ),
        StorageLocation(
          id: blockBId,
          parentId: muhaburaId,
          code: 'LOC-B-MUH-B',
          name: 'Block B',
          levelType: StorageLevel.block,
          sortOrder: 1,
        ),
        StorageLocation(
          id: coldRoomAId,
          parentId: mainStoreId,
          code: 'LOC-Z-COLD-A',
          name: 'Cold Room A',
          levelType: StorageLevel.zone,
          colorHex: '#2563EB',
          colorName: 'Blue',
          sortOrder: 3,
        ),
        StorageLocation(
          id: rack1Id,
          parentId: coldRoomAId,
          code: 'LOC-R-COLD-A1',
          name: 'Rack 1',
          levelType: StorageLevel.rack,
          sortOrder: 1,
        ),
      ];

  /// Demo stock split by location. The values sum to each item's demo stock.
  static Map<String, Map<String, double>> productLocationQuantities() => {
        'RW1010101000001': {blockAId: 20, row1Id: 100},
        'RW1010102000001': {blockAId: 150, rack3Id: 150, row1Id: 100},
        'RW1010103000001': {blockAId: 200, row1Id: 400},
        'RW1010104000001': {coldRoomAId: 50, rack1Id: 100},
        'RW1010105000001': {muhaburaId: 30, blockBId: 50},
        'RW1010106000001': {blockBId: 300},
        'RW1010107000001': {blockAId: 100, blockBId: 100},
        'RW1010108000001': {row1Id: 40},
        'RW1010109000001': {blockAId: 100, rack3Id: 150},
        'RW1010110000001': {muhaburaId: 40, blockBId: 50},
      };

  static List<Customer> customers() => [
        Customer(
          custNo: '1',
          custTin: 'NA',
          custNm: 'Walk-in Customer',
          custTypeId: 'ctype-individual',
          adrs: 'Counter sale',
        ),
        Customer(
          custNo: '2',
          custTin: '103456789',
          custNm: 'Kigali Retail Ltd',
          custTypeId: 'ctype-business',
          adrs: 'KN 3 Rd, Nyarugenge, Kigali',
          telNo: '+250 788 000 111',
          email: 'accounts@kigaliretail.rw',
        ),
        Customer(
          custNo: '3',
          custTin: '104567890',
          custNm: 'Nyabugogo Traders',
          custTypeId: 'ctype-business',
          adrs: 'Nyabugogo Market, Kigali',
          telNo: '+250 788 000 222',
          email: 'sales@nyabugogotraders.rw',
        ),
        Customer(
          custNo: '4',
          custTin: '105678901',
          custNm: 'Gasabo Electronics',
          custTypeId: 'ctype-business',
          adrs: 'Kimironko, Gasabo, Kigali',
          telNo: '+250 788 000 333',
          email: 'info@gasaboelectronics.rw',
        ),
      ];

  static List<Purchase> purchases() => const [
        Purchase(
          spplrTin: '100234567',
          spplrNm: 'Rwanda Beverages Ltd',
          invcNo: 'SUP-0001',
          pchsDt: '',
          taxblAmt: 95000,
          taxAmt: 14491.53,
          totAmt: 95000,
        ),
        Purchase(
          spplrTin: '100876543',
          spplrNm: 'Kigali Foods Distributors',
          invcNo: 'SUP-0002',
          pchsDt: '',
          taxblAmt: 58000,
          taxAmt: 8847.46,
          totAmt: 58000,
          status: 'Pending',
        ),
      ];

  static List<ImportItem> imports() => const [
        ImportItem(
          declarationNo: 'C-2026-000431',
          itemNm: 'Industrial Packaging Material',
          qty: 500,
          unit: 'KGM',
          value: 1250000,
          status: 'Cleared',
        ),
        ImportItem(
          declarationNo: 'C-2026-000512',
          itemNm: 'Solar Inverter 5kW',
          qty: 12,
          unit: 'PCS',
          value: 6400000,
          status: 'Pending clearance',
        ),
      ];

  static List<CodeEntry> codes() => const [
        CodeEntry(clsCd: '05', clsNm: 'Currency', cd: 'RWF', cdNm: 'Rwandan Franc'),
        CodeEntry(clsCd: '04', clsNm: 'Tax Type', cd: 'A', cdNm: 'Exempt'),
        CodeEntry(clsCd: '04', clsNm: 'Tax Type', cd: 'B', cdNm: 'Standard rate 18%'),
        CodeEntry(clsCd: '04', clsNm: 'Tax Type', cd: 'C', cdNm: 'Zero-rated'),
        CodeEntry(clsCd: '04', clsNm: 'Tax Type', cd: 'D', cdNm: 'Special rate'),
        CodeEntry(clsCd: '04', clsNm: 'Tax Type', cd: 'F', cdNm: 'Fuel'),
        CodeEntry(clsCd: '01', clsNm: 'Payment Type', cd: '01', cdNm: 'Cash'),
        CodeEntry(clsCd: '01', clsNm: 'Payment Type', cd: '02', cdNm: 'Credit'),
        CodeEntry(clsCd: '01', clsNm: 'Payment Type', cd: '03', cdNm: 'Bank / Cheque'),
        CodeEntry(clsCd: '01', clsNm: 'Payment Type', cd: '04', cdNm: 'Mobile Money'),
        CodeEntry(clsCd: '01', clsNm: 'Payment Type', cd: '05', cdNm: 'Card'),
        CodeEntry(clsCd: '10', clsNm: 'Quantity Unit', cd: 'U', cdNm: 'Unit'),
        CodeEntry(clsCd: '10', clsNm: 'Quantity Unit', cd: 'KGM', cdNm: 'Kilogram'),
        CodeEntry(clsCd: '10', clsNm: 'Quantity Unit', cd: 'LTR', cdNm: 'Litre'),
        CodeEntry(clsCd: '10', clsNm: 'Quantity Unit', cd: 'MTR', cdNm: 'Metre'),
        CodeEntry(clsCd: '17', clsNm: 'Package Unit', cd: 'NT', cdNm: 'Net'),
        CodeEntry(clsCd: '17', clsNm: 'Package Unit', cd: 'BX', cdNm: 'Box'),
        CodeEntry(clsCd: '17', clsNm: 'Package Unit', cd: 'PK', cdNm: 'Pack'),
        CodeEntry(clsCd: '11', clsNm: 'Receipt Type', cd: 'S', cdNm: 'Sale'),
        CodeEntry(clsCd: '11', clsNm: 'Receipt Type', cd: 'R', cdNm: 'Refund / Credit Note'),
        CodeEntry(clsCd: '12', clsNm: 'Sale Status', cd: '01', cdNm: 'Wait for release'),
        CodeEntry(clsCd: '12', clsNm: 'Sale Status', cd: '02', cdNm: 'Released / Approved'),
        CodeEntry(clsCd: '12', clsNm: 'Sale Status', cd: '03', cdNm: 'Cancel requested'),
        CodeEntry(clsCd: '12', clsNm: 'Sale Status', cd: '04', cdNm: 'Canceled'),
        CodeEntry(clsCd: '12', clsNm: 'Sale Status', cd: '05', cdNm: 'Refunded'),
      ];
}
