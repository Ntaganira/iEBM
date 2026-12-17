import 'package:intl/intl.dart';

final NumberFormat _moneyFormat = NumberFormat('#,##0.00', 'en_US');
final NumberFormat _intFormat = NumberFormat('#,##0', 'en_US');

/// Formats an amount in Rwandan Francs: `RWF 8,583.69`.
String formatMoney(num value, {bool withCurrency = true}) {
  final text = _moneyFormat.format(value);
  return withCurrency ? 'RWF $text' : text;
}

String formatNumber(num value) => _intFormat.format(value);

String formatQty(num value) => value == value.roundToDouble()
    ? value.toStringAsFixed(4)
    : value.toString();

/// Current timestamp in the EBM wire format `yyyyMMddHHmmss`.
String nowStamp() => DateFormat('yyyyMMddHHmmss').format(DateTime.now());

/// Current date in the EBM wire format `yyyyMMdd`.
String todayStamp() => DateFormat('yyyyMMdd').format(DateTime.now());

String formatClock(DateTime dt) => DateFormat('dd/MM/yyyy HH:mm:ss').format(dt);

/// Parses EBM stamps (`yyyyMMdd` or `yyyyMMddHHmmss`) into [DateTime].
DateTime? parseStamp(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final digits = raw.trim();
  try {
    if (digits.length >= 14) {
      return DateFormat('yyyyMMddHHmmss').parseStrict(digits.substring(0, 14));
    }
    if (digits.length >= 8) {
      return DateFormat('yyyyMMdd').parseStrict(digits.substring(0, 8));
    }
  } catch (_) {
    return null;
  }
  return null;
}

String formatStamp(String? raw, {bool time = false}) {
  if (raw == null || raw.isEmpty) return '—';
  final parsed = parseStamp(raw);
  if (parsed == null) return raw;
  return DateFormat(time ? 'dd/MM/yyyy HH:mm' : 'dd/MM/yyyy').format(parsed);
}

String formatDate(DateTime? dt) =>
    dt == null ? 'Select date' : DateFormat('dd/MM/yyyy').format(dt);

String ebmDate(DateTime dt) => DateFormat('yyyyMMdd').format(dt);

/// Generates a CSV cell with proper quoting.
String csvCell(Object? value) {
  final text = (value ?? '').toString();
  if (text.contains(',') || text.contains('"') || text.contains('\n')) {
    return '"${text.replaceAll('"', '""')}"';
  }
  return text;
}

String toCsv(List<String> headers, Iterable<List<Object?>> rows) {
  final buffer = StringBuffer()..writeln(headers.map(csvCell).join(','));
  for (final row in rows) {
    buffer.writeln(row.map(csvCell).join(','));
  }
  return buffer.toString();
}
