import 'dart:typed_data';

export 'invoice_save_outcome.dart';

import 'invoice_save_io.dart'
    if (dart.library.js_interop) 'invoice_save_web.dart' as impl;
import 'invoice_save_outcome.dart';

Future<InvoiceSaveOutcome> saveInvoicePdf(
  Uint8List bytes,
  String fileName,
) =>
    impl.saveInvoicePdf(bytes, fileName);

Future<bool> openSavedInvoice(String? path) => impl.openSavedInvoice(path);
