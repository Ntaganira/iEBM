import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'invoice_save_outcome.dart';

Future<InvoiceSaveOutcome> saveInvoicePdf(
  Uint8List bytes,
  String fileName,
) async {
  Directory? downloads;
  try {
    downloads = await getDownloadsDirectory();
  } catch (_) {
    downloads = null;
  }
  final Directory targetDir;
  if (downloads != null) {
    targetDir = Directory(p.join(downloads.path, 'iEBM', 'Invoices'));
  } else {
    final documents = await getApplicationDocumentsDirectory();
    targetDir = Directory(p.join(documents.path, 'iEBM', 'Invoices'));
  }
  await targetDir.create(recursive: true);
  final file = File(p.join(targetDir.path, fileName));
  await file.writeAsBytes(bytes, flush: true);
  return InvoiceSaveOutcome(fileName: fileName, path: file.path);
}

Future<bool> openSavedInvoice(String? path) async {
  if (path == null || path.isEmpty) return false;
  try {
    if (!await File(path).exists()) return false;
    final result = await OpenFilex.open(path);
    return result.type == ResultType.done;
  } catch (_) {
    return false;
  }
}
