import 'package:Telehealth/data/models/app_notification.dart';

/// Satu notifikasi yang tampil di halaman Notifikasi dokter.
///
/// [sessionId] dipakai untuk membuka sesi konsultasi terkait saat notifikasi
/// diketuk (mis. pesan baru dari pasien atau permintaan konsultasi baru).
class DoctorNotification {
  const DoctorNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.time,
    required this.category,
    this.sessionId,
    this.isRead = false,
  });

  final String id;
  final String title;
  final String message;
  final String time;
  final NotificationCategory category;
  final String? sessionId;
  final bool isRead;

  DoctorNotification copyWith({bool? isRead}) {
    return DoctorNotification(
      id: id,
      title: title,
      message: message,
      time: time,
      category: category,
      sessionId: sessionId,
      isRead: isRead ?? this.isRead,
    );
  }
}
