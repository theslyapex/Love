import 'dart:convert';
import 'dart:math';

import '../storage/local_key_store.dart';

class AccountKeyManager {
  AccountKeyManager({LocalKeyStore? store}) : _store = store ?? LocalKeyStore();

  final LocalKeyStore _store;

  String _slot(String userId) => 'account.$userId.bundle';

  Future<bool> hasKeyBundle(String userId) async =>
      await _store.readKeyMaterial(slot: _slot(userId)) != null;

  Future<List<int>> getOrCreateKeyBundle(String userId) async {
    final existing = await _store.readKeyMaterial(slot: _slot(userId));
    if (existing != null) {
      _validateBundle(existing);
      return existing;
    }

    final random = Random.secure();
    final masterKey = List<int>.generate(32, (_) => random.nextInt(256));
    final bundle = utf8.encode(jsonEncode({
      'version': 1,
      'master_key': base64Encode(masterKey),
    }));
    await _store.writeKeyMaterial(slot: _slot(userId), bytes: bundle);
    return bundle;
  }

  Future<void> restoreKeyBundle(String userId, List<int> bundle) async {
    _validateBundle(bundle);
    await _store.writeKeyMaterial(slot: _slot(userId), bytes: bundle);
  }

  void _validateBundle(List<int> bundle) {
    try {
      final decoded = jsonDecode(utf8.decode(bundle));
      if (decoded is! Map ||
          decoded['version'] != 1 ||
          decoded['master_key'] is! String) {
        throw const FormatException();
      }
      final key = base64Decode(decoded['master_key'] as String);
      if (key.length != 32) throw const FormatException();
    } catch (_) {
      throw const FormatException('بسته کلید محلی معتبر نیست.');
    }
  }
}
