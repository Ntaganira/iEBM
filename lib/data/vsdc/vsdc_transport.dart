class VsdcHttpResponse {
  const VsdcHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

class VsdcTransportException implements Exception {
  const VsdcTransportException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class VsdcTransport {
  Future<VsdcHttpResponse> postJson(
    Uri uri,
    Map<String, dynamic> body, {
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 15),
  });
}
