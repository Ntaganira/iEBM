import 'dart:convert';

import '../../core/utils/formatters.dart';
import '../../models/models.dart';
import 'vsdc_transport.dart';
import 'vsdc_transport_factory.dart';

const String vsdcSalesEndpoint = '/trnsSales/saveSales';

class VsdcRequestException implements Exception {
  const VsdcRequestException(this.message, {this.retryable = false});

  final String message;
  final bool retryable;

  @override
  String toString() => message;
}

class VsdcSaveResult {
  const VsdcSaveResult({
    required this.resultCd,
    this.resultMsg = '',
    this.resultDt = '',
    this.rcptNo = 0,
    this.totRcptNo = 0,
    this.intrlData = '',
    this.rcptSign = '',
    this.vsdcRcptPbctDate = '',
    this.sdcId = '',
    this.mrcNo = '',
  });

  final String resultCd;
  final String resultMsg;
  final String resultDt;
  final int rcptNo;
  final int totRcptNo;
  final String intrlData;
  final String rcptSign;
  final String vsdcRcptPbctDate;
  final String sdcId;
  final String mrcNo;

  bool get success => resultCd == '000';

  factory VsdcSaveResult.fromResponseBody(String body) {
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      throw const VsdcRequestException(
        'VSDC returned an unreadable response.',
        retryable: true,
      );
    }
    if (decoded is! Map) {
      throw const VsdcRequestException(
        'VSDC returned an unexpected response.',
        retryable: true,
      );
    }
    final root = Map<String, dynamic>.from(decoded);
    dynamic rawData = root['data'];
    if (rawData is String && rawData.trim().startsWith('{')) {
      try {
        rawData = jsonDecode(rawData);
      } catch (_) {
        rawData = null;
      }
    }
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : const <String, dynamic>{};
    final resultCd = _text(root['resultCd'] ?? root['result_cd']).trim();
    if (resultCd.isEmpty) {
      throw const VsdcRequestException(
        'VSDC response did not include a result code.',
        retryable: true,
      );
    }
    return VsdcSaveResult(
      resultCd: resultCd,
      resultMsg: _text(root['resultMsg'] ?? root['result_msg']),
      resultDt: _text(root['resultDt'] ?? root['result_dt']),
      rcptNo: _integer(data['rcptNo'] ?? root['rcptNo']),
      totRcptNo: _integer(data['totRcptNo'] ?? root['totRcptNo']),
      intrlData: _text(data['intrlData'] ?? root['intrlData']),
      rcptSign: _text(data['rcptSign'] ?? root['rcptSign']),
      vsdcRcptPbctDate: _text(
        data['vsdcRcptPbctDate'] ?? root['vsdcRcptPbctDate'],
      ),
      sdcId: _text(data['sdcId'] ?? root['sdcId']),
      mrcNo: _text(data['mrcNo'] ?? root['mrcNo']),
    );
  }
}

class VsdcSyncSummary {
  const VsdcSyncSummary({
    this.attempted = 0,
    this.submitted = 0,
    this.failed = 0,
    this.pending = 0,
  });

  final int attempted;
  final int submitted;
  final int failed;
  final int pending;

  int get succeeded => submitted;
}

String _text(dynamic value) => value == null ? '' : value.toString();

int _integer(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString().trim() ?? '') ?? 0;
}

double _round2(num value) =>
    double.parse(value.toDouble().toStringAsFixed(2));

Uri resolveVsdcEndpoint(String serverUrl, String endpoint) {
  var base = serverUrl.trim();
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  final path = endpoint.startsWith('/') ? endpoint : '/$endpoint';
  if (base.endsWith(path)) return Uri.parse(base);
  return Uri.parse('$base$path');
}

double _taxRateFor(double taxable, double tax) {
  if (taxable <= 0) return 0;
  return _round2(tax / taxable * 100);
}

