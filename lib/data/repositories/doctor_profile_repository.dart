import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_config.dart';
import '../models/doctor_profile.dart';
import 'auth_repository.dart';

/// Pengaturan praktik dokter (preferensi + kuota harian).
class DoctorSettings {
  const DoctorSettings({
    this.acceptingConsultations = true,
    this.notifyNewRequest = true,
    this.notifyChatMessage = true,
    this.autoSummarize = true,
    this.dailyQuota = 12,
  });

  final bool acceptingConsultations;
  final bool notifyNewRequest;
  final bool notifyChatMessage;
  final bool autoSummarize;
  final int dailyQuota;
}

/// Profil akun dokter lengkap dari database (`profile_overview`).
class DoctorAccountProfile {
  const DoctorAccountProfile({
    required this.name,
    required this.email,
    required this.phone,
    required this.specialization,
    required this.strNumber,
    required this.hospital,
    required this.experienceYears,
    required this.bio,
    required this.practiceSchedule,
    required this.verified,
    required this.directoryDoctorId,
    required this.settings,
  });

  final String name;
  final String email;
  final String phone;
  final String specialization;
  final String strNumber;
  final String hospital;
  final int experienceYears;
  final String bio;
  final Map<String, String> practiceSchedule;
  final bool verified;
  final String directoryDoctorId;
  final DoctorSettings settings;
}

/// Repository profil & pengaturan dokter di Supabase.
///
/// `null` client berarti aplikasi memakai data lokal (mode simulasi).
class DoctorProfileRepository {
  DoctorProfileRepository._();
  static final DoctorProfileRepository instance = DoctorProfileRepository._();

  SupabaseClient? get _db =>
      SupabaseConfig.firebaseAuthClient ?? SupabaseConfig.client;

  bool get isRemote => _db != null;

  String? get _uid => AuthRepository.instance.currentUser?.id;

  // ── Foto profil (Supabase Storage: bucket `doctor-avatars`) ────────────────
  static const _avatarBucket = 'doctor-avatars';
  static const maxAvatarBytes = 5 * 1024 * 1024;

  final _avatarChanges = StreamController<(String, Uint8List)>.broadcast();

  /// Perubahan foto milik [userId] (dipakai avatar dokter & pasien).
  Stream<Uint8List> watchAvatarChanges(String userId) => _avatarChanges.stream
      .where((change) => change.$1 == userId)
      .map((change) => change.$2);

  /// Peta `doctors.id` (direktori) → Firebase UID dokter.
  ///
  /// Dipakai halaman pasien (direktori, detail, checkout) untuk memuat foto
  /// profil dokter lewat [loadAvatarFor].
  Future<Map<String, String>> directoryUserIds(
    Iterable<String> directoryIds,
  ) async {
    final db = _db;
    if (db == null) return const {};
    final ids = directoryIds.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return const {};

    final data = await db
        .from('doctor_profiles')
        .select('user_id, directory_doctor_id')
        .inFilter('directory_doctor_id', ids);
    final map = <String, String>{};
    for (final row in data) {
      final directoryId = row['directory_doctor_id']?.toString() ?? '';
      final userId = row['user_id']?.toString() ?? '';
      if (directoryId.isNotEmpty && userId.isNotEmpty) {
        map[directoryId] = userId;
      }
    }
    return map;
  }

