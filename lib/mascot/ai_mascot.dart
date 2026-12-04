import 'dart:async';
import 'dart:math' as math;

import 'package:Telehealth/mascot/mascot_controller.dart';
import 'package:Telehealth/mascot/mascot_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rive/rive.dart' as rive;

class AIMascot extends StatelessWidget {
  const AIMascot({super.key, this.controller, this.size = 96});

  final MascotController? controller;
  final double size;
  static const riveAsset = 'assets/animations/medibot.riv';

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final reduceMotion = media.disableAnimations || media.accessibleNavigation;
    final controller = this.controller;
    return ExcludeSemantics(
      child: IgnorePointer(
        child: SizedBox.square(
          dimension: size,
          child: RepaintBoundary(
            child: controller == null
                ? _VectorMascot(state: MascotState.idle, animate: !reduceMotion)
                : ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) {
                      final state = controller.state;
                      final fallback = _VectorMascot(
                        state: state,
                        animate: !reduceMotion,
                      );
                      return reduceMotion
                          ? fallback
                          : _RiveMascot(state: state, fallback: fallback);
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

class _RiveMascot extends StatefulWidget {
  const _RiveMascot({required this.state, required this.fallback});

  final MascotState state;
  final Widget fallback;

  @override
  State<_RiveMascot> createState() => _RiveMascotState();
}

class _RiveMascotState extends State<_RiveMascot> {
  AssetBundle? _bundle;
  rive.Artboard? _artboard;
  rive.StateMachineController? _machine;
  rive.SMINumber? _input;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (identical(_bundle, bundle)) return;
    _bundle = bundle;
    _releaseArtboard();
    _load(bundle);
  }

  Future<void> _load(AssetBundle bundle) async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(bundle);
      if (!mounted ||
          !identical(_bundle, bundle) ||
          manifest.getAssetVariants(AIMascot.riveAsset) == null) {
        return;
      }
      final file = await rive.RiveFile.asset(
        AIMascot.riveAsset,
        bundle: bundle,
        loadCdnAssets: false,
      );
      if (!mounted || !identical(_bundle, bundle)) return;
      final artboard = file.mainArtboard.instance();
      final machine = rive.StateMachineController.fromArtboard(
        artboard,
        'MascotStateMachine',
      );
      if (machine == null) return;
      if (!artboard.addController(machine)) {
        machine.dispose();
        return;
      }
      final input = machine.findInput<double>('state');
      if (input is! rive.SMINumber) {
        artboard.removeController(machine);
        return;
      }
      input.value = widget.state.riveValue;
      setState(() {
        _artboard = artboard;
        _machine = machine;
        _input = input;
      });
    } catch (_) {
      // A missing or incompatible export must not block the chat UI.
    }
  }

  @override
  void didUpdateWidget(covariant _RiveMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state != oldWidget.state) _input?.value = widget.state.riveValue;
  }

  void _releaseArtboard() {
    final machine = _machine;
    if (machine != null) _artboard?.removeController(machine);
    _artboard = null;
    _machine = null;
    _input = null;
  }

  @override
  void dispose() {
    _releaseArtboard();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final artboard = _artboard;
    return artboard == null
        ? widget.fallback
        : rive.Rive(artboard: artboard, fit: BoxFit.contain);
  }
}

class _VectorMascot extends StatefulWidget {
  const _VectorMascot({required this.state, required this.animate});

  final MascotState state;
  final bool animate;

  @override
  State<_VectorMascot> createState() => _VectorMascotState();
}

class _VectorMascotState extends State<_VectorMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this)
    ..addStatusListener(_handleMotionStatus);
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    _play();
  }

  @override
  void didUpdateWidget(covariant _VectorMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state != oldWidget.state ||
        widget.animate != oldWidget.animate) {
      _play();
    }
  }

  void _play() {
    _idleTimer?.cancel();
    _motion.stop();
    final duration = switch (widget.state) {
      MascotState.idle => const Duration(milliseconds: 480),
      MascotState.greeting => const Duration(milliseconds: 1000),
      MascotState.speaking => const Duration(milliseconds: 750),
      _ => const Duration(milliseconds: 650),
    };
    if (!widget.animate) {
      _motion.value = 1;
      return;
    }
    _motion.duration = duration;
    if (widget.state == MascotState.idle) {
      _motion.value = 0;
      _idleTimer = Timer(const Duration(milliseconds: 1200), _playIdleGesture);
    } else if (widget.state == MascotState.listening ||
        widget.state == MascotState.thinking) {
      _motion.repeat();
    } else {
      _motion.forward(from: 0);
    }
  }

  void _playIdleGesture() {
    if (!mounted || !widget.animate || widget.state != MascotState.idle) return;
    _motion.forward(from: 0);
  }

  void _handleMotionStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed ||
        !widget.animate ||
        widget.state != MascotState.idle) {
      return;
    }
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(seconds: 3), _playIdleGesture);
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    builder: (context, _) => CustomPaint(
      painter: _MascotPainter(widget.state, _motion.value),
      size: Size.infinite,
    ),
  );
}

