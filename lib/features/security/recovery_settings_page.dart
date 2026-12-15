import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/crypto/account_key_manager.dart';
import '../../core/crypto/recovery_crypto.dart';
import '../../core/crypto/recovery_vault_service.dart';

class RecoverySettingsPage extends StatefulWidget {
  const RecoverySettingsPage({super.key});

  @override
  State<RecoverySettingsPage> createState() => _RecoverySettingsPageState();
}

class _RecoverySettingsPageState extends State<RecoverySettingsPage> {
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  final _keyManager = AccountKeyManager();
  final _crypto = RecoveryCrypto();
  final _vault = RecoveryVaultService();

  bool _loading = true;
  bool _busy = false;
  bool _configured = false;
  bool _backupOutdated = false;
  bool _hasLocalBundle = false;
  String? _message;
  bool _messageIsError = false;

  String? get _userId => Supabase.instance.client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final userId = _userId;
    if (userId == null) return;
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final vaultStatus = await _vault.status();
      final configured = vaultStatus.configured;
      var hasLocal = await _keyManager.hasKeyBundle(userId);
      if (!configured && !hasLocal) {
        await _keyManager.getOrCreateKeyBundle(userId);
        hasLocal = true;
      }
      if (!mounted) return;
      setState(() {
        _configured = configured;
        _backupOutdated = configured && !vaultStatus.isCurrent;
        _hasLocalBundle = hasLocal;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = error.toString();
        _messageIsError = true;
      });
    }
  }

  Future<void> _verifyAccountPassword(String userId) async {
    final auth = Supabase.instance.client.auth;
    final email = auth.currentUser?.email;
    if (email == null) throw const RecoveryVaultException('ایمیل حساب در دسترس نیست.');
    final response = await auth.signInWithPassword(
      email: email,
      password: _passwordController.text,
    );
    if (response.user?.id != userId) {
      throw const RecoveryVaultException('تأیید رمز عبور حساب ناموفق بود.');
    }
  }

  Future<void> _saveRecovery() async {
    final userId = _userId;
    if (userId == null || !_validateInputs()) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _verifyAccountPassword(userId);
      final bundle = await _keyManager.getOrCreateKeyBundle(userId);
      final envelope = await _crypto.encryptKeyBundle(
        userId: userId,
        accountPassword: _passwordController.text,
        recoveryCode: _codeController.text,
        keyBundle: bundle,
      );
      await _vault.save(envelope);
      if (!mounted) return;
      setState(() {
        _configured = true;
        _backupOutdated = false;
        _hasLocalBundle = true;
        _message = 'نسخه رمزنگاری‌شده کلیدها با موفقیت ذخیره شد.';
        _messageIsError = false;
        _codeController.clear();
        _passwordController.clear();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.toString();
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreRecovery() async {
    final userId = _userId;
    if (userId == null || !_validateInputs()) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _verifyAccountPassword(userId);
      final envelope = await _vault.fetch();
      if (envelope == null) {
        throw const RecoveryVaultException('برای این حساب نسخه بازیابی ثبت نشده است.');
      }
      final bundle = await _crypto.decryptKeyBundle(
        userId: userId,
        accountPassword: _passwordController.text,
        recoveryCode: _codeController.text,
        envelope: envelope,
      );
      await _keyManager.restoreKeyBundle(userId, bundle);
      // Upgrade legacy v1 backups so the X25519 identity key is recoverable too.
      final upgradedBundle = await _keyManager.getOrCreateKeyBundle(userId);
      final upgradedEnvelope = await _crypto.encryptKeyBundle(
        userId: userId,
        accountPassword: _passwordController.text,
        recoveryCode: _codeController.text,
        keyBundle: upgradedBundle,
      );
      await _vault.save(upgradedEnvelope);
      if (!mounted) return;
      setState(() {
        _configured = true;
        _backupOutdated = false;
        _hasLocalBundle = true;
        _message = 'کلیدهای حساب با موفقیت روی این گوشی بازیابی شدند.';
        _messageIsError = false;
        _codeController.clear();
        _passwordController.clear();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'بازیابی انجام نشد. رمز عبور و کد ۱۱ رقمی را بررسی کن.';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _validateInputs() {
    if (_passwordController.text.isEmpty) {
      setState(() {
        _message = 'رمز عبور حساب را وارد کن.';
        _messageIsError = true;
      });
      return false;
    }
    if (!RegExp(r'^\d{11}$').hasMatch(_codeController.text)) {
      setState(() {
        _message = 'کد بازیابی باید دقیقاً ۱۱ رقم باشد.';
        _messageIsError = true;
      });
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final canRestore = _configured && !_hasLocalBundle;
    return Scaffold(
      appBar: AppBar(title: const Text('امنیت و بازیابی حساب')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Icon(Icons.shield_outlined, size: 52, color: Color(0xFFB85C78)),
                const SizedBox(height: 16),
                Text(
                  canRestore ? 'بازیابی کلیدهای حساب' : 'کد بازیابی شخصی',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 10),
                Text(
                  canRestore
                      ? 'برای بازگرداندن دسترسی رمزنگاری‌شده، رمز عبور حساب و کد بازیابی مخصوص همین حساب را وارد کن.'
                      : 'یک کد ۱۱ رقمی جداگانه برای این حساب انتخاب کن. این کد همراه رمز عبور حساب، نسخه پشتیبان رمزنگاری‌شده کلیدها را می‌سازد.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              _configured ? Icons.cloud_done_outlined : Icons.cloud_upload_outlined,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _configured
                                    ? (_backupOutdated
                                        ? 'نسخه پشتیبان نیاز به به‌روزرسانی دارد'
                                        : 'نسخه پشتیبان رمزنگاری‌شده ثبت شده')
                                    : 'هنوز نسخه پشتیبان ثبت نشده',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _hasLocalBundle
                              ? 'کلید محلی این حساب در فضای امن اندروید موجود است.'
                              : 'کلید محلی روی این گوشی موجود نیست.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (_backupOutdated) ...[
                          const SizedBox(height: 8),
                          const Text(
                            'نسخه قبلی پشتیبان کلید هویت رمزنگاری پیام‌ها را ندارد. آن را با رمز عبور و کد بازیابی به‌روزرسانی کن تا بازیابی گوشی جدید کامل باشد.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: const InputDecoration(
                    labelText: 'رمز عبور حساب',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 11,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(11),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'کد بازیابی ۱۱ رقمی',
                    prefixIcon: Icon(Icons.password_outlined),
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 10),
                if (_message != null) ...[
                  Text(
                    _message!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _messageIsError ? colors.error : colors.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton.icon(
                  onPressed: _busy || canRestore ? null : _saveRecovery,
                  icon: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.security_update_good_outlined),
                  label: Text(_configured ? 'به‌روزرسانی نسخه پشتیبان' : 'ثبت کد و فعال‌سازی بازیابی'),
                ),
                if (canRestore) ...[
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _restoreRecovery,
                    icon: const Icon(Icons.settings_backup_restore),
                    label: const Text('بازیابی کلیدها روی این گوشی'),
                  ),
                ],
                const SizedBox(height: 18),
                const Text(
                  'کد بازیابی در سرور ذخیره نمی‌شود و به سرور ارسال نخواهد شد. آن را خارج از گوشی و در جای امن نگه دار. اگر هم رمز عبور و هم کد بازیابی را از دست بدهی، نسخه پشتیبان قابل رمزگشایی نخواهد بود.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
    );
  }
}
