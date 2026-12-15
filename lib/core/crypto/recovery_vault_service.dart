import 'package:supabase_flutter/supabase_flutter.dart';

import 'recovery_crypto.dart';

class RecoveryVaultException implements Exception {
  const RecoveryVaultException(this.message);

  final String message;

  @override
  String toString() => message;
}

class RecoveryVaultStatus {
  const RecoveryVaultStatus({
    required this.configured,
    this.version,
  });

  final bool configured;
  final int? version;

  bool get isCurrent => configured && version == 2;
}

/// Transfers only an authenticated, client-encrypted recovery envelope.
/// The recovery code and account password are never sent to this service.
class RecoveryVaultService {
  RecoveryVaultService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<RecoveryVaultStatus> status() async {
    final result = await _invoke({'action': 'status'});
    return RecoveryVaultStatus(
      configured: result['recoveryConfigured'] == true,
      version: result['recoveryVersion'] is num
          ? (result['recoveryVersion'] as num).toInt()
          : null,
    );
  }

  Future<bool> isConfigured() async => (await status()).configured;

  Future<bool> isBackupCurrent() async => (await status()).isCurrent;

  Future<void> save(RecoveryEnvelope envelope) async {
    await _invoke({
      'action': 'save',
      'envelope': envelope.toJson(),
    });
  }

  Future<RecoveryEnvelope?> fetch() async {
    final result = await _invoke({'action': 'fetch'});
    if (result['configured'] != true) return null;
    return RecoveryEnvelope.fromJson(result);
  }

  Future<Map<String, dynamic>> _invoke(Map<String, Object?> body) async {
    try {
      final response = await _client.functions.invoke(
        'pair-recovery',
        body: body,
      );
      if (response.status < 200 || response.status >= 300) {
        throw _mapError(response.data);
      }
      final data = response.data;
      if (data is! Map) {
        throw const RecoveryVaultException('پاسخ سرور معتبر نیست.');
      }
      return Map<String, dynamic>.from(data);
    } on FunctionException catch (error) {
      throw _mapError(error.details);
    } on RecoveryVaultException {
      rethrow;
    } catch (_) {
      throw const RecoveryVaultException(
        'ارتباط با سرویس بازیابی برقرار نشد. دوباره تلاش کن.',
      );
    }
  }

  RecoveryVaultException _mapError(Object? details) {
    final message = details is Map ? details['error']?.toString() : null;
    switch (message) {
      case 'recovery_temporarily_locked':
        return const RecoveryVaultException(
          'درخواست‌های بازیابی موقتاً محدود شده‌اند. ۱۵ دقیقه بعد دوباره تلاش کن.',
        );
      case 'forbidden':
        return const RecoveryVaultException('این حساب اجازه دسترسی به فضای خصوصی را ندارد.');
      case 'invalid_envelope':
        return const RecoveryVaultException('اطلاعات بازیابی معتبر نیست.');
      case 'unauthorized':
        return const RecoveryVaultException('نشست ورود منقضی شده است. دوباره وارد شو.');
      default:
        return const RecoveryVaultException('عملیات بازیابی انجام نشد. دوباره تلاش کن.');
    }
  }
}
