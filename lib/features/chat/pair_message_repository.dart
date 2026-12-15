import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/crypto/conversation_crypto.dart';

class ConversationSession {
  const ConversationSession({
    required this.conversationId,
    required this.peerUserId,
    required this.peerDisplayName,
  });

  final String conversationId;
  final String peerUserId;
  final String peerDisplayName;
}

class DecryptedChatMessage {
  const DecryptedChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
  });

  final String id;
  final String senderId;
  final String text;
  final DateTime createdAt;

  bool isMine(String currentUserId) => senderId == currentUserId;
}

class PairMessageRepository {
  PairMessageRepository({
    SupabaseClient? client,
    ConversationCrypto? crypto,
  })  : _client = client ?? Supabase.instance.client,
        _crypto = crypto ?? ConversationCrypto();

  final SupabaseClient _client;
  final ConversationCrypto _crypto;

  Future<ConversationSession> getSession() async {
    final currentUser = _client.auth.currentUser;
    if (currentUser == null) throw StateError('ورود به حساب لازم است.');

    final peerResult = await _client.rpc('pair_peer_profile');
    if (peerResult is! List || peerResult.isEmpty) {
      throw StateError('حساب مخاطب پیدا نشد.');
    }
    final peer = Map<String, dynamic>.from(peerResult.first as Map);
    final conversation = await _client
        .from('pair_conversations')
        .select('id')
        .limit(1)
        .single();

    return ConversationSession(
      conversationId: conversation['id'] as String,
      peerUserId: peer['user_id'] as String,
      peerDisplayName: peer['display_name'] as String? ?? 'مخاطب',
    );
  }

  Stream<List<DecryptedChatMessage>> watchMessages({
    required ConversationSession session,
  }) {
    final currentUserId = _client.auth.currentUser!.id;
    return _client
        .from('pair_messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', session.conversationId)
        .order('created_at')
        .asyncMap((rows) async {
          final visibleRows = rows.where((row) => row['deleted_at'] == null).toList();
          final messages = await Future.wait(
            visibleRows.map((row) async {
              final senderId = row['sender_id'] as String;
              final recipientId = senderId == currentUserId
                  ? session.peerUserId
                  : currentUserId;
              try {
                if (row['message_type'] != 'text' || row['encryption_version'] != 1) {
                  throw const FormatException('Unsupported message format.');
                }
                final clearText = await _crypto.decryptText(
                  conversationId: session.conversationId,
                  senderId: senderId,
                  recipientId: recipientId,
                  ciphertext: row['ciphertext'] as String,
                  nonce: row['nonce'] as String,
                );
                return DecryptedChatMessage(
                  id: row['id'] as String,
                  senderId: senderId,
                  text: clearText,
                  createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
                );
              } catch (_) {
                return DecryptedChatMessage(
                  id: row['id'] as String,
                  senderId: senderId,
                  text: 'این پیام قابل رمزگشایی نیست.',
                  createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
                );
              }
            }),
          );
          return messages;
        });
  }

  Future<void> sendText({
    required ConversationSession session,
    required String text,
  }) async {
    final currentUser = _client.auth.currentUser;
    if (currentUser == null) throw StateError('ورود به حساب لازم است.');

    final encrypted = await _crypto.encryptText(
      conversationId: session.conversationId,
      senderId: currentUser.id,
      recipientId: session.peerUserId,
      plaintext: text,
    );

    await _client.from('pair_messages').insert({
      'conversation_id': session.conversationId,
      'sender_id': currentUser.id,
      'message_type': 'text',
      'ciphertext': encrypted.ciphertext,
      'nonce': encrypted.nonce,
      'encryption_version': 1,
    });
  }
}
