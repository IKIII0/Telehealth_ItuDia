import 'package:flutter/material.dart';

import 'package:Telehealth/data/repositories/doctor_notification_repository.dart';

/// Ikon lonceng notifikasi untuk role dokter.
///
/// Badge merah hanya muncul bila ada notifikasi belum dibaca dari tabel
/// `doctor_notifications`, sehingga penanda tidak pernah palsu.
class DoctorNotificationBell extends StatefulWidget {
  const DoctorNotificationBell({
    super.key,
    required this.onTap,
    this.color = Colors.white,
    this.size = 28,
  });

  final VoidCallback onTap;
  final Color color;
  final double size;

  @override
  State<DoctorNotificationBell> createState() => _DoctorNotificationBellState();
}

class _DoctorNotificationBellState extends State<DoctorNotificationBell> {
  @override
  void initState() {
    super.initState();
    DoctorNotificationRepository.instance.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: DoctorNotificationRepository.instance,
      builder: (context, _) {
        final unread = DoctorNotificationRepository.instance.unreadCount;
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
