import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'account_key_manager.dart';
import 'peer_identity_service.dart';

class EncryptedText {
  const EncryptedText({required this.ciphertext, required this.nonce});

  final String ciphertext;
  final String nonce;
}

/// The authenticated-encryption primitive used by the conversation layer.
class ConversationCipher {
  final Xchacha20 _cipher = Xchacha20.poly1305Aead();

  Future<EncryptedText> encryptWithKey({
    required SecretKey key,
    required String plaintext,
    required List<int> associatedData,
  }) async {
    if (plaintext.trim().isEmpty) {
      throw ArgumentError.value(plaintext, 'plaintext', 'Message cannot be empty.');
    }
    final clearBytes = utf8.encode(plaintext);
    if (clearBytes.length > 64 * 1024) {
      throw ArgumentError.value(plaintext, 'plaintext', 'Message is too large.');
    }
    final random = Random.secure();
    final nonce = List<int>.generate(24, (_) => random.nextInt(256));
    final box = await _cipher.encrypt(
      clearBytes,
      secretKey: key,
      nonce: nonce,
      aad: associatedData,
    );
    return EncryptedText(
      nonce: base64Encode(box.nonce),
      ciphertext: base64Encode([...box.cipherText, ...box.mac.bytes]),
    );
  }

  Future<String> decryptWithKey({
    required SecretKey key,
    required String ciphertext,
    required String nonce,
    required List<int> associatedData,
  }) async {
    final encrypted = base64Decode(ciphertext);
    final nonceBytes = base64Decode(nonce);
    if (nonceBytes.length != 24 || encrypted.length <= 16) {
      throw const FormatException('پیام رمزنگاری‌شده معتبر نیست.');
    }
    final cipherText = encrypted.sublist(0, encrypted.length - 16);
    final mac = encrypted.sublist(encrypted.length - 16);
    final clearBytes = await _cipher.decrypt(
      SecretBox(cipherText, nonce: nonceBytes, mac: Mac(mac)),
      secretKey: key,
      aad: associatedData,
    );
    return utf8.decode(clearBytes);
  }
}

class ConversationCrypto {
  ConversationCrypto({
    AccountKeyManager? keyManager,
    PeerIdentityService? identityService,
    ConversationCipher? cipher,
  })  : _keyManager = keyManager ?? AccountKeyManager(),
        _identityService = identityService ?? PeerIdentityService(),
        _messageCipher = cipher ?? ConversationCipher();

  final AccountKeyManager _keyManager;
  final PeerIdentityService _identityService;
  final ConversationCipher _messageCipher;
  final X25519 _x25519 = X25519();
  final Hkdf _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

  Future<EncryptedText> encryptText({
    required String conversationId,
    required String senderId,
    required String recipientId,
    required String plaintext,
  }) async {
    final key = await _conversationKey(
      conversationId: conversationId,
      localUserId: senderId,
      peerUserId: recipientId,
    );
    return _messageCipher.encryptWithKey(
      key: key,
      plaintext: plaintext,
      associatedData: _associatedData(
        conversationId: conversationId,
        senderId: senderId,
        recipientId: recipientId,
      ),
    );
  }

  Future<String> decryptText({
    required String conversationId,
    required String senderId,
    required String recipientId,
    required String ciphertext,
    required String nonce,
  }) async {
    final key = await _conversationKey(
      conversationId: conversationId,
      localUserId: recipientId,
      peerUserId: senderId,
    );
    return _messageCipher.decryptWithKey(
      key: key,
      ciphertext: ciphertext,
      nonce: nonce,
      associatedData: _associatedData(
        conversationId: conversationId,
        senderId: senderId,
        recipientId: recipientId,
      ),
    );
  }

  Future<SecretKey> _conversationKey({
    required String conversationId,
    required String localUserId,
    required String peerUserId,
  }) async {
    if (conversationId.isEmpty || localUserId.isEmpty ||
        peerUserId.isEmpty || localUserId == peerUserId) {
      throw ArgumentError('شناسه‌های گفتگو معتبر نیستند.');
    }

    await _identityService.publishOwnIdentity(localUserId);
    final local = await _keyManager.getIdentityKeys(localUserId);
    final peerPublic = await _identityService.fetchPeerPublicKey(peerUserId);
    final fingerprint = await _identityService.safetyNumber(
      myUserId: localUserId,
      myPublicKey: local.x25519PublicKey,
      peerUserId: peerUserId,
      peerPublicKey: peerPublic,
    );
    final trusted = await _identityService.isPeerTrusted(
      peerUserId: peerUserId,
      currentSafetyNumber: fingerprint,
    );
    if (!trusted) throw const PeerIdentityNotVerifiedException();

    final localPair = await _x25519.newKeyPairFromSeed(local.x25519PrivateKey);
    final sharedSecret = await _x25519.sharedSecretKey(
      keyPair: localPair,
      remotePublicKey: SimplePublicKey(
        peerPublic,
        type: KeyPairType.x25519,
      ),
    );

    final participants = [localUserId, peerUserId]..sort();
    final context = 'Love/conversation-key/v1/'
        '${participants[0]}/${participants[1]}/$conversationId';
    return _hkdf.deriveKey(
      secretKey: sharedSecret,
      nonce: utf8.encode('Love/HKDF-SHA256/v1'),
      info: utf8.encode(context),
    );
  }

  List<int> _associatedData({
    required String conversationId,
    required String senderId,
    required String recipientId,
  }) =>
      utf8.encode(
        'Love/message/v1/$conversationId/$senderId/$recipientId/text',
      );
}
