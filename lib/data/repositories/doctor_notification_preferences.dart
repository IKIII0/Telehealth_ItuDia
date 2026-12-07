import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notifikasi HP (local notification) untuk dokter.
///
/// Menampilkan pemberitahuan sistem ketika muncul permintaan konsultasi baru
/// atau pesan baru dari pasien. Dipicu dari Supabase Realtime saat aplikasi
/// aktif. Push saat aplikasi tertutup total memerlukan FCM + Edge Function.
class DoctorNotificationPreferences {
  DoctorNotificationPreferences._();
  static final instance = DoctorNotificationPreferences._();

  final _plugin = FlutterLocalNotificationsPlugin();
  Future<bool?>? _initialization;

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _initialize() async {
    try {
      await (_initialization ??= _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      ));
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  /// Memeriksa (atau meminta) izin notifikasi pada perangkat.
  Future<bool> permission({bool request = false}) async {
    if (!supported) return false;
    await _initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      if (await android.areNotificationsEnabled() == true) return true;
      return request && await android.requestNotificationsPermission() == true;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if ((await ios?.checkPermissions())?.isAlertEnabled == true) return true;
    if (!request || ios == null) return false;
    await ios.requestPermissions(alert: true, sound: true);
    return (await ios.checkPermissions())?.isAlertEnabled == true;
  }

  Future<void> show({required bool chat, String? title, String? message}) =>
      _plugin.show(
        id: chat ? 7201 : 7200,
        title:
            title ??
            (chat ? 'Pesan baru dari pasien' : 'Permintaan konsultasi baru'),
        body:
            message ??
            (chat
                ? 'Buka Telehealth untuk membaca pesan pasien.'
                : 'Ada pasien yang menunggu konfirmasi konsultasi Anda.'),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'doctor_updates',
            'Pembaruan dokter',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
}
