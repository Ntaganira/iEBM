import 'package:flutter/services.dart';

class HardwareScannerDetector {
  HardwareScannerDetector({
    required this.onScan,
    this.minLength = 5,
    this.maxLength = 128,
    this.maxInterKeyGap = const Duration(milliseconds: 90),
    this.maxAverageGap = const Duration(milliseconds: 55),
    this.maxScanDuration = const Duration(milliseconds: 1500),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final void Function(String code) onScan;
  final int minLength;
  final int maxLength;
  final Duration maxInterKeyGap;
  final Duration maxAverageGap;
  final Duration maxScanDuration;
  final DateTime Function() _clock;

  final StringBuffer _buffer = StringBuffer();
  DateTime? _startedAt;
  DateTime? _lastAt;
  int? _previousAtMicros;
  int _gapSumMicros = 0;
  int _gapCount = 0;
  int _charCount = 0;

  bool handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (_isModifier(event.logicalKey)) return false;

    final now = _clock();
    if (_isTerminator(event.logicalKey)) {
      final code = _buffer.toString().trim();
      final valid = _isValidTermination(now, code);
      reset();
      if (valid) {
        onScan(code);
        return true;
      }
      return false;
    }

    if (_isCancel(event.logicalKey)) {
      reset();
      return false;
    }

    final character = _printableCharacter(event);
    if (character == null) {
      reset();
      return false;
    }

    final nowMicros = now.microsecondsSinceEpoch;
    if (_startedAt != null && _lastAt != null) {
      final gap = nowMicros - (_previousAtMicros ?? _lastAt!.microsecondsSinceEpoch);
      final elapsed = nowMicros - _startedAt!.microsecondsSinceEpoch;
      if (gap < 0 ||
          gap > maxInterKeyGap.inMicroseconds ||
          elapsed > maxScanDuration.inMicroseconds) {
        reset();
      } else {
        _gapSumMicros += gap;
        _gapCount += 1;
        if (gap > maxInterKeyGap.inMicroseconds) reset();
      }
    }

    if (_startedAt == null) {
      _startedAt = now;
      _gapSumMicros = 0;
      _gapCount = 0;
      _charCount = 0;
    }
    final charMicros = now.microsecondsSinceEpoch;
    _previousAtMicros = charMicros;
    _lastAt = now;
    _buffer.write(character);
    _charCount += 1;
    if (_buffer.length > maxLength) reset();
    return false;
  }

  void reset() {
    _buffer.clear();
    _startedAt = null;
    _lastAt = null;
    _previousAtMicros = null;
    _gapSumMicros = 0;
    _gapCount = 0;
    _charCount = 0;
  }

  bool _isValidTermination(DateTime now, String code) {
    if (_startedAt == null || _lastAt == null) return false;
    if (code.runes.length < minLength) return false;
    if (code.runes.toSet().length < 2) return false;
    final lastGap = now.microsecondsSinceEpoch - _lastAt!.microsecondsSinceEpoch;
    if (lastGap < 0 || lastGap > maxInterKeyGap.inMicroseconds) return false;
    final elapsed = now.microsecondsSinceEpoch - _startedAt!.microsecondsSinceEpoch;
    if (elapsed < 0 || elapsed > maxScanDuration.inMicroseconds) return false;
    if (_gapCount > 0) {
      final averageGap = _gapSumMicros / _gapCount;
      if (averageGap > maxAverageGap.inMicroseconds) return false;
    } else if (_charCount > 1) {
      return false;
    }
    return true;
  }

  static bool _isModifier(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.shiftLeft ||
      key == LogicalKeyboardKey.shiftRight ||
      key == LogicalKeyboardKey.controlLeft ||
      key == LogicalKeyboardKey.controlRight ||
      key == LogicalKeyboardKey.altLeft ||
      key == LogicalKeyboardKey.altRight ||
      key == LogicalKeyboardKey.metaLeft ||
      key == LogicalKeyboardKey.metaRight ||
      key == LogicalKeyboardKey.capsLock ||
      key == LogicalKeyboardKey.numLock ||
      key == LogicalKeyboardKey.scrollLock ||
      key == LogicalKeyboardKey.fn ||
      key == LogicalKeyboardKey.fnLock;

  static bool _isTerminator(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter ||
      key == LogicalKeyboardKey.tab;

  static bool _isCancel(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.escape ||
      key == LogicalKeyboardKey.backspace ||
      key == LogicalKeyboardKey.delete;

  static String? _printableCharacter(KeyEvent event) {
    final character = event.character;
    if (character == null || character.isEmpty) return null;
    final runes = character.runes.toList();
    if (runes.length != 1) return null;
    final rune = runes.first;
    if (rune < 0x20 || rune == 0x7F) return null;
    return String.fromCharCode(rune);
  }
}
