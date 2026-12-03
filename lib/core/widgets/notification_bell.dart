import 'package:flutter/material.dart';

import 'package:Telehealth/data/repositories/notification_repository.dart';

/// Ikon lonceng notifikasi.
///
/// Menampilkan badge merah berisi jumlah notifikasi belum dibaca — hanya
/// muncul bila memang ada notifikasi baru. Data berasal dari tabel
/// `patient_notifications` (tanpa data demo), jadi merah tidak pernah palsu.
class NotificationBell extends StatefulWidget {
  const NotificationBell({
    super.key,
    required this.onTap,
    this.color = Colors.white,
    this.size = 28,
  });

  final VoidCallback onTap;
  final Color color;
  final double size;

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  @override
  void initState() {
    super.initState();
    NotificationRepository.instance.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NotificationRepository.instance,
      builder: (context, _) {
        final unread = NotificationRepository.instance.unreadCount;
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            IconButton(
              tooltip: unread > 0
                  ? 'Notifikasi ($unread belum dibaca)'
                  : 'Notifikasi',
              onPressed: widget.onTap,
              icon: Icon(
                unread > 0
                    ? Icons.notifications_rounded
                    : Icons.notifications_none_rounded,
                size: widget.size,
                color: widget.color,
              ),
            ),
            if (unread > 0)
              Positioned(
                right: 6,
                top: 4,
                child: IgnorePointer(
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE53935),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: widget.color, width: 1.5),
                    ),
                    child: Text(
                      unread > 9 ? '9+' : '$unread',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        height: 1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
