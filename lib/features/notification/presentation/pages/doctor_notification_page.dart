import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/core/widgets/app_dialogs.dart';
import 'package:Telehealth/core/widgets/async_state.dart';
import 'package:Telehealth/core/widgets/role_badge.dart';
import 'package:Telehealth/data/models/app_notification.dart';
import 'package:Telehealth/data/models/doctor_notification.dart';
import 'package:Telehealth/data/repositories/doctor_notification_repository.dart';

/// Halaman daftar notifikasi untuk role dokter:
/// permintaan konsultasi baru, pesan pasien, dan pemberitahuan sistem.
class DoctorNotificationPage extends StatefulWidget {
  const DoctorNotificationPage({super.key});

  @override
  State<DoctorNotificationPage> createState() => _DoctorNotificationPageState();
}

class _DoctorNotificationPageState extends State<DoctorNotificationPage> {
  bool _loading = true;
  String? _error;
  List<DoctorNotification> _notifications = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final notifications = await DoctorNotificationRepository.instance
          .fetchAll();
      if (!mounted) return;
      setState(() {
        _notifications = notifications;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    try {
      final notifications = await DoctorNotificationRepository.instance
          .fetchAll();
      if (!mounted) return;
      setState(() => _notifications = notifications);
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, 'Gagal memuat notifikasi', success: false);
    }
  }

  Future<void> _open(DoctorNotification notification) async {
    if (!notification.isRead) {
      await DoctorNotificationRepository.instance.markRead(notification.id);
    }
    if (!mounted) return;

    final sessionId = notification.sessionId;
    if (sessionId != null && sessionId.isNotEmpty) {
      context.pushNamed(
        AppRoutes.doctorConsultationName,
        pathParameters: {'sessionId': sessionId},
      );
      return;
    }
    await _refresh();
  }

  Future<void> _markAllRead() async {
    await DoctorNotificationRepository.instance.markAllRead();
    await _refresh();
    if (!mounted) return;
    showAppSnack(context, 'Semua notifikasi ditandai sudah dibaca');
  }

  Future<void> _delete(DoctorNotification notification) async {
    setState(() {
      _notifications = [
        for (final item in _notifications)
          if (item.id != notification.id) item,
      ];
    });
    await DoctorNotificationRepository.instance.delete(notification.id);
    if (!mounted) return;
    showAppSnack(context, 'Notifikasi dihapus');
  }

  bool get _hasUnread => _notifications.any((n) => !n.isRead);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: scheme.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Notifikasi',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          const RoleBadge.doctor(),
          if (_hasUnread)
            IconButton(
              tooltip: 'Tandai semua dibaca',
              onPressed: _markAllRead,
              icon: const Icon(Icons.done_all_rounded),
            ),
        ],
      ),
      body: _buildBody(scheme),
    );
  }

  Widget _buildBody(ColorScheme scheme) {
    if (_loading) {
      return const LoadingView(message: 'Memuat notifikasi...');
    }
    if (_error != null) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    if (_notifications.isEmpty) {
      return const EmptyView(
        icon: Icons.notifications_none_rounded,
        title: 'Belum ada notifikasi',
        message:
            'Permintaan konsultasi baru dan pesan pasien akan muncul di sini.',
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        itemCount: _notifications.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final notification = _notifications[index];
          return Dismissible(
            key: ValueKey(notification.id),
            direction: DismissDirection.endToStart,
            onDismissed: (_) => _delete(notification),
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: scheme.error,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.delete_outline_rounded, color: scheme.onError),
            ),
            child: _buildTile(notification, scheme),
          );
        },
      ),
    );
  }

  Widget _buildTile(DoctorNotification notification, ColorScheme scheme) {
    final meta = _metaFor(notification.category, scheme);

    return Material(
      color: notification.isRead ? Colors.white : const Color(0xFFEFF6FF),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(notification),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: meta.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(meta.icon, size: 18, color: meta.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: notification.isRead
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!notification.isRead)
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(left: 6),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      notification.message,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          notification.time,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[500],
                          ),
                        ),
                        if (notification.sessionId != null) ...[
                          const Spacer(),
                          Text(
                            'Buka sesi',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: scheme.primary,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: scheme.primary,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _CategoryMeta _metaFor(NotificationCategory category, ColorScheme scheme) {
    switch (category) {
      case NotificationCategory.medication:
        return _CategoryMeta(Icons.medication_rounded, scheme.primary);
      case NotificationCategory.consultation:
        return _CategoryMeta(Icons.medical_services_rounded, scheme.primary);
      case NotificationCategory.chat:
        return _CategoryMeta(Icons.chat_bubble_rounded, scheme.primary);
      case NotificationCategory.system:
        return _CategoryMeta(Icons.info_outline_rounded, Colors.grey.shade600);
    }
  }
}

class _CategoryMeta {
  const _CategoryMeta(this.icon, this.color);

  final IconData icon;
  final Color color;
}
