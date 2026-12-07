import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/core/widgets/app_dialogs.dart';
import 'package:Telehealth/core/widgets/doctor_avatar_image.dart';
import 'package:Telehealth/core/widgets/doctor_nav_bar.dart';
import 'package:Telehealth/core/widgets/role_badge.dart';
import 'package:Telehealth/data/models/doctor_profile.dart';
import 'package:Telehealth/data/models/doctor_review.dart';
import 'package:Telehealth/data/repositories/auth_repository.dart';
import 'package:Telehealth/data/repositories/doctor_profile_repository.dart';
import 'package:Telehealth/data/repositories/review_repository.dart';
import 'package:Telehealth/features/profile/presentation/pages/profile_password_page.dart';
import 'package:Telehealth/features/profile/presentation/pages/profile_photo_crop_page.dart';

/// Halaman profil dokter.
///
/// Menyajikan informasi kredensial, STR, jadwal praktik, preferensi konsultasi,
/// dan data simulasi dokter dengan kemampuan ubah data langsung.
class DoctorProfilePage extends StatefulWidget {
  const DoctorProfilePage({super.key, this.showNavBar = false});

  final bool showNavBar;

  @override
  State<DoctorProfilePage> createState() => _DoctorProfilePageState();
}

class _DoctorProfilePageState extends State<DoctorProfilePage> {
  // ── Info profil dokter (diperbarui melalui dialog edit) ────────────────────
  late String _name;
  late String _email;
  late String _phone;
  late String _specialization;
  late String _strNumber;
  late String _hospital;
  late int _experienceYears;
  late String _bio;
  late Map<String, String> _schedule;
  late bool _verified;

  // ── Ulasan pasien ───────────────────────────────────────────────────────────
  String _directoryDoctorId = '';
  List<DoctorReview> _reviews = const [];
  bool _loadingReviews = true;

  // ── Preferensi dokter ───────────────────────────────────────────────────────
  bool _notifNewPatient = true;
  bool _notifChatMessage = true;
  bool _acceptingConsultations = true;
  bool _autoSummarize = true;
  bool _savingAvatar = false;

  @override
  void initState() {
    super.initState();
    _loadDoctorData();
  }

  void _loadDoctorData() {
    _applyLocalProfile();
    _loadRemoteProfile();
  }

  /// Muat profil & preferensi dari Supabase bila tersedia.
  Future<void> _loadRemoteProfile() async {
    final repo = DoctorProfileRepository.instance;
    if (!repo.isRemote) return;

    try {
      final account = await repo.loadAccount();
      if (!mounted) return;
      if (account == null) return;

      setState(() {
        if (account.name.isNotEmpty) _name = account.name;
        if (account.email.isNotEmpty) _email = account.email;
        _phone = account.phone;
        _specialization = account.specialization;
        _strNumber = account.strNumber;
        _hospital = account.hospital;
        _experienceYears = account.experienceYears;
        _bio = account.bio;
        _schedule = Map.from(account.practiceSchedule);
        _verified = account.verified;
        _directoryDoctorId = account.directoryDoctorId;
        _acceptingConsultations = account.settings.acceptingConsultations;
        _notifNewPatient = account.settings.notifyNewRequest;
        _notifChatMessage = account.settings.notifyChatMessage;
        _autoSummarize = account.settings.autoSummarize;
      });

      // Selaraskan sesi lokal agar layar lain memakai data database.
      final user = AuthRepository.instance.currentUser;
      _loadReviews();

      if (user != null) {
        AuthRepository.instance.updateCurrentUser(
          user.copyWith(
            name: account.name.isEmpty ? null : account.name,
            doctorProfile: DoctorProfile(
              doctorId: account.directoryDoctorId,
              specialization: account.specialization,
              strNumber: account.strNumber,
              hospital: account.hospital,
              experienceYears: account.experienceYears,
              bio: account.bio,
              practiceSchedule: account.practiceSchedule,
              phone: account.phone,
              verified: account.verified,
            ),
          ),
        );
      }
    } catch (error) {
      debugPrint('[DoctorProfilePage] gagal memuat profil dokter: $error');
    }
  }

  void _applyLocalProfile() {
    final user = AuthRepository.instance.currentUser;
    final profile = user?.doctorProfile;

    _name = user?.name ?? '';
    _email = user?.email ?? '';
    _phone = profile?.phone ?? '';
    _specialization = profile?.specialization ?? '';
    _strNumber = profile?.strNumber ?? '';
    _hospital = profile?.hospital ?? '';
    _experienceYears = profile?.experienceYears ?? 0;
    _bio = profile?.bio ?? '';
    _schedule = profile != null && profile.practiceSchedule.isNotEmpty
        ? Map.from(profile.practiceSchedule)
        : const {};
    _verified = profile?.verified ?? false;
    _directoryDoctorId = profile?.doctorId ?? '';
  }

