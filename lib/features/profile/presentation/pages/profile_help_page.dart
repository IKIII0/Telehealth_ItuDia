import 'package:flutter/material.dart';

class ProfileHelpPage extends StatelessWidget {
  const ProfileHelpPage({super.key});

  static const _topics = [
    (
      'Bagaimana cara memulai konsultasi?',
      'Buka daftar Dokter, pilih dokter, lalu ketuk Konsultasi. '
          'Isi keluhan dan ikuti langkah yang ditampilkan. Cek statusnya di '
          'Profil → Konsultasi Saya.',
    ),
    (
      'Di mana catatan medis saya?',
      'Buka percakapan dengan dokter di menu Pesan, lalu ketuk ikon '
          'Catatan medis untuk melihat ringkasan yang sudah tersedia.',
    ),
    (
      'Bagaimana cara menambah pengingat obat?',
      'Dari Beranda, buka Pengingat Obat, ketuk Tambah Obat, '
          'lalu isi jadwal dan simpan.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bantuan')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text('Pertanyaan umum', style: theme.textTheme.titleLarge),
          ),
          for (final (question, answer) in _topics)
            ExpansionTile(
              title: Text(question, style: theme.textTheme.titleMedium),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text(
                  answer,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
