import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/core/widgets/app_dialogs.dart';
import 'package:Telehealth/core/widgets/doctor_avatar_image.dart';
import 'package:Telehealth/core/widgets/app_icon.dart';
import 'package:Telehealth/core/widgets/role_badge.dart';
import 'package:Telehealth/core/widgets/doctor_nav_bar.dart';
import 'package:Telehealth/core/widgets/doctor_notification_bell.dart';
import 'package:Telehealth/data/models/consultation_session.dart';
import 'package:Telehealth/data/models/doctor_profile.dart';
import 'package:Telehealth/data/repositories/auth_repository.dart';
import 'package:Telehealth/data/repositories/consultation_repository.dart';
import 'package:Telehealth/data/repositories/doctor_profile_repository.dart';
import 'package:Telehealth/data/repositories/review_repository.dart';

/// Model dummy permintaan konsultasi dari pasien.
class _ConsultationRequest {
  _ConsultationRequest({
    required this.id,
    required this.patientName,
    required this.age,
    required this.gender,
    required this.complaint,
    required this.requestedTime,
    required this.method,
    required this.priority,
    this.status = _RequestStatus.pending,
  });

  final String id;
  final String patientName;
  final int age;
  final String gender;
  final String complaint;
  final String requestedTime;
  final String method;
  final String priority;
  _RequestStatus status;
}

enum _RequestStatus { pending, accepted, rejected }

/// Model dummy jadwal konsultasi dokter yang sudah terkonfirmasi.
class _DoctorAppointment {
  const _DoctorAppointment({
    required this.id,
    required this.patientName,
    required this.time,
    required this.date,
    required this.consultationType,
    required this.statusLabel,
    required this.isActiveNow,
  });

  final String id;
  final String patientName;
  final String time;
  final String date;
  final String consultationType;
  final String statusLabel;
  final bool isActiveNow;
}

/// Profil dokter kosong sebagai fallback saat data belum tersedia.
const DoctorProfile _emptyDoctorProfile = DoctorProfile(
  doctorId: '',
  specialization: '',
  strNumber: '',
  hospital: '',
  experienceYears: 0,
  bio: '',
  practiceSchedule: {},
  phone: '',
  verified: false,
);

/// Halaman utama (dashboard) untuk dokter.
///
/// Menyajikan jadwal kerja dokter, statistik praktik, antrean pasien yang
/// meminta sesi konsultasi, dan jadwal sesi terkonfirmasi.
class DoctorDashboardPage extends StatefulWidget {
  const DoctorDashboardPage({super.key, this.showNavBar = false});

  final bool showNavBar;

  @override
  State<DoctorDashboardPage> createState() => _DoctorDashboardPageState();
}

class _DoctorDashboardPageState extends State<DoctorDashboardPage> {
  bool _isOnline = true;

  // ── Sumber data dashboard ──────────────────────────────────────────────────
  final _repo = ConsultationRepository.instance;

  /// Permintaan yang tampil. Diisi dari Supabase bila terhubung, selain itu
  /// dari data simulasi di bawah.
  List<_ConsultationRequest> _requests = [];

  /// Sesi hari ini (terjadwal / berlangsung).
  List<_DoctorAppointment> _confirmedAppointments = [];

  int _completedTotal = 18;
  int _queueFilled = 8;
  int _dailyQuota = 12;

  /// Nama akun dari tabel `profiles` (hasil edit profil dokter).
  String? _profileName;

  /// Profil dokter dari database (spesialisasi, RS, jadwal praktik).
  DoctorProfile? _accountProfile;

  /// Rata-rata rating & jumlah ulasan nyata dari pasien.
  double? _ratingAverage;
  int _ratingCount = 0;

  String get _ratingText =>
      _ratingAverage == null ? '—' : _ratingAverage!.toStringAsFixed(1);

  @override
  void initState() {
    super.initState();
    AuthRepository.instance.addListener(_onAuthChanged);
    _loadDashboard();
  }

  /// Muat ulang data saat profil dokter diperbarui dari halaman lain.
  void _onAuthChanged() {
    if (!mounted) return;
    _loadDashboard();
  }

