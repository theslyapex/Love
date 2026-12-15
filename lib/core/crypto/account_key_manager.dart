import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../storage/local_key_store.dart';

class AccountIdentityKeys {
  const AccountIdentityKeys({
    required this.x25519PrivateKey,
    required this.x25519PublicKey,
  });

  final List<int> x25519PrivateKey;
  final List<int> x25519PublicKey;
}

/// Owns the account's long-lived identity key and master key bundle.
class AccountKeyManager {
  AccountKeyManager({LocalKeyStore? store}) : _store = store ?? LocalKeyStore();

  final LocalKeyStore _store;
  final X25519 _x25519 = X25519();

  String _slot(String userId) => 'account.$userId.bundle';

  Future<bool> hasKeyBundle(String userId) async =>
      await _store.readKeyMaterial(slot: _slot(userId)) != null;

  Future<List<int>> getOrCreateKeyBundle(String userId) async {
    if (userId.trim().isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'Must not be empty.');
    }

    final existing = await _store.readKeyMaterial(slot: _slot(userId));
    if (existing != null) {
      final decoded = _decodeBundle(existing);
      if (decoded['version'] == 2) {
        await _validateV2Bundle(decoded);
        return existing;
      }
      final upgraded = await _upgradeV1Bundle(decoded);
      await _store.writeKeyMaterial(slot: _slot(userId), bytes: upgraded);
      return upgraded;
    }

    final random = Random.secure();
    final masterKey = List<int>.generate(32, (_) => random.nextInt(256));
    final identityPair = await _x25519.newKeyPair();
    final identityPrivate = await identityPair.extractPrivateKeyBytes();
    final identityPublic = await identityPair.extractPublicKey();

    final bundle = _encodeBundle({
      'version': 2,
      'master_key': base64Encode(masterKey),
      'x25519_private': base64Encode(identityPrivate),
      'x25519_public': base64Encode(identityPublic.bytes),
    });
    await _store.writeKeyMaterial(slot: _slot(userId), bytes: bundle);
    return bundle;
  }

  Future<AccountIdentityKeys> getIdentityKeys(String userId) async {
    final bundle = await getOrCreateKeyBundle(userId);
    final decoded = _decodeBundle(bundle);
    return AccountIdentityKeys(
      x25519PrivateKey: base64Decode(decoded['x25519_private'] as String),
      x25519PublicKey: base64Decode(decoded['x25519_public'] as String),
    );
  }

  Future<void> restoreKeyBundle(String userId, List<int> bundle) async {
    final decoded = _decodeBundle(bundle);
    final normalized = decoded['version'] == 1
        ? await _upgradeV1Bundle(decoded)
        : bundle;
    final validated = _decodeBundle(normalized);
    await _validateV2Bundle(validated);
    await _store.writeKeyMaterial(slot: _slot(userId), bytes: normalized);
  }

  Future<List<int>> _upgradeV1Bundle(Map<String, dynamic> oldBundle) async {
    final master = base64Decode(oldBundle['master_key'] as String);
    if (master.length != 32) {
      throw const FormatException('کلید اصلی حساب معتبر نیست.');
    }
    final pair = await _x25519.newKeyPair();
    final privateKey = await pair.extractPrivateKeyBytes();
    final publicKey = await pair.extractPublicKey();
    return _encodeBundle({
      'version': 2,
      'master_key': base64Encode(master),
      'x25519_private': base64Encode(privateKey),
      'x25519_public': base64Encode(publicKey.bytes),
    });
  }

  Future<void> _validateV2Bundle(Map<String, dynamic> bundle) async {
    if (bundle['version'] != 2) {
      throw const FormatException('نسخه بسته کلید پشتیبانی نمی‌شود.');
    }
    final master = _read32(bundle, 'master_key');
    final privateKey = _read32(bundle, 'x25519_private');
    final publicKey = _read32(bundle, 'x25519_public');
    final pair = await _x25519.newKeyPairFromSeed(privateKey);
    final derivedPublic = await pair.extractPublicKey();
    if (!_constantTimeEquals(publicKey, derivedPublic.bytes) || master.isEmpty) {
      throw const FormatException('بسته کلید حساب دستکاری شده یا خراب است.');
    }
  }

  List<int> _read32(Map<String, dynamic> bundle, String key) {
    final value = bundle[key];
    if (value is! String) throw FormatException('فیلد $key موجود نیست.');
    final bytes = base64Decode(value);
    if (bytes.length != 32) throw FormatException('طول $key معتبر نیست.');
    return bytes;
  }

  Map<String, dynamic> _decodeBundle(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic> ||
          (decoded['version'] != 1 && decoded['version'] != 2) ||
          decoded['master_key'] is! String) {
        throw const FormatException();
      }
      return decoded;
    } catch (_) {
      throw const FormatException('بسته کلید محلی معتبر نیست.');
    }
  }

  List<int> _encodeBundle(Map<String, Object> values) =>
      utf8.encode(jsonEncode(values));

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}
