import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class PatientNotificationPreferences {
  PatientNotificationPreferences._();
  static final instance = PatientNotificationPreferences._();

  final _plugin = FlutterLocalNotificationsPlugin();
  final _storage = const FlutterSecureStorage();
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

  String _key(String uid, {required bool chat}) =>
      'patient_notifications_${chat ? 'chat' : 'general'}_$uid';

  Future<bool> enabled(String uid, {required bool chat}) async =>
      await _storage.read(key: _key(uid, chat: chat)) == 'true';

  Future<void> save(String uid, {required bool chat, required bool enabled}) =>
      _storage.write(
        key: _key(uid, chat: chat),
        value: enabled.toString(),
      );

  Future<void> show({required bool chat}) => _plugin.show(
    id: chat ? 7101 : 7100,
    title: chat ? 'Pesan baru dari dokter' : 'Notifikasi Telehealth',
    body: chat
        ? 'Buka Telehealth untuk melihat balasan.'
        : 'Buka Telehealth untuk melihat detail.',
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'patient_updates',
        'Pembaruan pasien',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    ),
  );
}
