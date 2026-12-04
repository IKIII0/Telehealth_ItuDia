import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/mascot/ai_mascot.dart';
import 'package:Telehealth/mascot/mascot_controller.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class PatientAssistantShortcut extends StatefulWidget {
  const PatientAssistantShortcut({super.key, this.respectBottomInset = false});

  final bool respectBottomInset;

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
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        bottom: widget.respectBottomInset,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Divider(height: 1, color: scheme.outlineVariant),
            InkWell(
              key: const Key('dashboard_assistant_shortcut'),
              onTap: () =>
                  context.pushNamed(AppRoutes.patientSymptomCheckerName),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 5,
                ),
                child: Row(
                  children: [
                    AIMascot(controller: _mascot, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Tanya asisten kesehatan',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