  /// Unduh foto profil dokter. `null` bila belum ada / tidak tersedia.
  Future<Uint8List?> loadAvatarFor(String userId) async {
    final db = _db;
    if (db == null || userId.isEmpty) return null;
    try {
      return await db.storage.from(_avatarBucket).download('$userId/avatar');
    } on StorageException catch (error) {
      if (error.statusCode == '404') return null;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Simpan foto profil dokter yang sedang login.
  Future<void> saveAvatar(Uint8List bytes) async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) {
      throw StateError('Masuk kembali untuk menyimpan foto profil.');
    }
    if (bytes.length > maxAvatarBytes) {
      throw const FormatException('Ukuran foto maksimal 5 MB.');
    }
    await db.storage
        .from(_avatarBucket)
        .uploadBinary(
          '$uid/avatar',
          bytes,
          fileOptions: FileOptions(
            upsert: true,
            contentType: _avatarContentType(bytes),
          ),
        );
    _avatarChanges.add((uid, bytes));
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

  static Map<String, String> _scheduleFrom(Object? raw) {
    if (raw is! Map) return const {};
    return raw.map((key, value) => MapEntry(key.toString(), value.toString()));
  }

  /// Nama tampilan akun (profiles.full_name), atau `null` bila tidak tersedia.
  Future<String?> loadDisplayName() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return null;
    try {
      final row = await db
          .from('profiles')
          .select('full_name')
          .eq('id', uid)
          .maybeSingle();
      final name = row?['full_name']?.toString().trim() ?? '';
      return name.isEmpty ? null : name;
    } catch (_) {
      return null;
    }
  }

  /// Ambil profil akun dokter + preferensi dalam satu panggilan.
  Future<DoctorAccountProfile?> loadAccount() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return null;

    final row = await db
        .from('profile_overview')
        .select()
        .eq('id', uid)
        .maybeSingle();
    if (row == null) return null;

