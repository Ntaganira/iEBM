import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'vsdc_transport.dart';

VsdcTransport createVsdcTransport() => WebVsdcTransport();

class WebVsdcTransport implements VsdcTransport {
  @override
  Future<VsdcHttpResponse> postJson(
    Uri uri,
    Map<String, dynamic> body, {
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 15),
  }) async {
    try {
      final requestHeaders = web.Headers();
      requestHeaders.set('Content-Type', 'application/json');
      requestHeaders.set('Accept', 'application/json');
      for (final entry in headers.entries) {
        requestHeaders.set(entry.key, entry.value);
      }
      final request = web.Request(
        uri.toString().toJS,
        web.RequestInit(
          method: 'POST',
          headers: requestHeaders,
          body: jsonEncode(body).toJS,
        ),
      );
      final response =
          await web.window.fetch(request).toDart.timeout(timeout);
      final text = (await response.text().toDart.timeout(timeout)).toDart;
      return VsdcHttpResponse(statusCode: response.status, body: text);
    } on TimeoutException {
      throw const VsdcTransportException(
        'VSDC server timed out. Receipt queued for retry.',
      );
    } catch (_) {
      throw const VsdcTransportException(
        'VSDC server is unreachable. Receipt queued for retry.',
      );
    }
  }
}
