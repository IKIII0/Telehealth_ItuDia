import 'dart:async';

import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/data/repositories/auth_repository.dart';
import 'package:Telehealth/mascot/ai_mascot.dart';
import 'package:Telehealth/mascot/mascot_controller.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Splash Screen - Halaman pembuka aplikasi.
///
/// Menyapa dengan maskot lalu melanjutkan ke halaman awal sesuai sesi.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final _mascot = MascotController()..greet();
  late final Timer _navigationTimer;

  @override
  void initState() {
    super.initState();
    _navigationTimer = Timer(const Duration(seconds: 3), _continueToApp);
  }

  void _continueToApp() {
    final user = AuthRepository.instance.currentUser;
    if (user == null) {
      context.goNamed(AppRoutes.loginName);
    } else {
      context.go(AppRoutes.homePathFor(user.role));
    }
  }

  @override
  void dispose() {
    _navigationTimer.cancel();
    _mascot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AIMascot(controller: _mascot, size: 164),
                const SizedBox(height: 12),
                Text(
                  'Telehealth',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Menyiapkan aplikasi…',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