  /// Muat ulasan pasien untuk dokter ini dari database.
  Future<void> _loadReviews() async {
    final uid = AuthRepository.instance.currentUser?.id ?? '';
    final doctorId = _directoryDoctorId.isNotEmpty
        ? _directoryDoctorId
        : (uid.isNotEmpty ? 'acc_$uid' : '');
    if (doctorId.isEmpty) {
      if (mounted) setState(() => _loadingReviews = false);
      return;
    }
    try {
      final reviews = await ReviewRepository.instance.fetchForDoctor(doctorId);
      if (!mounted) return;
      setState(() {
        _reviews = reviews;
        _loadingReviews = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingReviews = false);
    }
  }

  double? get _averageRating {
    if (_reviews.isEmpty) return null;
    final total = _reviews.fold<int>(0, (sum, r) => sum + r.rating);
    return total / _reviews.length;
  }

  /// Teks pengganti agar profil yang belum diisi tidak tampak seperti data palsu.
  String _orDash(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? 'Belum diisi' : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      bottomNavigationBar: widget.showNavBar
          ? const DoctorNavBar(currentIndex: 2)
          : null,
      appBar: AppBar(
        title: const Text('Profil'),
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        actions: [
          const RoleBadge.doctor(),
          IconButton(
            key: const Key('appbar_edit_doctor_button'),
            icon: const Icon(Icons.edit),
            tooltip: 'Ubah Data Dokter',
            onPressed: _openEditProfileDialog,
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            _buildHeader(scheme),
            const SizedBox(height: 20),
            _buildCredentialsCard(scheme),
            const SizedBox(height: 20),
            _buildPracticeScheduleCard(scheme),
            const SizedBox(height: 20),
            _buildReviewsCard(scheme),
            const SizedBox(height: 20),
            _buildPreferenceCard(scheme),
            const SizedBox(height: 20),
            _buildMenuCard(scheme),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  // ── Header Profil Dokter ────────────────────────────────────────────────────
  Widget _buildHeader(ColorScheme scheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 36),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            scheme.primary,
            Color.lerp(scheme.primary, Colors.black, 0.28)!,
          ],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
        // Latar ilustrasi dokter. Digambar oleh BoxDecoration sehingga tidak
        // ikut menentukan ukuran/posisi konten di atasnya.
        image: DecorationImage(
          image: const AssetImage('assets/icons/BG dokter'),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          colorFilter: ColorFilter.mode(
            Colors.white.withValues(alpha: 0.22),
            BlendMode.dstIn,
          ),
          // Abaikan kegagalan muat agar header tetap tampil dengan gradient.
          onError: (error, stackTrace) {},
        ),
      ),
      child: Column(
        children: [
          Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: CircleAvatar(
                  radius: 52,
                  backgroundColor: Colors.white,
                  child: DoctorAvatarImage(
                    userId: AuthRepository.instance.currentUser?.id ?? '',
                    size: 84,
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const CircleAvatar(
                    radius: 12,
                    backgroundColor: Color(0xFF2E7D32),
                    child: Icon(Icons.check, size: 16, color: Colors.white),
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                child: GestureDetector(
                  onTap: _savingAvatar ? null : _changeAvatar,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.outlineVariant),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: _savingAvatar
                        ? const Padding(
                            padding: EdgeInsets.all(9),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.photo_camera_outlined,
                            size: 18,
                            color: scheme.primary,
                          ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            _name,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            _specialization.trim().isEmpty
                ? 'Spesialisasi belum diisi'
                : _specialization,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _email.trim().isEmpty ? 'Email belum diisi' : _email,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Colors.white60),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.medical_services, size: 14, color: Colors.white),
                    SizedBox(width: 6),
                    Text(
                      'Dokter Spesialis',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.greenAccent.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _verified ? Icons.verified : Icons.hourglass_top,
                      size: 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _verified
                          ? 'Kredensial Terverifikasi'
                          : 'Menunggu Verifikasi',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Shared card wrapper ─────────────────────────────────────────────────────
  Widget _sectionCard(
    ColorScheme scheme, {
    String? title,
    IconData? icon,
    Widget? trailing,
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(20),
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  _cardTitle(scheme, title, icon, trailing),
                  const SizedBox(height: 16),
                ],
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cardTitle(
    ColorScheme scheme,
    String title,
    IconData? icon, [
    Widget? trailing,
  ]) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 22, color: scheme.primary),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
        ),
        ?trailing,
      ],
    );
  }

  Widget _infoRow(
    ColorScheme scheme,
    IconData icon,
    String label,
    String value,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: scheme.primary),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Informasi Kredensial & Praktik Medis ─────────────────────────────────────
  Widget _buildCredentialsCard(ColorScheme scheme) {
    final rows = [
      (
        Icons.local_hospital_outlined,
        'Rumah Sakit Praktik',
        _orDash(_hospital),
      ),
      (
        Icons.workspace_premium_outlined,
        'Spesialisasi',
        _orDash(_specialization),
      ),
      (
        Icons.badge_outlined,
        'Nomor STR (Surat Tanda Registrasi)',
        _orDash(_strNumber),
      ),
      (
        Icons.history_edu_outlined,
        'Pengalaman Praktik Klinis',
        _experienceYears > 0 ? '$_experienceYears tahun' : 'Belum diisi',
      ),
      (Icons.phone_outlined, 'Nomor Telepon Praktik', _orDash(_phone)),
      (
        Icons.verified_user_outlined,
        'Status Verifikasi Kredensial',
        _verified ? 'Terverifikasi (Aktif)' : 'Dalam Proses Tinjau',
      ),
    ];

    return _sectionCard(
      scheme,
      title: 'Informasi Kredensial Dokter',
      icon: Icons.assignment_ind_outlined,
      trailing: TextButton.icon(
        key: const Key('edit_doctor_profile_button'),
        onPressed: _openEditProfileDialog,
        icon: const Icon(Icons.edit_note, size: 18),
        label: const Text('Ubah'),
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
      ),
      child: Column(
        children: [
          for (final r in rows) ...[
            _infoRow(scheme, r.$1, r.$2, r.$3),
            const Divider(height: 28),
          ],
          _infoRow(
            scheme,
            Icons.notes_rounded,
            'Bio & Keahlian Medis',
            _orDash(_bio),
          ),
        ],
      ),
    );
  }

  // ── Jadwal Praktik Dokter ───────────────────────────────────────────────────
  Widget _buildPracticeScheduleCard(ColorScheme scheme) {
    return _sectionCard(
      scheme,
      title: 'Jadwal Praktik & Konsultasi',
      icon: Icons.event_available_outlined,
      trailing: TextButton.icon(
        onPressed: _openEditScheduleDialog,
        icon: const Icon(Icons.schedule, size: 18),
        label: const Text('Atur'),
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
      ),
      child: Column(
        children: [
          if (_schedule.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Jadwal praktik belum diatur. Tekan "Atur" untuk menambahkan.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
            ),
          for (final entry in _schedule.entries)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(Icons.calendar_month, size: 20, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      entry.key,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: entry.value.toLowerCase().contains('libur')
                          ? Colors.grey.shade200
                          : scheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      entry.value,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: entry.value.toLowerCase().contains('libur')
                            ? Colors.grey.shade700
                            : scheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ── Ulasan Pasien ───────────────────────────────────────────────────────────
  Widget _buildReviewsCard(ColorScheme scheme) {
    final avg = _averageRating;
    return _sectionCard(
      scheme,
      title: 'Ulasan Pasien',
      icon: Icons.star_rounded,
      trailing: avg == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star_rounded, color: Colors.amber, size: 18),
                const SizedBox(width: 4),
                Text(
                  '${avg.toStringAsFixed(1)} (${_reviews.length})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
      child: _loadingReviews
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          : (_reviews.isEmpty
                ? Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.3,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Belum ada ulasan. Ulasan pasien muncul otomatis setelah '
                      'sesi konsultasi selesai dan dinilai.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final review in _reviews)
                        _buildReviewItem(scheme, review),
                    ],
                  )),
    );
  }

  Widget _buildReviewItem(ColorScheme scheme, DoctorReview review) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: scheme.primary.withValues(alpha: 0.12),
                child: Text(
                  review.initials,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  review.patientName.isEmpty ? 'Pasien' : review.patientName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                _formatReviewDate(review.createdAt),
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: List.generate(
              5,
              (i) => Icon(
                i < review.rating
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                color: Colors.amber,
                size: 15,
              ),
            ),
          ),
          if (review.comment.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              review.comment,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  String _formatReviewDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  // ── Preferensi Dokter ───────────────────────────────────────────────────────
  Widget _buildPreferenceCard(ColorScheme scheme) {
    const tilePadding = EdgeInsets.symmetric(horizontal: 20, vertical: 6);
    return _sectionCard(
      scheme,
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _cardTitle(
              scheme,
              'Preferensi Praktik & Pasien',
              Icons.tune_rounded,
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: tilePadding,
            secondary: Icon(
              Icons.mark_chat_unread_outlined,
              color: scheme.primary,
            ),
            title: const Text('Notifikasi Permintaan Baru'),
            subtitle: const Text(
              'Terima pengingat instan pasien ingin konsultasi',
            ),
            value: _notifNewPatient,
            onChanged: (v) => _updatePreference(
              () => _notifNewPatient = v,
              'Preferensi permintaan konsultasi disimpan',
            ),
          ),
          _divider(),
          SwitchListTile(
            contentPadding: tilePadding,
            secondary: Icon(Icons.chat_bubble_outline, color: scheme.primary),
            title: const Text('Notifikasi Pesan Chat'),
            subtitle: const Text('Ingatkan saat pasien membalas chat'),
            value: _notifChatMessage,
            onChanged: (v) => _updatePreference(
              () => _notifChatMessage = v,
              'Preferensi pesan chat disimpan',
            ),
          ),
          _divider(),
          SwitchListTile(
            contentPadding: tilePadding,
            secondary: Icon(
              Icons.online_prediction_rounded,
              color: scheme.primary,
            ),
            title: const Text('Status Menerima Pasien'),
            subtitle: const Text('Tampilkan status online pada antrean pasien'),
            value: _acceptingConsultations,
            onChanged: (v) => _updatePreference(
              () => _acceptingConsultations = v,
              'Status ketersediaan praktik disimpan',
            ),
          ),
          _divider(),
          SwitchListTile(
            contentPadding: tilePadding,
            secondary: Icon(Icons.auto_stories_outlined, color: scheme.primary),
            title: const Text('Auto-Ringkasan Sesi'),
            subtitle: const Text('Buat rangkuman medis otomatis setelah sesi'),
            value: _autoSummarize,
            onChanged: (v) => _updatePreference(
              () => _autoSummarize = v,
              'Preferensi rangkuman medis disimpan',
            ),
          ),
        ],
      ),
    );
  }

  // ── Menu & Pengaturan Akun Dokter ───────────────────────────────────────────
  Widget _buildMenuCard(ColorScheme scheme) {
    return _sectionCard(
      scheme,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          _menuItem(
            scheme,
            Icons.edit_outlined,
            'Ubah Data Profil Dokter',
            onTap: _openEditProfileDialog,
          ),
          _divider(),
          _menuItem(
            scheme,
            Icons.calendar_month_outlined,
            'Atur Jadwal Praktik',
            onTap: _openEditScheduleDialog,
          ),
          _divider(),
          _menuItem(
            scheme,
            Icons.lock_outline,
            'Ganti Password Akun',
            onTap: _openChangePassword,
          ),
          _divider(),
          _menuItem(
            scheme,
            Icons.medical_information_outlined,
            'Pedoman Praktik Telehealth',
            onTap: () => _showTelehealthGuidelines(),
          ),
          _divider(),
          _menuItem(
            scheme,
            Icons.info_outline,
            'Tentang Telehealth',
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'Telehealth',
              applicationVersion: '1.0.0',
              applicationLegalese: '© 2026 Telehealth. Hak Cipta Dilindungi.',
            ),
          ),
          _divider(),
          _menuItem(
            scheme,
            Icons.logout,
            'Keluar akun',
            color: scheme.error,
            onTap: _confirmLogout,
          ),
        ],
      ),
    );
  }

  Widget _menuItem(
    ColorScheme scheme,
    IconData icon,
    String label, {
    VoidCallback? onTap,
    Color? color,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      leading: Icon(icon, color: color ?? scheme.primary),
      title: Text(
        label,
        style: TextStyle(
          color: color ?? const Color(0xFF424242),
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: Icon(Icons.chevron_right, color: Colors.grey[400]),
      onTap: onTap,
    );
  }

  Widget _divider() => const Divider(height: 1, indent: 20, endIndent: 20);

  // ── Dialog Ubah Data Profil Dokter ──────────────────────────────────────────
  Future<void> _openEditProfileDialog() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _EditDoctorProfileDialog(
        initialName: _name,
        initialPhone: _phone,
        initialSpecialization: _specialization,
        initialHospital: _hospital,
        initialStr: _strNumber,
        initialExperience: _experienceYears,
        initialBio: _bio,
      ),
    );

    if (result != null && mounted) {
      final updatedName = result['name'] as String;
      final updatedPhone = result['phone'] as String;
      final updatedSpec = result['specialization'] as String;
      final updatedHospital = result['hospital'] as String;
      final updatedStr = result['strNumber'] as String;
      final updatedExp = result['experienceYears'] as int;
      final updatedBio = result['bio'] as String;

      setState(() {
        _name = updatedName;
        _phone = updatedPhone;
        _specialization = updatedSpec;
        _hospital = updatedHospital;
        _strNumber = updatedStr;
        _experienceYears = updatedExp;
        _bio = updatedBio;
      });

      // Simpan ke database lebih dulu, lalu beri tahu sesi lokal agar layar
      // lain (dashboard) memuat ulang data terbaru dari database.
      final saved = await _persistProfile();

      AuthRepository.instance.updateDoctorProfile(
        name: updatedName,
        phone: updatedPhone,
        specialization: updatedSpec,
        hospital: updatedHospital,
        strNumber: updatedStr,
        experienceYears: updatedExp,
        bio: updatedBio,
      );

      if (!mounted) return;
      showAppSnack(
        context,
        saved
            ? 'Data profil dokter berhasil diperbarui'
            : 'Profil tersimpan lokal, gagal sinkron database',
        success: saved,
      );
    }
  }

  // ── Dialog Atur Jadwal Praktik ──────────────────────────────────────────────
  Future<void> _openEditScheduleDialog() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => _EditDoctorScheduleDialog(initialSchedule: _schedule),
    );

    if (result != null && mounted) {
      setState(() {
        _schedule = result;
      });

      try {
        await DoctorProfileRepository.instance.saveSchedule(result);
      } catch (error) {
        if (mounted) {
          showAppSnack(
            context,
            'Jadwal tersimpan lokal, gagal sinkron database: $error',
            success: false,
          );
        }
        return;
      }

      AuthRepository.instance.updateDoctorProfile(practiceSchedule: result);

      if (!mounted) return;
      showAppSnack(context, 'Jadwal praktik dokter berhasil diperbarui');
    }
  }

  void _showTelehealthGuidelines() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pedoman Praktik Telehealth'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '1. Validasi Identitas Pasien',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                'Selalu pastikan identitas pasien sesuai sebelum memberikan '
                'anjuran atau resep elektronik.',
                style: TextStyle(fontSize: 13),
              ),
              SizedBox(height: 10),
              Text(
                '2. Kewaspadaan Tanda Bahaya (Red Flags)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                'Bila pasien menunjukkan kegawatdaruratan, arahkan segera ke IGD '
                'atau rumah sakit terdekat.',
                style: TextStyle(fontSize: 13),
              ),
              SizedBox(height: 10),
              Text(
                '3. Kerahasiaan Rekam Medis',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                'Data riwayat konsultasi pasien terlindungi oleh standar privasi '
                'dan kerahasiaan medis.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _updatePreference(VoidCallback apply, String message) async {
    setState(apply);
    final saved = await _saveSettings();
    if (!mounted) return;
    showAppSnack(
      context,
      saved ? message : 'Preferensi tersimpan lokal, gagal sinkron database',
      success: saved,
    );
  }