Map<String, dynamic> buildVsdcSalePayload({
  required Sale sale,
  required DeviceSettings settings,
  AppUser? user,
}) {
  final userId = (user?.userId.trim().isNotEmpty ?? false)
      ? user!.userId.trim()
      : 'System';
  final userName = (user?.userNm.trim().isNotEmpty ?? false)
      ? user!.userNm.trim()
      : userId;
  final cfmDt = sale.cfmDt.trim().isNotEmpty ? sale.cfmDt : nowStamp();
  final salesDt = sale.salesDt.trim().isNotEmpty ? sale.salesDt : todayStamp();
  final itemList = <Map<String, dynamic>>[];
  for (final item in sale.items) {
    itemList.add({
      'itemSeq': item.itemSeq,
      'itemCd': item.itemCd,
      'itemClsCd': item.itemClsCd,
      'itemNm': item.itemNm,
      'bcd': item.bcd,
      'pkgUnitCd': item.pkgUnitCd,
      'pkg': item.pkg > 0 ? item.pkg : 1,
      'qtyUnitCd': item.qtyUnitCd,
      'qty': item.qty,
      'prc': _round2(item.prc),
      'splyAmt': _round2(item.splyAmt),
      'dcRt': _round2(item.dcRt),
      'dcAmt': _round2(item.dcAmt),
      'taxTyCd': item.taxTyCd,
      'taxblAmt': _round2(item.taxblAmt),
      'taxAmt': _round2(item.taxAmt),
      'totAmt': _round2(item.totAmt),
    });
  }
  final hasStandardTax =
      sale.taxblAmtB > 0 || sale.items.any((item) => item.taxTyCd == 'B');
  return {
    'tin': settings.tin.trim(),
    'bhfId': settings.bhfId.trim().isEmpty ? '00' : settings.bhfId.trim(),
    'cmcKey': settings.cmcKey.trim(),
    'dvcSrlNo': settings.deviceSerial.trim(),
    'invcNo': sale.invcNo,
    'orgInvcNo': sale.orgInvcNo,
    'custTin': sale.custTin,
    'custNm': sale.custNm,
    'salesTyCd': sale.salesTyCd.isEmpty ? 'N' : sale.salesTyCd,
    'rcptTyCd': sale.rcptTyCd,
    'pmtTyCd': sale.pmtTyCd,
    'salesSttsCd': '02',
    'cfmDt': cfmDt,
    'salesDt': salesDt,
    'stockRlsDt': cfmDt,
    'totItemCnt': sale.totItemCnt > 0 ? sale.totItemCnt : itemList.length,
    'taxblAmtA': _round2(sale.taxblAmtA),
    'taxblAmtB': _round2(sale.taxblAmtB),
    'taxblAmtC': _round2(sale.taxblAmtC),
    'taxblAmtD': _round2(sale.taxblAmtD),
    'taxRtA': 0,
    'taxRtB': hasStandardTax ? 18 : 0,
    'taxRtC': 0,
    'taxRtD': _taxRateFor(sale.taxblAmtD, sale.taxAmtD),
    'taxAmtA': _round2(sale.taxAmtA),
    'taxAmtB': _round2(sale.taxAmtB),
    'taxAmtC': _round2(sale.taxAmtC),
    'taxAmtD': _round2(sale.taxAmtD),
    'totTaxblAmt': _round2(sale.totTaxblAmt),
    'totTaxAmt': _round2(sale.totTaxAmt),
    'totAmt': _round2(sale.totAmt),
    'prchrAcptcYn': 'N',
    'remark': sale.remark,
    'regrId': userId,
    'regrNm': userName,
    'modrId': userId,
    'modrNm': userName,
    'receipt': {
      'custTin': sale.custTin,
      'rptNo': sale.invcNo,
      'prchrAcptcYn': 'N',
    },
    'itemList': itemList,
  };
}

class VsdcClient {
  VsdcClient({
    VsdcTransport? transport,
    this.timeout = const Duration(seconds: 15),
  }) : transport = transport ?? createVsdcTransport();

  final VsdcTransport transport;
  final Duration timeout;

  Future<VsdcSaveResult> saveSales({
    required DeviceSettings settings,
    required Map<String, dynamic> payload,
  }) async {
    final uri = resolveVsdcEndpoint(settings.serverUrl, vsdcSalesEndpoint);
    VsdcHttpResponse response;
    try {
      response = await transport.postJson(uri, payload, timeout: timeout);
    } on VsdcTransportException catch (error) {
      throw VsdcRequestException(error.message, retryable: true);
    } catch (_) {
      throw const VsdcRequestException(
        'VSDC server is unreachable. Receipt queued for retry.',
        retryable: true,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw VsdcRequestException(
        'VSDC server returned HTTP ${response.statusCode}. Receipt queued for retry.',
        retryable: true,
      );
    }
    return VsdcSaveResult.fromResponseBody(response.body);
  }
}
