import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'app.dart';
import 'data/app_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MobileScannerPlatform.instance.setBarcodeLibraryScriptUrl(
    'zxing-wasm/index.js',
  );
  final store = await AppStore.bootstrap();
  runApp(IebmApp(store: store));
}
