import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:Telehealth/core/supabase/supabase_config.dart';
import 'package:Telehealth/data/repositories/auth_repository.dart';

/// Data profil akun dari tabel `profiles` Supabase.
///
/// Kolomnya sama dengan yang diisi saat pendaftaran: nama, email, telepon,
/// tanggal lahir, jenis kelamin, dan alamat.
class PatientProfile {
  const PatientProfile({
    required this.name,
    required this.email,
    this.phone = '',
    this.birthDate,
    this.gender = '',
    this.address = '',
  });

  final String name;
  final String email;
  final String phone;
  final DateTime? birthDate;

  /// Label UI: 'Laki-laki', 'Perempuan', atau kosong bila belum diisi.
  final String gender;
  final String address;

  factory PatientProfile.fromRow(Map<String, dynamic> row) {
    final rawDate = row['birth_date']?.toString();
    return PatientProfile(
      name: (row['full_name'] ?? '').toString(),
      email: (row['email'] ?? '').toString(),
      phone: (row['phone'] ?? '').toString(),
      birthDate: rawDate == null ? null : DateTime.tryParse(rawDate),
      gender: switch (row['gender']?.toString()) {
        'male' => 'Laki-laki',
        'female' => 'Perempuan',
        _ => '',
      },
      address: (row['address'] ?? '').toString(),
    );
  }
}

/// Baca/tulis profil akun pasien di Supabase.
class PatientProfileRepository {
  PatientProfileRepository._();
  static final PatientProfileRepository instance = PatientProfileRepository._();

  SupabaseClient? get _db =>
      SupabaseConfig.firebaseAuthClient ?? SupabaseConfig.client;

  String? get _uid => AuthRepository.instance.currentUser?.id;

  /// Profil akun aktif, atau `null` bila offline/belum tersinkron.
  Future<PatientProfile?> load() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return null;

    try {
      final row = await db
          .from('profiles')
          .select()
          .eq('id', uid)
          .maybeSingle();
      return row == null ? null : PatientProfile.fromRow(row);
    } catch (_) {
      return null;
    }
  }

  /// Simpan perubahan profil. Tanpa koneksi, perubahan hanya berlaku lokal.
  Future<void> save({
    required String name,
    required String phone,
    required DateTime? birthDate,
    required String gender,
    required String address,
  }) async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return;

    await db
        .from('profiles')
        .update({
          'full_name': name,
          'phone': _clean(phone),
          'birth_date': birthDate == null ? null : _dateOnly(birthDate),
          'gender': _genderToDb(gender),
          'address': _clean(address),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', uid);
  }

  static String? _clean(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _genderToDb(String value) => switch (value.toLowerCase()) {
    'laki-laki' || 'male' || 'pria' => 'male',
    'perempuan' || 'female' || 'wanita' => 'female',
    '' => null,
    _ => 'other',
  };

  static String _dateOnly(DateTime value) {
    final year = value.year.toString().padLeft(4, '0');
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
