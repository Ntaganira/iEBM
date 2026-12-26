import 'dart:convert';
import 'dart:typed_data';

import '../core/utils/tax_engine.dart';

String _str(dynamic value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

List<String> _asAliases(dynamic value) {
  dynamic decoded = value;
  if (decoded is String) {
    final raw = decoded.trim();
    if (raw.isEmpty) return [];
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      decoded = raw.split(RegExp(r'[,;]'));
    }
  }
  if (decoded is! List) return [];
  final seen = <String>{};
  final result = <String>[];
  for (final entry in decoded) {
    final text = entry?.toString().trim() ?? '';
    if (text.isEmpty) continue;
    if (seen.add(text.toLowerCase())) result.add(text);
  }
  return result;
}

double _asDouble(dynamic value) => value is num
    ? value.toDouble()
    : double.tryParse(value?.toString() ?? '') ?? 0;

double? _asNullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  return double.tryParse(text);
}

int _asInt(dynamic value) => value is int
    ? value
    : value is num
        ? value.toInt()
        : int.tryParse(value?.toString() ?? '') ?? 0;

bool _asBool(dynamic value) =>
    value == true || value == 1 || value?.toString().toLowerCase() == 'true';

String paymentTypeLabel(String code) => switch (code) {
      '01' => 'Cash',
      '02' => 'Credit',
      '03' => 'Bank / Cheque',
      '04' => 'Mobile Money',
      '05' => 'Card',
      _ => code,
    };

String taxTypeLabel(String code) => switch (TaxEngine.normalizeTaxType(code)) {
      'A' => 'A · Exempt',
      'B' => 'B · Standard 18%',
      'C' => 'C · Zero-rated',
      'D' => 'D · Special',
      _ => code,
    };

String receiptTypeLabel(String code) => switch (code) {
      'S' => 'Sale',
      'R' => 'Refund / Credit Note',
      'P' => 'Purchase',
      _ => code,
    };

double _rate(dynamic value) => _asDouble(value);

String _cleanHex(dynamic value) =>
    _str(value).trim().toUpperCase();