  Future<void> _openChangePassword() async {
    final accountId = AuthRepository.instance.currentUser?.id;
    if (accountId == null) {
      showAppSnack(
        context,
        'Silakan masuk kembali untuk mengganti password.',
        success: false,
      );
      return;
    }

    final changed = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => ProfilePasswordPage(accountId: accountId),
      ),
    );
    if (!mounted || changed != true) return;
    showAppSnack(
      context,
      'Password akun berhasil diganti. Gunakan password baru saat masuk berikutnya.',
      title: 'Berhasil',
    );
  }

  /// Pilih, potong, lalu unggah foto profil dokter.
  Future<void> _changeAvatar() async {
    final accountId = AuthRepository.instance.currentUser?.id;
    if (accountId == null || _savingAvatar) return;

    setState(() => _savingAvatar = true);
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (!mounted || photo == null) return;
      if (await photo.length() > DoctorProfileRepository.maxAvatarBytes) {
        throw const FormatException('Ukuran foto maksimal 5 MB.');
      }
      final original = await photo.readAsBytes();
      if (!mounted) return;
      final codec = await ui.instantiateImageCodecWithSize(
        await ui.ImmutableBuffer.fromUint8List(original),
        getTargetSize: (width, height) => width >= height
            ? ui.TargetImageSize(width: width > 800 ? 800 : width)
            : ui.TargetImageSize(height: height > 800 ? 800 : height),
      );
      final ui.Image image;
      try {
        image = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      final Uint8List? bytes;
      try {
        if (!mounted || AuthRepository.instance.currentUser?.id != accountId) {
          return;
        }
        final route = MaterialPageRoute<Uint8List>(
          builder: (_) => ProfilePhotoCropPage(image: image),
        );
        bytes = await Navigator.of(context, rootNavigator: true).push(route);
        await route.completed;
      } finally {
        image.dispose();
      }
      if (!mounted || bytes == null) return;
      await DoctorProfileRepository.instance.saveAvatar(bytes);
      if (!mounted) return;
      showAppSnack(
        context,
        'Foto profil dokter berhasil diperbarui.',
        title: 'Berhasil',
      );
    } on FormatException catch (error) {
      if (mounted) showAppSnack(context, error.message, success: false);
    } on StorageException catch (error) {
      if (!mounted) return;
      final message = switch (error.statusCode) {
        '401' || '403' => 'Akses penyimpanan ditolak. Silakan masuk kembali.',
        '404' => 'Penyimpanan foto profil belum tersedia.',
        '413' => 'Ukuran foto maksimal 5 MB.',
        _ => 'Foto profil gagal disimpan. Coba lagi.',
      };
      showAppSnack(context, message, success: false);
    } on StateError catch (error) {
      if (mounted) showAppSnack(context, error.message, success: false);
    } catch (_) {
      if (mounted) {
        showAppSnack(
          context,
          'Foto profil gagal disimpan. Coba lagi.',
          success: false,
        );
      }
    } finally {
      if (mounted) setState(() => _savingAvatar = false);
    }
  }

  Future<bool> _saveSettings() async {
    final repo = DoctorProfileRepository.instance;
    if (!repo.isRemote) return true;
    try {
      await repo.saveSettings(
        acceptingConsultations: _acceptingConsultations,
        notifyNewRequest: _notifNewPatient,
        notifyChatMessage: _notifChatMessage,
        autoSummarize: _autoSummarize,
        dailyQuota: 12,
      );
      return true;
    } catch (error) {
      debugPrint('[DoctorProfilePage] gagal menyimpan preferensi: $error');
      return false;
    }
  }

  /// Simpan profil dokter ke Supabase (bila terhubung).
  Future<bool> _persistProfile() async {
    final repo = DoctorProfileRepository.instance;
    if (!repo.isRemote) return true;
    try {
      await repo.saveProfile(
        name: _name,
        phone: _phone,
        specialization: _specialization,
        strNumber: _strNumber,
        hospital: _hospital,
        experienceYears: _experienceYears,
        bio: _bio,
        practiceSchedule: _schedule,
        directoryDoctorId:
            AuthRepository.instance.currentUser?.doctorProfile?.doctorId ?? '',
      );
      return true;
    } catch (error) {
      debugPrint('[DoctorProfilePage] gagal menyimpan profil: $error');
      return false;
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Keluar',
      message: 'Apakah Anda yakin ingin keluar?',
      confirmLabel: 'Keluar',
    );
    if (!confirmed || !mounted) return;
    showAppSnack(context, 'Berhasil keluar');
    await AuthRepository.instance.signOut();
    if (!mounted) return;
    context.goNamed(AppRoutes.loginName);
  }
}

