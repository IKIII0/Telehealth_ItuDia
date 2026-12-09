import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class ProfilePhotoCropPage extends StatefulWidget {
  const ProfilePhotoCropPage({super.key, required this.image});

  final ui.Image image;

  @override
  State<ProfilePhotoCropPage> createState() => _ProfilePhotoCropPageState();
}

class _ProfilePhotoCropPageState extends State<ProfilePhotoCropPage> {
  late final _width = widget.image.width.toDouble();
  late final _height = widget.image.height.toDouble();
  late Offset _center = Offset(_width / 2, _height / 2);
  double _zoom = 1;
  double _startZoom = 1;
  Offset _anchor = Offset.zero;
  bool _exporting = false;
  bool _failed = false;

  Rect get _crop {
    final side = math.min(_width, _height) / _zoom;
    return Rect.fromCenter(center: _center, width: side, height: side);
  }

  void _position(double zoom, Offset center) {
    final radius = math.min(_width, _height) / (2 * zoom);
    setState(() {
      _zoom = zoom;
      _center = Offset(
        center.dx.clamp(radius, _width - radius),
        center.dy.clamp(radius, _height - radius),
      );
    });
  }

  Future<void> _usePhoto() async {
    if (_exporting) return;
    setState(() {
      _exporting = true;
      _failed = false;
    });
    final recorder = ui.PictureRecorder();
    const size = 512;
    _paintCrop(Canvas(recorder), widget.image, _crop, const Size.square(512));
    final picture = recorder.endRecording();
    ui.Image? output;
    try {
      output = await picture.toImage(size, size);
      final data = await output.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('PNG encoding failed');
      if (mounted) {
        Navigator.of(
          context,
        ).pop(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _exporting = false;
          _failed = true;
        });
      }
    } finally {
      output?.dispose();
      picture.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_exporting,
      child: Scaffold(
        appBar: AppBar(title: const Text('Potong foto profil')),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) => ListView(
              physics:
                  viewport.maxHeight >= 400 &&
                      MediaQuery.textScalerOf(context).scale(14) <= 18
                  ? const NeverScrollableScrollPhysics()
                  : null,
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Geser atau perbesar foto agar pas di dalam lingkaran.',
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: (viewport.maxHeight - 230).clamp(120.0, 360.0),
                    ),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final side = constraints.maxWidth;
                          Offset fromCenter(Offset point) =>
                              (point / side) - const Offset(0.5, 0.5);
                          return GestureDetector(
                            onScaleStart: _exporting
                                ? null
                                : (details) {
                                    _startZoom = _zoom;
                                    _anchor =
                                        _center +
                                        fromCenter(details.localFocalPoint) *
                                            _crop.width;
                                  },
                            onScaleUpdate: _exporting
                                ? null
                                : (details) {
                                    final zoom = (_startZoom * details.scale)
                                        .clamp(1.0, 4.0);
                                    final cropSide =
                                        math.min(_width, _height) / zoom;
                                    _position(
                                      zoom,
                                      _anchor -
                                          fromCenter(details.localFocalPoint) *
                                              cropSide,
                                    );
                                  },
                            child: ClipOval(
                              child: CustomPaint(
                                key: const Key('profile_crop_preview'),
                                painter: _CropPreview(widget.image, _crop),
                                child: const SizedBox.expand(),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Perbesaran', style: TextStyle(fontSize: 13)),
                Slider(
                  value: _zoom,
                  min: 1,
                  max: 4,
                  semanticFormatterCallback: (value) =>
                      '${(value * 100).round()} persen',
                  onChanged: _exporting
                      ? null
                      : (value) => _position(value, _center),
                ),
                if (_failed)
                  Text(
                    'Foto gagal dipotong. Coba lagi.',
                    style: TextStyle(color: scheme.error),
                  ),
                FilledButton(
                  onPressed: _exporting ? null : _usePhoto,
                  child: Text(_exporting ? 'Memproses…' : 'Gunakan foto'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void _paintCrop(Canvas canvas, ui.Image image, Rect crop, Size size) {
  canvas.drawImageRect(
    image,
    crop,
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.medium,
  );
}

class _CropPreview extends CustomPainter {
  const _CropPreview(this.image, this.crop);

  final ui.Image image;
  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) => _paintCrop(canvas, image, crop, size);

  @override
  bool shouldRepaint(_CropPreview oldDelegate) =>
      image != oldDelegate.image || crop != oldDelegate.crop;
}
