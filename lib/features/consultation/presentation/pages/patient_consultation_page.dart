import 'dart:async';

import 'package:flutter/material.dart';

import 'package:Telehealth/core/widgets/app_dialogs.dart';
import 'package:Telehealth/core/widgets/doctor_avatar_image.dart';
import 'package:Telehealth/data/models/consultation_session.dart';
import 'package:Telehealth/data/repositories/consultation_repository.dart';
import 'package:Telehealth/data/repositories/review_repository.dart';

/// Daftar konsultasi pasien: permintaan yang dikirim ke dokter beserta
/// statusnya (menunggu, terjadwal, berlangsung, selesai).
class PatientConsultationListPage extends StatefulWidget {
  const PatientConsultationListPage({super.key});

  @override
  State<PatientConsultationListPage> createState() =>
      _PatientConsultationListPageState();
}

class _PatientConsultationListPageState
    extends State<PatientConsultationListPage> {
  bool _loading = true;
  String? _error;
  List<ConsultationSession> _sessions = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _sessions.isEmpty;
      _error = null;
    });
    try {
      await ConsultationRepository.instance.runSessionMaintenance();
      final sessions = await ConsultationRepository.instance.getMySessions();
      if (!mounted) return;
      setState(() {
        _sessions = sessions;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat konsultasi: $error';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Konsultasi Saya'),
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _buildBody(scheme),
    );
  }

  Widget _buildBody(ColorScheme scheme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: scheme.error),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Coba Lagi')),
            ],
          ),
        ),
      );
    }
    if (_sessions.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            SizedBox(height: 120),
            Icon(Icons.forum_outlined, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Center(child: Text('Belum ada konsultasi')),
            SizedBox(height: 4),
            Center(
              child: Text(
                'Pilih dokter untuk memulai konsultasi.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        itemCount: _sessions.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (_, index) => _SessionCard(
          session: _sessions[index],
          onTap: () async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PatientConsultationRoomPage(
                  sessionId: _sessions[index].sessionId,
                ),
              ),
            );
            if (mounted) await _load();
          },
        ),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session, required this.onTap});

  final ConsultationSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = session.status.color;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: scheme.primaryContainer.withValues(
                      alpha: 0.6,
                    ),
                    child: DoctorAvatarImage(
                      userId: session.doctorUserId,
                      size: 44,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.doctorName.isEmpty
                              ? 'Dokter'
                              : session.doctorName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          session.doctorSpecialization.isEmpty
                              ? session.consultationType
                              : session.doctorSpecialization,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      session.status.label,
                      style: TextStyle(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                session.complaint,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade800,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.schedule, size: 14, color: Colors.grey.shade600),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      session.scheduledTime,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  Text(
                    'Buka',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 18, color: scheme.primary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Halaman chat/status satu sesi konsultasi dari sisi pasien.
class PatientConsultationRoomPage extends StatefulWidget {
  const PatientConsultationRoomPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  State<PatientConsultationRoomPage> createState() =>
      _PatientConsultationRoomPageState();
}

class _PatientConsultationRoomPageState
    extends State<PatientConsultationRoomPage> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  ConsultationSession? _session;
  List<ConsultationMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Timer? _poll;
  bool _reviewPrompted = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final session = await ConsultationRepository.instance.getSession(
        widget.sessionId,
      );
      if (!mounted) return;
      if (session == null) {
        setState(() {
          _error = 'Sesi konsultasi tidak ditemukan.';
          _loading = false;
        });
        return;
      }
      final messages = await ConsultationRepository.instance.getMessages(
        widget.sessionId,
      );
      if (!mounted) return;
      final ordered = List<ConsultationMessage>.of(messages)
        ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
      setState(() {
        _session = session;
        _messages = ordered;
        _loading = false;
      });
      _scrollToBottom();
      _syncPolling(session.status);
      _maybePromptReview(session);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat sesi: $error';
        _loading = false;
      });
    }
  }

  /// Polling ringan agar balasan dokter muncul tanpa menekan refresh.
  void _syncPolling(ConsultationStatus status) {
    final shouldPoll =
        status == ConsultationStatus.ongoing ||
        status == ConsultationStatus.scheduled ||
        status == ConsultationStatus.requested;
    if (!shouldPoll) {
      _poll?.cancel();
      _poll = null;
      return;
    }
    _poll ??= Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      // List dibalik (reverse: true), pesan terbaru berada di 0.
      _scrollCtrl.jumpTo(0);
    });
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ConsultationRepository.instance.sendPatientMessage(
        widget.sessionId,
        text,
      );
      _inputCtrl.clear();
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppSnack(context, 'Pesan gagal dikirim: $error', success: false);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _cancel() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Batalkan permintaan?',
      message:
          'Permintaan konsultasi ini akan dibatalkan dan tidak diproses dokter.',
      confirmLabel: 'Batalkan',
      cancelLabel: 'Tidak',
    );
    if (!confirmed || !mounted) return;
    try {
      await ConsultationRepository.instance.cancelRequest(widget.sessionId);
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppSnack(context, 'Gagal membatalkan: $error', success: false);
    }
  }

  /// Tampilkan pop-up rating sekali saat sesi selesai dan belum diulas.
  Future<void> _maybePromptReview(ConsultationSession session) async {
    if (_reviewPrompted ||
        session.status != ConsultationStatus.completed ||
        session.doctorName.isEmpty) {
      return;
    }
    _reviewPrompted = true;

    final reviewed = await ReviewRepository.instance.hasReviewedSession(
      session.sessionId,
    );
    if (!mounted || reviewed) return;

    final result = await showDialog<_PatientRatingResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PatientRatingDialog(
        doctorName: session.doctorName,
        specialty: session.doctorSpecialization,
      ),
    );
    if (result == null || !mounted) return;

    try {
      final doctorId = await ReviewRepository.instance.directoryDoctorIdForUser(
        session.doctorUserId,
      );
      await ReviewRepository.instance.submit(
        doctorId: doctorId,
        doctorName: session.doctorName,
        session: session,
        rating: result.rating,
        comment: result.comment,
      );
      if (!mounted) return;
      showAppSnack(context, 'Terima kasih atas ulasan Anda');
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, 'Gagal mengirim ulasan', success: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final session = _session;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        title: Row(
          children: [
            if (session != null) ...[
              DoctorAvatarImage(userId: session.doctorUserId, size: 36),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session?.doctorName.isNotEmpty == true
                        ? session!.doctorName
                        : 'Konsultasi',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (session != null)
                    Text(
                      session.status.label,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _buildBody(scheme),
    );
  }

  Widget _buildBody(ColorScheme scheme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final session = _session;
    if (session == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: scheme.error),
              const SizedBox(height: 12),
              Text(_error ?? 'Sesi tidak ditemukan.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Kembali'),
              ),
            ],
          ),
        ),
      );
    }

    final canChat = session.status == ConsultationStatus.ongoing;

    return Column(
      children: [
        _StatusBanner(session: session, onCancel: _cancel),
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      session.status == ConsultationStatus.requested
                          ? 'Permintaan Anda sedang menunggu konfirmasi dokter.'
                          : 'Belum ada pesan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  itemCount: _messages.length,
                  itemBuilder: (_, index) {
                    final message = _messages[_messages.length - 1 - index];
                    return _MessageBubble(message: message, scheme: scheme);
                  },
                ),
        ),
        if (canChat) _buildComposer(scheme),
      ],
    );
  }

  Widget _buildComposer(ColorScheme scheme) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('patient_chat_field'),
                controller: _inputCtrl,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Tulis pesan untuk dokter...',
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF3F4F6),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 20),
              style: IconButton.styleFrom(
                backgroundColor: scheme.primary,
                minimumSize: const Size(48, 48),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.session, required this.onCancel});

  final ConsultationSession session;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = session.status.color;

    final (icon, message) = switch (session.status) {
      ConsultationStatus.requested => (
        Icons.hourglass_top,
        'Menunggu dokter menerima permintaan Anda.',
      ),
      ConsultationStatus.scheduled => (
        Icons.event_available,
        'Diterima dokter. Sesi dijadwalkan ${session.scheduledTime}.',
      ),
      ConsultationStatus.ongoing => (
        Icons.forum_rounded,
        'Sesi berlangsung. Anda dapat mengirim pesan.',
      ),
      ConsultationStatus.completed => (Icons.check_circle, 'Sesi selesai.'),
      ConsultationStatus.cancelled => (
        Icons.cancel_outlined,
        'Sesi dibatalkan.',
      ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(fontSize: 13, height: 1.4),
                ),
              ),
            ],
          ),
          if (session.status == ConsultationStatus.requested ||
              session.status == ConsultationStatus.scheduled) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onCancel,
                child: Text(
                  'Batalkan konsultasi',
                  style: TextStyle(color: scheme.error),
                ),
              ),
            ),
          ],
          if (session.status == ConsultationStatus.completed &&
              session.diagnosisSummary.isNotEmpty) ...[
            const Divider(height: 24),
            Text(
              'Diagnosis dokter',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              session.diagnosisSummary,
              style: const TextStyle(fontSize: 13),
            ),
            if (session.doctorNotes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                session.doctorNotes,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade700,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _PatientRatingResult {
  const _PatientRatingResult({required this.rating, required this.comment});

  final int rating;
  final String comment;
}

/// Pop-up rating yang muncul saat sesi konsultasi selesai.
class _PatientRatingDialog extends StatefulWidget {
  const _PatientRatingDialog({
    required this.doctorName,
    required this.specialty,
  });

  final String doctorName;
  final String specialty;

  @override
  State<_PatientRatingDialog> createState() => _PatientRatingDialogState();
}

class _PatientRatingDialogState extends State<_PatientRatingDialog> {
  final _commentCtrl = TextEditingController();
  int _rating = 0;
  String? _error;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (_rating < 1) {
      setState(() => _error = 'Pilih rating bintang terlebih dahulu.');
      return;
    }
    Navigator.of(context).pop(
      _PatientRatingResult(rating: _rating, comment: _commentCtrl.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      title: Row(
        children: [
          Icon(Icons.rate_review_rounded, color: scheme.primary),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Beri Rating Dokter',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sesi konsultasi telah selesai. Bagaimana pengalaman Anda '
              'dengan dokter ini?',
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.doctorName,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            if (widget.specialty.trim().isNotEmpty)
              Text(
                widget.specialty,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (index) {
                final star = index + 1;
                return IconButton(
                  onPressed: () => setState(() {
                    _rating = star;
                    _error = null;
                  }),
                  icon: Icon(
                    star <= _rating
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: Colors.amber,
                    size: 36,
                  ),
                );
              }),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _commentCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Tulis ulasan Anda (opsional)',
                filled: true,
                fillColor: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Nanti'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _submit,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Kirim'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.scheme});

  final ConsultationMessage message;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final fromDoctor = message.fromDoctor;
    final align = fromDoctor ? Alignment.centerLeft : Alignment.centerRight;
    final color = fromDoctor ? Colors.white : scheme.primary;
    final textColor = fromDoctor ? Colors.black87 : Colors.white;

    return Align(
      alignment: align,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(fromDoctor ? 4 : 16),
            bottomRight: Radius.circular(fromDoctor ? 16 : 4),
          ),
          border: fromDoctor
              ? Border.all(color: const Color(0xFFE5E7EB))
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.text,
              style: TextStyle(fontSize: 13, color: textColor, height: 1.4),
            ),
            const SizedBox(height: 4),
            Text(
              '${message.sentAt.hour.toString().padLeft(2, '0')}:'
              '${message.sentAt.minute.toString().padLeft(2, '0')}',
              style: TextStyle(
                fontSize: 10,
                color: textColor.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
