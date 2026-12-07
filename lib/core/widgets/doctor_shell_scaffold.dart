import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:Telehealth/core/widgets/doctor_nav_bar.dart';
import 'package:Telehealth/data/repositories/doctor_notification_repository.dart';

/// Shell Scaffold untuk navigasi dokter dengan Bottom Navigation Bar persisten.
///
/// Shell ini membungkus tab dokter (Dashboard, Konsultasi, Profil Dokter) agar
/// [DoctorNavBar] tetap statis saat berpindah antar branch, sekaligus
/// berlangganan notifikasi dokter (Realtime + local notification HP).
class DoctorShellScaffold extends StatefulWidget {
  const DoctorShellScaffold({super.key, required this.navigationShell});

  /// Shell navigasi dari GoRouter yang mengelola branch aktif.
  final StatefulNavigationShell navigationShell;

  @override
  State<DoctorShellScaffold> createState() => _DoctorShellScaffoldState();
}

class _DoctorShellScaffoldState extends State<DoctorShellScaffold> {
  late final VoidCallback _stopNotifications;

  @override
  void initState() {
    super.initState();
    _stopNotifications = DoctorNotificationRepository.instance
        .watchDeviceNotifications();
  }

  @override
  void dispose() {
    _stopNotifications();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    return Scaffold(
      body: navigationShell,
      resizeToAvoidBottomInset: false,
      bottomNavigationBar: DoctorNavBar(
        currentIndex: navigationShell.currentIndex,
        onTap: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
      ),
    );
  }
}
