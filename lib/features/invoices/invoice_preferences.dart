import 'package:shared_preferences/shared_preferences.dart';

import 'invoice_paper_format.dart';

class InvoicePreferences {
  const InvoicePreferences(this._prefs);

  final SharedPreferences _prefs;

  static const _formatKey = 'iebm.invoice.format';
  static const _printerUrlKey = 'iebm.invoice.printer.url';
  static const _printerNameKey = 'iebm.invoice.printer.name';

  static Future<InvoicePreferences> load() async =>
      InvoicePreferences(await SharedPreferences.getInstance());

  InvoicePaperFormat get format {
    final stored = _prefs.getString(_formatKey);
    for (final format in InvoicePaperFormat.values) {
      if (format.name == stored) return format;
    }
    return InvoicePaperFormat.a4;
  }

  Future<void> setFormat(InvoicePaperFormat format) async {
    await _prefs.setString(_formatKey, format.name);
  }

  String get printerUrl => _prefs.getString(_printerUrlKey) ?? '';
  String get printerName => _prefs.getString(_printerNameKey) ?? '';

  Future<void> setPreferredPrinter({String? url, String? name}) async {
    if (url == null || url.trim().isEmpty) {
      await _prefs.remove(_printerUrlKey);
      await _prefs.remove(_printerNameKey);
      return;
    }
    await _prefs.setString(_printerUrlKey, url);
    await _prefs.setString(_printerNameKey, name ?? url);
  }
}
