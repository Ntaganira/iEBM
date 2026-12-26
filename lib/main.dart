import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MobileScannerPlatform.instance.setBarcodeLibraryScriptUrl(
    'zxing-wasm/index.js',
  );
  runApp(const IebmBootstrapApp());
}
