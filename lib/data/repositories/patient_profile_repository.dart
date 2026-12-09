import 'dart:async';
import 'dart:typed_data';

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
  PatientProfileRepository({SupabaseClient? avatarClient})
    : _avatarClientOverride = avatarClient;
  static final PatientProfileRepository instance = PatientProfileRepository();

  final SupabaseClient? _avatarClientOverride;
  SupabaseClient? get _avatarClient =>
      _avatarClientOverride ?? SupabaseConfig.firebaseAuthClient;

  final _avatarChanges = StreamController<(String, Uint8List)>.broadcast();

  Stream<Uint8List> watchAvatarChanges(String accountId) => _avatarChanges
      .stream
      .where((change) => change.$1 == accountId)
      .map((change) => change.$2);

  SupabaseClient? get _db =>
      SupabaseConfig.firebaseAuthClient ?? SupabaseConfig.client;

  String? get _uid => AuthRepository.instance.currentUser?.id;

  static const _avatarBucket = 'patient-avatars';
  static const maxAvatarBytes = 5 * 1024 * 1024;

  Future<Uint8List?> loadAvatar() async {
    final db = _avatarClient;
    final uid = _uid;
    if (db == null || uid == null) return null;
    try {
      return await db.storage.from(_avatarBucket).download('$uid/avatar');
    } on StorageException catch (error) {
      if (error.statusCode == '404') return null;
      rethrow;
    }
  }

  Future<void> saveAvatar(Uint8List bytes, {required String accountId}) async {
    final db = _avatarClient;
    if (db == null || _uid != accountId) {
      throw StateError('Masuk kembali untuk menyimpan foto profil.');
    }
    if (bytes.length > maxAvatarBytes) {
      throw const FormatException('Ukuran foto maksimal 5 MB.');
    }
    final contentType = _avatarContentType(bytes);
    await db.storage
        .from(_avatarBucket)
        .uploadBinary(
          '$accountId/avatar',
          bytes,
          fileOptions: FileOptions(upsert: true, contentType: contentType),
        );
    if (_uid == accountId) _avatarChanges.add((accountId, bytes));
  }

  static String _avatarContentType(Uint8List bytes) {
    bool startsWith(List<int> signature) =>
        bytes.length >= signature.length &&
        Iterable<int>.generate(
          signature.length,
        ).every((index) => bytes[index] == signature[index]);
    if (startsWith(const [0xff, 0xd8, 0xff])) return 'image/jpeg';
    if (startsWith(const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      return 'image/png';
    }
    throw const FormatException('Pilih foto JPG atau PNG.');
  }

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

  /// Simpan perubahan profil dan pastikan baris akun benar-benar diperbarui.
  Future<void> save({
    required String name,
    required String phone,
    required DateTime? birthDate,
    required String gender,
    required String address,
  }) async {
    final db = _db;
    final uid = _uid;
    if (uid == null)
      throw StateError('Silakan masuk kembali untuk mengedit profil.');
    if (db == null) throw StateError('Layanan profil belum tersedia.');

    final updated = await db
        .from('profiles')
        .update({
          'full_name': name,
          'phone': _clean(phone),
          'birth_date': birthDate == null ? null : _dateOnly(birthDate),
          'gender': _genderToDb(gender),
          'address': _clean(address),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', uid)
        .select('id')
        .maybeSingle();
    if (updated == null) {
      throw StateError('Profil akun belum tersedia atau tidak bisa diubah.');
    }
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
