import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:Telehealth/core/supabase/supabase_config.dart';
import 'package:Telehealth/data/models/app_notification.dart';
import 'package:Telehealth/data/repositories/auth_repository.dart';
import 'package:Telehealth/data/repositories/patient_notification_preferences.dart';

/// Notifikasi pasien dari tabel `patient_notifications`.
///
/// Tabel hanya menyimpan log pengiriman (tidak ada kolom "sudah dibaca"),
/// jadi status baca disimpan di memori selama aplikasi berjalan. Tanpa
/// koneksi, daftar kosong — lonceng tidak menampilkan penanda merah palsu.
class NotificationRepository extends ChangeNotifier {
  NotificationRepository._();
  static final NotificationRepository instance = NotificationRepository._();

  final Set<String> _readIds = {};
  List<AppNotification> _items = const [];
  bool _loaded = false;

  SupabaseClient? get _db =>
      SupabaseConfig.firebaseAuthClient ?? SupabaseConfig.client;

  String? get _uid => AuthRepository.instance.currentUser?.id;

  VoidCallback watchDeviceNotifications() {
    final uid = _uid;
    final db = SupabaseConfig.firebaseAuthClient;
    final preferences = PatientNotificationPreferences.instance;
    if (db == null || uid == null || !preferences.supported) return () {};
    var active = true;
    final channel = db
        .channel('patient-notifications-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'patient_notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'patient_uid',
            value: uid,
          ),
          callback: (event) async {
            final row = event.newRecord;
            if (!active || _uid != uid || row['patient_uid'] != uid) return;
            final chat = row['alert_reference_id'].toString().startsWith(
              'chat:',
            );
            try {
              if (await preferences.permission() &&
                  await preferences.enabled(uid, chat: chat) &&
                  active &&
                  _uid == uid) {
                await preferences.show(chat: chat);
              }
            } catch (_) {
              // Device alerts are optional; keep the in-app inbox available.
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

  List<AppNotification> get items => List.unmodifiable(_items);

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
          .from('patient_notifications')
          .select()
          .eq('patient_uid', uid)
          .order('created_at', ascending: false)
          .limit(50);
      if (_uid != uid) return;
      _items = rows.map(_fromRow).toList();
    } catch (error) {
      debugPrint('[NotificationRepository] gagal memuat notifikasi: $error');
    }
    _loaded = true;
    notifyListeners();
  }

  Future<List<AppNotification>> fetchAll({bool simulateError = false}) async {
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
          .from('patient_notifications')
          .update({'is_read': true})
          .eq('id', id);
    } catch (error) {
      debugPrint('[NotificationRepository] gagal menandai dibaca: $error');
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
          .from('patient_notifications')
          .update({'is_read': true})
          .eq('patient_uid', uid)
          .eq('is_read', false);
    } catch (error) {
      debugPrint('[NotificationRepository] gagal menandai semua: $error');
    }
  }

  /// Hapus satu notifikasi (dipakai saat kartu digeser).
  Future<void> delete(String id) async {
    _items = [
      for (final item in _items)
        if (item.id != id) item,
    ];
    notifyListeners();

    final db = _db;
    if (db == null) return;
    try {
      await db.from('patient_notifications').delete().eq('id', id);
    } catch (error) {
      debugPrint('[NotificationRepository] gagal menghapus: $error');
    }
  }

  AppNotification _fromRow(Map<String, dynamic> row) {
    final id = row['id'].toString();
    final title = (row['title'] ?? '').toString();
    return AppNotification(
      id: id,
      title: title,
      message: (row['message'] ?? '').toString(),
      time: _relativeTime(row['created_at']),
      category: row['alert_reference_id'].toString().startsWith('chat:')
          ? NotificationCategory.chat
          : _categoryFor(title),
      isRead: row['is_read'] == true || _readIds.contains(id),
    );
  }

  static NotificationCategory _categoryFor(String title) {
    final text = title.toLowerCase();
    if (text.contains('obat') || text.contains('dosis')) {
      return NotificationCategory.medication;
    }
    if (text.contains('konsultasi') || text.contains('dokter')) {
      return NotificationCategory.consultation;
    }
    if (text.contains('pesan') || text.contains('chat')) {
      return NotificationCategory.chat;
    }
    return NotificationCategory.system;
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
