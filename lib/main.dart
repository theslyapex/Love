import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/auth_gate.dart';

const _supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://jzupczhktrsyafwvqkfq.supabase.co',
);
const _supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_bkeVQV9N1SgnNQSDEIp8jA__gx0DNg4',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  var backendReady = false;
  if (_supabasePublishableKey.isNotEmpty) {
    try {
      await Supabase.initialize(
        url: _supabaseUrl,
        publishableKey: _supabasePublishableKey,
      );
      backendReady = true;
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Love startup',
          context: ErrorDescription('while initializing Supabase'),
        ),
      );
    }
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
      ),
      home: backendReady
          ? const AuthGate()
          : const ConfigurationPage(),
    );
  }
}

class ConfigurationPage extends StatelessWidget {
  const ConfigurationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.favorite_rounded,
                  size: 64,
                  color: Color(0xFFB85C78),
                ),
                const SizedBox(height: 24),
                Text(
                  'Love',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'برای راه‌اندازی، کلید عمومی Supabase باید هنگام ساخت برنامه تنظیم شود.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
