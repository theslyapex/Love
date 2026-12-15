import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Small Android-only wrapper around Android Keystore-backed secure storage.
///
/// Only cryptographic key material belongs here. Never store passwords,
/// recovery codes, plaintext messages, or Supabase service-role credentials.
class LocalKeyStore {
  LocalKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String _prefix = 'love.keys.v1.';
  final FlutterSecureStorage _storage;

  Future<void> writeKeyMaterial({
    required String slot,
    required List<int> bytes,
  }) async {
    _requireAndroid();
    _validateSlot(slot);
    if (bytes.isEmpty) {
      throw ArgumentError.value(bytes, 'bytes', 'Key material cannot be empty.');
    }

    await _storage.write(
      key: '$_prefix$slot',
      value: base64Encode(bytes),
    );
  }

  Future<List<int>?> readKeyMaterial({required String slot}) async {
    _requireAndroid();
    _validateSlot(slot);

    final encoded = await _storage.read(key: '$_prefix$slot');
    if (encoded == null) return null;

    try {
      final bytes = base64Decode(encoded);
      if (bytes.isEmpty) {
        throw const FormatException('Stored key material is empty.');
      }
      return bytes;
    } on FormatException {
      throw const FormatException('Stored key material is corrupted.');
    }
  }

  Future<void> deleteKeyMaterial({required String slot}) async {
    _requireAndroid();
    _validateSlot(slot);
    await _storage.delete(key: '$_prefix$slot');
  }

  void _requireAndroid() {
    if (!Platform.isAndroid) {
      throw UnsupportedError('Love currently supports Android only.');
    }
  }

  void _validateSlot(String slot) {
    if (!RegExp(r'^[a-z0-9._-]{1,64}$').hasMatch(slot)) {
      throw ArgumentError.value(slot, 'slot', 'Invalid key slot name.');
    }
  }
}
