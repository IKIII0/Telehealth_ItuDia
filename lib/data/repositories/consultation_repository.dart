import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_config.dart';
import '../models/consultation_session.dart';
import 'auth_repository.dart';
import 'simulated_api.dart';
import 'supabase_mappers.dart';

/// Repository sesi konsultasi dan rekam medis pasien.
///
/// Memakai tabel Supabase (`consultation_sessions`, `consultation_messages`,
/// `patient_vital_records`) dan RPC dokter bila aplikasi terhubung ke Supabase.
/// Tanpa koneksi, seluruh method memakai data simulasi lokal agar aplikasi tetap
/// bisa dijalankan (dan diuji) tanpa backend.
class ConsultationRepository {
  ConsultationRepository._() {
    _seed();
  }

  static final ConsultationRepository instance = ConsultationRepository._();

  final List<ConsultationSession> _sessions = [];
  final Map<String, List<PatientVitalRecord>> _vitalRecords = {};
  final Map<String, List<PatientMedicationRecord>> _medicationRecords = {};
  final Map<String, List<PastConsultationRecord>> _consultationHistory = {};
  final Map<String, List<ConsultationMessage>> _messages = {};
  int _messageCounter = 0;

  // ── Seed data simulasi ─────────────────────────────────────────────────────
  void _seed() {
    // Session aktif: Ny. Ratna Dewi
    final ratnaSesId = 'apt-d1';
    final ratnaPatientId = 'patient-ratna';
    _sessions.add(
      ConsultationSession(
        sessionId: ratnaSesId,
        patientId: ratnaPatientId,
        patientName: 'Ny. Ratna Dewi',
        patientAge: 42,
        patientGender: 'Perempuan',
        patientBloodType: 'A+',
        patientAllergies: ['Penisilin', 'Sulfonamide'],
        complaint:
            'Tekanan darah tinggi tidak terkontrol, pusing, dan mual. '
            'Sudah mengonsumsi Amlodipine selama 3 minggu.',
        scheduledTime: 'Hari ini, 09:30 WIB',
        consultationType: 'Chat Dokter',
        status: ConsultationStatus.ongoing,
        startedAt: DateTime.now().subtract(const Duration(minutes: 15)),
      ),
    );

    // Session terjadwal: Tn. Hendra
    _sessions.add(
      ConsultationSession(
        sessionId: 'apt-d2',
        patientId: 'patient-hendra',
        patientName: 'Tn. Hendra Wijaya',
        patientAge: 50,
        patientGender: 'Laki-laki',
        patientBloodType: 'O+',
        patientAllergies: ['Aspirin'],
        complaint: 'Kontrol rutin pasca operasi katup jantung 6 bulan lalu.',
        scheduledTime: 'Hari ini, 14:00 WIB',
        consultationType: 'Video Call',
        status: ConsultationStatus.scheduled,
        startedAt: DateTime.now().add(const Duration(hours: 4)),
      ),
    );

    // Session terjadwal: Sdr. Kevin
    _sessions.add(
      ConsultationSession(
        sessionId: 'apt-d3',
        patientId: 'patient-kevin',
        patientName: 'Sdr. Kevin Pratama',
        patientAge: 27,
        patientGender: 'Laki-laki',
        patientBloodType: 'B+',
        patientAllergies: [],
        complaint: 'Detak jantung berdebar tidak teratur saat berolahraga.',
        scheduledTime: 'Hari ini, 15:30 WIB',
        consultationType: 'Chat Dokter',
        status: ConsultationStatus.scheduled,
        startedAt: DateTime.now().add(const Duration(hours: 6)),
      ),
    );

    // ── Chat awal sesi ──────────────────────────────────────────────────────
    _addMessage(
      ratnaSesId,
      'Selamat pagi Dok, tekanan darah saya masih tinggi dan sering pusing.',
      fromDoctor: false,
      sentAt: DateTime.now().subtract(const Duration(minutes: 14)),
    );
    _addMessage(
      ratnaSesId,
      'Selamat pagi Bu Ratna. Sudah berapa lama keluhan ini, dan apakah ada mual?',
      fromDoctor: true,
      sentAt: DateTime.now().subtract(const Duration(minutes: 13)),
    );
    _addMessage(
      ratnaSesId,
      'Sekitar 3 minggu, Dok. Mual muncul terutama pagi hari.',
      fromDoctor: false,
      sentAt: DateTime.now().subtract(const Duration(minutes: 12)),
    );

    // ── Vital records untuk Ny. Ratna Dewi ──────────────────────────────────
    _vitalRecords[ratnaPatientId] = [
      // Tekanan darah (7 entri terakhir)
      PatientVitalRecord(
        id: 'vr1',
        metricName: 'Tekanan Darah',
        value: 158,
        unit: 'mmHg',
        date: DateTime.now().subtract(const Duration(days: 1)),
        status: 'Kritis',
        secondaryValue: 98,
        note: 'Malam hari, setelah aktivitas',
      ),
      PatientVitalRecord(
        id: 'vr2',
        metricName: 'Tekanan Darah',
        value: 150,
        unit: 'mmHg',
        date: DateTime.now().subtract(const Duration(days: 3)),
        status: 'Perhatian',
        secondaryValue: 95,
        note: 'Pagi hari',
      ),
      PatientVitalRecord(
        id: 'vr3',
        metricName: 'Tekanan Darah',
        value: 145,
        unit: 'mmHg',
        date: DateTime.now().subtract(const Duration(days: 5)),
        status: 'Perhatian',
        secondaryValue: 92,
        note: 'Setelah istirahat',
      ),
      PatientVitalRecord(
        id: 'vr4',
        metricName: 'Tekanan Darah',
        value: 142,
        unit: 'mmHg',
        date: DateTime.now().subtract(const Duration(days: 7)),
        status: 'Perhatian',
        secondaryValue: 90,
        note: 'Pagi hari',
      ),
      PatientVitalRecord(
        id: 'vr5',
        metricName: 'Tekanan Darah',
        value: 138,
        unit: 'mmHg',
        date: DateTime.now().subtract(const Duration(days: 10)),
        status: 'Perhatian',
        secondaryValue: 88,
        note: 'Sebelum minum obat',
      ),
      PatientVitalRecord(
        id: 'vr6',
        metricName: 'Tekanan Darah',
        value: 130,
        unit: 'mmHg',
        date: DateTime.now().subtract(const Duration(days: 14)),
        status: 'Normal',
        secondaryValue: 85,
        note: 'Setelah istirahat cukup',
      ),
      PatientVitalRecord(
        id: 'vr7',
        metricName: 'Tekanan Darah',
        value: 128,
        unit: 'mmHg',
        date: DateTime.now().subtract(const Duration(days: 21)),
        status: 'Normal',
        secondaryValue: 82,
        note: 'Sebelum mulai obat Amlodipine',
      ),
      // Berat badan
      PatientVitalRecord(
        id: 'vr8',
        metricName: 'Berat Badan',
        value: 68.5,
        unit: 'kg',
        date: DateTime.now().subtract(const Duration(days: 2)),
        status: 'Normal',
        note: 'Pagi hari',
      ),
      PatientVitalRecord(
        id: 'vr9',
        metricName: 'Berat Badan',
        value: 68.8,
        unit: 'kg',
        date: DateTime.now().subtract(const Duration(days: 9)),
        status: 'Normal',
        note: 'Pagi hari',
      ),
      PatientVitalRecord(
        id: 'vr10',
        metricName: 'Berat Badan',
        value: 69.2,
        unit: 'kg',
        date: DateTime.now().subtract(const Duration(days: 16)),
        status: 'Normal',
        note: 'Pagi hari',
      ),
      // Gula darah
      PatientVitalRecord(
        id: 'vr11',
        metricName: 'Gula Darah',
        value: 115,
        unit: 'mg/dL',
        date: DateTime.now().subtract(const Duration(days: 2)),
        status: 'Normal',
        note: 'Puasa pagi',
      ),
      PatientVitalRecord(
        id: 'vr12',
        metricName: 'Gula Darah',
        value: 142,
        unit: 'mg/dL',
        date: DateTime.now().subtract(const Duration(days: 5)),
        status: 'Perhatian',
        note: '2 jam setelah makan',
      ),
      PatientVitalRecord(
        id: 'vr13',
        metricName: 'Gula Darah',
        value: 108,
        unit: 'mg/dL',
        date: DateTime.now().subtract(const Duration(days: 9)),
        status: 'Normal',
        note: 'Puasa pagi',
      ),
      // Detak jantung
      PatientVitalRecord(
        id: 'vr14',
        metricName: 'Detak Jantung',
        value: 88,
        unit: 'BPM',
        date: DateTime.now().subtract(const Duration(days: 1)),
        status: 'Normal',
        note: 'Istirahat',
      ),
      PatientVitalRecord(
        id: 'vr15',
        metricName: 'Detak Jantung',
        value: 94,
        unit: 'BPM',
        date: DateTime.now().subtract(const Duration(days: 4)),
        status: 'Perhatian',
        note: 'Setelah aktivitas ringan',
      ),
      // Suhu tubuh
      PatientVitalRecord(
        id: 'vr16',
        metricName: 'Suhu Tubuh',
        value: 36.8,
        unit: '°C',
        date: DateTime.now().subtract(const Duration(days: 1)),
        status: 'Normal',
        note: 'Pagi hari',
      ),
    ];

    // ── Medication records untuk Ny. Ratna Dewi ──────────────────────────────
    _medicationRecords[ratnaPatientId] = [
      // Obat aktif
      const PatientMedicationRecord(
        id: 'pmr1',
        name: 'Amlodipine',
        dose: '10 mg',
        frequency: '1x sehari',
        startDate: '20 Okt 2026',
        endDate: '20 Nov 2026',
        prescribedBy: 'dr. Rifki Al Sauqy, Sp.JP',
        indication: 'Hipertensi (antihipertensi)',
        isActive: true,
        color: Color(0xFF43A047),
      ),
      const PatientMedicationRecord(
        id: 'pmr2',
        name: 'Candesartan',
        dose: '8 mg',
        frequency: '1x sehari',
        startDate: '01 Nov 2026',
        endDate: '01 Des 2026',
        prescribedBy: 'dr. Susi Kartini, Sp.PD',
        indication: 'Hipertensi dengan risiko gagal jantung',
        isActive: true,
        color: Color(0xFF1E88E5),
      ),
      // Riwayat obat (tidak aktif)
      const PatientMedicationRecord(
        id: 'pmr3',
        name: 'Nifedipine',
        dose: '30 mg',
        frequency: '1x sehari',
        startDate: '10 Jul 2026',
        endDate: '10 Okt 2026',
        prescribedBy: 'dr. Susi Kartini, Sp.PD',
        indication: 'Hipertensi (diganti Amlodipine karena efek samping)',
        isActive: false,
        color: Color(0xFFFF8F00),
      ),
      const PatientMedicationRecord(
        id: 'pmr4',
        name: 'Hydrochlorothiazide',
        dose: '12.5 mg',
        frequency: '1x sehari',
        startDate: '05 Jan 2026',
        endDate: '05 Apr 2026',
        prescribedBy: 'dr. Bambang Santoso, Sp.JP',
        indication: 'Hipertensi ringan (dihentikan karena kadar kalium rendah)',
        isActive: false,
        color: Color(0xFF8E24AA),
      ),
      const PatientMedicationRecord(
        id: 'pmr5',
        name: 'Metoprolol',
        dose: '50 mg',
        frequency: '2x sehari',
        startDate: '15 Mar 2025',
        endDate: '15 Jun 2025',
        prescribedBy: 'dr. Bambang Santoso, Sp.JP',
        indication: 'Hipertensi + takikardia (dihentikan karena bradikardia)',
        isActive: false,
        color: Color(0xFFE53935),
      ),
    ];

    // ── Riwayat konsultasi Ny. Ratna Dewi ───────────────────────────────────
    _consultationHistory[ratnaPatientId] = [
      PastConsultationRecord(
        id: 'pcr1',
        doctorName: 'dr. Susi Kartini, Sp.PD',
        specialization: 'Spesialis Penyakit Dalam',
        hospital: 'RSUD Fatmawati',
        date: DateTime.now().subtract(const Duration(days: 14)),
        complaint:
            'Tekanan darah tidak terkontrol meski sudah konsumsi Nifedipine',
        diagnosis: 'Hipertensi Stage II – ganti obat ke Amlodipine',
        notes:
            'Disarankan pola diet rendah garam, olahraga ringan 30 menit/hari. '
            'Pantau tekanan darah harian. Rujuk ke Sp.JP bila tekanan tidak membaik.',
        prescribedMedications: [
          'Amlodipine 10 mg 1x sehari',
          'Candesartan 8 mg 1x sehari',
        ],
        followUpDate: DateTime.now().add(const Duration(days: 14)),
      ),
      PastConsultationRecord(
        id: 'pcr2',
        doctorName: 'dr. Bambang Santoso, Sp.JP',
        specialization: 'Spesialis Jantung & Pembuluh Darah',
        hospital: 'RS Jantung Harapan Kita',
        date: DateTime.now().subtract(const Duration(days: 45)),
        complaint: 'Palpitasi dan sesak napas saat naik tangga',
        diagnosis: 'Hipertensi dengan takikardia sinus – observasi',
        notes:
            'EKG: ritme sinus, tidak ada tanda iskemia. '
            'Disarankan Holter monitor 24 jam. Pemberian Metoprolol dihentikan karena bradikardia.',
        prescribedMedications: ['Nifedipine 30 mg 1x sehari (dilanjutkan)'],
      ),
      PastConsultationRecord(
        id: 'pcr3',
        doctorName: 'dr. Rina Hastuti, Sp.PD',
        specialization: 'Spesialis Penyakit Dalam',
        hospital: 'Klinik Sejahtera',
        date: DateTime.now().subtract(const Duration(days: 90)),
        complaint: 'Rutin kontrol hipertensi, pusing dan kelelahan',
        diagnosis: 'Hipertensi Stage I terkontrol sebagian',
        notes:
            'Lab: kadar kalium rendah (3.3 mEq/L) akibat HCT. Hentikan HCT. '
            'Lanjutkan dengan suplemen kalium dan ganti ke golongan CCB.',
        prescribedMedications: [
          'Suplemen Kalium (KSR) 600 mg 2x sehari',
          'Nifedipine 30 mg 1x sehari',
        ],
      ),
      PastConsultationRecord(
        id: 'pcr4',
        doctorName: 'dr. Rina Hastuti, Sp.PD',
        specialization: 'Spesialis Penyakit Dalam',
        hospital: 'Klinik Sejahtera',
        date: DateTime.now().subtract(const Duration(days: 180)),
        complaint:
            'Sakit kepala berulang, tengkuk kaku, diagnosis awal hipertensi',
        diagnosis: 'Hipertensi primer – mulai terapi farmakologis',
        notes:
            'TD: 162/105 mmHg. Mulai terapi antihipertensi. '
            'Anjuran perubahan gaya hidup: hentikan merokok, kurangi alkohol, diet DASH.',
        prescribedMedications: ['Hydrochlorothiazide 12.5 mg 1x sehari'],
      ),
    ];
  }

