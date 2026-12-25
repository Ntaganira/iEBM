import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/core/theme/app_theme.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/data/demo_seed.dart';
import 'package:iebm/data/products/product_repository_prefs.dart';
import 'package:iebm/data/store/app_data_repository.dart';
import 'package:iebm/data/store/app_data_repository_io.dart';
import 'package:iebm/data/store/app_data_repository_prefs.dart';
import 'package:iebm/data/store_scope.dart';
import 'package:iebm/data/vsdc/vsdc_client.dart';
import 'package:iebm/data/vsdc/vsdc_transport.dart';
import 'package:iebm/data/vsdc/vsdc_transport_io.dart';
import 'package:iebm/features/environment/environment_pages.dart';
import 'package:iebm/features/invoices/invoice_document.dart';
import 'package:iebm/models/models.dart';
import 'package:iebm/shared/widgets/vsdc_queue_card.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

class _Request {
  const _Request(this.uri, this.body, this.headers, this.timeout);

  final Uri uri;
  final Map<String, dynamic> body;
  final Map<String, String> headers;
  final Duration timeout;
}

VsdcHttpResponse _successResponse({
  String resultCd = '000',
  String resultMsg = 'Accepted',
  String resultDt = '20260115103000',
  int rcptNo = 501,
  int totRcptNo = 502,
  String intrlData = 'INTRL-DEFAULT',
  String rcptSign = 'SIGN-DEFAULT',
  String vsdcRcptPbctDate = '20260115103100',
  String sdcId = 'SDC-DEFAULT',
  String mrcNo = 'MRC-DEFAULT',
}) {
  return VsdcHttpResponse(
    statusCode: 200,
    body: jsonEncode({
      'resultCd': resultCd,
      'resultMsg': resultMsg,
      'resultDt': resultDt,
      'data': {
        'rcptNo': rcptNo,
        'totRcptNo': totRcptNo,
        'intrlData': intrlData,
        'rcptSign': rcptSign,
        'vsdcRcptPbctDate': vsdcRcptPbctDate,
        'sdcId': sdcId,
        'mrcNo': mrcNo,
      },
    }),
  );
}

class _FakeTransport implements VsdcTransport {
  final List<_Request> requests = [];
  final List<Object> _script = [];

  void enqueueSuccess({
    String resultMsg = 'Accepted',
    String resultDt = '20260115103000',
    int rcptNo = 701,
    int totRcptNo = 705,
    String intrlData = 'INTRL-DEFAULT',
    String rcptSign = 'SIGN-DEFAULT',
    String vsdcRcptPbctDate = '20260115103100',
    String sdcId = 'SDC-DEFAULT',
    String mrcNo = 'MRC-DEFAULT',
  }) {
    _script.add(
      _successResponse(
        resultMsg: resultMsg,
        resultDt: resultDt,
        rcptNo: rcptNo,
        totRcptNo: totRcptNo,
        intrlData: intrlData,
        rcptSign: rcptSign,
        vsdcRcptPbctDate: vsdcRcptPbctDate,
        sdcId: sdcId,
        mrcNo: mrcNo,
      ),
    );
  }

  void enqueueFailure([
    String message = 'VSDC server is unreachable. Receipt queued for retry.',
  ]) {
    _script.add(VsdcTransportException(message));
  }

  void enqueueRejection({
    String code = '999',
    String message = 'Rejected',
    String resultDt = '20260115110000',
  }) {
    _script.add(
      VsdcHttpResponse(
        statusCode: 200,
        body: jsonEncode({
          'resultCd': code,
          'resultMsg': message,
          'resultDt': resultDt,
        }),
      ),
    );
  }

  void enqueueHttp(int statusCode) {
    _script.add(VsdcHttpResponse(statusCode: statusCode, body: ''));
  }

  void enqueueBody(String body, {int statusCode = 200}) {
    _script.add(VsdcHttpResponse(statusCode: statusCode, body: body));
  }

  @override
  Future<VsdcHttpResponse> postJson(
    Uri uri,
    Map<String, dynamic> body, {
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 15),
  }) async {
    requests.add(
      _Request(
        uri,
        Map<String, dynamic>.from(jsonDecode(jsonEncode(body)) as Map),
        Map<String, String>.from(headers),
        timeout,
      ),
    );
    if (_script.isNotEmpty) {
      final next = _script.removeAt(0);
      if (next is VsdcTransportException) throw next;
      return next as VsdcHttpResponse;
    }
    final invcNo = (body['invcNo'] as num?)?.toInt() ?? 0;
    return _successResponse(
      rcptNo: 500 + invcNo,
      totRcptNo: 500 + invcNo,
      intrlData: 'INTRL-$invcNo',
      rcptSign: 'SIGN-$invcNo',
    );
  }
}

class _HoldingTransport implements VsdcTransport {
  final Completer<VsdcHttpResponse> first = Completer<VsdcHttpResponse>();
  final List<_Request> requests = [];

  @override
  Future<VsdcHttpResponse> postJson(
    Uri uri,
    Map<String, dynamic> body, {
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 15),
  }) {
    requests.add(
      _Request(
        uri,
        Map<String, dynamic>.from(jsonDecode(jsonEncode(body)) as Map),
        Map<String, String>.from(headers),
        timeout,
      ),
    );
    if (requests.length == 1) return first.future;
    return Future.value(
      _successResponse(rcptNo: 1202, totRcptNo: 1203),
    );
  }
}

Future<AppStore> _boot({
  VsdcTransport? transport,
  Duration retryBase = const Duration(minutes: 1),
  DateTime Function()? clock,
  AppDataRepository? dataRepository,
}) async {
  final prefs = await SharedPreferences.getInstance();
  return AppStore.bootstrap(
    productRepository: PrefsProductRepository(prefs),
    dataRepository: dataRepository ?? PrefsAppDataRepository(prefs),
    vsdcClient: VsdcClient(transport: transport ?? _FakeTransport()),
    vsdcRetryBaseDelay: retryBase,
    vsdcClock: clock,
  );
}

