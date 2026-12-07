import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:Telehealth/core/supabase/supabase_config.dart';
import 'package:Telehealth/data/models/consultation_session.dart';
import 'package:Telehealth/data/models/doctor_review.dart';
import 'package:Telehealth/data/repositories/auth_repository.dart';
import 'package:Telehealth/data/repositories/consultation_repository.dart';

/// Baca/tulis ulasan dokter di tabel `doctor_reviews`.
///
/// Ulasan hanya bisa dibuat dari sesi konsultasi yang sudah selesai,
/// satu ulasan per sesi. Tidak ada data ulasan contoh.
class ReviewRepository {
  ReviewRepository._();
  static final ReviewRepository instance = ReviewRepository._();

  SupabaseClient? get _db =>
      SupabaseConfig.firebaseAuthClient ?? SupabaseConfig.client;

  String? get _uid => AuthRepository.instance.currentUser?.id;

  Future<List<DoctorReview>> fetchForDoctor(String doctorId) async {
    final db = _db;
    if (db == null) return const [];

    final rows = await db
        .from('doctor_reviews')
        .select()
        .eq('doctor_id', doctorId)
        .order('created_at', ascending: false);
    return rows.map(_fromRow).toList();
  }

  /// `true` bila sesi ini sudah pernah diberi ulasan oleh pasien.
  Future<bool> hasReviewedSession(String sessionId) async {
    final db = _db;
    if (db == null) return false;
    try {
      final row = await db
          .from('doctor_reviews')
          .select('id')
          .eq('session_id', sessionId)
          .maybeSingle();
      return row != null;
    } catch (_) {
      return false;
    }
  }

  /// ID direktori `doctors.id` dari Firebase UID dokter.
  ///
  /// Memakai kolom `doctor_profiles.directory_doctor_id`; bila kosong, ikuti
  /// konvensi trigger direktori (`acc_<user_id>`).
  Future<String> directoryDoctorIdForUser(String doctorUserId) async {
    final db = _db;
    if (db == null || doctorUserId.isEmpty) return '';
    try {
      final row = await db
          .from('doctor_profiles')
          .select('directory_doctor_id')
          .eq('user_id', doctorUserId)
          .maybeSingle();
      final id = (row?['directory_doctor_id'] ?? '').toString().trim();
      if (id.isNotEmpty) return id;
    } catch (_) {
      // Lanjut memakai konvensi id akun dokter.
    }
    return 'acc_$doctorUserId';
  }

  Future<Set<String>> _reviewedSessionIds() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return const {};

    final rows = await db
        .from('doctor_reviews')
        .select('session_id')
        .eq('patient_user_id', uid);
    return {for (final row in rows) row['session_id'].toString()};
  }

  /// Sesi selesai pasien dengan dokter ini yang belum diulas.
  Future<List<ConsultationSession>> reviewableSessions({
    required String doctorName,
  }) async {
    if (_db == null || _uid == null) return const [];

    final sessions = await ConsultationRepository.instance.getMySessions();
    final reviewed = await _reviewedSessionIds();
    return sessions
        .where(
          (s) =>
              s.status == ConsultationStatus.completed &&
              s.doctorName == doctorName &&
              !reviewed.contains(s.sessionId),
        )
        .toList();
  }

  Future<void> submit({
    required String doctorId,
    required String doctorName,
    required ConsultationSession session,
    required int rating,
    required String comment,
  }) async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) {
      throw StateError('Ulasan membutuhkan koneksi Supabase.');
    }

    await db.from('doctor_reviews').insert({
      'doctor_id': doctorId,
      'doctor_name': doctorName,
      'session_id': session.sessionId,
      'patient_user_id': uid,
      'patient_name':
          AuthRepository.instance.currentUser?.name ?? session.patientName,
      'rating': rating,
      'comment': comment.trim(),
    });
  }

  DoctorReview _fromRow(Map<String, dynamic> row) {
    final rawDate = row['created_at']?.toString();
    return DoctorReview(
      id: row['id'].toString(),
      doctorId: row['doctor_id'].toString(),
      sessionId: row['session_id'].toString(),
      patientName: (row['patient_name'] ?? '').toString(),
      rating: (row['rating'] as num?)?.toInt() ?? 0,
      comment: (row['comment'] ?? '').toString(),
      createdAt: DateTime.tryParse(rawDate ?? '')?.toLocal() ?? DateTime.now(),
    );
  }
}
