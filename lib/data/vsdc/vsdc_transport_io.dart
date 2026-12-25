import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'vsdc_transport.dart';

VsdcTransport createVsdcTransport() => IoVsdcTransport();

class IoVsdcTransport implements VsdcTransport {
  @override
  Future<VsdcHttpResponse> postJson(
    Uri uri,
    Map<String, dynamic> body, {
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.postUrl(uri).timeout(timeout);
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      headers.forEach(request.headers.set);
      request.add(utf8.encode(jsonEncode(body)));
      final response = await request.close().timeout(timeout);
      final text = await response.cast<List<int>>().transform(utf8.decoder).join().timeout(timeout);
      return VsdcHttpResponse(statusCode: response.statusCode, body: text);
    } on TimeoutException {
      throw const VsdcTransportException(
        'VSDC server timed out. Receipt queued for retry.',
      );
    } on HandshakeException {
      throw const VsdcTransportException(
        'Secure connection to VSDC failed. Receipt queued for retry.',
      );
    } on SocketException {
      throw const VsdcTransportException(
        'VSDC server is unreachable. Receipt queued for retry.',
      );
    } on IOException catch (error) {
      throw VsdcTransportException(
        'VSDC connection failed: $error. Receipt queued for retry.',
      );
    } finally {
      client.close(force: true);
    }
  }
}
