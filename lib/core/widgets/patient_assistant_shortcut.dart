import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/mascot/ai_mascot.dart';
import 'package:Telehealth/mascot/mascot_controller.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class PatientAssistantBubble extends StatefulWidget {
  const PatientAssistantBubble({
    super.key,
    required this.child,
    this.startOnLeft = false,
    this.startOnTop = false,
    this.bottomClearance = 0,
  });

  final Widget child;
  final bool startOnLeft;
  final bool startOnTop;
  final double bottomClearance;

  @override
  State<PatientAssistantBubble> createState() => _PatientAssistantBubbleState();
}

class _PatientAssistantBubbleState extends State<PatientAssistantBubble> {
  static const _inset = 12.0;
  static const _size = 56.0;
  late Offset _position = Offset(
    widget.startOnLeft ? 0 : 1,
    widget.startOnTop ? 0 : 1,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final travelX = constraints.maxWidth - 2 * _inset - _size;
      final travelY =
          constraints.maxHeight -
          2 * _inset -
          _size -
          widget.bottomClearance -
          (widget.bottomClearance > 0
              ? MediaQuery.paddingOf(context).bottom
              : 0);
      return Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (travelX >= 0 &&
              travelY >= 0 &&
              MediaQuery.viewInsetsOf(context).bottom == 0)
            Positioned(
              left: _inset + _position.dx * travelX,
              top: _inset + _position.dy * travelY,
              width: _size,
              height: _size,
              child: _PatientAssistantButton(
                onDrag: (delta) => setState(() {
                  _position = Offset(
                    travelX == 0
                        ? _position.dx
                        : (_position.dx + delta.dx / travelX).clamp(0.0, 1.0),
                    travelY == 0
                        ? _position.dy
                        : (_position.dy + delta.dy / travelY).clamp(0.0, 1.0),
                  );
                }),
              ),
            ),
        ],
      );
    },
  );
}

class _PatientAssistantButton extends StatefulWidget {
  const _PatientAssistantButton({required this.onDrag});

  final ValueChanged<Offset> onDrag;

  @override
  State<_PatientAssistantButton> createState() =>
      _PatientAssistantButtonState();
}

class _PatientAssistantButtonState extends State<_PatientAssistantButton> {
  final _mascot = MascotController()..greet();

  @override
  void dispose() {
    _mascot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final button = IconButton(
      key: const Key('dashboard_assistant_shortcut'),
      tooltip: 'Buka asisten Cek Gejala',
      style: IconButton.styleFrom(
        minimumSize: const Size.square(52),
        padding: const EdgeInsets.all(4),
        backgroundColor: scheme.surface,
        side: BorderSide(color: scheme.outlineVariant),
      ),
      onPressed: () => context.pushNamed(AppRoutes.patientSymptomCheckerName),
      icon: AIMascot(controller: _mascot, size: 44),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onPanStart: (_) => _mascot.listen(),
      onPanUpdate: (details) => widget.onDrag(details.delta),
      onPanEnd: (_) => _mascot.greet(),
      onPanCancel: _mascot.idle,
      child: Material(type: MaterialType.transparency, child: button),
    );
  }
}
