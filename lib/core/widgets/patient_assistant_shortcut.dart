import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/mascot/ai_mascot.dart';
import 'package:Telehealth/mascot/mascot_controller.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class PatientAssistantShortcut extends StatefulWidget {
  const PatientAssistantShortcut({super.key});

  @override
  State<PatientAssistantShortcut> createState() =>
      _PatientAssistantShortcutState();
}

class _PatientAssistantShortcutState extends State<PatientAssistantShortcut> {
  final _mascot = MascotController()..greet();

  @override
  void dispose() {
    _mascot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const Key('dashboard_assistant_shortcut'),
      tooltip: 'Buka asisten Cek Gejala',
      style: IconButton.styleFrom(
        minimumSize: const Size.square(52),
        padding: const EdgeInsets.all(4),
      ),
      onPressed: () => context.pushNamed(AppRoutes.patientSymptomCheckerName),
      icon: AIMascot(controller: _mascot, size: 44),
    );
  }
}
