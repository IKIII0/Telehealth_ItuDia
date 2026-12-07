import 'package:Telehealth/data/models/user.dart';

/// Nama dan path route aplikasi.
///
/// Navigasi antarlayar memakai nama route agar string path tidak tersebar
/// di banyak widget.
class AppRoutes {
  AppRoutes._();

  // ── Publik ─────────────────────────────────────────────────────────────────
  static const String splashName = 'splash';
  static const String splashPath = '/splash';

  static const String loginName = 'login';
  static const String loginPath = '/login';

  static const String registerName = 'register';
  static const String registerPath = '/register';

  static const String resetPasswordName = 'resetPassword';
  static const String resetPasswordPath = '/reset-password';

  static const String resetPasswordSentName = 'resetPasswordSent';
  static const String resetPasswordSentPath = '/reset-password/sent';

  // ── Pasien ─────────────────────────────────────────────────────────────────
  static const String patientDashboardName = 'patientDashboard';
  static const String patientDashboardPath = '/patient/dashboard';

  static const String patientProfileName = 'patientProfile';
  static const String patientProfilePath = '/patient/profile';

  static const String patientDoctorsName = 'patientDoctors';
  static const String patientDoctorsPath = '/patient/doctors';

  static const String patientDoctorDetailName = 'patientDoctorDetail';
  static const String patientDoctorDetailPath = '/patient/doctors/:doctorId';

  static const String patientConsultationName = 'patientConsultation';
  static const String patientConsultationPath =
      '/patient/consultation/:doctorId';

  static const String patientConsultationsName = 'patientConsultations';
  static const String patientConsultationsPath = '/patient/consultations';

  static const String patientConsultationRoomName = 'patientConsultationRoom';
  static const String patientConsultationRoomPath =
      '/patient/consultations/:sessionId';

  static const String patientNotificationsName = 'patientNotifications';
  static const String patientNotificationsPath = '/patient/notifications';

  static const String patientMedicalRecordsName = 'patientMedicalRecords';
  static const String patientMedicalRecordsPath = '/patient/medical-records';

  static const String patientChatName = 'patientChat';
  static const String patientChatPath = '/patient/chat';

  static const String patientChatRoomName = 'patientChatRoom';
  static const String patientChatRoomPath = '/patient/chat/:conversationId';

  static const String patientJournalName = 'patientJournal';
  static const String patientJournalPath = '/patient/journal';

  static const String patientJournalAddName = 'patientJournalAdd';
  static const String patientJournalAddPath = '/patient/journal/add';

  static const String patientSymptomCheckerName = 'patientSymptomChecker';
  static const String patientSymptomCheckerPath = '/patient/symptom-checker';

  static const String patientMedicationName = 'patientMedication';
  static const String patientMedicationPath = '/patient/medication';

  // ── Dokter ─────────────────────────────────────────────────────────────────
  static const String doctorDashboardName = 'doctorDashboard';
  static const String doctorDashboardPath = '/doctor/dashboard';

  static const String doctorConsultationsName = 'doctorConsultations';
  static const String doctorConsultationsPath = '/doctor/consultations';

  static const String doctorProfileName = 'doctorProfile';
  static const String doctorProfilePath = '/doctor/profile';

  static const String doctorNotificationsName = 'doctorNotifications';
  static const String doctorNotificationsPath = '/doctor/notifications';

  static const String doctorConsultationName = 'doctorConsultation';
  static const String doctorConsultationPath =
      '/doctor/consultation/:sessionId';

  // ── Admin Rumah Sakit (Web Dashboard) ──────────────────────────────────────
  static const String hospitalAdminDashboardName = 'hospitalAdminDashboard';
  static const String hospitalAdminDashboardPath = '/hospital-admin/dashboard';

  static const String hospitalAdminMedicationName = 'hospitalAdminMedication';
  static const String hospitalAdminMedicationPath =
      '/hospital-admin/medications';

  static const String hospitalAdminPatientsName = 'hospitalAdminPatients';
  static const String hospitalAdminPatientsPath = '/hospital-admin/patients';

  static const String hospitalAdminCatalogName = 'hospitalAdminCatalog';
  static const String hospitalAdminCatalogPath =
      '/hospital-admin/medicines-catalog';

  /// Halaman utama sesuai role akun.
  static String homePathFor(UserRole role) => switch (role) {
    UserRole.patient => patientDashboardPath,
    UserRole.doctor => doctorDashboardPath,
    UserRole.hospitalAdmin => hospitalAdminDashboardPath,
  };

  /// Memvalidasi tujuan redirect agar hanya path internal yang sesuai role.
  static String? safePathForRole(String? path, UserRole role) {
    if (path == null || !path.startsWith('/')) return null;
    final allowedPrefix = switch (role) {
      UserRole.patient => '/patient/',
      UserRole.doctor => '/doctor/',
      UserRole.hospitalAdmin => '/hospital-admin/',
    };
    return path.startsWith(allowedPrefix) ? path : null;
  }

  /// Redirect dari path lama (sebelum migrasi GoRouter) ke path baru.
  ///
  /// Dipertahankan agar tautan lama tetap berfungsi selama masa transisi.
  static const Map<String, String> legacyRedirects = {
    '/dashboard': patientDashboardPath,
    '/profile': patientProfilePath,
    '/journal': patientJournalPath,
    '/journal/add': patientJournalAddPath,
    '/symptom-checker': patientSymptomCheckerPath,
    '/doctors': patientDoctorsPath,
    '/chat': patientChatPath,
    '/medication': patientMedicationPath,
  };
}
