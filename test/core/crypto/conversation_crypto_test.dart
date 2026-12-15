import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:love/core/crypto/conversation_crypto.dart';

void main() {
  group('ConversationCipher', () {
    test('two X25519 peers derive the same key and exchange ciphertext', () async {
      final x25519 = X25519();
      final alicePair = await x25519.newKeyPair();
      final bobPair = await x25519.newKeyPair();
      final alicePrivate = await alicePair.extractPrivateKeyBytes();
      final alicePublic = await alicePair.extractPublicKey();
      final bobPrivate = await bobPair.extractPrivateKeyBytes();
      final bobPublic = await bobPair.extractPublicKey();

      final aliceRestored = await x25519.newKeyPairFromSeed(alicePrivate);
      final bobRestored = await x25519.newKeyPairFromSeed(bobPrivate);
      final aliceShared = await x25519.sharedSecretKey(
        keyPair: aliceRestored,
        remotePublicKey: bobPublic,
      );
      final bobShared = await x25519.sharedSecretKey(
        keyPair: bobRestored,
        remotePublicKey: alicePublic,
      );

      const context = 'Love/conversation-key/v1/alice/bob/conversation';
      final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
      final aliceKey = await hkdf.deriveKey(
        secretKey: aliceShared,
        nonce: utf8.encode('Love/HKDF-SHA256/v1'),
        info: utf8.encode(context),
      );
      final bobKey = await hkdf.deriveKey(
        secretKey: bobShared,
        nonce: utf8.encode('Love/HKDF-SHA256/v1'),
        info: utf8.encode(context),
      );
      expect(await aliceKey.extractBytes(), await bobKey.extractBytes());

      const aad = 'Love/message/v1/conversation/alice/bob/text';
      final cipher = ConversationCipher();
      final encrypted = await cipher.encryptWithKey(
        key: aliceKey,
        plaintext: 'سلام حدیث',
        associatedData: utf8.encode(aad),
      );
      final clearText = await cipher.decryptWithKey(
        key: bobKey,
        ciphertext: encrypted.ciphertext,
        nonce: encrypted.nonce,
        associatedData: utf8.encode(aad),
      );
      expect(clearText, 'سلام حدیث');
    });

    test('rejects altered associated data', () async {
      final cipher = ConversationCipher();
      final key = SecretKey(List<int>.filled(32, 7));
      final encrypted = await cipher.encryptWithKey(
        key: key,
        plaintext: 'secret',
        associatedData: utf8.encode('conversation-a'),
      );

      await expectLater(
        cipher.decryptWithKey(
          key: key,
          ciphertext: encrypted.ciphertext,
          nonce: encrypted.nonce,
          associatedData: utf8.encode('conversation-b'),
        ),
        throwsA(anything),
      );
    });

    test('rejects empty and oversized messages', () async {
      final cipher = ConversationCipher();
      final key = SecretKey(List<int>.filled(32, 9));
      await expectLater(
        cipher.encryptWithKey(
          key: key,
          plaintext: '   ',
          associatedData: const [],
        ),
        throwsArgumentError,
      );
      await expectLater(
        cipher.encryptWithKey(
          key: key,
          plaintext: List<String>.filled(64 * 1024 + 1, 'x').join(),
          associatedData: const [],
        ),
        throwsArgumentError,
      );
    });
  });
}
