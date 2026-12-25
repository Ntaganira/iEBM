import 'vsdc_transport.dart';
import 'vsdc_transport_web.dart'
    if (dart.library.io) 'vsdc_transport_io.dart' as platform;

VsdcTransport createVsdcTransport() => platform.createVsdcTransport();