class _MascotPainter extends CustomPainter {
  const _MascotPainter(this.state, this.progress);

  final MascotState state;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final phase = math.pi * progress;
    final motion = math.sin(phase);
    const shell = Color(0xff91c9f3);
    const joint = Color(0xff497aa9);
    const visor = Color(0xff163047);
    const light = Color(0xffaaf5fa);
    const coat = Color(0xfff0f5fb);
    const seam = Color(0xffc4d8e8);

    void box(double x, double y, double w, double h, double r, Color color) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        Paint()..color = color,
      );
    }

    if (state == MascotState.greeting || state == MascotState.success) {
      canvas.translate(0, -2.5 * motion);
    } else if (state == MascotState.idle) {
      canvas.translate(0, -5 * motion);
    }
    box(28, 78, 19, 17, 8, joint);
    box(53, 78, 19, 17, 8, joint);
    box(28, 54, 44, 34, 13, seam);
    box(39, 55, 22, 26, 8, shell);
    box(26, 54, 17, 32, 7, coat);
    box(57, 54, 17, 32, 7, coat);
    box(70, 57, 13, 24, 6, joint);
    canvas.save();
    canvas.translate(28, 59);
    final wave = state == MascotState.greeting ? math.sin(phase * 3) : 0.0;
    canvas.rotate(0.45 + wave * 0.55 * motion);
    box(-10, -2, 13, 24, 6, shell);
    canvas.restore();
    box(43, 63, 14, 14, 5, visor);
    box(46, 69, 8, 2, 1, coat);
    box(49, 66, 2, 8, 1, coat);

    canvas.save();
    canvas.translate(50, 36);
    final tilt = switch (state) {
      MascotState.greeting => -0.10 * motion,
      MascotState.idle => 0.08 * motion,
      MascotState.listening => -0.09 * motion,
      MascotState.thinking => 0.09 * motion,
      MascotState.empathy || MascotState.error => 0.07 * progress,
      _ => 0.0,
    };
    canvas.rotate(tilt);
    canvas.translate(-50, -36);
    box(10, 23, 12, 23, 6, seam);
    box(78, 23, 12, 23, 6, seam);
    box(15, 10, 70, 49, 19, shell);
    box(38, 8, 24, 7, 4, coat);
    box(22, 17, 56, 36, 13, visor);

    final blink = switch (state) {
      MascotState.idle || MascotState.greeting || MascotState.listening =>
        (1 - (progress - 0.55).abs() / 0.10).clamp(0.0, 1.0),
      _ => 0.0,
    };
    final eyeX = state == MascotState.thinking ? 2 * motion : 0.0;
    final eyeY = state == MascotState.thinking ? -2 * motion : 0.0;
    final eyeHeight = (state == MascotState.error ? 6 : 9) * (1 - 0.86 * blink);
    for (final x in [36.0, 64.0]) {
      box(x + eyeX - 4, 33 + eyeY - eyeHeight / 2, 8, eyeHeight, 4, light);
    }
    if (state == MascotState.speaking && motion > 0.1) {
      box(46, 39, 8, 2 + 5 * math.sin(phase * 3).abs(), 4, light);
    } else if (state == MascotState.error || state == MascotState.thinking) {
      box(46, 41, 8, 2, 1, light);
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(44, 40)
          ..quadraticBezierTo(50, 46, 56, 40),
        Paint()
          ..color = light
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MascotPainter oldDelegate) =>
      oldDelegate.state != state || oldDelegate.progress != progress;
}