/// Dialog stateful untuk ubah data dokter agar controller dikelola dengan aman.
InputDecoration _dialogDecoration({
  required String labelText,
  String? hintText,
  bool alignLabelWithHint = false,
  required Icon prefixIcon,
}) {
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    alignLabelWithHint: alignLabelWithHint,
    prefixIcon: prefixIcon,
    border: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
  );
}

ButtonStyle _dialogButtonShape(
  ButtonStyle Function({EdgeInsetsGeometry? padding, OutlinedBorder? shape})
  factory,
) {
  return factory(
    padding: const EdgeInsets.symmetric(vertical: 14),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );
}

Widget _dialogTitle(BuildContext context, String text, IconData icon) {
  final scheme = Theme.of(context).colorScheme;
  return Row(
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 22, color: scheme.primary),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
      ),
    ],
  );
}

class _EditDoctorProfileDialog extends StatefulWidget {
  const _EditDoctorProfileDialog({
    required this.initialName,
    required this.initialPhone,
    required this.initialSpecialization,
    required this.initialHospital,
    required this.initialStr,
    required this.initialExperience,
    required this.initialBio,
  });

  final String initialName;
  final String initialPhone;
  final String initialSpecialization;
  final String initialHospital;
  final String initialStr;
  final int initialExperience;
  final String initialBio;

