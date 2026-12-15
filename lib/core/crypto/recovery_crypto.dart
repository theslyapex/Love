import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

const int _recoveryFormatVersion = 1;
const int _recoveryMemoryKiB = 64 * 1024;
const int _recoveryIterations = 3;
const int _recoveryParallelism = 1;
const int _recoveryKeyLength = 32;
const int _recoverySaltLength = 16;

/// Versioned, authenticated encryption envelope for the recovery key bundle.
///
/// The account password and the account-specific 11-digit recovery code are
/// used only in memory to derive the backup-encryption key. Neither value is
/// serialized into this envelope.
class RecoveryEnvelope {
  const RecoveryEnvelope({
    required this.version,
    required this.kdf,
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
    required this.salt,
    required this.cipher,
    required this.nonce,
    required this.cipherText,
    required this.mac,
  });

  final int version;
  final String kdf;
  final int memoryKiB;
  final int iterations;
  final int parallelism;
  final String salt;
  final String cipher;
  final String nonce;
  final String cipherText;
  final String mac;

  Map<String, Object> toJson() => {
        'version': version,
        'kdf': kdf,
        'memory_kib': memoryKiB,
        'iterations': iterations,
        'parallelism': parallelism,
        'salt': salt,
        'cipher': cipher,
        'nonce': nonce,
        'ciphertext': cipherText,
        'mac': mac,
      };

  factory RecoveryEnvelope.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1 ||
        json['kdf'] != 'argon2id' ||
        json['memory_kib'] != _recoveryMemoryKiB ||
        json['iterations'] != _recoveryIterations ||
        json['parallelism'] != _recoveryParallelism ||
        json['cipher'] != 'xchacha20-poly1305') {
      throw const FormatException('Unsupported recovery envelope parameters.');
    }

    String readString(String key) {
      final value = json[key];
      if (value is! String || value.isEmpty) {
        throw FormatException('Invalid recovery envelope field: $key');
      }
      return value;
    }

    return RecoveryEnvelope(
      version: 1,
      kdf: 'argon2id',
      memoryKiB: _memoryKiB,
      iterations: _iterations,
      parallelism: _parallelism,
      salt: readString('salt'),
      cipher: 'xchacha20-poly1305',
      nonce: readString('nonce'),
      cipherText: readString('ciphertext'),
      mac: readString('mac'),
    );
  }
}

class RecoveryCrypto {
  RecoveryCrypto();

  static const int _recoveryFormatVersion = 1;
  static const int _memoryKiB = 64 * 1024;
  static const int _iterations = 3;
  static const int _parallelism = 1;
  static const int _recoveryKeyLength = 32;
  static const int _recoverySaltLength = 16;

  final Argon2id _kdf = Argon2id(
    memory: _memoryKiB,
    iterations: _iterations,
    parallelism: _parallelism,
    hashLength: _keyLength,
  );

  final Xchacha20 _cipher = Xchacha20.poly1305Aead();

  /// Encrypts a serialized key bundle for one Supabase account.
  ///
  /// [accountPassword] is the password used for the current authenticated
  /// account. It is not retained. If the account password changes, the
  /// recovery envelope must be re-encrypted while the current key bundle is
  /// still available.
  Future<RecoveryEnvelope> encryptKeyBundle({
    required String userId,
    required String accountPassword,
    required String recoveryCode,
    required List<int> keyBundle,
  }) async {
    _validateCredentials(
      userId: userId,
      accountPassword: accountPassword,
      recoveryCode: recoveryCode,
    );
    if (keyBundle.isEmpty) {
      throw ArgumentError.value(keyBundle, 'keyBundle', 'Must not be empty.');
    }

    final salt = _secureRandomBytes(_saltLength);
    final nonce = _cipher.newNonce();
    final key = await _deriveKey(
      accountPassword: accountPassword,
      recoveryCode: recoveryCode,
      salt: salt,
    );

    final box = await _cipher.encrypt(
      keyBundle,
      secretKey: key,
      nonce: nonce,
      aad: _associatedData(userId),
    );

    return RecoveryEnvelope(
      version: _formatVersion,
      kdf: 'argon2id',
      memoryKiB: _memoryKiB,
      iterations: _iterations,
      parallelism: _parallelism,
      salt: base64Encode(salt),
      cipher: 'xchacha20-poly1305',
      nonce: base64Encode(box.nonce),
      cipherText: base64Encode(box.cipherText),
      mac: base64Encode(box.mac.bytes),
    );
  }

  /// Decrypts a key bundle only after successful AEAD authentication.
  Future<List<int>> decryptKeyBundle({
    required String userId,
    required String accountPassword,
    required String recoveryCode,
    required RecoveryEnvelope envelope,
  }) async {
    _validateCredentials(
      userId: userId,
      accountPassword: accountPassword,
      recoveryCode: recoveryCode,
    );

    if (envelope.version != _formatVersion ||
        envelope.kdf != 'argon2id' ||
        envelope.cipher != 'xchacha20-poly1305' ||
        envelope.memoryKiB != _memoryKiB ||
        envelope.iterations != _iterations ||
        envelope.parallelism != _parallelism) {
      throw const FormatException('Unsupported recovery envelope.');
    }

    final salt = _decodeBase64(envelope.salt, 'salt');
    final nonce = _decodeBase64(envelope.nonce, 'nonce');
    final cipherText = _decodeBase64(envelope.cipherText, 'ciphertext');
    final macBytes = _decodeBase64(envelope.mac, 'mac');

    if (salt.length != _saltLength ||
        nonce.length != 24 ||
        macBytes.length != 16 ||
        cipherText.isEmpty) {
      throw const FormatException('Invalid recovery envelope lengths.');
    }

    final key = await _deriveKey(
      accountPassword: accountPassword,
      recoveryCode: recoveryCode,
      salt: salt,
    );

    return _cipher.decrypt(
      SecretBox(
        cipherText,
        nonce: nonce,
        mac: Mac(macBytes),
      ),
      secretKey: key,
      aad: _associatedData(userId),
    );
  }

  Future<SecretKey> _deriveKey({
    required String accountPassword,
    required String recoveryCode,
    required List<int> salt,
  }) {
    // Domain separation prevents this input from being confused with a
    // password used for another cryptographic purpose.
    final combinedSecret =
        'Love recovery v1\u0000$accountPassword\u0000$recoveryCode';
    return _kdf.deriveKeyFromPassword(
      password: combinedSecret,
      nonce: salt,
    );
  }

  List<int> _associatedData(String userId) =>
      utf8.encode('Love/recovery/v1/$userId');

  void _validateCredentials({
    required String userId,
    required String accountPassword,
    required String recoveryCode,
  }) {
    if (userId.trim().isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'Must not be empty.');
    }
    if (accountPassword.isEmpty) {
      throw ArgumentError.value(
        accountPassword,
        'accountPassword',
        'Must not be empty.',
      );
    }
    if (!RegExp(r'^\d{11}$').hasMatch(recoveryCode)) {
      throw ArgumentError.value(
        recoveryCode,
        'recoveryCode',
        'Must contain exactly 11 digits.',
      );
    }
  }

  List<int> _decodeBase64(String value, String field) {
    try {
      return base64Decode(value);
    } on FormatException {
      throw FormatException('Invalid base64 value in $field.');
    }
  }

  List<int> _secureRandomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }
}