void _goLive(AppStore store, {String cmcKey = 'live-cmc-key'}) {
  store.updateSettings(
    store.settings.copyWith(
      demoMode: false,
      cmcKey: cmcKey,
      serverUrl: 'https://sdcsandbox.rra.gov.rw/',
    ),
  );
}

Future<void> _waitUntil(bool Function() predicate) async {
  final watch = Stopwatch()..start();
  while (!predicate()) {
    if (watch.elapsed > const Duration(seconds: 2)) {
      throw TimeoutException('Condition was not met in time.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('VSDC client resolves endpoint, parses nested receipt and reports retryable failures', () async {
    final transport = _FakeTransport()
      ..enqueueBody(
        jsonEncode({
          'resultCd': '000',
          'resultMsg': 'Accepted',
          'resultDt': '20260115103000',
          'data': jsonEncode({
            'rcptNo': '701',
            'totRcptNo': '705',
            'intrlData': 'INTRL-CLIENT',
            'rcptSign': 'SIGN-CLIENT',
            'vsdcRcptPbctDate': '20260115103100',
            'sdcId': 'SDC-CLIENT',
            'mrcNo': 'MRC-CLIENT',
          }),
        }),
      )
      ..enqueueFailure(
        'VSDC server is unreachable. Receipt queued for retry.',
      )
      ..enqueueHttp(503)
      ..enqueueBody('not-json');
    final client = VsdcClient(transport: transport);
    final settings = DemoSeed.settings().copyWith(
      serverUrl: 'https://sdcsandbox.rra.gov.rw/',
      cmcKey: 'cmc-key',
    );

    final result = await client.saveSales(
      settings: settings,
      payload: {'invcNo': 2},
    );
    expect(result.success, isTrue);
    expect(result.resultCd, '000');
    expect(result.resultMsg, 'Accepted');
    expect(result.resultDt, '20260115103000');
    expect(result.rcptNo, 701);
    expect(result.totRcptNo, 705);
    expect(result.intrlData, 'INTRL-CLIENT');
    expect(result.rcptSign, 'SIGN-CLIENT');
    expect(result.vsdcRcptPbctDate, '20260115103100');
    expect(result.sdcId, 'SDC-CLIENT');
    expect(result.mrcNo, 'MRC-CLIENT');
    expect(
      transport.requests.single.uri.toString(),
      'https://sdcsandbox.rra.gov.rw/trnsSales/saveSales',
    );
    expect(
      resolveVsdcEndpoint(
        'https://sdcsandbox.rra.gov.rw/trnsSales/saveSales',
        vsdcSalesEndpoint,
      ).toString(),
      'https://sdcsandbox.rra.gov.rw/trnsSales/saveSales',
    );

    final retryableFailure = throwsA(
      isA<VsdcRequestException>().having(
        (error) => error.retryable,
        'retryable',
        isTrue,
      ),
    );
    await expectLater(
      client.saveSales(settings: settings, payload: {'invcNo': 2}),
      retryableFailure,
    );
    await expectLater(
      client.saveSales(settings: settings, payload: {'invcNo': 2}),
      retryableFailure,
    );
    await expectLater(
      client.saveSales(settings: settings, payload: {'invcNo': 2}),
      retryableFailure,
    );
    expect(transport.requests, hasLength(4));
  });

  test('IO transport posts JSON to a local VSDC endpoint', () async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final captured = Completer<Map<String, dynamic>>();
    server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      captured.complete({
        'method': request.method,
        'path': request.uri.path,
        'contentType': request.headers.contentType?.mimeType,
        'body': jsonDecode(raw),
      });
      request.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'resultCd': '000',
            'resultMsg': 'Accepted',
            'resultDt': '20260115100000',
            'data': {'rcptNo': 42},
          }),
        );
      await request.response.close();
    });
    try {
      final client = VsdcClient(
        transport: IoVsdcTransport(),
        timeout: const Duration(seconds: 5),
      );
      final result = await client.saveSales(
        settings: DemoSeed.settings().copyWith(
          serverUrl: 'http://${server.address.address}:${server.port}',
        ),
        payload: {'invcNo': 10, 'cmcKey': 'secret'},
      );
      final seen = await captured.future.timeout(const Duration(seconds: 5));
      expect(seen['method'], 'POST');
      expect(seen['path'], '/trnsSales/saveSales');
      expect(seen['contentType'], 'application/json');
      expect((seen['body'] as Map)['invcNo'], 10);
      expect((seen['body'] as Map)['cmcKey'], 'secret');
      expect(result.success, isTrue);
      expect(result.rcptNo, 42);
    } finally {
      await server.close(force: true);
      HttpOverrides.global = previousOverrides;
    }
  });

  test('live VSDC success updates receipt metadata, queue, QR and persists', () async {
    final transport = _FakeTransport()
      ..enqueueSuccess(
        resultMsg: 'Accepted',
        resultDt: '20260115103000',
        rcptNo: 701,
        totRcptNo: 705,
        intrlData: 'INTERNAL-DATA',
        rcptSign: 'SIGNATURE-XYZ',
        vsdcRcptPbctDate: '20260115103100',
        sdcId: 'SDC-01',
        mrcNo: 'MRC-01',
      );
    final store = await _boot(transport: transport);
    try {
      expect(store.login('admin', '1234'), isNull);
      final initial = store.sales.firstWhere((sale) => !sale.sent);
      _goLive(store);
      await store.waitForVsdc();

      expect(transport.requests, hasLength(1));
      final request = transport.requests.single;
      expect(
        request.uri.toString(),
        'https://sdcsandbox.rra.gov.rw/trnsSales/saveSales',
      );
      expect(request.headers, isEmpty);
      expect(request.timeout, const Duration(seconds: 15));
      expect(request.body['tin'], '102345678');
      expect(request.body['bhfId'], '00');
      expect(request.body['cmcKey'], 'live-cmc-key');
      expect(request.body['dvcSrlNo'], 'POS-001');
      expect(request.body['invcNo'], initial.invcNo);
      expect(request.body['salesSttsCd'], '02');
      expect(request.body['taxRtB'], 18);
      expect(request.body['taxRtA'], 0);
      expect(request.body['regrId'], 'admin');
      expect(request.body['regrNm'], 'Admin');
      final receipt = request.body['receipt'] as Map<String, dynamic>;
      expect(receipt['rptNo'], initial.invcNo);
      expect(receipt['custTin'], initial.custTin);
      expect(receipt['prchrAcptcYn'], 'N');
      final itemList = request.body['itemList'] as List<dynamic>;
      expect(itemList, hasLength(initial.items.length));
      final firstItem = itemList.first as Map<String, dynamic>;
      expect(firstItem['itemCd'], initial.items.first.itemCd);
      expect(firstItem['pkg'], 1);
      expect(firstItem['taxTyCd'], initial.items.first.taxTyCd);

      final sale = store.saleByInvc(initial.invcNo)!;
      expect(sale.sent, isTrue);
      expect(sale.salesSttsCd, '02');
      expect(sale.sentDt, '20260115103000');
      expect(sale.rcptNo, 701);
      expect(sale.totRcptNo, 705);
      expect(sale.intrlData, 'INTERNAL-DATA');
      expect(sale.rcptSign, 'SIGNATURE-XYZ');
      expect(sale.vsdcRcptPbctDate, '20260115103100');
      expect(sale.sdcId, 'SDC-01');
      expect(sale.mrcNo, 'MRC-01');
      expect(sale.vsdcResultCd, '000');
      expect(sale.vsdcResultMsg, 'Accepted');
      expect(sale.vsdcResultDt, '20260115103000');
      expect(sale.hasVsdcReceipt, isTrue);
      final entry = store.queueEntryForSale(sale.invcNo)!;
      expect(entry.status, VsdcQueueStatus.synced);
      expect(entry.retryCount, 0);
      expect(entry.lastError, isEmpty);
      expect(store.settings.lastRcptNo, 705);
      expect(store.pendingVsdcCount, 0);
      expect(store.pendingQueueCount, 0);
      expect(store.failedVsdcCount, 0);
      expect(store.vsdcLastError, isNull);

      final doc = InvoiceDocument.fromSale(
        sale: sale,
        settings: store.settings,
        customer: store.customerForSale(sale),
      );
      expect(doc.qrPayload, contains('status=SUBMITTED'));
      expect(doc.qrPayload, contains('rcpt=701'));
      expect(doc.qrPayload, contains('totRcpt=705'));
      expect(doc.qrPayload, contains('intrl=INTERNAL-DATA'));
      expect(doc.qrPayload, contains('sign=SIGNATURE-XYZ'));
      expect(doc.qrPayload, contains('pbct=20260115103100'));
      expect(doc.qrPayload, contains('sdc=SDC-01'));
      expect(doc.qrPayload, contains('mrc=MRC-01'));
      expect(doc.qrPayload, contains('sent=20260115103000'));
      expect(doc.vsdcStatusDetail, contains('Receipt #701'));

      await store.flush();
      await store.close();

      final reopenedTransport = _FakeTransport();
      final reopened = await _boot(transport: reopenedTransport);
      try {
        expect(reopened.settings.demoMode, isFalse);
        expect(reopened.settings.cmcKey, 'live-cmc-key');
        final persisted = reopened.saleByInvc(initial.invcNo)!;
        expect(persisted.sent, isTrue);
        expect(persisted.rcptNo, 701);
        expect(persisted.totRcptNo, 705);
        expect(persisted.intrlData, 'INTERNAL-DATA');
        expect(persisted.rcptSign, 'SIGNATURE-XYZ');
        expect(persisted.vsdcRcptPbctDate, '20260115103100');
        expect(persisted.sdcId, 'SDC-01');
        expect(persisted.mrcNo, 'MRC-01');
        expect(persisted.vsdcResultCd, '000');
        expect(persisted.vsdcResultMsg, 'Accepted');
        expect(persisted.vsdcResultDt, '20260115103000');
        final persistedEntry = reopened.queueEntryForSale(initial.invcNo)!;
        expect(persistedEntry.status, VsdcQueueStatus.synced);
        expect(persistedEntry.retryCount, 0);
        expect(persistedEntry.lastError, isEmpty);
        expect(reopened.failedVsdcCount, 0);
        await reopened.waitForVsdc();
        expect(reopenedTransport.requests, isEmpty);
      } finally {
        await reopened.close();
      }
    } finally {
      await store.close();
    }
  });

  test('RRA rejection marks entry failed and manual retry succeeds', () async {
    final transport = _FakeTransport()
      ..enqueueRejection(
        code: '999',
        message: 'Invalid CMC key for device',
        resultDt: '20260115110000',
      );
    final store = await _boot(transport: transport);
    try {
      expect(store.login('admin', '1234'), isNull);
      final sale = store.sales.firstWhere((item) => !item.sent);
      _goLive(store);
      await store.waitForVsdc();

      expect(transport.requests, hasLength(1));
      expect(sale.sent, isFalse);
      expect(sale.rcptNo, 0);
      expect(sale.vsdcResultCd, '999');
      expect(sale.vsdcResultMsg, 'Invalid CMC key for device');
      expect(sale.vsdcResultDt, '20260115110000');
      final entry = store.queueEntryForSale(sale.invcNo)!;
      expect(entry.status, VsdcQueueStatus.failed);
      expect(entry.retryCount, 0);
      expect(entry.lastError, 'Invalid CMC key for device');
      expect(store.failedVsdcCount, 1);
      expect(store.pendingQueueCount, 0);
      expect(store.pendingVsdcCount, 1);
      expect(store.vsdcLastError, 'Invalid CMC key for device');
      final docBefore = InvoiceDocument.fromSale(
        sale: sale,
        settings: store.settings,
        customer: store.customerForSale(sale),
      );
      expect(
        docBefore.vsdcStatusDetail,
        contains('VSDC rejected: Invalid CMC key for device'),
      );

      final automatic = await store.syncPendingVsdc(
        includeFailed: false,
        force: false,
      );
      expect(automatic.attempted, 0);
      expect(transport.requests, hasLength(1));

      transport.enqueueSuccess(
        resultMsg: 'Accepted',
        resultDt: '20260115110500',
        rcptNo: 702,
        totRcptNo: 703,
        intrlData: 'RETRY-INTRL',
        rcptSign: 'RETRY-SIGN',
        vsdcRcptPbctDate: '20260115110600',
        sdcId: 'SDC-RETRY',
        mrcNo: 'MRC-RETRY',
      );
      final manual = await store.syncPendingVsdc(invcNo: sale.invcNo);
      expect(manual.attempted, 1);
      expect(manual.submitted, 1);
      expect(manual.failed, 0);
      expect(manual.pending, 0);
      expect(transport.requests, hasLength(2));
      expect(transport.requests.last.body['invcNo'], sale.invcNo);
      expect(sale.sent, isTrue);
      expect(sale.rcptNo, 702);
      expect(sale.totRcptNo, 703);
      expect(sale.intrlData, 'RETRY-INTRL');
      expect(sale.vsdcResultCd, '000');
      expect(sale.vsdcResultMsg, 'Accepted');
      expect(entry.status, VsdcQueueStatus.synced);
      expect(entry.retryCount, 0);
      expect(entry.lastError, isEmpty);
      expect(store.failedVsdcCount, 0);
      expect(store.pendingVsdcCount, 0);
      expect(store.pendingQueueCount, 0);
    } finally {
      await store.close();
    }
  });

  test('network failures stay pending, refresh modified payloads and retry with backoff', () async {
    var now = DateTime(2026, 1, 15, 12);
    final transport = _FakeTransport()
      ..enqueueFailure(
        'VSDC server is unreachable. Receipt queued for retry.',
      )
      ..enqueueFailure('VSDC server is unreachable again.')
      ..enqueueSuccess(
        resultMsg: 'Accepted',
        resultDt: '20260115120130',
        rcptNo: 810,
        totRcptNo: 811,
        intrlData: 'AUTO-RETRY',
        rcptSign: 'SIGN-AUTO',
        vsdcRcptPbctDate: '20260115120130',
        sdcId: 'SDC-AUTO',
        mrcNo: 'MRC-AUTO',
      );
    final store = await _boot(
      transport: transport,
      retryBase: const Duration(seconds: 30),
      clock: () => now,
    );
    try {
      expect(store.login('admin', '1234'), isNull);
      final sale = store.sales.firstWhere((item) => !item.sent);
      _goLive(store);
      await store.waitForVsdc();

      expect(transport.requests, hasLength(1));
      expect(sale.sent, isFalse);
      final entry = store.queueEntryForSale(sale.invcNo)!;
      expect(entry.status, VsdcQueueStatus.pending);
      expect(entry.retryCount, 1);
      expect(entry.updatedAt, '20260115120000');
      expect(entry.lastError, contains('unreachable'));
      expect(store.pendingQueueCount, 1);
      expect(store.failedVsdcCount, 0);
      expect(store.vsdcLastError, contains('unreachable'));

      final otherCustomer = store.customers.firstWhere(
        (customer) => customer.custTin != sale.custTin,
      );
      expect(
        store.modifySale(
          sale.invcNo,
          customer: otherCustomer,
          pmtTyCd: '02',
          remark: 'Retry with updated payload',
        ),
        isTrue,
      );
      await store.waitForVsdc();
      expect(transport.requests, hasLength(1));
      final payload = jsonDecode(entry.payloadJson) as Map<String, dynamic>;
      expect(payload['remark'], 'Retry with updated payload');
      expect(payload['pmtTyCd'], '02');
      expect(payload['custTin'], otherCustomer.custTin);
      expect(entry.status, VsdcQueueStatus.pending);
      expect(entry.retryCount, 1);

      final early = await store.syncPendingVsdc(
        includeFailed: false,
        force: false,
      );
      expect(early.attempted, 0);
      expect(transport.requests, hasLength(1));

      now = DateTime(2026, 1, 15, 12, 0, 30);
      final second = await store.syncPendingVsdc(
        includeFailed: false,
        force: false,
      );
      expect(second.attempted, 1);
      expect(second.submitted, 0);
      expect(second.failed, 1);
      expect(transport.requests, hasLength(2));
      expect(entry.status, VsdcQueueStatus.pending);
      expect(entry.retryCount, 2);
      expect(entry.updatedAt, '20260115120030');
      expect(entry.lastError, contains('unreachable again'));

      now = DateTime(2026, 1, 15, 12, 1, 29);
      final notYet = await store.syncPendingVsdc(
        includeFailed: false,
        force: false,
      );
      expect(notYet.attempted, 0);
      expect(transport.requests, hasLength(2));

      now = DateTime(2026, 1, 15, 12, 1, 30);
      final third = await store.syncPendingVsdc(
        includeFailed: false,
        force: false,
      );
      expect(third.attempted, 1);
      expect(third.submitted, 1);
      expect(third.failed, 0);
      expect(third.pending, 0);
      expect(transport.requests, hasLength(3));
      final retriedBody = transport.requests.last.body;
      expect(retriedBody['remark'], 'Retry with updated payload');
      expect(retriedBody['pmtTyCd'], '02');
      expect(retriedBody['custTin'], otherCustomer.custTin);
      expect(sale.sent, isTrue);
      expect(sale.rcptNo, 810);
      expect(sale.totRcptNo, 811);
      expect(entry.status, VsdcQueueStatus.synced);
      expect(entry.retryCount, 0);
      expect(entry.lastError, isEmpty);
      expect(store.settings.lastRcptNo, 811);
    } finally {
      await store.close();
    }
  });

  test('missing live credentials fail without network and refresh after settings changes', () async {
    final transport = _FakeTransport();
    final store = await _boot(transport: transport);
    try {
      expect(store.login('admin', '1234'), isNull);
      final sale = store.sales.firstWhere((item) => !item.sent);
      store.updateSettings(store.settings.copyWith(demoMode: false, cmcKey: ''));
      await store.waitForVsdc();

      expect(transport.requests, isEmpty);
      final entry = store.queueEntryForSale(sale.invcNo)!;
      expect(entry.status, VsdcQueueStatus.failed);
      expect(entry.lastError, 'CMC key is not configured.');
      expect(store.failedVsdcCount, 1);
      expect(store.pendingVsdcCount, 1);
      expect(sale.sent, isFalse);

      store.updateSettings(
        store.settings.copyWith(
          contactEmail: 'new-brand@example.rw',
          website: 'www.new.example.rw',
          bhfNm: 'Renamed Branch',
        ),
      );
      await store.waitForVsdc();
      expect(transport.requests, isEmpty);
      expect(entry.status, VsdcQueueStatus.failed);
      expect(store.failedVsdcCount, 1);

      transport.enqueueSuccess(
        resultMsg: 'Accepted',
        resultDt: '20260115131500',
        rcptNo: 950,
        totRcptNo: 951,
      );
      store.updateSettings(
        store.settings.copyWith(cmcKey: 'fixed-cmc-key'),
      );
      await store.waitForVsdc();

      expect(transport.requests, hasLength(1));
      expect(transport.requests.single.body['cmcKey'], 'fixed-cmc-key');
      expect(sale.sent, isTrue);
      expect(sale.rcptNo, 950);
      expect(entry.status, VsdcQueueStatus.synced);
      expect(entry.lastError, isEmpty);
      expect(store.failedVsdcCount, 0);
      expect(store.pendingVsdcCount, 0);
    } finally {
      await store.close();
    }
  });

  test('demo mode keeps submissions local and manual sync simulates receipts', () async {
    final transport = _FakeTransport();
    final store = await _boot(transport: transport);
    try {
      expect(store.login('admin', '1234'), isNull);
      final seeded = store.sales.firstWhere((sale) => !sale.sent);
      expect(store.settings.demoMode, isTrue);
      expect(
        store.queueEntryForSale(seeded.invcNo)!.status,
        VsdcQueueStatus.pending,
      );
      await store.waitForVsdc();
      final item = store.items.firstWhere((entry) => entry.stock >= 1);
      final created = store.createSale(
        customer: store.customers.first,
        drafts: [SaleDraft(item: item, qty: 1)],
        pmtTyCd: '01',
        remark: 'Demo queued locally',
      );
      await store.waitForVsdc();

      expect(transport.requests, isEmpty);
      expect(created.sent, isFalse);
      expect(seeded.sent, isFalse);
      expect(store.pendingVsdcCount, 2);
      expect(store.pendingQueueCount, 2);

      final before = store.settings.lastRcptNo;
      final summary = await store.syncPendingVsdc();
      expect(summary.attempted, 2);
      expect(summary.submitted, 2);
      expect(summary.failed, 0);
      expect(summary.pending, 0);
      expect(transport.requests, isEmpty);
      expect(seeded.sent, isTrue);
      expect(created.sent, isTrue);
      expect(seeded.rcptNo, greaterThan(before));
      expect(created.rcptNo, seeded.rcptNo + 1);
      expect(seeded.intrlData, startsWith('DEMO'));
      expect(created.rcptSign, contains('DEMO-SIGN-'));
      expect(seeded.rcptSign, contains('DEMO-SIGN-'));
      expect(store.settings.lastRcptNo, created.rcptNo);
      expect(
        store.queueEntryForSale(seeded.invcNo)!.status,
        VsdcQueueStatus.synced,
      );
      expect(
        store.queueEntryForSale(created.invcNo)!.status,
        VsdcQueueStatus.synced,
      );
      final doc = InvoiceDocument.fromSale(
        sale: created,
        settings: store.settings,
        customer: store.customerForSale(created),
      );
      expect(doc.qrPayload, contains('status=SUBMITTED'));
      expect(doc.qrPayload, contains('rcpt=${created.rcptNo}'));
      expect(doc.qrPayload, contains('intrl=${created.intrlData}'));
    } finally {
      await store.close();
    }
  });

  test('in-flight VSDC entries block delete and modify until the request finishes', () async {
    final transport = _HoldingTransport();
    final store = await _boot(transport: transport);
    try {
      expect(store.login('admin', '1234'), isNull);
      _goLive(store);
      await _waitUntil(() => transport.requests.isNotEmpty);

      expect(store.isVsdcSyncing, isTrue);
      final entry = store.vsdcQueue.firstWhere(
        (item) => item.status == VsdcQueueStatus.inFlight,
      );
      final sale = store.saleByInvc(entry.invcNo)!;
      final originalRemark = sale.remark;
      final otherCustomer = store.customers.firstWhere(
        (customer) => customer.custTin != sale.custTin,
      );
      expect(
        store.deleteSale(sale.invcNo),
        contains('being submitted'),
      );
      expect(
        store.modifySale(
          sale.invcNo,
          customer: otherCustomer,
          pmtTyCd: '02',
          remark: 'Blocked edit',
        ),
        isFalse,
      );
      expect(sale.remark, originalRemark);
      expect(sale.pmtTyCd, '01');
      expect(store.saleByInvc(sale.invcNo), isNotNull);
      final payload = jsonDecode(entry.payloadJson) as Map<String, dynamic>;
      expect(payload['remark'], originalRemark);

      transport.first.complete(
        _successResponse(
          resultMsg: 'Accepted',
          resultDt: '20260115140000',
          rcptNo: 1201,
          totRcptNo: 1201,
        ),
      );
      await store.waitForVsdc();
      expect(store.isVsdcSyncing, isFalse);
      expect(sale.sent, isTrue);
      expect(sale.rcptNo, 1201);
      expect(entry.status, VsdcQueueStatus.synced);
      expect(
        store.deleteSale(sale.invcNo),
        contains('Sent invoices cannot be deleted'),
      );
    } finally {
      if (!transport.first.isCompleted) {
        transport.first.complete(
          _successResponse(resultDt: '20260115140000', rcptNo: 1201),
        );
      }
      await store.waitForVsdc();
      await store.close();
    }
  });

  test('loading store reconciles sent, stale in-flight, missing and orphan queue entries', () async {
    final builder = await _boot();
    expect(builder.login('admin', '1234'), isNull);
    final sent = Sale.fromJson(
      builder.sales.firstWhere((sale) => sale.sent).toJson(),
    );
    final unsent = Sale.fromJson(
      builder.sales.firstWhere((sale) => !sale.sent).toJson(),
    );
    final item = builder.items.firstWhere((entry) => entry.stock >= 1);
    final missing = builder.createSale(
      customer: builder.customers.first,
      drafts: [SaleDraft(item: item, qty: 1)],
      remark: 'Missing queue entry',
    );
    final settings = DeviceSettings.fromJson(builder.settings.toJson());
    final users = builder.users
        .map((user) => AppUser.fromJson(user.toJson()))
        .toList();
    final customers = builder.customers
        .map((customer) => Customer.fromJson(customer.toJson()))
        .toList();
    final sales = [
      sent,
      unsent,
      Sale.fromJson(missing.toJson()),
    ];
    await builder.close();

    final prefs = await SharedPreferences.getInstance();
    final seedRepo = PrefsAppDataRepository(prefs);
    await seedRepo.init();
    await seedRepo.replaceAll(
      AppDataSnapshot(
        settings: settings,
        users: users,
        customers: customers,
        sales: sales,
        queue: [
          VsdcQueueEntry(
            id: sent.invcNo,
            invcNo: sent.invcNo,
            payloadJson: '{"old":true}',
            status: VsdcQueueStatus.pending,
            retryCount: 2,
            lastError: 'old failure',
            createdAt: '20260101000001',
            updatedAt: '20260101000001',
          ),
          VsdcQueueEntry(
            id: unsent.invcNo,
            invcNo: unsent.invcNo,
            payloadJson: '{"old":true}',
            status: VsdcQueueStatus.inFlight,
            retryCount: 3,
            lastError: 'stale in-flight',
            createdAt: '20260101000002',
            updatedAt: '20260101000002',
          ),
        ],
      ),
    );
    await seedRepo.saveVsdcQueueEntry(
      VsdcQueueEntry(
        id: 999,
        invcNo: 999,
        payloadJson: '{}',
        createdAt: '20260101000003',
        updatedAt: '20260101000003',
      ),
    );
    await seedRepo.flush();

    final transport = _FakeTransport();
    final reopened = await _boot(
      transport: transport,
      dataRepository: PrefsAppDataRepository(prefs),
    );
    try {
      expect(transport.requests, isEmpty);
      expect(
        reopened.vsdcQueue.map((entry) => entry.invcNo).toSet(),
        {sent.invcNo, unsent.invcNo, missing.invcNo},
      );
      final sentEntry = reopened.queueEntryForSale(sent.invcNo)!;
      expect(sentEntry.status, VsdcQueueStatus.synced);
      expect(sentEntry.retryCount, 0);
      expect(sentEntry.lastError, isEmpty);
      final unsentEntry = reopened.queueEntryForSale(unsent.invcNo)!;
      expect(unsentEntry.status, VsdcQueueStatus.pending);
      expect(unsentEntry.retryCount, 3);
      expect(unsentEntry.lastError, 'stale in-flight');
      final missingEntry = reopened.queueEntryForSale(missing.invcNo)!;
      expect(missingEntry.status, VsdcQueueStatus.pending);
      final missingPayload =
          jsonDecode(missingEntry.payloadJson) as Map<String, dynamic>;
      expect(missingPayload['invcNo'], missing.invcNo);
      expect(reopened.pendingQueueCount, 2);
      expect(reopened.failedVsdcCount, 0);
      await reopened.flush();
      await reopened.close();

      final verify = await _boot(
        transport: _FakeTransport(),
        dataRepository: PrefsAppDataRepository(prefs),
      );
      try {
        expect(
          verify.vsdcQueue.map((entry) => entry.invcNo).toSet(),
          {sent.invcNo, unsent.invcNo, missing.invcNo},
        );
        expect(
          verify.queueEntryForSale(sent.invcNo)!.status,
          VsdcQueueStatus.synced,
        );
        expect(
          verify.queueEntryForSale(unsent.invcNo)!.status,
          VsdcQueueStatus.pending,
        );
        expect(
          verify.queueEntryForSale(missing.invcNo)!.status,
          VsdcQueueStatus.pending,
        );
        expect(verify.queueEntryForSale(999), isNull);
      } finally {
        await verify.close();
      }
    } finally {
      await reopened.close();
    }
  });

  test('SQLite v1 database upgrades with settings, receipt metadata and queue schema', () async {
    final tempDir = await Directory.systemTemp.createTemp('iebm_vsdc_db_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final dbPath = p.join(tempDir.path, 'core.db');
    ffi.sqfliteFfiInit();
    final oldDb = await ffi.databaseFactoryFfi.openDatabase(
      dbPath,
      options: ffi.OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE device_settings (
              id INTEGER PRIMARY KEY CHECK (id = 1),
              tin TEXT NOT NULL,
              bhf_id TEXT NOT NULL DEFAULT '00',
              taxpr_nm TEXT NOT NULL DEFAULT '',
              bhf_nm TEXT NOT NULL DEFAULT '',
              device_serial TEXT NOT NULL DEFAULT '',
              server_url TEXT NOT NULL DEFAULT '',
              contact_adrs TEXT NOT NULL DEFAULT '',
              contact_tel TEXT NOT NULL DEFAULT '',
              contact_email TEXT NOT NULL DEFAULT '',
              website TEXT NOT NULL DEFAULT '',
              logo_base64 TEXT NOT NULL DEFAULT '',
              last_sale_invc_no INTEGER NOT NULL DEFAULT 0,
              last_pchs_invc_no INTEGER NOT NULL DEFAULT 0,
              last_rcpt_no INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE sales (
              invc_no INTEGER PRIMARY KEY,
              tin TEXT NOT NULL DEFAULT '',
              bhf_id TEXT NOT NULL DEFAULT '00',
              org_invc_no INTEGER NOT NULL DEFAULT 0,
              cust_tin TEXT NOT NULL DEFAULT '',
              cust_nm TEXT NOT NULL DEFAULT '',
              cust_bhf_id TEXT NOT NULL DEFAULT '00',
              sales_ty_cd TEXT NOT NULL DEFAULT 'N',
              rcpt_ty_cd TEXT NOT NULL DEFAULT 'S',
              pmt_ty_cd TEXT NOT NULL DEFAULT '01',
              sales_stts_cd TEXT NOT NULL DEFAULT '01',
              sales_dt TEXT NOT NULL DEFAULT '',
              cfm_dt TEXT NOT NULL DEFAULT '',
              reg_dt TEXT NOT NULL DEFAULT '',
              rfd_dt TEXT NOT NULL DEFAULT '',
              cncl_dt TEXT NOT NULL DEFAULT '',
              remark TEXT NOT NULL DEFAULT '',
              tot_item_cnt INTEGER NOT NULL DEFAULT 0,
              taxbl_amt_a REAL NOT NULL DEFAULT 0,
              taxbl_amt_b REAL NOT NULL DEFAULT 0,
              taxbl_amt_c REAL NOT NULL DEFAULT 0,
              taxbl_amt_d REAL NOT NULL DEFAULT 0,
              tax_amt_a REAL NOT NULL DEFAULT 0,
              tax_amt_b REAL NOT NULL DEFAULT 0,
              tax_amt_c REAL NOT NULL DEFAULT 0,
              tax_amt_d REAL NOT NULL DEFAULT 0,
              tot_taxbl_amt REAL NOT NULL DEFAULT 0,
              tot_tax_amt REAL NOT NULL DEFAULT 0,
              tot_amt REAL NOT NULL DEFAULT 0,
              sent INTEGER NOT NULL DEFAULT 0,
              sent_dt TEXT NOT NULL DEFAULT ''
            )
          ''');
          await db.insert('device_settings', {
            'id': 1,
            'tin': '123456789',
            'bhf_id': '00',
            'taxpr_nm': 'Legacy Taxpayer',
            'bhf_nm': 'Legacy Branch',
            'device_serial': 'POS-LEGACY',
            'server_url': 'https://sdcsandbox.rra.gov.rw',
            'last_sale_invc_no': 5,
            'last_pchs_invc_no': 0,
            'last_rcpt_no': 4,
          });
          await db.insert('sales', {
            'invc_no': 5,
            'tin': '123456789',
            'cust_tin': '999888777',
            'cust_nm': 'Legacy Buyer',
            'sales_dt': '20260102090000',
            'cfm_dt': '20260102090000',
            'reg_dt': '20260102090000',
            'tot_item_cnt': 1,
            'tot_taxbl_amt': 100,
            'tot_tax_amt': 18,
            'tot_amt': 118,
            'sent': 0,
          });
        },
      ),
    );
    await oldDb.close();

    var repo = SqliteAppDataRepository(databasePath: dbPath);
    var repoClosed = false;
    try {
      await repo.init();
      var loaded = await repo.load();
      expect(loaded, isNotNull);
      expect(loaded!.settings.tin, '123456789');
      expect(loaded.settings.cmcKey, isEmpty);
      expect(loaded.settings.demoMode, isTrue);
      expect(loaded.sales, hasLength(1));
      var migratedSale = loaded.sales.single;
      expect(migratedSale.invcNo, 5);
      expect(migratedSale.sent, isFalse);
      expect(migratedSale.rcptNo, 0);
      expect(migratedSale.totRcptNo, 0);
      expect(migratedSale.intrlData, isEmpty);
      expect(migratedSale.rcptSign, isEmpty);
      expect(migratedSale.vsdcRcptPbctDate, isEmpty);
      expect(migratedSale.sdcId, isEmpty);
      expect(migratedSale.mrcNo, isEmpty);
      expect(migratedSale.vsdcResultCd, isEmpty);
      expect(migratedSale.vsdcResultMsg, isEmpty);
      expect(migratedSale.vsdcResultDt, isEmpty);
      expect(loaded.queue, isEmpty);

      await repo.saveSettings(
        loaded.settings.copyWith(cmcKey: 'cmc-migrated', demoMode: false),
      );
      migratedSale = Sale.fromJson(migratedSale.toJson())
        ..sent = true
        ..sentDt = '20260103093000'
        ..rcptNo = 88
        ..totRcptNo = 90
        ..intrlData = 'INTRL-MIGRATED'
        ..rcptSign = 'SIGN-MIGRATED'
        ..vsdcRcptPbctDate = '20260103093000'
        ..sdcId = 'SDC-MIG'
        ..mrcNo = 'MRC-MIG'
        ..vsdcResultCd = '000'
        ..vsdcResultMsg = 'Accepted'
        ..vsdcResultDt = '20260103093000';
      await repo.saveSale(migratedSale);
      await repo.saveVsdcQueueEntry(
        VsdcQueueEntry(
          id: 5,
          invcNo: 5,
          payloadJson: jsonEncode({'invcNo': 5, 'cmcKey': 'cmc-migrated'}),
          status: VsdcQueueStatus.failed,
          retryCount: 2,
          lastError: 'Invalid CMC key',
          createdAt: '20260103092900',
          updatedAt: '20260103092930',
        ),
      );
      await repo.flush();
      await repo.close();
      repoClosed = true;

      repo = SqliteAppDataRepository(databasePath: dbPath);
      repoClosed = false;
      await repo.init();
      final second = await repo.load();
      expect(second, isNotNull);
      expect(second!.settings.cmcKey, 'cmc-migrated');
      expect(second.settings.demoMode, isFalse);
      final storedSale = second.sales.single;
      expect(storedSale.sent, isTrue);
      expect(storedSale.rcptNo, 88);
      expect(storedSale.totRcptNo, 90);
      expect(storedSale.intrlData, 'INTRL-MIGRATED');
      expect(storedSale.rcptSign, 'SIGN-MIGRATED');
      expect(storedSale.vsdcRcptPbctDate, '20260103093000');
      expect(storedSale.sdcId, 'SDC-MIG');
      expect(storedSale.mrcNo, 'MRC-MIG');
      expect(storedSale.vsdcResultCd, '000');
      expect(storedSale.vsdcResultMsg, 'Accepted');
      expect(storedSale.vsdcResultDt, '20260103093000');
      final storedEntry = second.queue.single;
      expect(storedEntry.id, 5);
      expect(storedEntry.status, VsdcQueueStatus.failed);
      expect(storedEntry.retryCount, 2);
      expect(storedEntry.lastError, 'Invalid CMC key');
      expect(
        jsonDecode(storedEntry.payloadJson)['cmcKey'],
        'cmc-migrated',
      );

      await repo.replaceAll(
        AppDataSnapshot(
          settings: second.settings,
          users: const [],
          customers: const [],
          sales: [Sale.fromJson(storedSale.toJson())],
          queue: [
            VsdcQueueEntry(
              id: 5,
              invcNo: 5,
              payloadJson: storedEntry.payloadJson,
              status: VsdcQueueStatus.synced,
              retryCount: 0,
              lastError: '',
              createdAt: storedEntry.createdAt,
              updatedAt: '20260103094000',
            ),
            VsdcQueueEntry(
              id: 77,
              invcNo: 77,
              payloadJson: '{}',
              createdAt: '20260103094000',
              updatedAt: '20260103094000',
            ),
          ],
        ),
      );
      final replaced = await repo.load();
      expect(replaced!.sales.single.invcNo, 5);
      expect(replaced.queue.single.invcNo, 5);
      expect(replaced.queue.single.status, VsdcQueueStatus.synced);

      await repo.deleteSale(5);
      final cleared = await repo.load();
      expect(cleared!.sales, isEmpty);
      expect(cleared.queue, isEmpty);
      expect(cleared.settings.cmcKey, 'cmc-migrated');
    } finally {
      if (!repoClosed) await repo.close();
    }
  });

  testWidgets('VSDC queue card shows rejection error and syncs pending receipts', (
    tester,
  ) async {
    final transport = _FakeTransport()
      ..enqueueRejection(
        code: '999',
        message: 'Invalid CMC key for device',
      );
    final store = await _boot(transport: transport);
    expect(store.login('admin', '1234'), isNull);
    _goLive(store);
    await store.waitForVsdc();
    expect(store.failedVsdcCount, 1);
    expect(store.isVsdcSyncing, isFalse);

    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: VsdcQueueCard(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('VSDC submission queue'), findsOneWidget);
    expect(find.text('Live VSDC'), findsOneWidget);
    expect(find.textContaining('Invalid CMC key for device'), findsOneWidget);
    expect(find.text('Sync Now'), findsOneWidget);

    transport.enqueueSuccess(
      resultMsg: 'Accepted',
      resultDt: '20260115120000',
      rcptNo: 901,
      totRcptNo: 902,
    );
    await tester.tap(find.text('Sync Now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(transport.requests, hasLength(2));
    expect(store.isVsdcSyncing, isFalse);
    expect(store.vsdcLastError, isNull);
    expect(store.failedVsdcCount, 0);
    expect(store.pendingVsdcCount, 0);
    expect(store.sales.firstWhere((sale) => sale.invcNo == 2).sent, isTrue);
    expect(find.text('All receipts are submitted to VSDC.'), findsOneWidget);
    expect(find.text('Submitted 1 receipt(s) to RRA VSDC.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('settings requires a CMC key for live VSDC and saves it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await _boot();
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: SettingsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final demoToggle = find.byKey(const Key('settings-demo-mode'));
    await tester.ensureVisible(demoToggle);
    await tester.tap(demoToggle);
    await tester.pump();
    await tester.ensureVisible(find.text('Save Settings'));
    await tester.tap(find.text('Save Settings'));
    await tester.pump();
    expect(
      find.text('CMC key is required for live VSDC submission.'),
      findsOneWidget,
    );
    expect(store.settings.demoMode, isTrue);

    final cmcField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == 'CMC key from RRA VSDC',
    );
    await tester.ensureVisible(cmcField);
    await tester.enterText(cmcField, 'live-cmc-key');
    await tester.pump();
    await tester.ensureVisible(find.text('Save Settings'));
    await tester.tap(find.text('Save Settings'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(store.settings.demoMode, isFalse);
    expect(store.settings.cmcKey, 'live-cmc-key');
    expect(store.failedVsdcCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });
}
