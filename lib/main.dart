import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabasePublishableKey =
    String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  var backendReady = false;
  if (_supabaseUrl.isNotEmpty && _supabasePublishableKey.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      anonKey: _supabasePublishableKey,
    );
    backendReady = true;
  }

  runApp(LoveApp(backendReady: backendReady));
}

class LoveApp extends StatelessWidget {
  const LoveApp({required this.backendReady, super.key});

  final bool backendReady;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFFB85C78);
    return MaterialApp(
      title: 'Love',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFFFFBFC),
        fontFamily: 'Roboto',
      ),
      home: PrivateWelcomePage(backendReady: backendReady),
    );
  }
}

class PrivateWelcomePage extends StatelessWidget {
  const PrivateWelcomePage({required this.backendReady, super.key});

  final bool backendReady;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.favorite_rounded,
                    size: 64,
                    color: Color(0xFFB85C78),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Love',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'یک فضای خصوصی، فقط برای دو نفر',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 32),
                  Icon(
                    backendReady ? Icons.cloud_done_outlined : Icons.cloud_off,
                    size: 28,
                    color: backendReady
                        ? Colors.green.shade700
                        : Colors.orange.shade800,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    backendReady
                        ? 'اتصال اولیه به سرویس آماده است.'
                        : 'برای اتصال، تنظیمات امن Supabase هنگام اجرا لازم است.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'این نسخه پایه توسعه است و هنوز برای استفاده واقعی یا تبادل پیام آماده نیست.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
