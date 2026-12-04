import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/core/widgets/app_dialogs.dart';
import 'package:Telehealth/core/widgets/patient_assistant_shortcut.dart';
import 'package:Telehealth/core/widgets/patient_nav_bar.dart';
import 'package:Telehealth/core/widgets/role_badge.dart';
import 'package:Telehealth/data/repositories/auth_repository.dart';
import 'package:Telehealth/data/repositories/patient_profile_repository.dart';
import 'package:Telehealth/data/repositories/patient_notification_preferences.dart';
import 'package:Telehealth/features/profile/presentation/pages/profile_help_page.dart';
import 'package:Telehealth/features/profile/presentation/pages/profile_password_page.dart';
import 'package:Telehealth/features/profile/presentation/pages/profile_photo_crop_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, this.showNavBar = false});

  final bool showNavBar;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> with WidgetsBindingObserver {
  // ── Info pengguna (dapat diubah lewat dialog edit) ──────────────────────
  String _name = 'ItuDia';
  String _email = 'ItuDia@gmail.com';
  String _phone = '';
  DateTime? _birthDate;
  String _gender = '';
  String _address = '';
  Uint8List? _avatar;
  bool _savingAvatar = false;

  // ── Preferensi ──────────────────────────────────────────────────────────────
  final _notifications = PatientNotificationPreferences.instance;
  bool _notifEnabled = false;
  bool _chatReminder = false;
  bool _savingPreferences = false;

  @override
  void initState() {
    super.initState();
    final user = AuthRepository.instance.currentUser;
    if (user != null) {
      _name = user.name;
      _email = user.email;
    }
    _loadProfile();
    _loadAvatar();
    WidgetsBinding.instance.addObserver(this);
    _loadNotificationPreferences();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_savingPreferences) {
      _loadNotificationPreferences();
    }
  }

  Future<void> _loadNotificationPreferences() async {
    final uid = AuthRepository.instance.currentUser?.id;
    if (uid == null || !_notifications.supported) return;
    try {
      final allowed = await _notifications.permission();
      final general = allowed && await _notifications.enabled(uid, chat: false);
      final chat = allowed && await _notifications.enabled(uid, chat: true);
      if (!mounted ||
          _savingPreferences ||
          AuthRepository.instance.currentUser?.id != uid)
        return;
      setState(() {
        _notifEnabled = general;
        _chatReminder = chat;
      });
    } catch (_) {
      // Leave the current switches unchanged if device settings cannot be read.
    }
  }

  Future<void> _loadAvatar() async {
    final accountId = AuthRepository.instance.currentUser?.id;
    try {
      final avatar = await PatientProfileRepository.instance.loadAvatar();
      if (!mounted ||
          _avatar != null ||
          AuthRepository.instance.currentUser?.id != accountId)
        return;
      setState(() => _avatar = avatar);
    } catch (_) {
      // The default avatar remains visible if storage is unavailable.
    }
  }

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
      if (await photo.length() > PatientProfileRepository.maxAvatarBytes) {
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
        if (!mounted || AuthRepository.instance.currentUser?.id != accountId)
          return;
        final route = MaterialPageRoute<Uint8List>(
          builder: (_) => ProfilePhotoCropPage(image: image),
        );
        bytes = await Navigator.of(context, rootNavigator: true).push(route);
        await route.completed;
      } finally {
        image.dispose();
      }
      if (!mounted || bytes == null) return;
      await PatientProfileRepository.instance.saveAvatar(
        bytes,
        accountId: accountId,
      );
      if (!mounted || AuthRepository.instance.currentUser?.id != accountId)
        return;
      setState(() => _avatar = bytes);
      showAppSnack(context, 'Foto profil diperbarui.');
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

  Future<void> _loadProfile() async {
    final profile = await PatientProfileRepository.instance.load();
    if (!mounted || profile == null) return;
    setState(() {
      _name = profile.name.isEmpty ? _name : profile.name;
      _email = profile.email.isEmpty ? _email : profile.email;
      _phone = profile.phone;
      _birthDate = profile.birthDate;
      _gender = profile.gender;
      _address = profile.address;
    });
  }

  static const List<String> _months = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  String _formatBirthDate(DateTime? value) {
    if (value == null) return '-';
    return '${value.day} ${_months[value.month - 1]} ${value.year}';
  }

  // ── Build ───────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      bottomNavigationBar: widget.showNavBar
          ? const PatientNavBar(currentIndex: 2)
          : null,
      appBar: AppBar(
        title: const Text('Profil'),
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        actions: [
          const RoleBadge.patient(),
          IconButton(
            icon: const Icon(Icons.edit),
            tooltip: 'Edit profil',
            onPressed: _openEditProfile,
          ),
        ],
      ),
      body: PatientAssistantBubble(
        child: SingleChildScrollView(
          child: Column(
            children: [
              _buildHeader(scheme),
              const SizedBox(height: 20),
              _buildInfoCard(scheme),
              const SizedBox(height: 20),
              _buildPreferenceCard(scheme),
              const SizedBox(height: 20),
              _buildMenuCard(scheme),
              const SizedBox(height: 76),
            ],
          ),
        ),
      ),
    );
  }

  // ── Header ──────────────────────────────────────────────────────────────────
  Widget _buildHeader(ColorScheme scheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 36),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
        image: DecorationImage(
          image: const AssetImage('assets/icons/BG.jpg'),
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          // Lapisan warna tema agar teks putih tetap terbaca.
          colorFilter: ColorFilter.mode(
            scheme.primary.withValues(alpha: 0.78),
            BlendMode.srcOver,
          ),
        ),
      ),
      child: Column(
        children: [
          Stack(
            alignment: AlignmentDirectional.bottomEnd,
            children: [
              CircleAvatar(
                radius: 52,
                backgroundColor: scheme.primaryContainer,
                foregroundImage: _avatar == null ? null : MemoryImage(_avatar!),
                onForegroundImageError: _avatar == null ? null : (_, _) {},
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Image.asset(
                    RoleBadge.patientIcon,
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: _savingAvatar ? 'Menyimpan foto' : 'Ganti foto profil',
                onPressed:
                    _savingAvatar || AuthRepository.instance.currentUser == null
                    ? null
                    : _changeAvatar,
                style: IconButton.styleFrom(
                  backgroundColor: scheme.surface,
                  disabledBackgroundColor: scheme.surface,
                  foregroundColor: scheme.primary,
                  side: BorderSide(color: scheme.outlineVariant),
                ),
                icon: _savingAvatar
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.photo_camera_outlined, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            _name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _email,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              AuthRepository.instance.currentUser?.role.label ?? 'Pasien',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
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
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(20),
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Row(
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 22, color: scheme.primary),
                        const SizedBox(width: 10),
                      ],
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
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

  // ── Info card ───────────────────────────────────────────────────────────────
  Widget _buildInfoCard(ColorScheme scheme) {
    final rows = [
      (Icons.phone_outlined, 'Telepon', _phone),
      (Icons.cake_outlined, 'Tanggal Lahir', _formatBirthDate(_birthDate)),
      (Icons.wc_outlined, 'Jenis Kelamin', _gender.isEmpty ? '-' : _gender),
      (Icons.location_on_outlined, 'Alamat', _address),
    ];

    return _sectionCard(
      scheme,
      title: 'Informasi Pribadi',
      icon: Icons.badge_outlined,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(rows[i].$1, size: 20, color: scheme.primary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rows[i].$2,
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        rows[i].$3,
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
            ),
          ],
        ],
      ),
    );
  }

  // ── Preference card ─────────────────────────────────────────────────────────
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
            child: Row(
              children: [
                Icon(Icons.tune_rounded, size: 22, color: scheme.primary),
                const SizedBox(width: 10),
                const Text(
                  'Preferensi',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: tilePadding,
            secondary: Icon(
              Icons.notifications_outlined,
              color: scheme.primary,
            ),
            title: const Text('Notifikasi'),
            subtitle: Text(
              _notificationSubtitle('Pembaruan pasien saat aplikasi aktif'),
            ),
            value: _notifEnabled,
            onChanged: _canChangeNotifications
                ? (value) => _updateNotification(value, chat: false)
                : null,
          ),
          const Divider(height: 1, indent: 20, endIndent: 20),
          SwitchListTile(
            contentPadding: tilePadding,
            secondary: Icon(Icons.chat_outlined, color: scheme.primary),
            title: const Text('Pengingat Chat Dokter'),
            subtitle: Text(
              _notificationSubtitle('Balasan dokter saat aplikasi aktif'),
            ),
            value: _chatReminder,
            onChanged: _canChangeNotifications
                ? (value) => _updateNotification(value, chat: true)
                : null,
          ),
        ],
      ),
    );
  }

  // ── Menu card ───────────────────────────────────────────────────────────────
  Widget _buildMenuCard(ColorScheme scheme) {
    return _sectionCard(
      scheme,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          _menuItem(
            scheme,
            Icons.forum_outlined,
            'Konsultasi Saya',
            onTap: () => context.pushNamed(AppRoutes.patientConsultationsName),
          ),
          _divider(),
          _menuItem(scheme, Icons.edit, 'Edit Profil', onTap: _openEditProfile),
          _divider(),
          _menuItem(
            scheme,
            Icons.lock_outline,
            'Ganti Password',
            onTap: _openChangePassword,
          ),
          _divider(),
          _menuItem(
            scheme,
            Icons.help_outline,
            'Bantuan',
            onTap: () => Navigator.of(context, rootNavigator: true).push<void>(
              MaterialPageRoute(builder: (_) => const ProfileHelpPage()),
            ),
          ),
          _divider(),
          _menuItem(
            scheme,
            Icons.info_outline,
            'Tentang Aplikasi',
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'Telehealth App',
              applicationVersion: '0.1.0',
              children: const [
                Text(
                  'Telehealth membantu pasien berkonsultasi dengan dokter, '
                  'melihat catatan medis, dan mengatur pengingat obat.',
                ),
              ],
            ),
          ),
          _divider(),
          _menuItem(
            scheme,
            Icons.logout,
            'Keluar',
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

  // ── Actions ─────────────────────────────────────────────────────────────────
  bool get _canChangeNotifications =>
      !_savingPreferences &&
      _notifications.supported &&
      AuthRepository.instance.currentUser != null;

  String _notificationSubtitle(String description) =>
      _notifications.supported ? description : 'Tersedia di Android dan iOS';

  Future<void> _updateNotification(bool enabled, {required bool chat}) async {
    final uid = AuthRepository.instance.currentUser?.id;
    if (uid == null || !_canChangeNotifications) return;
    setState(() => _savingPreferences = true);
    try {
      if (enabled && !await _notifications.permission(request: true)) {
        if (mounted) {
          showAppSnack(
            context,
            'Izinkan notifikasi Telehealth di pengaturan perangkat.',
            success: false,
          );
        }
        return;
      }
      if (!mounted || AuthRepository.instance.currentUser?.id != uid) return;
      await _notifications.save(uid, chat: chat, enabled: enabled);
    } catch (_) {
      if (mounted)
        showAppSnack(
          context,
          'Preferensi notifikasi gagal disimpan.',
          success: false,
        );
    } finally {
      if (mounted) {
        setState(() => _savingPreferences = false);
        await _loadNotificationPreferences();
      }
    }
  }

  Future<void> _openChangePassword() async {
    final accountId = AuthRepository.instance.currentUser?.id;
    final changed = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => ProfilePasswordPage(accountId: accountId),
      ),
    );
    if (mounted && changed == true) {
      showAppSnack(context, 'Password berhasil diganti.');
    }
  }

  Future<void> _openEditProfile() async {
    final result = await showDialog<_ProfileEditResult>(
      context: context,
      builder: (_) => _EditProfileDialog(
        initialName: _name,
        initialEmail: _email,
        initialPhone: _phone,
        initialBirthDate: _birthDate,
        initialGender: _gender,
        initialAddress: _address,
      ),
    );

    if (result == null || !mounted) return;

    try {
      await PatientProfileRepository.instance.save(
        name: result.name,
        phone: result.phone,
        birthDate: result.birthDate,
        gender: result.gender,
        address: result.address,
      );
    } on StateError catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, success: false);
      return;
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        '42501' ||
        'PGRST301' ||
        'PGRST303' => 'Akses ditolak. Silakan masuk kembali.',
        '23514' || '22007' => 'Periksa kembali data yang kamu masukkan.',
        _ => 'Data profil gagal disimpan. Coba lagi.',
      };
      showAppSnack(context, message, success: false);
      return;
    } catch (_) {
      if (!mounted) return;
      showAppSnack(
        context,
        'Data profil gagal disimpan. Coba lagi.',
        success: false,
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _name = result.name;
      _phone = result.phone;
      _birthDate = result.birthDate;
      _gender = result.gender;
      _address = result.address;
    });

    final current = AuthRepository.instance.currentUser;
    if (current != null) {
      AuthRepository.instance.updateCurrentUser(
        current.copyWith(name: result.name),
      );
    }
    showAppSnack(context, 'Profil berhasil diperbarui');
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Keluar',
      message: 'Apakah Anda yakin ingin keluar dari akun ini?',
      confirmLabel: 'Keluar',
    );
    if (!confirmed || !mounted) return;
    showAppSnack(context, 'Berhasil keluar');
    await AuthRepository.instance.signOut();
    if (!mounted) return;
    context.goNamed(AppRoutes.loginName);
  }
}

