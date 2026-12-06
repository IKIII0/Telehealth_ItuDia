import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:Telehealth/core/widgets/app_icon.dart';
import 'package:Telehealth/data/repositories/doctor_profile_repository.dart';

/// Foto profil dokter dengan ikon aset sebagai pengganti sementara.
///
/// Dipakai di sisi dokter (profil & dashboard) maupun pasien (konsultasi).
/// Memuat sekali dari Supabase Storage dan ikut berubah saat dokter mengganti
/// fotonya ([DoctorProfileRepository.watchAvatarChanges]).
class DoctorAvatarImage extends StatefulWidget {
  const DoctorAvatarImage({
    super.key,
    required this.userId,
    this.size = 44,
    this.fallbackAsset = 'Dokter',
    this.fallbackIcon = Icons.person,
  });

  final String userId;
  final double size;
  final String fallbackAsset;
  final IconData fallbackIcon;

  @override
  State<DoctorAvatarImage> createState() => _DoctorAvatarImageState();
}

class _DoctorAvatarImageState extends State<DoctorAvatarImage> {
  Uint8List? _bytes;
  StreamSubscription<Uint8List>? _watch;
  int _revision = 0;

  DoctorProfileRepository get _repo => DoctorProfileRepository.instance;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(covariant DoctorAvatarImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      _watch?.cancel();
      _bytes = null;
      _bind();
    }
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  void _bind() {
    if (widget.userId.isEmpty) return;
    final revision = ++_revision;
    _watch = _repo.watchAvatarChanges(widget.userId).listen((bytes) {
      if (!mounted) return;
      _revision++;
      setState(() => _bytes = bytes);
    });
    unawaited(_load(revision));
  }

  Future<void> _load(int revision) async {
    final bytes = await _repo.loadAvatarFor(widget.userId);
    if (!mounted || revision != _revision || bytes == null) return;
    setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) {
      return AppIcon(
        widget.fallbackAsset,
        size: widget.size,
        fallback: widget.fallbackIcon,
      );
    }
    return ClipOval(
      child: Image.memory(
        bytes,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        // Abaikan foto rusak; ikon aset tetap tampil.
        errorBuilder: (context, error, stackTrace) => AppIcon(
          widget.fallbackAsset,
          size: widget.size,
          fallback: widget.fallbackIcon,
        ),
      ),
    );
  }
}
