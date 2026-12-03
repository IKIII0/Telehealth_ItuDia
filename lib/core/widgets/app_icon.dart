import 'package:flutter/material.dart';

/// Ikon ilustrasi dari `assets/icons` dengan ukuran seragam.
///
/// Aset berupa PNG berwarna dengan latar transparan. [fallback] dipakai bila
/// aset gagal dimuat (mis. saat pengujian tanpa bundle aset) agar layout tidak
/// rusak dan tetap ada ikon pengganti.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.file, {
    super.key,
    this.size = 20,
    this.fallback = Icons.circle_outlined,
    this.semanticLabel,
  });

  /// Nama berkas tanpa ekstensi, mis. `'request'` untuk `assets/icons/request.png`.
  final String file;

  final double size;
  final IconData fallback;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/icons/$file.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: semanticLabel,
      errorBuilder: (context, error, stackTrace) =>
          Icon(fallback, size: size),
    );
  }
}