  @override
  State<_EditDoctorProfileDialog> createState() =>
      _EditDoctorProfileDialogState();
}

class _EditDoctorProfileDialogState extends State<_EditDoctorProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _specCtrl;
  late final TextEditingController _hospitalCtrl;
  late final TextEditingController _strCtrl;
  late final TextEditingController _expCtrl;
  late final TextEditingController _bioCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
    _specCtrl = TextEditingController(text: widget.initialSpecialization);
    _hospitalCtrl = TextEditingController(text: widget.initialHospital);
    _strCtrl = TextEditingController(text: widget.initialStr);
    _expCtrl = TextEditingController(text: widget.initialExperience.toString());
    _bioCtrl = TextEditingController(text: widget.initialBio);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _specCtrl.dispose();
    _hospitalCtrl.dispose();
    _strCtrl.dispose();
    _expCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop({
        'name': _nameCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'specialization': _specCtrl.text.trim(),
        'hospital': _hospitalCtrl.text.trim(),
        'strNumber': _strCtrl.text.trim(),
        'experienceYears': int.parse(_expCtrl.text.trim()),
        'bio': _bioCtrl.text.trim(),
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(28, 28, 28, 8),
      contentPadding: const EdgeInsets.fromLTRB(28, 12, 28, 8),
      actionsPadding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
      title: _dialogTitle(context, 'Ubah Profil Dokter', Icons.edit_outlined),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('edit_doctor_name_field'),
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                decoration: _dialogDecoration(
                  labelText: 'Nama Lengkap & Gelar',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  if (value.isEmpty) return 'Nama dokter wajib diisi';
                  if (value.length < 3) return 'Nama minimal 3 karakter';
                  return null;
                },
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _specCtrl,
                textInputAction: TextInputAction.next,
                decoration: _dialogDecoration(
                  labelText: 'Spesialisasi Medis',
                  prefixIcon: Icon(Icons.workspace_premium_outlined),
                ),
                validator: (v) => v?.trim().isEmpty == true
                    ? 'Spesialisasi wajib diisi'
                    : null,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _hospitalCtrl,
                textInputAction: TextInputAction.next,
                decoration: _dialogDecoration(
                  labelText: 'Rumah Sakit / Faskes Praktik',
                  prefixIcon: Icon(Icons.local_hospital_outlined),
                ),
                validator: (v) => v?.trim().isEmpty == true
                    ? 'Rumah sakit wajib diisi'
                    : null,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _strCtrl,
                textInputAction: TextInputAction.next,
                decoration: _dialogDecoration(
                  labelText: 'Nomor STR',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (v) =>
                    v?.trim().isEmpty == true ? 'Nomor STR wajib diisi' : null,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _expCtrl,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: _dialogDecoration(
                  labelText: 'Pengalaman (Tahun)',
                  prefixIcon: Icon(Icons.history_edu_outlined),
                ),
                validator: (v) {
                  final val = int.tryParse(v?.trim() ?? '');
                  if (val == null || val < 0) return 'Masukkan angka valid';
                  return null;
                },
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: _dialogDecoration(
                  labelText: 'Nomor Telepon Praktik',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (v) {
                  final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                  if (digits.length < 9) return 'Nomor minimal 9 digit';
                  return null;
                },
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _bioCtrl,
                maxLines: 3,
                decoration: _dialogDecoration(
                  labelText: 'Bio & Ringkasan Keahlian',
                  alignLabelWithHint: true,
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
                validator: (v) =>
                    v?.trim().isEmpty == true ? 'Bio wajib diisi' : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: _dialogButtonShape(OutlinedButton.styleFrom),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Batal'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                key: const Key('save_doctor_profile_button'),
                style: _dialogButtonShape(FilledButton.styleFrom),
                onPressed: _submit,
                child: const Text('Simpan'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Rentang waktu praktik hasil pembacaan nilai jadwal tersimpan.
class _ScheduleRange {
  const _ScheduleRange(this.start, this.end, this.closed);

  final TimeOfDay start;
  final TimeOfDay end;
  final bool closed;
}

/// Dialog stateful untuk mengatur jadwal praktik memakai pemilih jam
/// (tanpa mengetik manual dari keyboard).
class _EditDoctorScheduleDialog extends StatefulWidget {
  const _EditDoctorScheduleDialog({required this.initialSchedule});

  final Map<String, String> initialSchedule;

  @override
  State<_EditDoctorScheduleDialog> createState() =>
      _EditDoctorScheduleDialogState();
}

class _EditDoctorScheduleDialogState extends State<_EditDoctorScheduleDialog> {
  static const String _weekdayKey = 'Senin - Jumat';
  static const String _saturdayKey = 'Sabtu';
  static const String _sundayKey = 'Minggu';

  late TimeOfDay _weekdayStart;
  late TimeOfDay _weekdayEnd;
  late bool _weekdayClosed;

  late TimeOfDay _saturdayStart;
  late TimeOfDay _saturdayEnd;
  late bool _saturdayClosed;

  late TimeOfDay _sundayStart;
  late TimeOfDay _sundayEnd;
  late bool _sundayClosed;

  String? _error;

  @override
  void initState() {
    super.initState();
    final weekday = _parseRange(
      widget.initialSchedule[_weekdayKey],
      const TimeOfDay(hour: 9, minute: 0),
      const TimeOfDay(hour: 15, minute: 0),
      defaultClosed: false,
    );
    _weekdayStart = weekday.start;
    _weekdayEnd = weekday.end;
    _weekdayClosed = weekday.closed;

    final saturday = _parseRange(
      widget.initialSchedule[_saturdayKey],
      const TimeOfDay(hour: 9, minute: 0),
      const TimeOfDay(hour: 12, minute: 0),
      defaultClosed: false,
    );
    _saturdayStart = saturday.start;
    _saturdayEnd = saturday.end;
    _saturdayClosed = saturday.closed;

    final sunday = _parseRange(
      widget.initialSchedule[_sundayKey],
      const TimeOfDay(hour: 9, minute: 0),
      const TimeOfDay(hour: 12, minute: 0),
      defaultClosed: true,
    );
    _sundayStart = sunday.start;
    _sundayEnd = sunday.end;
    _sundayClosed = sunday.closed;
  }

  _ScheduleRange _parseRange(
    String? value,
    TimeOfDay fallbackStart,
    TimeOfDay fallbackEnd, {
    required bool defaultClosed,
  }) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return _ScheduleRange(fallbackStart, fallbackEnd, defaultClosed);
    }
    final lower = raw.toLowerCase();
    if (lower.contains('libur') || lower.contains('on call')) {
      return _ScheduleRange(fallbackStart, fallbackEnd, true);
    }
    final parts = raw.split(RegExp(r'\s*-\s*'));
    final start = _parseTime(
      parts.isNotEmpty ? parts.first : '',
      fallbackStart,
    );
    final end = _parseTime(parts.length > 1 ? parts[1] : '', fallbackEnd);
    return _ScheduleRange(start, end, false);
  }

  TimeOfDay _parseTime(String value, TimeOfDay fallback) {
    final match = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(value);
    if (match == null) return fallback;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      return fallback;
    }
    return TimeOfDay(hour: hour, minute: minute);
  }

  String _format(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  bool _isValidRange(TimeOfDay start, TimeOfDay end) {
    return (start.hour * 60 + start.minute) < (end.hour * 60 + end.minute);
  }

  Future<void> _pickTime({
    required TimeOfDay initial,
    required String helpText,
    required ValueChanged<TimeOfDay> onPicked,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: helpText,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) onPicked(picked);
  }

  void _submit() {
    if (!_weekdayClosed && !_isValidRange(_weekdayStart, _weekdayEnd)) {
      setState(
        () => _error = 'Jam selesai "Senin - Jumat" harus setelah jam mulai.',
      );
      return;
    }
    if (!_saturdayClosed && !_isValidRange(_saturdayStart, _saturdayEnd)) {
      setState(() => _error = 'Jam selesai "Sabtu" harus setelah jam mulai.');
      return;
    }
    if (!_sundayClosed && !_isValidRange(_sundayStart, _sundayEnd)) {
      setState(() => _error = 'Jam selesai "Minggu" harus setelah jam mulai.');
      return;
    }

    Navigator.of(context).pop(<String, String>{
      _weekdayKey: _weekdayClosed
          ? 'Libur'
          : '${_format(_weekdayStart)} - ${_format(_weekdayEnd)}',
      _saturdayKey: _saturdayClosed
          ? 'Libur'
          : '${_format(_saturdayStart)} - ${_format(_saturdayEnd)}',
      _sundayKey: _sundayClosed
          ? 'Libur / On Call'
          : '${_format(_sundayStart)} - ${_format(_sundayEnd)}',
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(28, 28, 28, 8),
      contentPadding: const EdgeInsets.fromLTRB(28, 12, 28, 8),
      actionsPadding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
      title: _dialogTitle(
        context,
        'Atur Jadwal Praktik Dokter',
        Icons.schedule,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Pilih jam mulai dan selesai. Aktifkan "Libur" untuk hari tanpa '
              'praktik.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            _buildDayGroup(
              label: _weekdayKey,
              closed: _weekdayClosed,
              start: _weekdayStart,
              end: _weekdayEnd,
              onClosedChanged: (v) => setState(() => _weekdayClosed = v),
              onStartChanged: (v) => setState(() => _weekdayStart = v),
              onEndChanged: (v) => setState(() => _weekdayEnd = v),
            ),
            _buildDayGroup(
              label: _saturdayKey,
              closed: _saturdayClosed,
              start: _saturdayStart,
              end: _saturdayEnd,
              onClosedChanged: (v) => setState(() => _saturdayClosed = v),
              onStartChanged: (v) => setState(() => _saturdayStart = v),
              onEndChanged: (v) => setState(() => _saturdayEnd = v),
            ),
            _buildDayGroup(
              label: _sundayKey,
              closed: _sundayClosed,
              start: _sundayStart,
              end: _sundayEnd,
              onClosedChanged: (v) => setState(() => _sundayClosed = v),
              onStartChanged: (v) => setState(() => _sundayStart = v),
              onEndChanged: (v) => setState(() => _sundayEnd = v),
            ),
            if (_error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: _dialogButtonShape(OutlinedButton.styleFrom),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Batal'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                style: _dialogButtonShape(FilledButton.styleFrom),
                onPressed: _submit,
                child: const Text('Simpan'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDayGroup({
    required String label,
    required bool closed,
    required TimeOfDay start,
    required TimeOfDay end,
    required ValueChanged<bool> onClosedChanged,
    required ValueChanged<TimeOfDay> onStartChanged,
    required ValueChanged<TimeOfDay> onEndChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.calendar_month, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                'Libur',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(width: 2),
              Transform.scale(
                scale: 0.8,
                child: Switch(
                  value: closed,
                  onChanged: onClosedChanged,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _buildTimeField(
                  label: 'Mulai',
                  time: start,
                  enabled: !closed,
                  helpText: 'Jam mulai $label',
                  onPicked: onStartChanged,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: Colors.grey.shade500,
                ),
              ),
              Expanded(
                child: _buildTimeField(
                  label: 'Selesai',
                  time: end,
                  enabled: !closed,
                  helpText: 'Jam selesai $label',
                  onPicked: onEndChanged,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimeField({
    required String label,
    required TimeOfDay time,
    required bool enabled,
    required String helpText,
    required ValueChanged<TimeOfDay> onPicked,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: enabled
          ? () =>
                _pickTime(initial: time, helpText: helpText, onPicked: onPicked)
          : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: enabled
              ? scheme.surface
              : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: enabled
                ? scheme.outlineVariant
                : scheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.access_time_rounded,
              size: 16,
              color: enabled ? scheme.primary : Colors.grey.shade400,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    enabled ? _format(time) : '--:--',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: enabled ? scheme.onSurface : Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
