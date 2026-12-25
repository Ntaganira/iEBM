import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/core/utils/password_hasher.dart';

void main() {
  group('PasswordHasher', () {
    test('hashes with PBKDF2-HMAC-SHA256 in the documented format', () {
      final salt = List<int>.filled(PasswordHasher.saltLength, 1);
      final hash = PasswordHasher.hashPassword('password', salt: salt);
      final parts = hash.split(r'$');

      expect(PasswordHasher.isHashed(hash), isTrue);
      expect(parts, hasLength(4));
      expect(parts[0], 'pbkdf2_sha256');
      expect(parts[1], '10000');
      expect(parts[2], base64Encode(salt));
      expect(parts[3], 'kvGZfqd7cOTbchUKVR0nI9t4SU9bIDJmsmR+YwlPfr0=');
      expect(PasswordHasher.verifyPassword('password', hash), isTrue);
      expect(PasswordHasher.verifyPassword('Password', hash), isFalse);
      expect(PasswordHasher.verifyPassword('', hash), isFalse);
    });

    test('generates a unique 16-byte salt for every password hash', () {
      final first = PasswordHasher.hashPassword('same-password');
      final second = PasswordHasher.hashPassword('same-password');
      final firstParts = first.split(r'$');
      final secondParts = second.split(r'$');

      expect(first, isNot(second));
      expect(firstParts[2], isNot(secondParts[2]));
      expect(base64Decode(firstParts[2]), hasLength(16));
      expect(base64Decode(secondParts[2]), hasLength(16));
      expect(PasswordHasher.verifyPassword('same-password', first), isTrue);
      expect(PasswordHasher.verifyPassword('same-password', second), isTrue);
    });

    test('rejects tampered salts, hashes, and malformed stored values', () {
      final hash = PasswordHasher.hashPassword('secret');
      final parts = hash.split(r'$');

      final hashBytes = List<int>.from(base64Decode(parts[3]));
      hashBytes[hashBytes.length - 1] ^= 1;
      final tamperedHash =
          '${parts[0]}\$${parts[1]}\$${parts[2]}\$${base64Encode(hashBytes)}';

      final saltBytes = List<int>.from(base64Decode(parts[2]));
      saltBytes[0] ^= 1;
      final tamperedSalt =
          '${parts[0]}\$${parts[1]}\$${base64Encode(saltBytes)}\$${parts[3]}';

      expect(PasswordHasher.verifyPassword('secret', tamperedHash), isFalse);
      expect(PasswordHasher.verifyPassword('secret', tamperedSalt), isFalse);
      expect(PasswordHasher.verifyPassword('secret', 'not-a-hash'), isFalse);
      expect(
        PasswordHasher.verifyPassword(
          'secret',
          r'pbkdf2_sha256$10000$invalid$invalid',
        ),
        isFalse,
      );
      expect(
        PasswordHasher.verifyPassword(
          'secret',
          r'pbkdf2_sha256$0$AQEBAQEBAQEBAQEBAQEBAQ==$kvGZfqd7cOTbchUKVR0nI9t4SU9bIDJmsmR+YwlPfr0=',
        ),
        isFalse,
      );
    });

    test('recognizes and verifies legacy plaintext values', () {
      expect(PasswordHasher.isHashed('1234'), isFalse);
      expect(PasswordHasher.isHashed('not-a-hash'), isFalse);
      expect(PasswordHasher.verifyPassword('1234', '1234'), isTrue);
      expect(PasswordHasher.verifyPassword('wrong', '1234'), isFalse);
      expect(PasswordHasher.verifyPassword('', ''), isTrue);
    });
  });
}
