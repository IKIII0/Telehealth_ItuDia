import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:Telehealth/core/supabase/supabase_config.dart';
import 'package:Telehealth/data/models/app_notification.dart';
import 'package:Telehealth/data/models/doctor_notification.dart';
import 'package:Telehealth/data/repositories/auth_repository.dart';
import 'package:Telehealth/data/repositories/doctor_notification_preferences.dart';

/// Notifikasi dokter dari tabel `doctor_notifications`.
///
/// Baris dibuat otomatis oleh trigger database saat ada permintaan konsultasi
/// baru, pesan pasien, atau pembatalan. Tanpa koneksi, daftar kosong sehingga
/// lonceng tidak menampilkan penanda merah palsu.
class DoctorNotificationRepository extends ChangeNotifier {
  DoctorNotificationRepository._();
  static final DoctorNotificationRepository instance =
      DoctorNotificationRepository._();

  final Set<String> _readIds = {};
  List<DoctorNotification> _items = const [];
  bool _loaded = false;

  SupabaseClient? get _db =>
      SupabaseConfig.firebaseAuthClient ?? SupabaseConfig.client;

  String? get _uid => AuthRepository.instance.currentUser?.id;

  /// Berlangganan notifikasi baru untuk menampilkan local notification di HP.
  ///
  /// Mengembalikan fungsi untuk menghentikan langganan (dipanggil dari
  /// `dispose` shell dokter).
  VoidCallback watchDeviceNotifications() {
    final uid = _uid;
    final db = _db;
    final prefs = DoctorNotificationPreferences.instance;
    if (db == null || uid == null || !prefs.supported) return () {};

    // Minta izin notifikasi sekali saat dokter membuka aplikasi.
    prefs.permission(request: true);

    var active = true;
    final channel = db
        .channel('doctor-notifications-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'doctor_notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'doctor_uid',
            value: uid,
          ),
          callback: (event) async {
            final row = event.newRecord;
            if (!active || _uid != uid || row['doctor_uid'] != uid) return;
            final chat = (row['category'] ?? '').toString() == 'chat';
            try {
              if (await prefs.permission()) {
                await prefs.show(
                  chat: chat,
                  title: (row['title'] ?? '').toString().isEmpty
                      ? null
                      : row['title'].toString(),
                  message: (row['message'] ?? '').toString().isEmpty
                      ? null
                      : row['message'].toString(),
                );
              }
            } catch (_) {
              // Notifikasi HP opsional; kotak masuk in-app tetap tersedia.
            }
            if (active && _uid == uid) await refresh();
          },
        )
        .subscribe();

    return () {
      active = false;
      db.removeChannel(channel);
    };
  }

  List<DoctorNotification> get items => List.unmodifiable(_items);

  int get unreadCount => _items.where((n) => !n.isRead).length;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    await refresh();
  }

  Future<void> refresh() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) {
      _items = const [];
      _loaded = true;
      notifyListeners();
      return;
    }

    try {
      final rows = await db
          .from('doctor_notifications')
          .select()
          .eq('doctor_uid', uid)
          .order('created_at', ascending: false)
          .limit(50);
      if (_uid != uid) return;
      _items = rows.map(_fromRow).toList();
    } catch (error) {
      debugPrint('[DoctorNotificationRepository] gagal memuat: $error');
    }
    _loaded = true;
    notifyListeners();
  }

  Future<List<DoctorNotification>> fetchAll({
    bool simulateError = false,
  }) async {
    await refresh();
    if (simulateError) {
      throw StateError('Gagal memuat notifikasi.');
    }
    return items;
  }

  Future<void> markRead(String id) async {
    _readIds.add(id);
    _items = [
      for (final item in _items)
        item.id == id ? item.copyWith(isRead: true) : item,
    ];
    notifyListeners();

    final db = _db;
    if (db == null) return;
    try {
      await db
          .from('doctor_notifications')
          .update({'is_read': true})
          .eq('id', id);
    } catch (error) {
      debugPrint(
        '[DoctorNotificationRepository] gagal menandai dibaca: $error',
      );
    }
  }

  Future<void> markAllRead() async {
    _readIds.addAll(_items.map((item) => item.id));
    _items = [for (final item in _items) item.copyWith(isRead: true)];
    notifyListeners();

    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return;
    try {
      await db
          .from('doctor_notifications')
          .update({'is_read': true})
          .eq('doctor_uid', uid)
          .eq('is_read', false);
    } catch (error) {
      debugPrint('[DoctorNotificationRepository] gagal menandai semua: $error');
    }
  }

  Future<void> delete(String id) async {
    _items = [
      for (final item in _items)
        if (item.id != id) item,
    ];
    notifyListeners();

    final db = _db;
    if (db == null) return;
    try {
      await db.from('doctor_notifications').delete().eq('id', id);
    } catch (error) {
      debugPrint('[DoctorNotificationRepository] gagal menghapus: $error');
    }
  }

  DoctorNotification _fromRow(Map<String, dynamic> row) {
    final id = row['id'].toString();
    return DoctorNotification(
      id: id,
      title: (row['title'] ?? '').toString(),
      message: (row['message'] ?? '').toString(),
      time: _relativeTime(row['created_at']),
      category: _categoryFor(row['category']?.toString()),
      sessionId: row['session_id']?.toString(),
      isRead: row['is_read'] == true || _readIds.contains(id),
    );
  }

  static NotificationCategory _categoryFor(String? raw) {
    switch (raw) {
      case 'consultation':
        return NotificationCategory.consultation;
      case 'chat':
        return NotificationCategory.chat;
      case 'session':
        return NotificationCategory.consultation;
      case 'prescription':
        return NotificationCategory.medication;
      default:
        return NotificationCategory.system;
    }
  }

  static String _relativeTime(Object? value) {
    final created = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (created == null) return '';

    final diff = DateTime.now().difference(created);
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays == 1) return 'Kemarin';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';

    final day = created.day.toString().padLeft(2, '0');
    final month = created.month.toString().padLeft(2, '0');
    return '$day/$month/${created.year}';
  }
}