class ProductCategory {
  const ProductCategory({
    required this.id,
    required this.name,
    this.description = '',
    this.iconName = '',
    this.displayOrder = 0,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String description;
  final String iconName;
  final int displayOrder;
  final bool isActive;

  ProductCategory copyWith({
    String? id,
    String? name,
    String? description,
    String? iconName,
    int? displayOrder,
    bool? isActive,
  }) =>
      ProductCategory(
        id: id ?? this.id,
        name: name ?? this.name,
        description: description ?? this.description,
        iconName: iconName ?? this.iconName,
        displayOrder: displayOrder ?? this.displayOrder,
        isActive: isActive ?? this.isActive,
      );

  factory ProductCategory.fromJson(Map<String, dynamic> json) => ProductCategory(
        id: _str(json['id']),
        name: _str(json['name']),
        description: _str(json['description']),
        iconName: _str(json['iconName']),
        displayOrder: _asInt(json['displayOrder']),
        isActive: json.containsKey('isActive') ? _asBool(json['isActive']) : true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'iconName': iconName,
        'displayOrder': displayOrder,
        'isActive': isActive,
      };
}

class ProductColor {
  const ProductColor({
    required this.id,
    required this.name,
    required this.hexCode,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String hexCode;
  final bool isActive;

  ProductColor copyWith({
    String? id,
    String? name,
    String? hexCode,
    bool? isActive,
  }) =>
      ProductColor(
        id: id ?? this.id,
        name: name ?? this.name,
        hexCode: hexCode ?? this.hexCode,
        isActive: isActive ?? this.isActive,
      );

  factory ProductColor.fromJson(Map<String, dynamic> json) => ProductColor(
        id: _str(json['id']),
        name: _str(json['name']),
        hexCode: _cleanHex(json['hexCode'] ?? json['hex']),
        isActive: json.containsKey('isActive') ? _asBool(json['isActive']) : true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'hexCode': hexCode,
        'isActive': isActive,
      };
}

class UnitOfMeasure {
  const UnitOfMeasure({
    required this.id,
    required this.name,
    required this.symbol,
    this.description = '',
    this.isActive = true,
  });

  final String id;
  final String name;
  final String symbol;
  final String description;
  final bool isActive;

  UnitOfMeasure copyWith({
    String? id,
    String? name,
    String? symbol,
    String? description,
    bool? isActive,
  }) =>
      UnitOfMeasure(
        id: id ?? this.id,
        name: name ?? this.name,
        symbol: symbol ?? this.symbol,
        description: description ?? this.description,
        isActive: isActive ?? this.isActive,
      );

  factory UnitOfMeasure.fromJson(Map<String, dynamic> json) => UnitOfMeasure(
        id: _str(json['id']),
        name: _str(json['name']),
        symbol: _str(json['symbol']),
        description: _str(json['description']),
        isActive: json.containsKey('isActive') ? _asBool(json['isActive']) : true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'symbol': symbol,
        'description': description,
        'isActive': isActive,
      };
}

class PaymentMethod {
  const PaymentMethod({
    required this.id,
    required this.name,
    required this.code,
    this.iconName = '',
    this.description = '',
    this.isActive = true,
  });

  final String id;
  final String name;
  final String code;
  final String iconName;
  final String description;
  final bool isActive;

  PaymentMethod copyWith({
    String? id,
    String? name,
    String? code,
    String? iconName,
    String? description,
    bool? isActive,
  }) =>
      PaymentMethod(
        id: id ?? this.id,
        name: name ?? this.name,
        code: code ?? this.code,
        iconName: iconName ?? this.iconName,
        description: description ?? this.description,
        isActive: isActive ?? this.isActive,
      );

  factory PaymentMethod.fromJson(Map<String, dynamic> json) => PaymentMethod(
        id: _str(json['id']),
        name: _str(json['name']),
        code: _str(json['code']),
        iconName: _str(json['iconName']),
        description: _str(json['description']),
        isActive: json.containsKey('isActive') ? _asBool(json['isActive']) : true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'iconName': iconName,
        'description': description,
        'isActive': isActive,
      };
}

class InvoiceType {
  const InvoiceType({
    required this.id,
    required this.name,
    required this.code,
    this.description = '',
    this.isActive = true,
  });

  final String id;
  final String name;
  final String code;
  final String description;
  final bool isActive;

  InvoiceType copyWith({
    String? id,
    String? name,
    String? code,
    String? description,
    bool? isActive,
  }) =>
      InvoiceType(
        id: id ?? this.id,
        name: name ?? this.name,
        code: code ?? this.code,
        description: description ?? this.description,
        isActive: isActive ?? this.isActive,
      );

  factory InvoiceType.fromJson(Map<String, dynamic> json) => InvoiceType(
        id: _str(json['id']),
        name: _str(json['name']),
        code: _str(json['code']),
        description: _str(json['description']),
        isActive: json.containsKey('isActive') ? _asBool(json['isActive']) : true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'description': description,
        'isActive': isActive,
      };
}

class Currency {
  const Currency({
    required this.id,
    required this.name,
    required this.code,
    required this.symbol,
    this.decimalPrecision = 2,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String code;
  final String symbol;
  final int decimalPrecision;
  final bool isActive;

  Currency copyWith({
    String? id,
    String? name,
    String? code,
    String? symbol,
    int? decimalPrecision,
    bool? isActive,
  }) =>
      Currency(
        id: id ?? this.id,
        name: name ?? this.name,
        code: code ?? this.code,
        symbol: symbol ?? this.symbol,
        decimalPrecision: decimalPrecision ?? this.decimalPrecision,
        isActive: isActive ?? this.isActive,
      );

  factory Currency.fromJson(Map<String, dynamic> json) => Currency(
        id: _str(json['id']),
        name: _str(json['name']),
        code: _str(json['code']),
        symbol: _str(json['symbol']),
        decimalPrecision: _asInt(json['decimalPrecision']),
        isActive: json.containsKey('isActive') ? _asBool(json['isActive']) : true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'symbol': symbol,
        'decimalPrecision': decimalPrecision,
        'isActive': isActive,
      };
}

class CustomerType {
  const CustomerType({
    required this.id,
    required this.name,
    this.description = '',
    this.isActive = true,
  });

  final String id;
  final String name;
  final String description;
  final bool isActive;

  CustomerType copyWith({
    String? id,
    String? name,
    String? description,
    bool? isActive,
  }) =>
      CustomerType(
        id: id ?? this.id,
        name: name ?? this.name,
        description: description ?? this.description,
        isActive: isActive ?? this.isActive,
      );

  factory CustomerType.fromJson(Map<String, dynamic> json) => CustomerType(
        id: _str(json['id']),
        name: _str(json['name']),
        description: _str(json['description']),
        isActive: json.containsKey('isActive') ? _asBool(json['isActive']) : true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'isActive': isActive,
      };
}

class TaxCategory {
  const TaxCategory({
    required this.id,
    required this.name,
    required this.taxCode,
    required this.taxRate,
    this.description = '',
    this.isActive = true,
  });

  final String id;
  final String name;
  final String taxCode;
  final double taxRate;
  final String description;
  final bool isActive;

  TaxCategory copyWith({
    String? id,
    String? name,
    String? taxCode,
    double? taxRate,
    String? description,
    bool? isActive,
  }) =>
      TaxCategory(
        id: id ?? this.id,
        name: name ?? this.name,
        taxCode: taxCode ?? this.taxCode,
        taxRate: taxRate ?? this.taxRate,
        description: description ?? this.description,
        isActive: isActive ?? this.isActive,
      );

  factory TaxCategory.fromJson(Map<String, dynamic> json) => TaxCategory(
        id: _str(json['id']),
        name: _str(json['name']),
        taxCode: _str(json['taxCode']).trim().toUpperCase(),
        taxRate: _rate(json['taxRate'] ?? json['rate']),
        description: _str(json['description']),
        isActive: json.containsKey('isActive') ? _asBool(json['isActive']) : true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'taxCode': taxCode,
        'taxRate': taxRate,
        'description': description,
        'isActive': isActive,
      };
}

class MasterDataCatalog {
  const MasterDataCatalog({
    this.categories = const [],
    this.colors = const [],
    this.units = const [],
    this.paymentMethods = const [],
    this.invoiceTypes = const [],
    this.currencies = const [],
    this.customerTypes = const [],
    this.taxCategories = const [],
    this.seeded = false,
  });

  final List<ProductCategory> categories;
  final List<ProductColor> colors;
  final List<UnitOfMeasure> units;
  final List<PaymentMethod> paymentMethods;
  final List<InvoiceType> invoiceTypes;
  final List<Currency> currencies;
  final List<CustomerType> customerTypes;
  final List<TaxCategory> taxCategories;
  final bool seeded;

  bool get isEmpty =>
      categories.isEmpty &&
      colors.isEmpty &&
      units.isEmpty &&
      paymentMethods.isEmpty &&
      invoiceTypes.isEmpty &&
      currencies.isEmpty &&
      customerTypes.isEmpty &&
      taxCategories.isEmpty;

  static List<Map<String, dynamic>> _encode(List<dynamic> values) => [
        for (final value in values)
          Map<String, dynamic>.from(value.toJson() as Map),
      ];

  static List<T> _decode<T>(
    dynamic value,
    T Function(Map<String, dynamic>) fromJson,
  ) =>
      ((value as List?) ?? const [])
          .whereType<Map>()
          .map((entry) => fromJson(Map<String, dynamic>.from(entry)))
          .toList();

  factory MasterDataCatalog.fromJson(Map<String, dynamic> json) =>
      MasterDataCatalog(
        categories: _decode(json['categories'], ProductCategory.fromJson),
        colors: _decode(json['colors'], ProductColor.fromJson),
        units: _decode(json['units'], UnitOfMeasure.fromJson),
        paymentMethods: _decode(json['paymentMethods'], PaymentMethod.fromJson),
        invoiceTypes: _decode(json['invoiceTypes'], InvoiceType.fromJson),
        currencies: _decode(json['currencies'], Currency.fromJson),
        customerTypes: _decode(json['customerTypes'], CustomerType.fromJson),
        taxCategories: _decode(json['taxCategories'], TaxCategory.fromJson),
        seeded: _asBool(json['seeded']),
      );

  Map<String, dynamic> toJson() => {
        'categories': _encode(categories),
        'colors': _encode(colors),
        'units': _encode(units),
        'paymentMethods': _encode(paymentMethods),
        'invoiceTypes': _encode(invoiceTypes),
        'currencies': _encode(currencies),
        'customerTypes': _encode(customerTypes),
        'taxCategories': _encode(taxCategories),
        'seeded': seeded,
      };
}

class AppRole {
  static const administratorId = 'administrator';
  static const managerId = 'manager';
  static const cashierId = 'cashier';

  final String id;
  String name;
  String description;
  List<String> permissions;
  final bool isSystem;

  AppRole({
    required this.id,
    required this.name,
    this.description = '',
    List<String> permissions = const [],
    this.isSystem = false,
  }) : permissions = List<String>.of(permissions);

  bool get isAdministrator => id.toLowerCase() == administratorId;

  bool hasPermission(String permission) =>
      isAdministrator || permissions.contains(permission);

  AppRole copyWith({
    String? name,
    String? description,
    List<String>? permissions,
    bool? isSystem,
  }) =>
      AppRole(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        permissions: permissions ?? this.permissions,
        isSystem: isSystem ?? this.isSystem,
      );

  factory AppRole.fromJson(Map<String, dynamic> json) => AppRole(
        id: _str(json['id']),
        name: _str(json['name']),
        description: _str(json['description']),
        permissions: _asAliases(json['permissions']),
        isSystem: _asBool(json['isSystem']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'permissions': permissions,
        'isSystem': isSystem,
      };
}

class AppUser {
  final String userId;
  String userNm;
  String pwd;
  String role;
  bool useYn;

  AppUser({
    required this.userId,
    required this.userNm,
    required this.pwd,
    required this.role,
    this.useYn = true,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        userId: _str(json['userId']),
        userNm: _str(json['userNm']),
        pwd: _str(json['pwd']),
        role: _str(json['role'], 'Cashier'),
        useYn: json.containsKey('useYn') ? _asBool(json['useYn']) : true,
      );

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'userNm': userNm,
        'pwd': pwd,
        'role': role,
        'useYn': useYn,
      };
}

class DeviceSettings {
  String tin;
  String bhfId;
  String taxprNm;
  String bhfNm;
  String deviceSerial;
  String serverUrl;
  String cmcKey;
  bool demoMode;
  String contactAdrs;
  String contactTel;
  String contactEmail;
  String website;
  String logoBase64;
  int lastSaleInvcNo;
  int lastPchsInvcNo;
  int lastRcptNo;

  DeviceSettings({
    required this.tin,
    required this.bhfId,
    required this.taxprNm,
    required this.bhfNm,
    required this.deviceSerial,
    required this.serverUrl,
    this.cmcKey = '',
    this.demoMode = true,
    this.contactAdrs = '',
    this.contactTel = '',
    this.contactEmail = '',
    this.website = '',
    this.logoBase64 = '',
    this.lastSaleInvcNo = 0,
    this.lastPchsInvcNo = 0,
    this.lastRcptNo = 0,
  });

  Uint8List? get logoBytes {
    final raw = logoBase64.trim();
    if (raw.isEmpty) return null;
    try {
      final bytes = base64Decode(raw);
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  DeviceSettings copyWith({
    String? tin,
    String? bhfId,
    String? taxprNm,
    String? bhfNm,
    String? deviceSerial,
    String? serverUrl,
    String? cmcKey,
    bool? demoMode,
    String? contactAdrs,
    String? contactTel,
    String? contactEmail,
    String? website,
    String? logoBase64,
    int? lastSaleInvcNo,
    int? lastPchsInvcNo,
    int? lastRcptNo,
  }) {
    return DeviceSettings(
      tin: tin ?? this.tin,
      bhfId: bhfId ?? this.bhfId,
      taxprNm: taxprNm ?? this.taxprNm,
      bhfNm: bhfNm ?? this.bhfNm,
      deviceSerial: deviceSerial ?? this.deviceSerial,
      serverUrl: serverUrl ?? this.serverUrl,
      cmcKey: cmcKey ?? this.cmcKey,
      demoMode: demoMode ?? this.demoMode,
      contactAdrs: contactAdrs ?? this.contactAdrs,
      contactTel: contactTel ?? this.contactTel,
      contactEmail: contactEmail ?? this.contactEmail,
      website: website ?? this.website,
      logoBase64: logoBase64 ?? this.logoBase64,
      lastSaleInvcNo: lastSaleInvcNo ?? this.lastSaleInvcNo,
      lastPchsInvcNo: lastPchsInvcNo ?? this.lastPchsInvcNo,
      lastRcptNo: lastRcptNo ?? this.lastRcptNo,
    );
  }

  factory DeviceSettings.fromJson(Map<String, dynamic> json) => DeviceSettings(
        tin: _str(json['tin']),
        bhfId: _str(json['bhfId'], '00'),
        taxprNm: _str(json['taxprNm']),
        bhfNm: _str(json['bhfNm']),
        deviceSerial: _str(json['deviceSerial']),
        serverUrl: _str(json['serverUrl'], 'https://sdcsandbox.rra.gov.rw'),
        cmcKey: _str(json['cmcKey'] ?? json['cmc_key']),
        demoMode: json.containsKey('demoMode') || json.containsKey('demo_mode')
            ? _asBool(json['demoMode'] ?? json['demo_mode'])
            : true,
        contactAdrs: _str(json['contactAdrs']),
        contactTel: _str(json['contactTel']),
        contactEmail: _str(json['contactEmail']),
        website: _str(json['website']),
        logoBase64: _str(json['logoBase64']),
        lastSaleInvcNo: _asInt(json['lastSaleInvcNo']),
        lastPchsInvcNo: _asInt(json['lastPchsInvcNo']),
        lastRcptNo: _asInt(json['lastRcptNo']),
      );

  Map<String, dynamic> toJson() => {
        'tin': tin,
        'bhfId': bhfId,
        'taxprNm': taxprNm,
        'bhfNm': bhfNm,
        'deviceSerial': deviceSerial,
        'serverUrl': serverUrl,
        'cmcKey': cmcKey,
        'demoMode': demoMode,
        'contactAdrs': contactAdrs,
        'contactTel': contactTel,
        'contactEmail': contactEmail,
        'website': website,
        'logoBase64': logoBase64,
        'lastSaleInvcNo': lastSaleInvcNo,
        'lastPchsInvcNo': lastPchsInvcNo,
        'lastRcptNo': lastRcptNo,
      };
}

class Item {
  String itemCd;
  String itemNm;
  String itemClsCd;
  String categoryId;
  String itemTyCd;
  String pkgUnitCd;
  String qtyUnitCd;
  String taxTyCd;
  String ttCatCd;
  String bcd;
  String partNo;
  String weight;
  String batchNo;
  String expiryDate;
  List<String> aliases;
  double dftPrc;
  double? minPrice;
  double? maxPrice;
  double rrp;
  double stock;
  bool useYn;

  Item({
    required this.itemCd,
    required this.itemNm,
    required this.itemClsCd,
    this.categoryId = '',
    this.itemTyCd = '1',
    this.pkgUnitCd = 'NT',
    this.qtyUnitCd = 'U',
    this.taxTyCd = 'B',
    this.ttCatCd = '',
    this.bcd = '',
    this.partNo = '',
    this.weight = '',
    this.batchNo = '',
    this.expiryDate = '',
    List<String>? aliases,
    required this.dftPrc,
    this.minPrice,
    this.maxPrice,
    this.rrp = 0,
    this.stock = 0,
    this.useYn = true,
  }) : aliases = aliases ?? [];

  factory Item.fromJson(Map<String, dynamic> json) => Item(
        itemCd: _str(json['itemCd']),
        itemNm: _str(json['itemNm']),
        itemClsCd: _str(json['itemClsCd']),
        categoryId: _str(json['categoryId']),
        itemTyCd: _str(json['itemTyCd'], '1'),
        pkgUnitCd: _str(json['pkgUnitCd'], 'NT'),
        qtyUnitCd: _str(json['qtyUnitCd'], 'U'),
        taxTyCd: TaxEngine.normalizeTaxType(_str(json['taxTyCd'], 'B')),
        ttCatCd: _str(json['ttCatCd']),
        bcd: _str(json['bcd']),
        partNo: _str(json['partNo']),
        weight: _str(json['weight']),
        batchNo: _str(json['batchNo']),
        expiryDate: _str(json['expiryDate']),
        aliases: _asAliases(json['aliases'] ?? json['alias']),
        dftPrc: _asDouble(json['dftPrc']),
        minPrice: _asNullableDouble(json['minPrice'] ?? json['min_price']),
        maxPrice: _asNullableDouble(json['maxPrice'] ?? json['max_price']),
        rrp: _asDouble(json['rrp']),
        stock: _asDouble(json['stock']),
        useYn: json.containsKey('useYn') ? _asBool(json['useYn']) : true,
      );

  Map<String, dynamic> toJson() => {
        'itemCd': itemCd,
        'itemNm': itemNm,
        'itemClsCd': itemClsCd,
        'categoryId': categoryId,
        'itemTyCd': itemTyCd,
        'pkgUnitCd': pkgUnitCd,
        'qtyUnitCd': qtyUnitCd,
        'taxTyCd': taxTyCd,
        'ttCatCd': ttCatCd,
        'bcd': bcd,
        'partNo': partNo,
        'weight': weight,
        'batchNo': batchNo,
        'expiryDate': expiryDate,
        'aliases': aliases,
        'dftPrc': dftPrc,
        'minPrice': minPrice,
        'maxPrice': maxPrice,
        'rrp': rrp,
        'stock': stock,
        'useYn': useYn,
      };

  static String? validatePriceRange(double? min, double? max) {
    if (min == null && max == null) return null;
    if (min == null || max == null) {
      return 'Enter both minimum and maximum prices, or leave both empty.';
    }
    if (!min.isFinite || !max.isFinite) {
      return 'Price range values must be valid numbers.';
    }
    if (min < 0 || max < 0) return 'Prices cannot be negative.';
    if (min > max) return 'Minimum price cannot exceed maximum price.';
    return null;
  }

  String? get priceRangeError => validatePriceRange(minPrice, maxPrice);

  bool get hasPriceRange =>
      priceRangeError == null && minPrice != null && maxPrice != null;

  bool get allowsPriceOverride =>
      hasPriceRange &&
      (maxPrice! > minPrice! || dftPrc != minPrice);

  bool isPriceWithinRange(double price) {
    if (!hasPriceRange) return true;
    return price >= minPrice! && price <= maxPrice!;
  }
}

class ItemClassification {
  const ItemClassification({
    required this.code,
    required this.description,
    this.keywords = '',
  });

  final String code;
  final String description;
  final String keywords;

  String get label => '$code · $description';

  factory ItemClassification.fromJson(Map<String, dynamic> json) =>
      ItemClassification(
        code: _str(json['code'] ?? json['clsCd']),
        description: _str(json['description'] ?? json['clsNm']),
        keywords: _str(json['keywords']),
      );

  Map<String, dynamic> toJson() => {
        'code': code,
        'description': description,
        'keywords': keywords,
      };
}

class Customer {
  String custNo;
  String custTin;
  String custNm;
  String custBhfId;
  String custTypeId;
  String adrs;
  String telNo;
  String email;
  bool useYn;

  Customer({
    required this.custNo,
    required this.custTin,
    required this.custNm,
    this.custBhfId = '00',
    this.custTypeId = '',
    this.adrs = '',
    this.telNo = '',
    this.email = '',
    this.useYn = true,
  });

  factory Customer.fromJson(Map<String, dynamic> json) => Customer(
        custNo: _str(json['custNo']),
        custTin: _str(json['custTin']),
        custNm: _str(json['custNm']),
        custBhfId: _str(json['custBhfId'], '00'),
        custTypeId: _str(json['custTypeId']),
        adrs: _str(json['adrs']),
        telNo: _str(json['telNo']),
        email: _str(json['email']),
        useYn: json.containsKey('useYn') ? _asBool(json['useYn']) : true,
      );

  Map<String, dynamic> toJson() => {
        'custNo': custNo,
        'custTin': custTin,
        'custNm': custNm,
        'custBhfId': custBhfId,
        'custTypeId': custTypeId,
        'adrs': adrs,
        'telNo': telNo,
        'email': email,
        'useYn': useYn,
      };
}

class SaleItem {
  int itemSeq;
  String itemCd;
  String itemNm;
  String itemClsCd;
  String bcd;
  String pkgUnitCd;
  double pkg;
  String qtyUnitCd;
  double qty;
  double prc;
  double splyAmt;
  double dcRt;
  double dcAmt;
  String taxTyCd;
  String taxTyNm;
  double taxRt;
  String ttCatCd;
  double taxblAmt;
  double taxAmt;
  double totAmt;

  SaleItem({
    required this.itemSeq,
    required this.itemCd,
    required this.itemNm,
    required this.itemClsCd,
    this.bcd = '',
    this.pkgUnitCd = 'NT',
    this.pkg = 0,
    this.qtyUnitCd = 'U',
    required this.qty,
    required this.prc,
    required this.splyAmt,
    this.dcRt = 0,
    this.dcAmt = 0,
    required this.taxTyCd,
    this.taxTyNm = '',
    this.taxRt = 0,
    this.ttCatCd = '',
    required this.taxblAmt,
    required this.taxAmt,
    required this.totAmt,
  });

  double get netAmt => TaxEngine.round2(taxblAmt - taxAmt);

  factory SaleItem.fromJson(Map<String, dynamic> json) => SaleItem(
        itemSeq: _asInt(json['itemSeq']),
        itemCd: _str(json['itemCd']),
        itemNm: _str(json['itemNm']),
        itemClsCd: _str(json['itemClsCd']),
        bcd: _str(json['bcd']),
        pkgUnitCd: _str(json['pkgUnitCd'], 'NT'),
        pkg: _asDouble(json['pkg']),
        qtyUnitCd: _str(json['qtyUnitCd'], 'U'),
        qty: _asDouble(json['qty']),
        prc: _asDouble(json['prc']),
        splyAmt: _asDouble(json['splyAmt']),
        dcRt: _asDouble(json['dcRt']),
        dcAmt: _asDouble(json['dcAmt']),
        taxTyCd: TaxEngine.normalizeTaxType(_str(json['taxTyCd'], 'B')),
        taxTyNm: _str(json['taxTyNm']),
        taxRt: _asDouble(json['taxRt']),
        ttCatCd: _str(json['ttCatCd']),
        taxblAmt: _asDouble(json['taxblAmt']),
        taxAmt: _asDouble(json['taxAmt']),
        totAmt: _asDouble(json['totAmt']),
      );

  Map<String, dynamic> toJson() => {
        'itemSeq': itemSeq,
        'itemCd': itemCd,
        'itemNm': itemNm,
        'itemClsCd': itemClsCd,
        'bcd': bcd,
        'pkgUnitCd': pkgUnitCd,
        'pkg': pkg,
        'qtyUnitCd': qtyUnitCd,
        'qty': qty,
        'prc': prc,
        'splyAmt': splyAmt,
        'dcRt': dcRt,
        'dcAmt': dcAmt,
        'taxTyCd': taxTyCd,
        'taxTyNm': taxTyNm,
        'taxRt': taxRt,
        'ttCatCd': ttCatCd,
        'taxblAmt': taxblAmt,
        'taxAmt': taxAmt,
        'totAmt': totAmt,
      };
}

/// Unsaved invoice line used while composing a sale.
class SaleDraft {
  final Item item;
  final double qty;
  final double discountRate;
  final double? unitPrice;

  const SaleDraft({
    required this.item,
    required this.qty,
    this.discountRate = 0,
    this.unitPrice,
  });

  double get price {
    final override = unitPrice;
    if (override != null) return override;
    return item.dftPrc;
  }

  SaleDraft copyWith({
    double? qty,
    double? discountRate,
    double? unitPrice,
  }) =>
      SaleDraft(
        item: item,
        qty: qty ?? this.qty,
        discountRate: discountRate ?? this.discountRate,
        unitPrice: unitPrice ?? this.unitPrice,
      );

  TaxLine get line => TaxEngine.calculateLine(
        price: price,
        qty: qty,
        discountRate: discountRate,
        taxType: item.taxTyCd,
      );
}

class Sale {
  String tin;
  String bhfId;
  int invcNo;
  int orgInvcNo;
  String custTin;
  String custNm;
  String custBhfId;
  String salesTyCd;
  String rcptTyCd;
  String rcptTyNm;
  String pmtTyCd;
  String pmtTyNm;
  String currencyCd;
  String currencyNm;
  String currencySymbol;
  int currencyPrecision;
  String salesSttsCd;
  String salesDt;
  String cfmDt;
  String regDt;
  String rfdDt;
  String cnclDt;
  String remark;
  int totItemCnt;
  double taxblAmtA;
  double taxblAmtB;
  double taxblAmtC;
  double taxblAmtD;
  double taxAmtA;
  double taxAmtB;
  double taxAmtC;
  double taxAmtD;
  double totTaxblAmt;
  double totTaxAmt;
  double totAmt;
  bool sent;
  String sentDt;
  int rcptNo;
  int totRcptNo;
  String intrlData;
  String rcptSign;
  String vsdcRcptPbctDate;
  String sdcId;
  String mrcNo;
  String vsdcResultCd;
  String vsdcResultMsg;
  String vsdcResultDt;
  List<SaleItem> items;

  Sale({
    required this.tin,
    required this.bhfId,
    required this.invcNo,
    this.orgInvcNo = 0,
    required this.custTin,
    required this.custNm,
    this.custBhfId = '00',
    this.salesTyCd = 'N',
    this.rcptTyCd = 'S',
    this.rcptTyNm = '',
    this.pmtTyCd = '01',
    this.pmtTyNm = '',
    this.currencyCd = 'RWF',
    this.currencyNm = '',
    this.currencySymbol = 'RWF',
    this.currencyPrecision = 2,
    this.salesSttsCd = '01',
    this.salesDt = '',
    this.cfmDt = '',
    this.regDt = '',
    this.rfdDt = '',
    this.cnclDt = '',
    this.remark = '',
    this.totItemCnt = 0,
    this.taxblAmtA = 0,
    this.taxblAmtB = 0,
    this.taxblAmtC = 0,
    this.taxblAmtD = 0,
    this.taxAmtA = 0,
    this.taxAmtB = 0,
    this.taxAmtC = 0,
    this.taxAmtD = 0,
    this.totTaxblAmt = 0,
    this.totTaxAmt = 0,
    this.totAmt = 0,
    this.sent = false,
    this.sentDt = '',
    this.rcptNo = 0,
    this.totRcptNo = 0,
    this.intrlData = '',
    this.rcptSign = '',
    this.vsdcRcptPbctDate = '',
    this.sdcId = '',
    this.mrcNo = '',
    this.vsdcResultCd = '',
    this.vsdcResultMsg = '',
    this.vsdcResultDt = '',
    List<SaleItem>? items,
  }) : items = items ?? [];

  bool get hasVsdcReceipt =>
      rcptNo > 0 || intrlData.isNotEmpty || rcptSign.isNotEmpty;

  bool get isCreditNote => rcptTyCd == 'R';
  bool get isCanceled => salesSttsCd == '04';
  bool get isRefunded => salesSttsCd == '05';

  String get receiptTypeDisplay =>
      rcptTyNm.trim().isEmpty ? receiptTypeLabel(rcptTyCd) : rcptTyNm.trim();

  String get paymentTypeDisplay =>
      pmtTyNm.trim().isEmpty ? paymentTypeLabel(pmtTyCd) : pmtTyNm.trim();

  String get effectiveCurrencyCode =>
      currencyCd.trim().isEmpty ? 'RWF' : currencyCd.trim().toUpperCase();

  String get effectiveCurrencyName =>
      currencyNm.trim().isEmpty ? 'Rwandan Franc' : currencyNm.trim();

  String get effectiveCurrencySymbol =>
      currencySymbol.trim().isEmpty ? effectiveCurrencyCode : currencySymbol.trim();

  int get effectiveCurrencyPrecision =>
      currencyPrecision < 0 ? 2 : currencyPrecision;

  String get statusLabel {
    if (isCreditNote) return 'Credit Note';
    return switch (salesSttsCd) {
      '01' => 'Pending',
      '02' => 'Approved',
      '03' => 'Cancel Requested',
      '04' => 'Canceled',
      '05' => 'Refunded',
      _ => 'Pending',
    };
  }

  String get rateLabel {
    if (items.isEmpty) return '—';
    final rates = <double>{};
    for (final item in items) {
      final normalized = TaxEngine.normalizeTaxType(item.taxTyCd);
      final hasSnapshot = item.taxTyNm.trim().isNotEmpty || item.taxRt > 0;
      final rate = hasSnapshot
          ? item.taxRt
          : (normalized == 'B' ? 18.0 : 0.0);
      rates.add(rate);
    }
    if (rates.length > 1) return 'Mixed';
    final rate = rates.first;
    final text = rate == rate.roundToDouble()
        ? rate.toInt().toString()
        : rate.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    return '$text%';
  }

  double get netAmt => TaxEngine.round2(totAmt - totTaxAmt);

  int get sign => isCreditNote ? -1 : 1;

  DateTime? get salesDate => parseStampSafe(salesDt);

  factory Sale.fromJson(Map<String, dynamic> json) => Sale(
        tin: _str(json['tin']),
        bhfId: _str(json['bhfId'], '00'),
        invcNo: _asInt(json['invcNo']),
        orgInvcNo: _asInt(json['orgInvcNo']),
        custTin: _str(json['custTin']),
        custNm: _str(json['custNm']),
        custBhfId: _str(json['custBhfId'], '00'),
        salesTyCd: _str(json['salesTyCd'], 'N'),
        rcptTyCd: _str(json['rcptTyCd'], 'S'),
        rcptTyNm: _str(json['rcptTyNm']),
        pmtTyCd: _str(json['pmtTyCd'], '01'),
        pmtTyNm: _str(json['pmtTyNm']),
        currencyCd: _str(json['currencyCd'], 'RWF'),
        currencyNm: _str(json['currencyNm']),
        currencySymbol: _str(json['currencySymbol'], 'RWF'),
        currencyPrecision: json.containsKey('currencyPrecision')
            ? _asInt(json['currencyPrecision'])
            : 2,
        salesSttsCd: _str(json['salesSttsCd'], '01'),
        salesDt: _str(json['salesDt']),
        cfmDt: _str(json['cfmDt']),
        regDt: _str(json['regDt']),
        rfdDt: _str(json['rfdDt']),
        cnclDt: _str(json['cnclDt']),
        remark: _str(json['remark']),
        totItemCnt: _asInt(json['totItemCnt']),
        taxblAmtA: _asDouble(json['taxblAmtA']),
        taxblAmtB: _asDouble(json['taxblAmtB']),
        taxblAmtC: _asDouble(json['taxblAmtC']),
        taxblAmtD: _asDouble(json['taxblAmtD']),
        taxAmtA: _asDouble(json['taxAmtA']),
        taxAmtB: _asDouble(json['taxAmtB']),
        taxAmtC: _asDouble(json['taxAmtC']),
        taxAmtD: _asDouble(json['taxAmtD']),
        totTaxblAmt: _asDouble(json['totTaxblAmt']),
        totTaxAmt: _asDouble(json['totTaxAmt']),
        totAmt: _asDouble(json['totAmt']),
        sent: _asBool(json['sent']),
        sentDt: _str(json['sentDt']),
        rcptNo: _asInt(json['rcptNo']),
        totRcptNo: _asInt(json['totRcptNo']),
        intrlData: _str(json['intrlData']),
        rcptSign: _str(json['rcptSign']),
        vsdcRcptPbctDate: _str(json['vsdcRcptPbctDate']),
        sdcId: _str(json['sdcId']),
        mrcNo: _str(json['mrcNo']),
        vsdcResultCd: _str(json['vsdcResultCd']),
        vsdcResultMsg: _str(json['vsdcResultMsg']),
        vsdcResultDt: _str(json['vsdcResultDt']),
        items: ((json['items'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => SaleItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'tin': tin,
        'bhfId': bhfId,
        'invcNo': invcNo,
        'orgInvcNo': orgInvcNo,
        'custTin': custTin,
        'custNm': custNm,
        'custBhfId': custBhfId,
        'salesTyCd': salesTyCd,
        'rcptTyCd': rcptTyCd,
        'rcptTyNm': rcptTyNm,
        'pmtTyCd': pmtTyCd,
        'pmtTyNm': pmtTyNm,
        'currencyCd': currencyCd,
        'currencyNm': currencyNm,
        'currencySymbol': currencySymbol,
        'currencyPrecision': currencyPrecision,
        'salesSttsCd': salesSttsCd,
        'salesDt': salesDt,
        'cfmDt': cfmDt,
        'regDt': regDt,
        'rfdDt': rfdDt,
        'cnclDt': cnclDt,
        'remark': remark,
        'totItemCnt': totItemCnt,
        'taxblAmtA': taxblAmtA,
        'taxblAmtB': taxblAmtB,
        'taxblAmtC': taxblAmtC,
        'taxblAmtD': taxblAmtD,
        'taxAmtA': taxAmtA,
        'taxAmtB': taxAmtB,
        'taxAmtC': taxAmtC,
        'taxAmtD': taxAmtD,
        'totTaxblAmt': totTaxblAmt,
        'totTaxAmt': totTaxAmt,
        'totAmt': totAmt,
        'sent': sent,
        'sentDt': sentDt,
        'rcptNo': rcptNo,
        'totRcptNo': totRcptNo,
        'intrlData': intrlData,
        'rcptSign': rcptSign,
        'vsdcRcptPbctDate': vsdcRcptPbctDate,
        'sdcId': sdcId,
        'mrcNo': mrcNo,
        'vsdcResultCd': vsdcResultCd,
        'vsdcResultMsg': vsdcResultMsg,
        'vsdcResultDt': vsdcResultDt,
        'items': items.map((e) => e.toJson()).toList(),
      };
}

enum VsdcQueueStatus { pending, inFlight, synced, failed }

extension VsdcQueueStatusInfo on VsdcQueueStatus {
  String get code => switch (this) {
        VsdcQueueStatus.pending => 'PENDING',
        VsdcQueueStatus.inFlight => 'IN_FLIGHT',
        VsdcQueueStatus.synced => 'SYNCED',
        VsdcQueueStatus.failed => 'FAILED',
      };

  String get label => switch (this) {
        VsdcQueueStatus.pending => 'Pending VSDC Sync',
        VsdcQueueStatus.inFlight => 'Sending…',
        VsdcQueueStatus.synced => 'Synced',
        VsdcQueueStatus.failed => 'Failed',
      };

  static VsdcQueueStatus parse(Object? raw) {
    final value = raw?.toString().trim().toLowerCase() ?? '';
    if (value == 'in_flight' ||
        value == 'inflight' ||
        value == 'in-flight' ||
        value == 'sending') {
      return VsdcQueueStatus.inFlight;
    }
    if (value == 'synced' || value == 'sent' || value == 'success') {
      return VsdcQueueStatus.synced;
    }
    if (value == 'failed' || value == 'fail' || value == 'rejected') {
      return VsdcQueueStatus.failed;
    }
    return VsdcQueueStatus.pending;
  }
}

class VsdcQueueEntry {
  VsdcQueueEntry({
    required this.id,
    required this.invcNo,
    this.endpoint = '/trnsSales/saveSales',
    required this.payloadJson,
    this.status = VsdcQueueStatus.pending,
    this.retryCount = 0,
    this.lastError = '',
    required this.createdAt,
    required this.updatedAt,
  });

  int id;
  int invcNo;
  String endpoint;
  String payloadJson;
  VsdcQueueStatus status;
  int retryCount;
  String lastError;
  String createdAt;
  String updatedAt;

  factory VsdcQueueEntry.fromJson(Map<String, dynamic> json) => VsdcQueueEntry(
        id: _asInt(json['id']),
        invcNo: _asInt(json['invcNo'] ?? json['invc_no']),
        endpoint: _str(json['endpoint'], '/trnsSales/saveSales'),
        payloadJson: _str(json['payloadJson'] ?? json['payload_json']),
        status: VsdcQueueStatusInfo.parse(json['status']),
        retryCount: _asInt(json['retryCount'] ?? json['retry_count']),
        lastError: _str(json['lastError'] ?? json['last_error']),
        createdAt: _str(json['createdAt'] ?? json['created_at']),
        updatedAt: _str(json['updatedAt'] ?? json['updated_at']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'invcNo': invcNo,
        'endpoint': endpoint,
        'payloadJson': payloadJson,
        'status': status.code,
        'retryCount': retryCount,
        'lastError': lastError,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  VsdcQueueEntry copyWith({
    int? id,
    int? invcNo,
    String? endpoint,
    String? payloadJson,
    VsdcQueueStatus? status,
    int? retryCount,
    String? lastError,
    String? createdAt,
    String? updatedAt,
  }) {
    return VsdcQueueEntry(
      id: id ?? this.id,
      invcNo: invcNo ?? this.invcNo,
      endpoint: endpoint ?? this.endpoint,
      payloadJson: payloadJson ?? this.payloadJson,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      lastError: lastError ?? this.lastError,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

DateTime? parseStampSafe(String? raw) {
  if (raw == null || raw.length < 8) return null;
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 8) return null;
  final year = int.tryParse(digits.substring(0, 4));
  final month = int.tryParse(digits.substring(4, 6));
  final day = int.tryParse(digits.substring(6, 8));
  if (year == null || month == null || day == null) return null;
  final hour = digits.length >= 10 ? int.tryParse(digits.substring(8, 10)) ?? 0 : 0;
  final minute =
      digits.length >= 12 ? int.tryParse(digits.substring(10, 12)) ?? 0 : 0;
  final second =
      digits.length >= 14 ? int.tryParse(digits.substring(12, 14)) ?? 0 : 0;
  return DateTime(year, month, day, hour, minute, second);
}

class Purchase {
  final String spplrTin;
  final String spplrNm;
  final String invcNo;
  final String pchsDt;
  final double taxblAmt;
  final double taxAmt;
  final double totAmt;
  final String status;

  const Purchase({
    required this.spplrTin,
    required this.spplrNm,
    required this.invcNo,
    required this.pchsDt,
    required this.taxblAmt,
    required this.taxAmt,
    required this.totAmt,
    this.status = 'Accepted',
  });
}

class ImportItem {
  final String declarationNo;
  final String itemNm;
  final double qty;
  final String unit;
  final double value;
  final String status;

  const ImportItem({
    required this.declarationNo,
    required this.itemNm,
    required this.qty,
    required this.unit,
    required this.value,
    required this.status,
  });
}

enum StorageLevel { store, zone, aisle, block, rack, bin }

extension StorageLevelInfo on StorageLevel {
  String get code => name;

  String get label => switch (this) {
        StorageLevel.store => 'Store / Branch',
        StorageLevel.zone => 'Room / Zone',
        StorageLevel.aisle => 'Container / Aisle',
        StorageLevel.block => 'Block / Section',
        StorageLevel.rack => 'Rack / Shelf',
        StorageLevel.bin => 'Row / Bin',
      };

  bool get canContainChildren => this != StorageLevel.bin;

  static StorageLevel parse(String? raw, {StorageLevel fallback = StorageLevel.zone}) {
    final needle = (raw ?? '').trim().toLowerCase();
    for (final level in StorageLevel.values) {
      if (level.name == needle) return level;
    }
    return fallback;
  }
}

class StorageLocation {
  const StorageLocation({
    required this.id,
    this.parentId,
    required this.name,
    this.code = '',
    this.description = '',
    this.address = '',
    required this.levelType,
    this.colorHex = '',
    this.colorName = '',
    this.sortOrder = 0,
    this.isActive = true,
  });

  final String id;
  final String? parentId;
  final String name;
  final String code;
  final String description;
  final String address;
  final StorageLevel levelType;
  final String colorHex;
  final String colorName;
  final int sortOrder;
  final bool isActive;

  StorageLocation copyWith({
    String? id,
    String? parentId,
    bool clearParent = false,
    String? name,
    String? code,
    String? description,
    String? address,
    StorageLevel? levelType,
    String? colorHex,
    String? colorName,
    int? sortOrder,
    bool? isActive,
  }) {
    return StorageLocation(
      id: id ?? this.id,
      parentId: clearParent ? null : (parentId ?? this.parentId),
      name: name ?? this.name,
      code: code ?? this.code,
      description: description ?? this.description,
      address: address ?? this.address,
      levelType: levelType ?? this.levelType,
      colorHex: colorHex ?? this.colorHex,
      colorName: colorName ?? this.colorName,
      sortOrder: sortOrder ?? this.sortOrder,
      isActive: isActive ?? this.isActive,
    );
  }

  factory StorageLocation.fromJson(Map<String, dynamic> json) => StorageLocation(
        id: _str(json['id']),
        parentId: _str(json['parentId']).trim().isEmpty
            ? null
            : _str(json['parentId']).trim(),
        name: _str(json['name']),
        code: _str(json['code']),
        description: _str(json['description']),
        address: _str(json['address']),
        levelType: StorageLevelInfo.parse(_str(json['levelType'])),
        colorHex: _str(json['colorHex']).trim(),
        colorName: _str(json['colorName']).trim(),
        sortOrder: _asInt(json['sortOrder']),
        isActive: json.containsKey('isActive') ? _asBool(json['isActive']) : true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'parentId': parentId,
        'name': name,
        'code': code,
        'description': description,
        'address': address,
        'levelType': levelType.name,
        'colorHex': colorHex,
        'colorName': colorName,
        'sortOrder': sortOrder,
        'isActive': isActive,
      };
}

class ProductImage {
  const ProductImage({
    required this.id,
    required this.itemCd,
    required this.fileName,
    required this.mimeType,
    required this.thumbnailBytes,
    required this.imageBytes,
    this.width = 0,
    this.height = 0,
    this.isPrimary = false,
    this.sortOrder = 0,
  });

  final String id;
  final String itemCd;
  final String fileName;
  final String mimeType;
  final Uint8List thumbnailBytes;
  final Uint8List imageBytes;
  final int width;
  final int height;
  final bool isPrimary;
  final int sortOrder;

  ProductImage copyWith({
    String? id,
    String? itemCd,
    String? fileName,
    String? mimeType,
    Uint8List? thumbnailBytes,
    Uint8List? imageBytes,
    int? width,
    int? height,
    bool? isPrimary,
    int? sortOrder,
  }) {
    return ProductImage(
      id: id ?? this.id,
      itemCd: itemCd ?? this.itemCd,
      fileName: fileName ?? this.fileName,
      mimeType: mimeType ?? this.mimeType,
      thumbnailBytes: thumbnailBytes ?? this.thumbnailBytes,
      imageBytes: imageBytes ?? this.imageBytes,
      width: width ?? this.width,
      height: height ?? this.height,
      isPrimary: isPrimary ?? this.isPrimary,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  factory ProductImage.fromJson(Map<String, dynamic> json) => ProductImage(
        id: _str(json['id']),
        itemCd: _str(json['itemCd']),
        fileName: _str(json['fileName']),
        mimeType: _str(json['mimeType'], 'image/png'),
        thumbnailBytes: _bytesFromJson(json['thumbnailBytes']),
        imageBytes: _bytesFromJson(json['imageBytes']),
        width: _asInt(json['width']),
        height: _asInt(json['height']),
        isPrimary: _asBool(json['isPrimary']),
        sortOrder: _asInt(json['sortOrder']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'itemCd': itemCd,
        'fileName': fileName,
        'mimeType': mimeType,
        'thumbnailBytes': base64Encode(thumbnailBytes),
        'imageBytes': base64Encode(imageBytes),
        'width': width,
        'height': height,
        'isPrimary': isPrimary,
        'sortOrder': sortOrder,
      };
}

class ProductLocation {
  const ProductLocation({
    required this.itemCd,
    required this.locationId,
    required this.quantity,
  });

  final String itemCd;
  final String locationId;
  final double quantity;

  ProductLocation copyWith({
    String? itemCd,
    String? locationId,
    double? quantity,
  }) {
    return ProductLocation(
      itemCd: itemCd ?? this.itemCd,
      locationId: locationId ?? this.locationId,
      quantity: quantity ?? this.quantity,
    );
  }

  factory ProductLocation.fromJson(Map<String, dynamic> json) => ProductLocation(
        itemCd: _str(json['itemCd']),
        locationId: _str(json['locationId']),
        quantity: _asDouble(json['quantity']),
      );

  Map<String, dynamic> toJson() => {
        'itemCd': itemCd,
        'locationId': locationId,
        'quantity': quantity,
      };
}

Uint8List _bytesFromJson(dynamic value) {
  if (value is Uint8List) return value;
  if (value is List<int>) return Uint8List.fromList(value);
  if (value is List) {
    return Uint8List.fromList(value.whereType<num>().map((e) => e.toInt()).toList());
  }
  final raw = value?.toString().trim() ?? '';
  if (raw.isEmpty) return Uint8List(0);
  try {
    return base64Decode(raw);
  } catch (_) {
    return Uint8List(0);
  }
}

class CodeEntry {
  final String clsCd;
  final String clsNm;
  final String cd;
  final String cdNm;

  const CodeEntry({
    required this.clsCd,
    required this.clsNm,
    required this.cd,
    required this.cdNm,
  });
}
