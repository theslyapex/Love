import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/crypto/account_key_manager.dart';
import '../../core/crypto/peer_identity_service.dart';
import '../../core/crypto/recovery_vault_service.dart';
import '../security/recovery_settings_page.dart';
import '../security/security_verification_page.dart';
import 'pair_message_repository.dart';

class ConversationPage extends StatefulWidget {
  const ConversationPage({super.key});

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  final _repository = PairMessageRepository();
  final _identity = PeerIdentityService();
  final _keyManager = AccountKeyManager();
  final _vault = RecoveryVaultService();
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  ConversationSession? _session;
  Stream<List<DecryptedChatMessage>>? _messages;
  String? _error;
  bool _loading = true;
  bool _sending = false;
  bool _trusted = false;
  bool _needsRecovery = false;

  String get _myUserId => Supabase.instance.client.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      final session = await _repository.getSession();
      final hasLocalBundle = await _keyManager.hasKeyBundle(_myUserId);
      if (!hasLocalBundle) {
        if (!mounted) return;
        setState(() {
          _session = session;
          _loading = false;
          _needsRecovery = true;
          _error = 'کلیدهای این حساب روی این گوشی موجود نیستند. ابتدا بازیابی را انجام بده یا نسخه پشتیبان این حساب را فعال کن.';
        });
        return;
      }
      await _keyManager.getIdentityKeys(_myUserId);
      if (!await _vault.isBackupCurrent()) {
        if (!mounted) return;
        setState(() {
          _session = session;
          _loading = false;
          _needsRecovery = true;
          _error = 'نسخه پشتیبان هنوز شامل کلید هویت پیام‌رسان نیست. پیش از شروع گفت‌وگو، نسخه پشتیبان را به‌روزرسانی کن.';
        });
        return;
      }
      await _identity.publishOwnIdentity(_myUserId);
      String? safety;
      var trusted = false;
      try {
        safety = await _identity.currentSafetyNumber(
          myUserId: _myUserId,
          peerUserId: session.peerUserId,
        );
        trusted = await _identity.isPeerTrusted(
          peerUserId: session.peerUserId,
          currentSafetyNumber: safety,
        );
      } on PeerIdentityNotFoundException {
        // The other account has not published its public identity yet.
      }
      final stream = _repository.watchMessages(session: session);
      if (!mounted) return;
      setState(() {
        _session = session;
        _messages = stream;
        _trusted = trusted;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'راه‌اندازی گفت‌وگو ممکن نشد. وضعیت حساب و اتصال اینترنت را بررسی کن.';
      });
    }
  }

  Future<void> _send() async {
    final session = _session;
    final text = _messageController.text.trim();
    if (session == null || text.isEmpty || _sending) return;
    if (!_trusted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ابتدا باید کد امنیتی مخاطب را تأیید کنی.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await _repository.sendText(session: session, text: text);
      _messageController.clear();
    } on PeerIdentityNotVerifiedException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('کلید مخاطب تأیید نشده است.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('پیام ارسال نشد. دوباره تلاش کن.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openRecoverySettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const RecoverySettingsPage(),
      ),
    );
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      _needsRecovery = false;
    });
    await _initialize();
  }

  Future<void> _openVerification() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SecurityVerificationPage(),
      ),
    );
    final session = _session;
    if (session == null) return;
    try {
      final safety = await _identity.currentSafetyNumber(
        myUserId: _myUserId,
        peerUserId: session.peerUserId,
      );
      final trusted = await _identity.isPeerTrusted(
        peerUserId: session.peerUserId,
        currentSafetyNumber: safety,
      );
      if (!mounted) return;
      setState(() {
        _trusted = trusted;
        _messages = _repository.watchMessages(session: session);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _trusted = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_session?.peerDisplayName ?? 'گفت‌وگوی خصوصی'),
        actions: [
          IconButton(
            tooltip: 'تأیید امنیت',
            onPressed: _loading || _needsRecovery || _error != null ? null : _openVerification,
            icon: Icon(_trusted ? Icons.verified_user_outlined : Icons.shield_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.shield_outlined, size: 48),
                        const SizedBox(height: 16),
                        Text(_error!, textAlign: TextAlign.center),
                        if (_needsRecovery) ...[
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: _openRecoverySettings,
                            icon: const Icon(Icons.settings_backup_restore),
                            label: const Text('رفتن به امنیت و بازیابی'),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    if (!_trusted)
                      Material(
                        color: colors.tertiaryContainer,
                        child: InkWell(
                          onTap: _openVerification,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(
                              children: [
                                const Icon(Icons.shield_outlined),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text('برای فعال شدن پیام رمزنگاری‌شده، هویت دو حساب را تأیید کن.'),
                                ),
                                const Icon(Icons.chevron_left),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: StreamBuilder<List<DecryptedChatMessage>>(
                        stream: _messages,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return const Center(child: Text('دریافت پیام‌ها با خطا روبه‌رو شد.'));
                          }
                          if (!snapshot.hasData) {
                            return const Center(child: CircularProgressIndicator());
                          }
                          final messages = snapshot.data!;
                          if (messages.isEmpty) {
                            return const Center(
                              child: Text('هنوز پیامی ردوبدل نشده است.'),
                            );
                          }
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (_scrollController.hasClients) {
                              _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
                            }
                          });
                          return ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.all(16),
                            itemCount: messages.length,
                            itemBuilder: (context, index) {
                              final message = messages[index];
                              final mine = message.isMine(_myUserId);
                              return Align(
                                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  constraints: BoxConstraints(
                                    maxWidth: MediaQuery.sizeOf(context).width * .78,
                                  ),
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: mine ? colors.primaryContainer : colors.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(message.text),
                                      const SizedBox(height: 4),
                                      Text(
                                        TimeOfDay.fromDateTime(message.createdAt).format(context),
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _messageController,
                                minLines: 1,
                                maxLines: 5,
                                textInputAction: TextInputAction.newline,
                                decoration: const InputDecoration(
                                  hintText: 'پیام بنویس...',
                                  border: OutlineInputBorder(),
                                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              onPressed: _trusted && !_sending ? _send : null,
                              icon: _sending
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.send_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
