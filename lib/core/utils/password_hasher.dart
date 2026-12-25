import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

abstract final class PasswordHasher {
  static const String algorithm = 'pbkdf2_sha256';
  static const int defaultIterations = 10000;
  static const int saltLength = 16;
  static const int keyLength = 32;

  static List<int> generateSalt() {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(saltLength, (_) => random.nextInt(256)),
    );
  }

  static String hashPassword(String plainPassword, {List<int>? salt}) {
    final saltBytes = salt ?? generateSalt();
    if (saltBytes.length != saltLength) {
      throw ArgumentError.value(
        saltBytes.length,
        'salt',
        'Salt must be $saltLength bytes.',
      );
    }
    final derived = _pbkdf2(
      utf8.encode(plainPassword),
      saltBytes,
      defaultIterations,
      keyLength,
    );
    return '$algorithm\$$defaultIterations\$${base64Encode(saltBytes)}\$${base64Encode(derived)}';
  }

  static bool isHashed(String storedValue) => _parse(storedValue) != null;

  static bool verifyPassword(String plainPassword, String storedValue) {
    final parsed = _parse(storedValue);
    if (parsed == null) {
      if (storedValue.startsWith('$algorithm\$')) return false;
      return _constantTimeEquals(
        utf8.encode(plainPassword),
        utf8.encode(storedValue),
      );
    }
    final derived = _pbkdf2(
      utf8.encode(plainPassword),
      parsed.salt,
      parsed.iterations,
      keyLength,
    );
    return _constantTimeEquals(derived, parsed.hash);
  }

  static ({int iterations, List<int> salt, List<int> hash})? _parse(
    String storedValue,
  ) {
    final parts = storedValue.split(r'$');
    if (parts.length != 4 || parts[0] != algorithm) return null;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 1) return null;
    try {
      final salt = base64Decode(parts[2]);
      final hash = base64Decode(parts[3]);
      if (salt.length != saltLength || hash.length != keyLength) return null;
      return (iterations: iterations, salt: salt, hash: hash);
    } catch (_) {
      return null;
    }
  }

  static List<int> _pbkdf2(
    List<int> password,
    List<int> salt,
    int iterations,
    int length,
  ) {
    final hmac = Hmac(sha256, password);
    final output = <int>[];
    var blockIndex = 1;
    while (output.length < length) {
      final indexBytes = <int>[
        (blockIndex >> 24) & 0xff,
        (blockIndex >> 16) & 0xff,
        (blockIndex >> 8) & 0xff,
        blockIndex & 0xff,
      ];
      var u = hmac.convert(<int>[...salt, ...indexBytes]).bytes;
      final block = List<int>.from(u);
      for (var iteration = 1; iteration < iterations; iteration++) {
        u = hmac.convert(u).bytes;
        for (var i = 0; i < block.length; i++) {
          block[i] ^= u[i];
        }
      }
      output.addAll(block);
      blockIndex++;
    }
    return output.sublist(0, length);
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    var difference = a.length ^ b.length;
    final length = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}
