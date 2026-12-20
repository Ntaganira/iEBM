import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/services/hardware_scanner_detector.dart';

KeyDownEvent _charKey(String character) {
  final key = character == '\t'
      ? LogicalKeyboardKey.tab
      : character == '\n'
          ? LogicalKeyboardKey.enter
          : LogicalKeyboardKey(character.toUpperCase().codeUnitAt(0));
  return KeyDownEvent(
    physicalKey: PhysicalKeyboardKey(0),
    logicalKey: key,
    timeStamp: Duration.zero,
    character: character,
  );
}

void main() {
  test('detects a fast keyboard-wedge burst terminated by Enter', () {
    var now = DateTime(2026, 1, 1);
    final scans = <String>[];
    final detector = HardwareScannerDetector(
      onScan: scans.add,
      clock: () => now,
    );

    for (final char in 'RW1010101000001'.split('')) {
      final consumed = detector.handleKeyEvent(_charKey(char));
      expect(consumed, isFalse);
      now = now.add(const Duration(milliseconds: 12));
    }
    final accepted = detector.handleKeyEvent(_charKey('\n'));

    expect(accepted, isTrue);
    expect(scans, ['RW1010101000001']);
  });

  test('supports Tab as a scanner suffix and modifier key down events', () {
    var now = DateTime(2026, 1, 1);
    final scans = <String>[];
    final detector = HardwareScannerDetector(
      onScan: scans.add,
      clock: () => now,
    );

    detector.reset();
    expect(
      detector.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.shiftLeft,
          logicalKey: LogicalKeyboardKey.shiftLeft,
          timeStamp: Duration.zero,
        ),
      ),
      isFalse,
    );
    for (final char in 'ABC123'.split('')) {
      detector.handleKeyEvent(_charKey(char));
      now = now.add(const Duration(milliseconds: 15));
    }
    expect(detector.handleKeyEvent(_charKey('\t')), isTrue);
    expect(scans, ['ABC123']);
  });

  test('ignores normally typed text with human key gaps', () {
    var now = DateTime(2026, 1, 1);
    final scans = <String>[];
    final detector = HardwareScannerDetector(
      onScan: scans.add,
      clock: () => now,
    );

    for (final char in 'milk'.split('')) {
      detector.handleKeyEvent(_charKey(char));
      now = now.add(const Duration(milliseconds: 160));
    }
    expect(detector.handleKeyEvent(_charKey('\n')), isFalse);
    expect(scans, isEmpty);
  });

  test('rejects too-short buffers and resets stale partial input', () {
    var now = DateTime(2026, 1, 1);
    final scans = <String>[];
    final detector = HardwareScannerDetector(
      onScan: scans.add,
      clock: () => now,
    );

    for (final char in 'ABC'.split('')) {
      detector.handleKeyEvent(_charKey(char));
      now = now.add(const Duration(milliseconds: 10));
    }
    expect(detector.handleKeyEvent(_charKey('\n')), isFalse);
    expect(scans, isEmpty);

    for (final char in 'AB'.split('')) {
      detector.handleKeyEvent(_charKey(char));
      now = now.add(const Duration(milliseconds: 10));
    }
    now = now.add(const Duration(milliseconds: 200));
    for (final char in '123456'.split('')) {
      detector.handleKeyEvent(_charKey(char));
      now = now.add(const Duration(milliseconds: 10));
    }
    expect(detector.handleKeyEvent(_charKey('\n')), isTrue);
    expect(scans, ['123456']);
  });
}
