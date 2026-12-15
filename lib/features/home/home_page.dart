import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../security/recovery_settings_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  Future<void> _signOut(BuildContext context) async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final email = Supabase.instance.client.auth.currentUser?.email ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Love'),
        actions: [
          IconButton(
            tooltip: 'خروج از حساب',
            onPressed: () => _signOut(context),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.favorite_rounded, size: 56, color: Color(0xFFB85C78)),
              const SizedBox(height: 20),
              const Text(
                'فضای خصوصی شما آماده توسعه است',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(email, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              const Text(
                'قابلیت‌های پیام‌رسان و رمزنگاری هنوز در حال پیاده‌سازی هستند.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const RecoverySettingsPage(),
                    ),
                  ),
                  icon: const Icon(Icons.shield_outlined),
                  label: const Text('امنیت و بازیابی حساب'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
