import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/crypto/peer_identity_service.dart';
import '../chat/pair_message_repository.dart';

class SecurityVerificationPage extends StatefulWidget {
  const SecurityVerificationPage({super.key});

  @override
  State<SecurityVerificationPage> createState() => _SecurityVerificationPageState();
}

class _SecurityVerificationPageState extends State<SecurityVerificationPage> {
  final _repository = PairMessageRepository();
  final _identity = PeerIdentityService();
  final _enteredController = TextEditingController();

  ConversationSession? _session;
  String? _safetyNumber;
  String? _error;
  bool _loading = true;
  bool _trusted = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _enteredController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final session = await _repository.getSession();
      final userId = Supabase.instance.client.auth.currentUser!.id;
      final number = await _identity.currentSafetyNumber(
        myUserId: userId,
        peerUserId: session.peerUserId,
      );
      final trusted = await _identity.isPeerTrusted(
        peerUserId: session.peerUserId,
        currentSafetyNumber: number,
      );
      if (!mounted) return;
      setState(() {
        _session = session;
        _safetyNumber = number;
        _trusted = trusted;
        _loading = false;
      });
    } on PeerIdentityNotFoundException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'برای ساخت کد امنیتی، حساب مخاطب باید حداقل یک‌بار وارد برنامه شود و این صفحه را باز کند.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'دریافت اطلاعات امنیتی ممکن نشد. اتصال اینترنت و ورود حساب را بررسی کن.';
      });
    }
  }

  Future<void> _confirm() async {
    final session = _session;
    final number = _safetyNumber;
    if (session == null || number == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _identity.trustPeer(
        peerUserId: session.peerUserId,
        enteredSafetyNumber: _enteredController.text,
        currentSafetyNumber: number,
      );
      if (!mounted) return;
      setState(() {
        _trusted = true;
        _enteredController.clear();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('تأیید هویت مخاطب')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Icon(
                  _trusted ? Icons.verified_user_rounded : Icons.shield_outlined,
                  size: 56,
                  color: _trusted ? colors.primary : colors.secondary,
                ),
                const SizedBox(height: 18),
                Text(
                  _trusted ? 'هویت مخاطب تأیید شده است' : 'کد امنیتی دو حساب',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                const Text(
                  'این کد باید روی گوشی هر دو نفر دقیقاً یکسان باشد. آن را از طریق تماس تصویری یا حضوری با مخاطب مقایسه کن. صرفاً دیدن کد روی همین گوشی کافی نیست.',
                  textAlign: TextAlign.center,
                ),
                if (_safetyNumber != null) ...[
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: SelectableText(
                      _safetyNumber!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        height: 1.8,
                        fontFeatures: [],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => Clipboard.setData(ClipboardData(text: _safetyNumber!)),
                    icon: const Icon(Icons.copy),
                    label: const Text('کپی کد امنیتی'),
                  ),
                ],
                if (!_trusted && _safetyNumber != null) ...[
                  const SizedBox(height: 20),
                  TextField(
                    controller: _enteredController,
                    maxLength: 64,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'کد ۶۴ رقمی نمایش‌داده‌شده در گوشی مخاطب',
                      border: OutlineInputBorder(),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _saving ? null : _confirm,
                    child: _saving
                        ? const CircularProgressIndicator()
                        : const Text('تأیید و اعتماد به این هویت'),
                  ),
                ],
                if (_trusted) ...[
                  const SizedBox(height: 18),
                  const Text(
                    'کلید عمومی فعلی مخاطب در این گوشی ثبت و تأیید شده است. اگر کلید او تغییر کند، ارسال و دریافت پیام رمزنگاری‌شده تا تأیید دوباره متوقف می‌شود.',
                    textAlign: TextAlign.center,
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: colors.error)),
                ],
              ],
            ),
    );
  }
}
