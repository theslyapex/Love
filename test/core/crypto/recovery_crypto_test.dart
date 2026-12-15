import 'package:flutter_test/flutter_test.dart';
import 'package:love/core/crypto/recovery_crypto.dart';

void main() {
  group('RecoveryCrypto input validation', () {
    final crypto = RecoveryCrypto();

    test('rejects a recovery code that is not exactly 11 digits', () {
      expectLater(
        crypto.encryptKeyBundle(
          userId: 'test-user',
          accountPassword: 'a-strong-password',
          recoveryCode: '12345',
          keyBundle: const [1, 2, 3],
        ),
        throwsArgumentError,
      );
    });

    test('rejects non-numeric recovery codes', () {
      expectLater(
        crypto.encryptKeyBundle(
          userId: 'test-user',
          accountPassword: 'a-strong-password',
          recoveryCode: '12345abc678',
          keyBundle: const [1, 2, 3],
        ),
        throwsArgumentError,
      );
    });

    test('rejects empty key bundles', () {
      expectLater(
        crypto.encryptKeyBundle(
          userId: 'test-user',
          accountPassword: 'a-strong-password',
          recoveryCode: '12345678901',
          keyBundle: const [],
        ),
        throwsArgumentError,
      );
    });
  });

  group('RecoveryEnvelope parsing', () {
    test('rejects unsupported format versions and KDF parameters', () {
      expect(
        () => RecoveryEnvelope.fromJson({
          'version': 3,
          'kdf': 'argon2id',
          'memory_kib': 65536,
          'iterations': 3,
          'parallelism': 1,
          'salt': 'c2FsdA==',
          'cipher': 'xchacha20-poly1305',
          'nonce': 'bm9uY2U=',
          'ciphertext': 'Y2lwaGVy',
          'mac': 'bWFj',
        }),
        throwsFormatException,
      );
    });
  });

    test('accepts supported legacy and current envelope versions', () {
      Map<String, Object> envelope(int version) => {
            'version': version,
            'kdf': 'argon2id',
            'memory_kib': 65536,
            'iterations': 3,
            'parallelism': 1,
            'salt': 'c2FsdA==',
            'cipher': 'xchacha20-poly1305',
            'nonce': 'bm9uY2U=',
            'ciphertext': 'Y2lwaGVy',
            'mac': 'bWFj',
          };

      expect(RecoveryEnvelope.fromJson(envelope(1)).version, 1);
      expect(RecoveryEnvelope.fromJson(envelope(2)).version, 2);
    });
}
