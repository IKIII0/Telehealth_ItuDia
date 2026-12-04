import 'package:Telehealth/core/widgets/patient_nav_bar.dart';
import 'package:Telehealth/data/repositories/notification_repository.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Shell Scaffold untuk navigasi pasien dengan Bottom Navigation Bar yang di-anchor.
///
/// Shell ini membungkus tab utama pasien (Dashboard, Chat, Profil)
/// agar [PatientNavBar] tetap statis (tidak bergerak atau beranimasi) saat berpindah
/// antar halaman tab.
class PatientShellScaffold extends StatefulWidget {
  const PatientShellScaffold({super.key, required this.navigationShell});

  /// Shell navigasi dari GoRouter yang mengelola branch aktif.
  final StatefulNavigationShell navigationShell;

  @override
  State<PatientShellScaffold> createState() => _PatientShellScaffoldState();
}

class _PatientShellScaffoldState extends State<PatientShellScaffold> {
  late final VoidCallback _stopNotifications;

  @override
  void initState() {
    super.initState();
    _stopNotifications = NotificationRepository.instance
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
      bottomNavigationBar: PatientNavBar(
        currentIndex: navigationShell.currentIndex,

        onTap: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
      ),
    );
  }
}