    return DoctorAccountProfile(
      name: row['full_name']?.toString() ?? '',
      email: row['email']?.toString() ?? '',
      phone: row['phone']?.toString() ?? '',
      specialization: row['specialization']?.toString() ?? '',
      strNumber: row['str_number']?.toString() ?? '',
      hospital: row['hospital']?.toString() ?? '',
      experienceYears: (row['experience_years'] as num?)?.toInt() ?? 0,
      bio: row['bio']?.toString() ?? '',
      practiceSchedule: _scheduleFrom(row['practice_schedule']),
      verified: row['verified'] as bool? ?? false,
      directoryDoctorId: row['directory_doctor_id']?.toString() ?? '',
      settings: (await fetchSettings()) ?? const DoctorSettings(),
    );
  }

  /// Ambil profil dokter milik akun yang login.
  Future<DoctorProfile?> fetchMine() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return null;

    final row = await db
        .from('doctor_profiles')
        .select()
        .eq('user_id', uid)
        .maybeSingle();
    if (row == null) return null;

    return DoctorProfile(
      doctorId: row['directory_doctor_id']?.toString() ?? '',
      specialization: row['specialization']?.toString() ?? '',
      strNumber: row['str_number']?.toString() ?? '',
      hospital: row['hospital']?.toString() ?? '',
      experienceYears: (row['experience_years'] as num?)?.toInt() ?? 0,
      bio: row['bio']?.toString() ?? '',
      practiceSchedule: _scheduleFrom(row['practice_schedule']),
      phone: '',
      verified: row['verified'] as bool? ?? false,
    );
  }

  /// Ambil preferensi praktik dokter.
  Future<DoctorSettings?> fetchSettings() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return null;

    final row = await db
        .from('doctor_profiles')
        .select(
          'accepting_consultations, notify_new_request, notify_chat_message, '
          'auto_summarize, daily_quota',
        )
        .eq('user_id', uid)
        .maybeSingle();
    if (row == null) return null;

    return DoctorSettings(
      acceptingConsultations: row['accepting_consultations'] as bool? ?? true,
      notifyNewRequest: row['notify_new_request'] as bool? ?? true,
      notifyChatMessage: row['notify_chat_message'] as bool? ?? true,
      autoSummarize: row['auto_summarize'] as bool? ?? true,
      dailyQuota: (row['daily_quota'] as num?)?.toInt() ?? 12,
    );
  }

  /// Simpan data profil (kredensial, bio, jadwal) dan nama/telepon akun.
  ///
  /// Bila [directoryDoctorId] diisi, baris direktori `doctors` ikut diperbarui
  /// agar pasien melihat data terbaru (nama, spesialisasi, RS, bio).
  Future<void> saveProfile({
    required String name,
    required String phone,
    required String specialization,
    required String strNumber,
    required String hospital,
    required int experienceYears,
    required String bio,
    Map<String, String> practiceSchedule = const {},
    String directoryDoctorId = '',
  }) async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return;

    await db.from('doctor_profiles').upsert({
      'user_id': uid,
      'specialization': specialization,
      'str_number': strNumber,
      'hospital': hospital,
      'experience_years': experienceYears,
      'bio': bio,
      'practice_schedule': practiceSchedule,
    }, onConflict: 'user_id');

    await db
        .from('profiles')
        .update({'full_name': name, 'phone': phone.isEmpty ? null : phone})
        .eq('id', uid);

    if (directoryDoctorId.isNotEmpty) {
      try {
        await db
            .from('doctors')
            .update({
              'name': name,
              'specialization': specialization,
              'hospital': hospital,
              'bio': bio,
              'experience': experienceYears,
            })
            .eq('id', directoryDoctorId);
      } catch (_) {
        // Direktori opsional; profil akun tetap tersimpan.
      }
    }
  }

  /// Simpan jadwal praktik saja.
  ///
  /// Memakai `upsert` agar jadwal tetap tersimpan walau baris profil dokter
  /// belum pernah dibuat (mis. dokter baru pertama kali mengatur jadwal).
  Future<void> saveSchedule(Map<String, String> practiceSchedule) async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return;

    await db.from('doctor_profiles').upsert({
      'user_id': uid,
      'practice_schedule': practiceSchedule,
    }, onConflict: 'user_id');
  }

  /// Simpan preferensi praktik (status menerima pasien, notifikasi, kuota).
  Future<void> saveSettings({
    required bool acceptingConsultations,
    required bool notifyNewRequest,
    required bool notifyChatMessage,
    required bool autoSummarize,
    required int dailyQuota,
  }) async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return;

    await db.from('doctor_profiles').upsert({
      'user_id': uid,
      'accepting_consultations': acceptingConsultations,
      'notify_new_request': notifyNewRequest,
      'notify_chat_message': notifyChatMessage,
      'auto_summarize': autoSummarize,
      'daily_quota': dailyQuota,
    }, onConflict: 'user_id');

    // Sinkronkan status ke direktori agar pasien melihat Aktif/Istirahat.
    await _syncDirectoryAvailability(uid, acceptingConsultations);
  }

  /// Perbarui status praktik dokter (Aktif / Istirahat).
  ///
  /// Disimpan di `doctor_profiles.accepting_consultations` sekaligus
  /// `doctors.available` agar terlihat oleh pasien di daftar & detail dokter.
  Future<void> setAvailability(bool active) async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return;

    await db.from('doctor_profiles').upsert({
      'user_id': uid,
      'accepting_consultations': active,
    }, onConflict: 'user_id');

    await _syncDirectoryAvailability(uid, active);
  }

  /// ID direktori `doctors.id` efektif untuk akun dokter ([uid]).
  Future<String> _effectiveDirectoryId(String uid) async {
    final db = _db;
    if (db == null) return 'acc_$uid';
    try {
      final row = await db
          .from('doctor_profiles')
          .select('directory_doctor_id')
          .eq('user_id', uid)
          .maybeSingle();
      final id = (row?['directory_doctor_id'] ?? '').toString().trim();
      if (id.isNotEmpty) return id;
    } catch (_) {
      // Jatuh ke konvensi id akun dokter.
    }
    return 'acc_$uid';
  }

  Future<void> _syncDirectoryAvailability(String uid, bool active) async {
    final db = _db;
    if (db == null) return;
    try {
      final directoryId = await _effectiveDirectoryId(uid);
      await db
          .from('doctors')
          .update({'available': active})
          .eq('id', directoryId);
    } catch (_) {
      // Status tetap tersimpan di doctor_profiles bila direktori belum ada.
    }
  }
}
