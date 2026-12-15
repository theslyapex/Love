import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../storage/local_key_store.dart';
import 'account_key_manager.dart';

class PeerIdentityNotFoundException implements Exception {
  const PeerIdentityNotFoundException();
}

class PeerIdentityNotVerifiedException implements Exception {
  const PeerIdentityNotVerifiedException();
}

class PeerIdentityService {
  PeerIdentityService({
    AccountKeyManager? keyManager,
    LocalKeyStore? localStore,
    SupabaseClient? client,
  })  : _keyManager = keyManager ?? AccountKeyManager(),
        _localStore = localStore ?? LocalKeyStore(),
        _client = client ?? Supabase.instance.client;

  final AccountKeyManager _keyManager;
  final LocalKeyStore _localStore;
  final SupabaseClient _client;
  final Sha256 _sha256 = Sha256();

  String _trustSlot(String peerUserId) => 'peer.$peerUserId.fingerprint';

  Future<List<int>> publishOwnIdentity(String userId) async {
    final keys = await _keyManager.getIdentityKeys(userId);
    final publicKey = base64Encode(keys.x25519PublicKey);
    await _client.from('pair_identity_keys').upsert({
      'user_id': userId,
      'x25519_public_key': publicKey,
      'key_version': 1,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    return keys.x25519PublicKey;
  }

  Future<List<int>> fetchPeerPublicKey(String peerUserId) async {
    final row = await _client
        .from('pair_identity_keys')
        .select('x25519_public_key')
        .eq('user_id', peerUserId)
        .maybeSingle();
    if (row == null) throw const PeerIdentityNotFoundException();
    final value = row['x25519_public_key'];
    if (value is! String) throw const FormatException('کلید عمومی مخاطب معتبر نیست.');
    final bytes = base64Decode(value);
    if (bytes.length != 32) throw const FormatException('طول کلید عمومی مخاطب معتبر نیست.');
    return bytes;
  }

  Future<String> safetyNumber({
    required String myUserId,
    required List<int> myPublicKey,
    required String peerUserId,
    required List<int> peerPublicKey,
  }) async {
    if (myUserId == peerUserId || myPublicKey.length != 32 || peerPublicKey.length != 32) {
      throw ArgumentError('اطلاعات هویت دو حساب معتبر نیست.');
    }
    final entries = <MapEntry<String, List<int>>>[
      MapEntry(myUserId, myPublicKey),
      MapEntry(peerUserId, peerPublicKey),
    ]..sort((a, b) => a.key.compareTo(b.key));

    final material = utf8.encode(
      'Love/safety-number/v1\n'
      '${entries[0].key}\n${base64Encode(entries[0].value)}\n'
      '${entries[1].key}\n${base64Encode(entries[1].value)}',
    );
    final digest = await _sha256.hash(material);
    final hex = digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
    return RegExp('.{1,4}').allMatches(hex).map((m) => m.group(0)!).join(' ');
  }

  Future<String> currentSafetyNumber({
    required String myUserId,
    required String peerUserId,
  }) async {
    final myPublicKey = await publishOwnIdentity(myUserId);
    final peerPublicKey = await fetchPeerPublicKey(peerUserId);
    return safetyNumber(
      myUserId: myUserId,
      myPublicKey: myPublicKey,
      peerUserId: peerUserId,
      peerPublicKey: peerPublicKey,
    );
  }

  Future<void> trustPeer({
    required String peerUserId,
    required String enteredSafetyNumber,
    required String currentSafetyNumber,
  }) async {
    final normalize = (String value) => value.replaceAll(RegExp(r'[^A-Fa-f0-9]'), '').toUpperCase();
    final entered = normalize(enteredSafetyNumber);
    final current = normalize(currentSafetyNumber);
    if (entered.length != 64 || current.length != 64 || entered != current) {
      throw const FormatException('کد امنیتی مخاطب مطابقت ندارد.');
    }
    await _localStore.writeKeyMaterial(
      slot: _trustSlot(peerUserId),
      bytes: utf8.encode(current),
    );
  }

  Future<bool> isPeerTrusted({
    required String peerUserId,
    required String currentSafetyNumber,
  }) async {
    final saved = await _localStore.readKeyMaterial(slot: _trustSlot(peerUserId));
    if (saved == null) return false;
    final normalize = (String value) => value.replaceAll(RegExp(r'[^A-Fa-f0-9]'), '').toUpperCase();
    return normalize(utf8.decode(saved)) == normalize(currentSafetyNumber);
  }
}
