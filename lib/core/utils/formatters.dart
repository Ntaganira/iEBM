import 'package:intl/intl.dart';

final Map<int, NumberFormat> _moneyFormats = {};

NumberFormat _moneyFormatFor(int digits) => _moneyFormats.putIfAbsent(
      digits,
      () => NumberFormat(
        digits <= 0 ? '#,##0' : '#,##0.${'0' * digits}',
        'en_US',
      ),
    );
final NumberFormat _intFormat = NumberFormat('#,##0', 'en_US');

/// Formats an amount in the selected currency. Defaults to Rwandan Francs.
String formatMoney(
  num value, {
  bool withCurrency = true,
  String currencySymbol = 'RWF',
  int decimalDigits = 2,
}) {
  final digits = decimalDigits.clamp(0, 6);
  final text = _moneyFormatFor(digits).format(value);
  return withCurrency && currencySymbol.trim().isNotEmpty
      ? '${currencySymbol.trim()} $text'
      : text;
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
  if (raw == null) return null;
  final digits = raw.trim();
  if (digits.length < 8) return null;
  final year = int.tryParse(digits.substring(0, 4));
  final month = int.tryParse(digits.substring(4, 6));
  final day = int.tryParse(digits.substring(6, 8));
  if (year == null || month == null || day == null) return null;
  final hasTime = digits.length >= 14;
  final hour = hasTime ? int.tryParse(digits.substring(8, 10)) : 0;
  final minute = hasTime ? int.tryParse(digits.substring(10, 12)) : 0;
  final second = hasTime ? int.tryParse(digits.substring(12, 14)) : 0;
  if (hour == null || minute == null || second == null) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  if (second < 0 || second > 59) return null;
  final parsed = DateTime(year, month, day, hour, minute, second);
  if (parsed.year != year ||
      parsed.month != month ||
      parsed.day != day ||
      parsed.hour != hour ||
      parsed.minute != minute ||
      parsed.second != second) {
    return null;
  }
  return parsed;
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