  /// Ubah status praktik (Aktif / Istirahat) dan simpan ke database agar
  /// terlihat oleh pasien.
  Future<void> _toggleAvailability() async {
    final next = !_isOnline;
    setState(() => _isOnline = next);
    showAppSnack(
      context,
      next
          ? 'Status Anda sekarang: Aktif. Pasien dapat melihat Anda siap melayani.'
          : 'Status Anda sekarang: Istirahat. Pasien melihat Anda sedang beristirahat.',
    );
    try {
      await DoctorProfileRepository.instance.setAvailability(next);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isOnline = !next);
      showAppSnack(context, 'Gagal memperbarui status praktik', success: false);
    }
  }

  @override
  void dispose() {
    AuthRepository.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    try {
      // Tutup sesi yang melewati batas waktu & kirim pengingat sebelum memuat.
      await _repo.runSessionMaintenance();
      final data = await _repo.getDashboardData();
      String? profileName;
      DoctorProfile? accountProfile;
      double? ratingAverage;
      var ratingCount = 0;
      bool? acceptingConsultations;
      try {
        final account = await DoctorProfileRepository.instance.loadAccount();
        profileName = (account?.name.trim().isEmpty ?? true)
            ? null
            : account!.name.trim();
        if (account != null) {
          acceptingConsultations = account.settings.acceptingConsultations;
          accountProfile = DoctorProfile(
            doctorId: account.directoryDoctorId,
            specialization: account.specialization,
            strNumber: account.strNumber,
            hospital: account.hospital,
            experienceYears: account.experienceYears,
            bio: account.bio,
            practiceSchedule: account.practiceSchedule,
            phone: account.phone,
            verified: account.verified,
          );
          final uid = AuthRepository.instance.currentUser?.id ?? '';
          final directoryId = account.directoryDoctorId.isNotEmpty
              ? account.directoryDoctorId
              : (uid.isNotEmpty ? 'acc_$uid' : '');
          if (directoryId.isNotEmpty) {
            try {
              final reviews = await ReviewRepository.instance.fetchForDoctor(
                directoryId,
              );
              if (reviews.isNotEmpty) {
                final total = reviews.fold<int>(0, (s, r) => s + r.rating);
                ratingAverage = total / reviews.length;
                ratingCount = reviews.length;
              }
            } catch (_) {
              // Rating opsional; dashboard tetap tampil tanpa nilai.
            }
          }
        }
      } catch (_) {
        // Nama & profil dari sesi lokal tetap dipakai bila gagal.
      }
      if (!mounted) return;
      setState(() {
        _completedTotal = data.completedTotal;
        _queueFilled = data.queueFilled;
        _dailyQuota = data.dailyQuota;
        _profileName = profileName;
        _accountProfile = accountProfile;
        _ratingAverage = ratingAverage;
        _ratingCount = ratingCount;
        _isOnline = acceptingConsultations ?? _isOnline;
        _requests = data.isRemote
            ? data.requests.map(_requestFromSession).toList()
            : _demoRequests();
        _confirmedAppointments = data.isRemote
            ? data.todaySessions.map(_appointmentFromSession).toList()
            : _demoAppointments();
      });
    } catch (error) {
      if (!mounted) return;
      showAppSnack(
        context,
        'Gagal memuat data dashboard: $error',
        success: false,
      );
    }
  }

  _ConsultationRequest _requestFromSession(ConsultationSession session) {
    return _ConsultationRequest(
      id: session.sessionId,
      patientName: session.patientName,
      age: session.patientAge,
      gender: session.patientGender,
      complaint: session.complaint,
      requestedTime: session.scheduledTime,
      method: session.consultationType,
      priority: switch (session.priority) {
        'high' => 'Prioritas Tinggi',
        'medium' => 'Prioritas Sedang',
        _ => 'Rutin',
      },
    );
  }

  _DoctorAppointment _appointmentFromSession(ConsultationSession session) {
    final parts = session.scheduledTime.split(', ');
    return _DoctorAppointment(
      id: session.sessionId,
      patientName: session.patientAge > 0
          ? '${session.patientName} (${session.patientAge} th)'
          : session.patientName,
      time: parts.length > 1 ? parts.last : session.scheduledTime,
      date: parts.length > 1 ? parts.first : 'Hari ini',
      consultationType: session.consultationType,
      statusLabel: session.status == ConsultationStatus.ongoing
          ? 'Sedang Berlangsung'
          : 'Mendatang',
      isActiveNow: session.status == ConsultationStatus.ongoing,
    );
  }

  // ── Data simulasi (dipakai bila Supabase belum dikonfigurasi) ──────────────
  List<_ConsultationRequest> _demoRequests() => [
    _ConsultationRequest(
      id: 'req-1',
      patientName: 'Budi Santoso',
      age: 48,
      gender: 'Laki-laki',
      complaint:
          'Nyeri dada sebelah kiri tembus ke punggung setelah menaiki tangga dan napas terasa berat.',
      requestedTime: 'Hari ini, 10:30 WIB',
      method: 'Chat Online',
      priority: 'Prioritas Tinggi',
    ),
    _ConsultationRequest(
      id: 'req-2',
      patientName: 'Siti Aminah',
      age: 35,
      gender: 'Perempuan',
      complaint:
          'Evaluasi hasil rekam EKG dan tekanan darah mingguan setelah 2 minggu mengonsumsi obat antihipertensi.',
      requestedTime: 'Hari ini, 11:15 WIB',
      method: 'Video Call',
      priority: 'Rutin',
    ),
    _ConsultationRequest(
      id: 'req-3',
      patientName: 'Rudi Hermawan',
      age: 52,
      gender: 'Laki-laki',
      complaint:
          'Detak jantung berdebar cepat (palpitasi) mendadak di malam hari disertai rasa cemas.',
      requestedTime: 'Hari ini, 13:00 WIB',
      method: 'Chat Online',
      priority: 'Prioritas Sedang',
    ),
    _ConsultationRequest(
      id: 'req-4',
      patientName: 'Dewi Lestari',
      age: 29,
      gender: 'Perempuan',
      complaint:
          'Pemeriksaan rujukan lanjutan nyeri ulu hati dan riwayat aritmia ringan.',
      requestedTime: 'Hari ini, 14:15 WIB',
      method: 'Chat Online',
      priority: 'Rutin',
    ),
  ];

  List<_DoctorAppointment> _demoAppointments() => [
    const _DoctorAppointment(
      id: 'apt-d1',
      patientName: 'Ny. Ratna Dewi (42 th)',
      time: '09:30 WIB',
      date: 'Hari ini',
      consultationType: 'Chat Dokter',
      statusLabel: 'Sedang Berlangsung',
      isActiveNow: true,
    ),
    const _DoctorAppointment(
      id: 'apt-d2',
      patientName: 'Tn. Hendra Wijaya (50 th)',
      time: '14:00 WIB',
      date: 'Hari ini',
      consultationType: 'Video Call',
      statusLabel: 'Mendatang',
      isActiveNow: false,
    ),
    const _DoctorAppointment(
      id: 'apt-d3',
      patientName: 'Sdr. Kevin Pratama (27 th)',
      time: '15:30 WIB',
      date: 'Hari ini',
      consultationType: 'Chat Dokter',
      statusLabel: 'Mendatang',
      isActiveNow: false,
    ),
  ];

  Future<void> _acceptRequest(_ConsultationRequest request) async {
    if (_repo.isRemote) {
      try {
        await _repo.respondRequest(request.id, accept: true);
        await _loadDashboard();
      } catch (error) {
        if (!mounted) return;
        showAppSnack(
          context,
          'Gagal menerima permintaan: $error',
          success: false,
        );
        return;
      }
    } else {
      setState(() => request.status = _RequestStatus.accepted);
    }
    if (!mounted) return;
    showAppSnack(
      context,
      'Permintaan konsultasi dari ${request.patientName} diterima. Sesi telah dijadwalkan.',
    );
  }

  Future<void> _rejectRequest(_ConsultationRequest request) async {
    if (_repo.isRemote) {
      try {
        await _repo.respondRequest(request.id, accept: false);
        await _loadDashboard();
      } catch (error) {
        if (!mounted) return;
        showAppSnack(
          context,
          'Gagal menolak permintaan: $error',
          success: false,
        );
        return;
      }
    } else {
      setState(() => request.status = _RequestStatus.rejected);
    }
    if (!mounted) return;
    showAppSnack(
      context,
      'Permintaan konsultasi dari ${request.patientName} ditolak.',
      success: false,
    );
  }

  void _goToProfile() {
    context.goNamed(AppRoutes.doctorProfileName);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = AuthRepository.instance.currentUser;
    final profile =
        _accountProfile ?? user?.doctorProfile ?? _emptyDoctorProfile;

    final pendingRequests = _requests
        .where((r) => r.status == _RequestStatus.pending)
        .toList();

    return Scaffold(
      bottomNavigationBar: widget.showNavBar
          ? const DoctorNavBar(currentIndex: 0)
          : null,
      appBar: AppBar(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Portal Dokter',
              style: TextStyle(fontSize: 12, color: Colors.white70),
            ),
            Text(
              _profileName ?? user?.name ?? 'Dokter',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          const RoleBadge.doctor(size: 26),
          // Toggle Online Status
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: InkWell(
              onTap: _toggleAvailability,
              borderRadius: BorderRadius.circular(20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _isOnline
                          ? Colors.greenAccent
                          : Colors.orangeAccent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _isOnline ? 'Aktif' : 'Istirahat',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
          DoctorNotificationBell(
            onTap: () => context.pushNamed(AppRoutes.doctorNotificationsName),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              onTap: _goToProfile,
              child: CircleAvatar(
                radius: 17,
                backgroundColor: Colors.white,
                child: DoctorAvatarImage(
                  userId: AuthRepository.instance.currentUser?.id ?? '',
                  size: 26,
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadDashboard();
          if (!mounted) return;
          showAppSnack(context, 'Data dashboard diperbarui');
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 1. Banner Dokter & Ringkasan Statistik ────────────────────
              _buildDoctorHeaderCard(
                scheme,
                _profileName ?? user?.name,
                profile,
              ),
              const SizedBox(height: 16),

              // ── 2. Jadwal Kerja Dokter ────────────────────────────────────
              _buildSectionTitle(
                context,
                title: 'Jadwal Praktik',
                iconFile: 'appointment',
                actionLabel: 'Lihat',
                onAction: () => _showWeeklyScheduleModal(context, profile),
              ),
              const SizedBox(height: 8),
              _buildWorkScheduleCard(scheme, profile),
              const SizedBox(height: 20),

              // ── 3. Daftar Pasien yang Meminta Sesi Konsultasi ─────────────
              _buildSectionTitle(
                context,
                title: 'Permintaan Konsultasi',
                iconFile: 'request',
                badgeCount: pendingRequests.length,
              ),
              const SizedBox(height: 8),
              _buildConsultationRequestsSection(scheme, pendingRequests),
              const SizedBox(height: 20),

              // ── 4. Sesi Konsultasi Terkonfirmasi / Hari Ini ───────────────
              _buildSectionTitle(context, title: 'Sesi Hari Ini'),
              const SizedBox(height: 8),
              _buildConfirmedScheduleList(scheme),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }

  String _profileSubtitle(DoctorProfile profile) {
    final parts = [
      profile.specialization.trim(),
      profile.hospital.trim(),
    ].where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? 'Info profil belum dilengkapi' : parts.join(' • ');
  }

  // ── Header Banner Dokter & Ringkasan Statistik ──────────────────────────────
  Widget _buildDoctorHeaderCard(
    ColorScheme scheme,
    String? name,
    DoctorProfile profile,
  ) {
    final pendingCount = _requests
        .where((r) => r.status == _RequestStatus.pending)
        .length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary,
            Color.lerp(scheme.primary, Colors.black, 0.3)!,
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DoctorAvatarImage(
                userId: AuthRepository.instance.currentUser?.id ?? '',
                size: 44,
                fallbackIcon: Icons.medical_services_rounded,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name ?? 'Dokter',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _profileSubtitle(profile),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(color: Colors.white24, height: 24),
          // Baris Statistik Cepat
          Row(
            children: [
              _buildStatCol('Permintaan', '$pendingCount', iconFile: 'request'),
              _buildStatDivider(),
              _buildStatCol(
                'Hari Ini',
                '${_confirmedAppointments.length}',
                iconFile: 'appointment',
              ),
              _buildStatDivider(),
              _buildStatCol('Selesai', '$_completedTotal', iconFile: 'finish'),
              _buildStatDivider(),
              _buildStatCol(
                _ratingCount > 0 ? 'Rating ($_ratingCount)' : 'Rating',
                _ratingText,
                iconFile: 'rating',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatCol(String label, String value, {String? iconFile}) {
    return Expanded(
      child: Column(
        children: [
          if (iconFile != null) ...[
            AppIcon(iconFile, size: 24),
            const SizedBox(height: 4),
          ],
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 10),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStatDivider() {
    return Container(width: 1, height: 26, color: Colors.white24);
  }

  // ── Section Title Helper ────────────────────────────────────────────────────
  Widget _buildSectionTitle(
    BuildContext context, {
    required String title,
    String? iconFile,
    int? badgeCount,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              if (iconFile != null) ...[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: AppIcon(iconFile, size: 18),
                ),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (badgeCount != null && badgeCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.shade600,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  actionLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: scheme.primary,
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ── Jadwal Kerja Dokter ─────────────────────────────────────────────────────

  /// Kunci jadwal yang berlaku untuk hari ini.
  String _todayScheduleKey() {
    final weekday = DateTime.now().weekday;
    if (weekday <= 5) return 'Senin - Jumat';
    if (weekday == 6) return 'Sabtu';
    return 'Minggu';
  }

  /// Label jadwal praktik hari ini ("HH:MM - HH:MM", "Libur hari ini",
  /// atau kosong bila belum diatur).
  String _todayScheduleLabel(DoctorProfile profile) {
    final raw = (profile.practiceSchedule[_todayScheduleKey()] ?? '').trim();
    if (raw.isEmpty) return '';
    final lower = raw.toLowerCase();
    if (lower.contains('libur') || lower.contains('on call')) {
      return 'Libur hari ini';
    }
    return raw;
  }

  Widget _buildWorkScheduleCard(ColorScheme scheme, DoctorProfile profile) {
    final scheduleToday = _todayScheduleLabel(profile);
    final isOff = scheduleToday.contains('Libur');
    final filled = _queueFilled;
    final quota = _dailyQuota > 0 ? _dailyQuota : 12;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon('appointment', size: 30),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Praktik Hari Ini',
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      scheduleToday.isEmpty
                          ? 'Jadwal belum diatur'
                          : (isOff ? scheduleToday : '$scheduleToday WIB'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: (_isOnline ? Colors.green : Colors.orange).withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _isOnline ? 'Bertugas' : 'Istirahat',
                  style: TextStyle(
                    color: _isOnline ? Colors.green : Colors.orange.shade800,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              AppIcon('hospital', size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  profile.hospital.trim().isEmpty
                      ? 'Rumah sakit belum diisi'
                      : profile.hospital,
                  style: const TextStyle(fontSize: 13, color: Colors.black87),
                ),
              ),
            ],
          ),
          const Divider(height: 32),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Antrean',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ),
              Text(
                '$filled / $quota pasien',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: filled / quota,
              minHeight: 8,
              backgroundColor: Colors.grey.shade200,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => _showWeeklyScheduleModal(context, profile),
            icon: const Icon(Icons.calendar_today, size: 16),
            label: const Text('Jadwal Mingguan'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardDecoration(ColorScheme scheme, {Color? borderColor}) {
    return BoxDecoration(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: borderColor ?? scheme.outlineVariant),
    );
  }

  // ── Modal Jadwal Mingguan Dokter ────────────────────────────────────────────
  void _showWeeklyScheduleModal(BuildContext context, DoctorProfile profile) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Jadwal Praktik Dokter Mingguan',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const Divider(),
            if (profile.practiceSchedule.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Jadwal praktik belum diatur.'),
              ),
            ...profile.practiceSchedule.entries.map(
              (e) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.event_note, size: 20, color: Colors.blue),
                    const SizedBox(width: 12),
                    Text(
                      e.key,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: e.value.toLowerCase().contains('libur')
                            ? Colors.grey.shade100
                            : Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        e.value,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: e.value.toLowerCase().contains('libur')
                              ? Colors.grey.shade700
                              : Colors.blue.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                _goToProfile();
              },
              icon: const Icon(Icons.edit, size: 16),
              label: const Text('Atur Jadwal di Halaman Profil'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Permintaan Sesi Konsultasi Pasien ────────────────────────────────────────
  Widget _buildConsultationRequestsSection(
    ColorScheme scheme,
    List<_ConsultationRequest> pendingRequests,
  ) {
    if (pendingRequests.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
        decoration: _cardDecoration(scheme),
        child: Column(
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 44,
              color: Colors.green.shade400,
            ),
            const SizedBox(height: 12),
            const Text(
              'Tidak ada permintaan baru',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ],
        ),
      );
    }

    return Column(
      children: pendingRequests.map((req) {
        final isHighPriority = req.priority == 'Prioritas Tinggi';
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(20),
          decoration: _cardDecoration(
            scheme,
            borderColor: isHighPriority
                ? Colors.red.withValues(alpha: 0.35)
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppIcon('request', size: 32, fallback: Icons.person),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          req.patientName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${req.age} th • ${req.gender}',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isHighPriority)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Prioritas',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  req.complaint,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF263238),
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '${req.method} • ${req.requestedTime}',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _rejectRequest(req),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: scheme.error,
                        side: BorderSide(
                          color: scheme.error.withValues(alpha: 0.5),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Tolak'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _acceptRequest(req),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Terima'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  // ── Sesi Konsultasi Terkonfirmasi / Hari Ini ─────────────────────────────────
  Widget _buildConfirmedScheduleList(ColorScheme scheme) {
    return SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _confirmedAppointments.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final apt = _confirmedAppointments[i];
          final statusColor = apt.isActiveNow
              ? const Color(0xFF2E7D32)
              : scheme.onSurfaceVariant;

          return Container(
            width: 260,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AppIcon('Pasien', size: 30, fallback: Icons.person),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        apt.patientName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        apt.statusLabel,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  apt.consultationType,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${apt.date}, ${apt.time}',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => context.pushNamed(
                        AppRoutes.doctorConsultationName,
                        pathParameters: {'sessionId': apt.id},
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          apt.isActiveNow ? 'Mulai Chat' : 'Detail',
                          style: TextStyle(
                            color: scheme.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