/// Hasil pengisian form edit profil.
class _ProfileEditResult {
  const _ProfileEditResult({
    required this.name,
    required this.phone,
    required this.birthDate,
    required this.gender,
    required this.address,
  });

  final String name;
  final String phone;
  final DateTime? birthDate;
  final String gender;
  final String address;
}

/// Dialog edit profil sebagai widget berstate sendiri.
///
/// Controller dimiliki dan dibuang oleh dialog ini, sehingga tidak ada
/// controller yang dipakai setelah dibuang saat dialog ditutup (penyebab
/// error `_dependents.isEmpty`).
class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({
    required this.initialName,
    required this.initialEmail,
    required this.initialPhone,
    required this.initialBirthDate,
    required this.initialGender,
    required this.initialAddress,
  });

  final String initialName;
  final String initialEmail;
  final String initialPhone;
  final DateTime? initialBirthDate;
  final String initialGender;
  final String initialAddress;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _birthCtrl;
  late final TextEditingController _addressCtrl;
  DateTime? _birthDate;
  String? _gender;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _emailCtrl = TextEditingController(text: widget.initialEmail);
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
    _birthDate = widget.initialBirthDate;
    _birthCtrl = TextEditingController(text: _formatDate(_birthDate));
    _gender = widget.initialGender.isEmpty ? null : widget.initialGender;
    _addressCtrl = TextEditingController(text: widget.initialAddress);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _birthCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  static String _formatDate(DateTime? value) {
    if (value == null) return '';
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    return '$day/$month/${value.year}';
  }

  Future<void> _pickBirthDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(2000),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
    );
    if (picked == null || !mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _birthDate = picked;
      _birthCtrl.text = _formatDate(picked);
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    _closeWith(
      _ProfileEditResult(
        name: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        birthDate: _birthDate,
        gender: _gender ?? '',
        address: _addressCtrl.text.trim(),
      ),
    );
  }

  /// Lepas fokus input sebelum menutup dialog.
  ///
  /// TextField yang masih fokus saat dialog dibuang membuat `TapRegionSurface`
  /// melepas dependents setelah elemennya unmount sehingga memicu assertion
  /// `_dependents.isEmpty` pada framework.
  void _closeWith([_ProfileEditResult? result]) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(28, 28, 28, 8),
      contentPadding: const EdgeInsets.fromLTRB(28, 12, 28, 8),
      actionsPadding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.edit_outlined, size: 22, color: scheme.primary),
          ),
          const SizedBox(width: 14),
          const Text(
            'Edit Profil',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nama',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                ),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  if (value.isEmpty) return 'Nama wajib diisi';
                  if (value.length < 3) return 'Nama minimal 3 karakter';
                  return null;
                },
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _emailCtrl,
                enabled: false,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  helperText: 'Email akun tidak dapat diubah di sini',
                  prefixIcon: Icon(Icons.email_outlined),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nomor Telepon',
                  prefixIcon: Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                ),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  if (value.isEmpty) return 'Nomor telepon wajib diisi';
                  final digits = value.replaceAll(RegExp(r'\D'), '');
                  if (digits.length < 9) {
                    return 'Nomor telepon minimal 9 digit';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _birthCtrl,
                readOnly: true,
                onTap: _pickBirthDate,
                decoration: const InputDecoration(
                  labelText: 'Tanggal Lahir',
                  hintText: 'Pilih tanggal lahir',
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                ),
                validator: (v) {
                  if ((v ?? '').trim().isEmpty) {
                    return 'Tanggal lahir wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                initialValue: _gender,
                decoration: const InputDecoration(
                  labelText: 'Jenis Kelamin',
                  prefixIcon: Icon(Icons.wc_outlined),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                ),
                items: const [
                  DropdownMenuItem<String>(
                    value: 'Laki-laki',
                    child: Text('Laki-laki'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'Perempuan',
                    child: Text('Perempuan'),
                  ),
                ],
                onChanged: (value) => setState(() => _gender = value),
                validator: (value) =>
                    value == null ? 'Jenis kelamin wajib dipilih' : null,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _addressCtrl,
                textInputAction: TextInputAction.done,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Alamat (opsional)',
                  hintText: 'Jalan, kota',
                  prefixIcon: Icon(Icons.location_on_outlined),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                ),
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
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _closeWith(),
                child: const Text('Batal'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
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
