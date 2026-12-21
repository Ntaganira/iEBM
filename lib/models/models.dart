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
    this.lastSaleInvcNo = 0,
    this.lastPchsInvcNo = 0,
    this.lastRcptNo = 0,
  });

  DeviceSettings copyWith({
    String? tin,
    String? bhfId,
    String? taxprNm,
    String? bhfNm,
    String? deviceSerial,
    String? serverUrl,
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
        'lastSaleInvcNo': lastSaleInvcNo,
        'lastPchsInvcNo': lastPchsInvcNo,
        'lastRcptNo': lastRcptNo,
      };
}

class Item {
  String itemCd;
  String itemNm;
  String itemClsCd;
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
  double rrp;
  double stock;
  bool useYn;

  Item({
    required this.itemCd,
    required this.itemNm,
    required this.itemClsCd,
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
    this.rrp = 0,
    this.stock = 0,
    this.useYn = true,
  }) : aliases = aliases ?? [];

  factory Item.fromJson(Map<String, dynamic> json) => Item(
        itemCd: _str(json['itemCd']),
        itemNm: _str(json['itemNm']),
        itemClsCd: _str(json['itemClsCd']),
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
        rrp: _asDouble(json['rrp']),
        stock: _asDouble(json['stock']),
        useYn: json.containsKey('useYn') ? _asBool(json['useYn']) : true,
      );

  Map<String, dynamic> toJson() => {
        'itemCd': itemCd,
        'itemNm': itemNm,
        'itemClsCd': itemClsCd,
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
        'rrp': rrp,
        'stock': stock,
        'useYn': useYn,
      };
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
  String adrs;
  String telNo;
  String email;
  bool useYn;

  Customer({
    required this.custNo,
    required this.custTin,
    required this.custNm,
    this.custBhfId = '00',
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

  const SaleDraft({required this.item, required this.qty, this.discountRate = 0});

  TaxLine get line => TaxEngine.calculateLine(
        price: item.dftPrc,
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
  String pmtTyCd;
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
    this.pmtTyCd = '01',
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
    List<SaleItem>? items,
  }) : items = items ?? [];

  bool get isCreditNote => rcptTyCd == 'R';
  bool get isCanceled => salesSttsCd == '04';
  bool get isRefunded => salesSttsCd == '05';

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
    final hasStandard =
        items.any((item) => TaxEngine.normalizeTaxType(item.taxTyCd) == 'B');
    final hasOther =
        items.any((item) => TaxEngine.normalizeTaxType(item.taxTyCd) != 'B');
    if (hasStandard && hasOther) return 'Mixed';
    return hasStandard ? '18%' : '0%';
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
        pmtTyCd: _str(json['pmtTyCd'], '01'),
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
        'pmtTyCd': pmtTyCd,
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
        'items': items.map((e) => e.toJson()).toList(),
      };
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
    required this.levelType,
    this.colorHex = '',
    this.colorName = '',
    this.sortOrder = 0,
  });

  final String id;
  final String? parentId;
  final String name;
  final StorageLevel levelType;
  final String colorHex;
  final String colorName;
  final int sortOrder;

  StorageLocation copyWith({
    String? id,
    String? parentId,
    bool clearParent = false,
    String? name,
    StorageLevel? levelType,
    String? colorHex,
    String? colorName,
    int? sortOrder,
  }) {
    return StorageLocation(
      id: id ?? this.id,
      parentId: clearParent ? null : (parentId ?? this.parentId),
      name: name ?? this.name,
      levelType: levelType ?? this.levelType,
      colorHex: colorHex ?? this.colorHex,
      colorName: colorName ?? this.colorName,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  factory StorageLocation.fromJson(Map<String, dynamic> json) => StorageLocation(
        id: _str(json['id']),
        parentId: _str(json['parentId']).trim().isEmpty
            ? null
            : _str(json['parentId']).trim(),
        name: _str(json['name']),
        levelType: StorageLevelInfo.parse(_str(json['levelType'])),
        colorHex: _str(json['colorHex']).trim(),
        colorName: _str(json['colorName']).trim(),
        sortOrder: _asInt(json['sortOrder']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'parentId': parentId,
        'name': name,
        'levelType': levelType.name,
        'colorHex': colorHex,
        'colorName': colorName,
        'sortOrder': sortOrder,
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