  ConsultationMessage _addMessage(
    String sessionId,
    String text, {
    required bool fromDoctor,
    DateTime? sentAt,
  }) {
    _messageCounter++;
    final message = ConsultationMessage(
      id: 'cmsg_$_messageCounter',
      sessionId: sessionId,
      text: text,
      fromDoctor: fromDoctor,
      sentAt: sentAt ?? DateTime.now(),
    );
    _messages.putIfAbsent(sessionId, () => []).add(message);
    return message;
  }

  // ── Sumber data: Supabase atau simulasi ────────────────────────────────────
  /// Client Supabase dengan JWT Firebase (wajib untuk RLS & RPC dokter).
  /// `null` berarti aplikasi memakai data simulasi lokal.
  SupabaseClient? get _db =>
      SupabaseConfig.firebaseAuthClient ?? SupabaseConfig.client;

  /// `true` bila data konsultasi berasal dari tabel di Supabase.
  bool get isRemote => _db != null;

  List<Map<String, dynamic>> _rows(Object? data) {
    if (data is! List) return const [];
    return data
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList(growable: false);
  }

  /// Urutan chat selalu dari pesan terlama ke terbaru, apa pun urutan
  /// yang dikembalikan server. `id` menjadi penentu saat waktu sama.
  List<ConsultationMessage> _sortedMessages(
    Iterable<ConsultationMessage> items,
  ) {
    final list = items.toList();
    list.sort((a, b) {
      final byTime = a.sentAt.compareTo(b.sentAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return list;
  }

  Map<String, dynamic> _row(Object? data) =>
      Map<String, dynamic>.from(data as Map);

  String? get _currentUid => AuthRepository.instance.currentUser?.id;

  // ── API Publik ─────────────────────────────────────────────────────────────

  /// Mulai sesi terjadwal: status menjadi berlangsung dan waktu mulai dicatat.
  Future<ConsultationSession> startSession(String sessionId) async {
    final db = _db;
    if (db != null) {
      await db.rpc<dynamic>(
        'doctor_start_consultation',
        params: {'p_session_id': sessionId},
      );
      final updated = await getSession(sessionId);
      if (updated == null) {
        throw StateError('Sesi tidak ditemukan: $sessionId');
      }
      return updated;
    }

    return SimulatedApi.run(() {
      final idx = _sessions.indexWhere((s) => s.sessionId == sessionId);
      if (idx == -1) throw StateError('Sesi tidak ditemukan: $sessionId');
      final current = _sessions[idx];
      if (current.status != ConsultationStatus.scheduled) {
        throw StateError('Hanya sesi terjadwal yang dapat dimulai.');
      }
      final updated = current.copyWith(
        status: ConsultationStatus.ongoing,
        startedAt: DateTime.now(),
      );
      _sessions[idx] = updated;
      return updated;
    });
  }

  /// Pesan chat sesi, urut dari yang terlama.
  Future<List<ConsultationMessage>> getMessages(String sessionId) async {
    final db = _db;
    if (db != null) {
      final data = await db
          .from('consultation_messages')
          .select()
          .eq('session_id', sessionId)
          .order('created_at')
          .order('id');
      return _sortedMessages(_rows(data).map(consultationMessageFromRow));
    }

    return SimulatedApi.run(
      () => _sortedMessages(_messages[sessionId] ?? const []),
    );
  }

  /// Kirim pesan dokter. Hanya diizinkan pada sesi yang sedang berlangsung.
  Future<ConsultationMessage> sendDoctorMessage(
    String sessionId,
    String text,
  ) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw ArgumentError('Pesan tidak boleh kosong.');

    final db = _db;
    if (db != null) {
      final uid = _currentUid;
      if (uid == null) {
        throw StateError('Sesi login tidak valid.');
      }
      final row = await db
          .from('consultation_messages')
          .insert({
            'session_id': sessionId,
            'sender_role': 'doctor',
            'sender_user_id': uid,
            'body': trimmed,
          })
          .select()
          .single();
      return consultationMessageFromRow(_row(row));
    }

    return SimulatedApi.run(() {
      final session = _sessions
          .where((s) => s.sessionId == sessionId)
          .firstOrNull;
      if (session == null) throw StateError('Sesi tidak ditemukan: $sessionId');
      if (session.status != ConsultationStatus.ongoing) {
        throw StateError('Chat hanya dapat dikirim saat sesi berlangsung.');
      }
      return _addMessage(sessionId, trimmed, fromDoctor: true);
    });
  }

  /// Balasan pasien otomatis (hanya untuk data simulasi).
  Future<ConsultationMessage?> simulatePatientReply(String sessionId) async {
    if (_db != null) return null;

    return SimulatedApi.run(() {
      final session = _sessions
          .where((s) => s.sessionId == sessionId)
          .firstOrNull;
      if (session == null || session.status != ConsultationStatus.ongoing) {
        return null;
      }
      return _addMessage(
        sessionId,
        'Baik Dok, terima kasih. Saya akan ikuti arahannya.',
        fromDoctor: false,
      );
    });
  }

  /// Ambil sesi berdasarkan sessionId.
  Future<ConsultationSession?> getSession(String sessionId) async {
    final db = _db;
    if (db != null) {
      final data = await db
          .from('consultation_sessions')
          .select()
          .eq('id', sessionId)
          .maybeSingle();
      return data == null ? null : consultationSessionFromRow(_row(data));
    }

    return SimulatedApi.run(
      () => _sessions.where((s) => s.sessionId == sessionId).firstOrNull,
    );
  }

  /// Sesi milik pasien yang sedang login (RLS membatasi ke dirinya).
  Future<List<ConsultationSession>> getMySessions() async {
    final db = _db;
    if (db == null) return const [];

    final data = await db
        .from('consultation_sessions')
        .select()
        .order('requested_at', ascending: false);
    return _rows(data).map(consultationSessionFromRow).toList();
  }

  /// Nama dokter untuk setiap sesi pasien, dipakai daftar Chat.
  ///
  /// Kunci: `sessionId`, nilai: nama dokter dari tabel `profiles`.
  Future<Map<String, String>> sessionDoctorNames() async {
    final db = _db;
    if (db == null) return const {};

    final rows = await db
        .from('consultation_sessions')
        .select('id, doctor_user_id');
    if (rows.isEmpty) return const {};

    final doctorIds = rows
        .map((r) => r['doctor_user_id'].toString())
        .toSet()
        .toList();
    final profiles = await db
        .from('profiles')
        .select('id, full_name')
        .inFilter('id', doctorIds);

    final nameById = {
      for (final p in profiles)
        p['id'].toString(): (p['full_name'] ?? '').toString(),
    };

    return {
      for (final r in rows)
        r['id'].toString():
            nameById[r['doctor_user_id'].toString()] ?? 'Dokter',
    };
  }

  /// Batalkan permintaan konsultasi yang belum ditanggapi dokter.
  Future<ConsultationSession?> cancelRequest(String sessionId) async {
    final db = _db;
    if (db == null) return null;

    final data = await db
        .from('consultation_sessions')
        .update({'status': 'cancelled'})
        .eq('id', sessionId)
        .select()
        .maybeSingle();
    return data == null ? null : consultationSessionFromRow(_row(data));
  }

  /// Kirim pesan dari sisi pasien. Hanya saat sesi berlangsung.
  Future<ConsultationMessage> sendPatientMessage(
    String sessionId,
    String text,
  ) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw ArgumentError('Pesan tidak boleh kosong.');

    final db = _db;
    if (db == null) {
      throw StateError('Chat pasien membutuhkan koneksi Supabase.');
    }
    final uid = _currentUid;
    if (uid == null) {
      throw StateError('Sesi login tidak valid.');
    }
    final row = await db
        .from('consultation_messages')
        .insert({
          'session_id': sessionId,
          'sender_role': 'patient',
          'sender_user_id': uid,
          'body': trimmed,
        })
        .select()
        .single();
    return consultationMessageFromRow(_row(row));
  }

  /// Ambil semua sesi untuk tampilan daftar dokter.
  Future<List<ConsultationSession>> getAllSessions() async {
    final db = _db;
    if (db != null) {
      final data = await db
          .from('consultation_sessions')
          .select()
          .order('requested_at', ascending: false);
      return _rows(data).map(consultationSessionFromRow).toList();
    }

    return SimulatedApi.run(() => List.unmodifiable(_sessions));
  }

  /// Tanggapi permintaan konsultasi (terima → terjadwal, tolak → ditolak).
  Future<ConsultationSession?> respondRequest(
    String sessionId, {
    required bool accept,
  }) async {
    final db = _db;
    if (db == null) return getSession(sessionId);

    await db.rpc<dynamic>(
      'doctor_respond_consultation',
      params: {'p_session_id': sessionId, 'p_accept': accept},
    );
    return getSession(sessionId);
  }

  /// Sesi aktif pasien (requested/scheduled/ongoing), bila ada.
  ///
  /// Dipakai untuk memastikan pasien hanya memiliki satu konsultasi aktif.
  Future<ConsultationSession?> findActiveSession() async {
    final sessions = await getMySessions();
    for (final session in sessions) {
      if (session.status == ConsultationStatus.requested ||
          session.status == ConsultationStatus.scheduled ||
          session.status == ConsultationStatus.ongoing) {
        return session;
      }
    }
    return null;
  }

  /// Jalankan pemeliharaan sesi: kirim pengingat sesi ≥4 jam dan tutup
  /// otomatis sesi `ongoing` yang sudah ≥5 jam.
  ///
  /// Fungsi database juga dijadwalkan lewat pg_cron; pemanggilan dari aplikasi
  /// bersifat best-effort agar sesi langsung tertutup saat layar dibuka.
  Future<void> runSessionMaintenance() async {
    final db = _db;
    if (db == null) return;
    try {
      await db.rpc<dynamic>('process_consultation_timeouts');
    } catch (error) {
      debugPrint('[ConsultationRepository] maintenance sesi gagal: $error');
    }
  }

  /// Ambil baris `doctor_profiles` (user_id + jadwal praktik) untuk dokter
  /// direktori. Menangani dokter baru dengan id `acc_<firebase_uid>`.
  Future<Map<String, dynamic>?> _doctorProfileRow(
    SupabaseClient db,
    String doctorDirectoryId,
  ) async {
    final row = await db
        .from('doctor_profiles')
        .select('user_id, practice_schedule')
        .eq('directory_doctor_id', doctorDirectoryId)
        .maybeSingle();
    if (row != null) return row;

    if (doctorDirectoryId.startsWith('acc_')) {
      final uidFromDirectory = doctorDirectoryId.substring(4);
      return db
          .from('doctor_profiles')
          .select('user_id, practice_schedule')
          .eq('user_id', uidFromDirectory)
          .maybeSingle();
    }
    return null;
  }

  /// Validasi apakah waktu sekarang berada dalam jam praktik dokter.
  ///
  /// Melempar [StateError] berisi pesan ramah bila di luar jam praktik.
  /// Jadwal kosong / belum diatur tidak menghalangi konsultasi.
  Future<void> ensureDoctorAvailableNow(String doctorDirectoryId) async {
    final db = _db;
    if (db == null) return;
    final row = await _doctorProfileRow(db, doctorDirectoryId);
    if (row == null) return;
    _ensureWithinPracticeHours(row['practice_schedule']);
  }

  void _ensureWithinPracticeHours(Object? rawSchedule) {
    final schedule = _scheduleFromJson(rawSchedule);
    if (schedule.isEmpty) return;

    final now = DateTime.now();
    final key = _scheduleKeyFor(now.weekday);
    final value = (schedule[key] ?? '').trim();
    if (value.isEmpty) return;

    final lower = value.toLowerCase();
    if (lower.contains('libur') || lower.contains('on call')) {
      throw StateError(
        'Dokter tidak menerima konsultasi pada hari ini ($key). '
        'Silakan ajukan konsultasi sesuai jadwal praktik dokter.',
      );
    }

    final range = _parseTimeRange(value);
    if (range == null) return;

    final minutes = now.hour * 60 + now.minute;
    if (minutes < range[0] || minutes > range[1]) {
      throw StateError(
        'Saat ini di luar jam praktik dokter. Jadwal $key: '
        '${_formatMinutes(range[0])}–${_formatMinutes(range[1])} WIB. '
        'Silakan ajukan konsultasi pada jam tersebut.',
      );
    }
  }

  static Map<String, String> _scheduleFromJson(Object? raw) {
    if (raw is! Map) return const {};
    return raw.map((key, value) => MapEntry(key.toString(), value.toString()));
  }

  static String _scheduleKeyFor(int weekday) {
    if (weekday <= 5) return 'Senin - Jumat';
    if (weekday == 6) return 'Sabtu';
    return 'Minggu';
  }

  static List<int>? _parseTimeRange(String value) {
    final matches = RegExp(r'(\d{1,2})[:.](\d{2})').allMatches(value).toList();
    if (matches.length < 2) return null;
    final startHour = int.tryParse(matches[0].group(1)!);
    final startMinute = int.tryParse(matches[0].group(2)!);
    final endHour = int.tryParse(matches[1].group(1)!);
    final endMinute = int.tryParse(matches[1].group(2)!);
    if (startHour == null ||
        startMinute == null ||
        endHour == null ||
        endMinute == null) {
      return null;
    }
    final start = startHour * 60 + startMinute;
    final end = endHour * 60 + endMinute;
    if (start < 0 || start >= 1440 || end <= start || end > 1440) return null;
    return [start, end];
  }

  static String _formatMinutes(int minutes) {
    final hour = (minutes ~/ 60).toString().padLeft(2, '0');
    final minute = (minutes % 60).toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  /// Buat permintaan konsultasi baru dari sisi pasien.
  ///
  /// Mengembalikan `null` bila aplikasi belum terhubung ke Supabase atau dokter
  /// belum ditautkan ke akun Firebase-nya (`doctor_profiles.directory_doctor_id`).
  Future<ConsultationSession?> createRequest({
    required String doctorDirectoryId,
    required String patientName,
    required String patientRelation,
    required String complaint,
    required String consultationType,
    int fee = 0,
  }) async {
    final db = _db;
    final uid = _currentUid;
    if (db == null || uid == null) return null;

    // Satu konsultasi aktif per pasien: harus diselesaikan/dibatalkan dulu.
    final active = await findActiveSession();
    if (active != null) {
      throw StateError(
        'Anda masih memiliki konsultasi berstatus ${active.status.label}. '
        'Selesaikan atau batalkan konsultasi tersebut sebelum memulai yang baru.',
      );
    }

    final doctorRow = await _doctorProfileRow(db, doctorDirectoryId);
    if (doctorRow == null) return null;

    // Tolak konsultasi di luar jam praktik yang diatur dokter.
    _ensureWithinPracticeHours(doctorRow['practice_schedule']);

    final doctorUid = doctorRow['user_id'].toString();
    return _createRequestFor(
      db: db,
      uid: uid,
      doctorUid: doctorUid,
      patientName: patientName,
      patientRelation: patientRelation,
      complaint: complaint,
      consultationType: consultationType,
      fee: fee,
    );
  }

  Future<ConsultationSession?> _createRequestFor({
    required SupabaseClient db,
    required String uid,
    required String doctorUid,
    required String patientName,
    required String patientRelation,
    required String complaint,
    required String consultationType,
    required int fee,
  }) async {
    // Data profil pasien; kegagalan di sini tidak menghalangi pembuatan sesi.
    int? age;
    String? gender;
    var bloodType = '-';
    List<String> allergies = const [];
    try {
      final profile = await db
          .from('profile_overview')
          .select('birth_date, gender, blood_type, allergies')
          .eq('id', uid)
          .maybeSingle();
      if (profile != null) {
        final birth = DateTime.tryParse(
          profile['birth_date']?.toString() ?? '',
        );
        if (birth != null) {
          final now = DateTime.now();
          age =
              now.year -
              birth.year -
              ((now.month < birth.month ||
                      (now.month == birth.month && now.day < birth.day))
                  ? 1
                  : 0);
        }
        gender = profile['gender']?.toString();
        bloodType = profile['blood_type']?.toString() ?? '-';
        final rawAllergies = profile['allergies'];
        if (rawAllergies is List) {
          allergies = rawAllergies.map((e) => e.toString()).toList();
        }
      }
    } catch (_) {
      // Abaikan: sesi tetap bisa dibuat dengan data minimal.
    }

    final row = await db
        .from('consultation_sessions')
        .insert({
          'doctor_user_id': doctorUid,
          'patient_user_id': uid,
          'patient_name': patientName,
          'patient_relation': patientRelation,
          'patient_age': age,
          'patient_gender': gender,
          'patient_blood_type': bloodType,
          'patient_allergies': allergies,
          'complaint': complaint,
          'consultation_type': consultationType == 'Video Call'
              ? 'video'
              : 'chat',
          'priority': 'routine',
          'status': 'requested',
          'fee': fee,
        })
        .select()
        .single();
    return consultationSessionFromRow(_row(row));
  }

  /// Serahkan resep ke admin rumah sakit (tabel `prescriptions`).
  Future<Map<String, dynamic>> submitPrescription({
    required String sessionId,
    required List<String> medications,
    String note = '',
  }) async {
    final db = _db;
    if (db == null) {
      throw StateError(
        'Resep ke admin membutuhkan koneksi Supabase yang aktif.',
      );
    }
    final data = await db.rpc<dynamic>(
      'doctor_submit_prescription',
      params: {
        'p_session_id': sessionId,
        'p_items': medications,
        'p_note': note,
      },
    );
    return _row(data);
  }

  /// Ambil vital records pasien, diurutkan terbaru dulu per metrik.
  Future<List<PatientVitalRecord>> getVitalRecords(String patientId) async {
    final db = _db;
    if (db != null) {
      final data = await db
          .from('patient_vital_records')
          .select()
          .eq('patient_user_id', patientId)
          .order('recorded_at', ascending: false);
      return _rows(data).map(vitalRecordFromRow).toList();
    }

    return SimulatedApi.run(() {
      final records = _vitalRecords[patientId] ?? [];
      final sorted = List<PatientVitalRecord>.from(records)
        ..sort((a, b) => b.date.compareTo(a.date));
      return sorted;
    });
  }

  /// Ambil rekam obat pasien.
  Future<List<PatientMedicationRecord>> getMedicationRecords(
    String patientId,
  ) async {
    final db = _db;
    if (db != null) {
      final data = await db.rpc<dynamic>(
        'doctor_patient_medications',
        params: {'p_patient_user_id': patientId},
      );
      final rows = _rows(data);
      return [
        for (var i = 0; i < rows.length; i++)
          patientMedicationFromRow(rows[i], index: i),
      ];
    }

    return SimulatedApi.run(
      () => List.unmodifiable(_medicationRecords[patientId] ?? []),
    );
  }

  /// Ambil riwayat konsultasi pasien dengan dokter lain.
  Future<List<PastConsultationRecord>> getConsultationHistory(
    String patientId, {
    String? excludeSessionId,
  }) async {
    final db = _db;
    if (db != null) {
      final data = await db.rpc<dynamic>(
        'doctor_patient_consultation_history',
        params: {
          'p_patient_user_id': patientId,
          'p_exclude_session_id': excludeSessionId,
        },
      );
      return _rows(data).map(pastConsultationFromRow).toList();
    }

    return SimulatedApi.run(() {
      final records = _consultationHistory[patientId] ?? [];
      final sorted = List<PastConsultationRecord>.from(records)
        ..sort((a, b) => b.date.compareTo(a.date));
      return sorted;
    });
  }

  /// Simpan catatan dokter dan perbarui status sesi.
  ///
  /// Saat terhubung ke Supabase, daftar obat tidak ikut disimpan di sesi;
  /// kirim lewat [submitPrescription] agar masuk ke alur verifikasi admin.
  Future<ConsultationSession> saveSessionNotes({
    required String sessionId,
    required String diagnosisSummary,
    required String doctorNotes,
    required List<String> prescribedMedications,
    bool complete = false,
  }) async {
    final db = _db;
    if (db != null) {
      final data = await db.rpc<dynamic>(
        'doctor_save_consultation_notes',
        params: {
          'p_session_id': sessionId,
          'p_diagnosis': diagnosisSummary,
          'p_notes': doctorNotes,
          'p_complete': complete,
        },
      );
      return consultationSessionFromRow(_row(data));
    }

    return SimulatedApi.run(() {
      final idx = _sessions.indexWhere((s) => s.sessionId == sessionId);
      if (idx == -1) throw StateError('Sesi tidak ditemukan: $sessionId');
      final updated = _sessions[idx].copyWith(
        diagnosisSummary: diagnosisSummary,
        doctorNotes: doctorNotes,
        prescribedMedications: prescribedMedications,
        status: complete ? ConsultationStatus.completed : _sessions[idx].status,
        completedAt: complete ? DateTime.now() : null,
      );
      _sessions[idx] = updated;
      return updated;
    });
  }

  /// Hitung ringkasan vital terkini per metrik (nilai terakhir per nama metrik).
  Future<Map<String, PatientVitalRecord>> getLatestVitals(
    String patientId,
  ) async {
    final db = _db;
    if (db != null) {
      final data = await db
          .from('patient_latest_vitals')
          .select()
          .eq('patient_user_id', patientId);
      final latest = <String, PatientVitalRecord>{};
      for (final record in _rows(data).map(vitalRecordFromRow)) {
        latest[record.metricName] = record;
      }
      return Map.unmodifiable(latest);
    }

    return SimulatedApi.run(() {
      final records = _vitalRecords[patientId] ?? [];
      final Map<String, PatientVitalRecord> latest = {};
      for (final r in records) {
        if (!latest.containsKey(r.metricName) ||
            r.date.isAfter(latest[r.metricName]!.date)) {
          latest[r.metricName] = r;
        }
      }
      return Map.unmodifiable(latest);
    });
  }

  /// Data kartu dashboard dokter (permintaan baru, sesi hari ini, statistik).
  Future<DoctorDashboardData> getDashboardData() async {
    final db = _db;
    if (db == null) {
      return SimulatedApi.run(() {
        final today = _sessions
            .where(
              (s) =>
                  s.status == ConsultationStatus.scheduled ||
                  s.status == ConsultationStatus.ongoing,
            )
            .toList();
        return DoctorDashboardData(
          isRemote: false,
          requests: const [],
          todaySessions: today,
          completedTotal: 18,
          queueFilled: 8,
          dailyQuota: 12,
          accepting: true,
        );
      });
    }

    final summary = _row(await db.rpc<dynamic>('doctor_dashboard_summary'));
    final sessions = await getAllSessions();

    int asInt(String key, int fallback) =>
        (summary[key] as num?)?.toInt() ?? fallback;

    return DoctorDashboardData(
      isRemote: true,
      requests: sessions.where((s) => s.isRequest).toList(),
      todaySessions: sessions
          .where(
            (s) =>
                s.status == ConsultationStatus.scheduled ||
                s.status == ConsultationStatus.ongoing,
          )
          .toList(),
      completedTotal: asInt('completed_total', 0),
      queueFilled: asInt('queue_filled', 0),
      dailyQuota: asInt('daily_quota', 12),
      accepting: summary['accepting_consultations'] as bool? ?? true,
    );
  }
}

/// Ringkasan data dashboard dokter.
class DoctorDashboardData {
  const DoctorDashboardData({
    required this.isRemote,
    required this.requests,
    required this.todaySessions,
    required this.completedTotal,
    required this.queueFilled,
    required this.dailyQuota,
    required this.accepting,
  });

  /// `true` bila data berasal dari Supabase.
  final bool isRemote;

  /// Sesi berstatus `requested` (permintaan yang belum ditanggapi).
  final List<ConsultationSession> requests;

  /// Sesi `scheduled` atau `ongoing`.
  final List<ConsultationSession> todaySessions;

  final int completedTotal;
  final int queueFilled;
  final int dailyQuota;
  final bool accepting;
}
