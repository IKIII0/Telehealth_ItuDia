import 'dart:async';

import 'package:flutter/material.dart';

import 'package:Telehealth/core/widgets/app_dialogs.dart';
import 'package:Telehealth/data/models/consultation_session.dart';
import 'package:Telehealth/data/repositories/consultation_repository.dart';

/// Tab Percakapan: dokter berkirim pesan dengan pasien selama sesi.
///
/// Pesan disimpan pada `consultation_messages` (tabel yang sama dengan yang
/// dipakai pasien), sehingga kedua pihak melihat percakapan yang sama.
/// Pesan baru hanya bisa dikirim saat sesi berstatus berlangsung.
class ConsultationChatTab extends StatefulWidget {
  const ConsultationChatTab({super.key, required this.session});

  final ConsultationSession session;

  @override
  State<ConsultationChatTab> createState() => _ConsultationChatTabState();
}

class _ConsultationChatTabState extends State<ConsultationChatTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<ConsultationMessage> _messages = [];
  bool _loading = true;
  bool _sending = false;
  bool _patientTyping = false;
  String? _error;
  Timer? _poll;

  bool get _canSend =>
      widget.session.status == ConsultationStatus.ongoing && !_sending;

  ConsultationRepository get _repo => ConsultationRepository.instance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ConsultationChatTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.status != widget.session.status) {
      _syncPolling();
    }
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
      final messages = await _repo.getMessages(widget.session.sessionId);
      if (!mounted) return;
      // Pastikan urutan kronologis (terlama → terbaru) walau sumber data
      // mengembalikan urutan lain.
      final ordered = List<ConsultationMessage>.of(messages)
        ..sort((a, b) => a.sentAt.compareTo(b.sentAt));
      setState(() {
        _messages = ordered;
        _loading = false;
        _error = null;
      });
      _scrollToEnd();
      _syncPolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Gagal memuat percakapan: $e';
      });
    }
  }

  /// Pesan pasien masuk tanpa refresh saat sesi berlangsung.
  void _syncPolling() {
    if (_repo.isRemote && widget.session.status == ConsultationStatus.ongoing) {
      _poll ??= Timer.periodic(const Duration(seconds: 5), (_) => _load());
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      // Daftar normal: posisi terjauh = pesan terbaru di bawah.
      _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || !_canSend) return;

    setState(() => _sending = true);
    _inputCtrl.clear();
    try {
      final sent = await _repo.sendDoctorMessage(
        widget.session.sessionId,
        text,
      );
      if (!mounted) return;
      setState(() {
        _messages = [..._messages, sent];
        _sending = false;
      });
      _scrollToEnd();

      // Mode simulasi: tiru balasan pasien agar demo tetap hidup.
      if (!_repo.isRemote) {
        setState(() => _patientTyping = true);
        await Future<void>.delayed(const Duration(milliseconds: 800));
        final reply = await _repo.simulatePatientReply(
          widget.session.sessionId,
        );
        if (!mounted) return;
        setState(() {
          _patientTyping = false;
          if (reply != null) _messages = [..._messages, reply];
        });
        _scrollToEnd();
        return;
      }

      // Pesan pasien dari perangkat lain langsung disegarkan.
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _patientTyping = false;
      });
      _inputCtrl.text = text;
      showAppSnack(context, 'Pesan gagal terkirim: $e', success: false);
    }
  }

  String _formatTime(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String get _inputHint => switch (widget.session.status) {
    ConsultationStatus.requested => 'Terima permintaan untuk membalas',
    ConsultationStatus.ongoing => 'Tulis pesan untuk pasien...',
    ConsultationStatus.scheduled => 'Mulai konsultasi untuk mengirim pesan',
    ConsultationStatus.completed => 'Sesi telah selesai',
    ConsultationStatus.cancelled => 'Sesi dibatalkan',
  };

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scheme = Theme.of(context).colorScheme;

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
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Coba Lagi')),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: Text(
                    'Belum ada percakapan.',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                )
              : ListView.builder(
                  key: const Key('consultation_chat_list'),
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  itemCount: _messages.length + (_patientTyping ? 1 : 0),
                  itemBuilder: (context, i) {
                    // Pesan terbaru selalu di bawah; indikator mengetik paling
                    // bawah karena muncul setelah pesan terakhir.
                    if (i >= _messages.length) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${widget.session.patientName} sedang mengetik...',
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      );
                    }
                    final message = _messages[i];
                    return _Bubble(
                      message: message,
                      time: _formatTime(message.sentAt),
                      scheme: scheme,
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('consultation_chat_input'),
                    controller: _inputCtrl,
                    enabled:
                        widget.session.status == ConsultationStatus.ongoing,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: _inputHint,
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFFF5F7FA),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  key: const Key('consultation_chat_send'),
                  onPressed: _canSend ? _send : null,
                  icon: const Icon(Icons.send_rounded, size: 20),
                  tooltip: 'Kirim',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.time,
    required this.scheme,
  });

  final ConsultationMessage message;
  final String time;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromDoctor;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.75,
        ),
        decoration: BoxDecoration(
          color: mine ? scheme.primary : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(mine ? 14 : 2),
            bottomRight: Radius.circular(mine ? 2 : 14),
          ),
          border: mine ? null : Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              message.text,
              style: TextStyle(
                fontSize: 14,
                color: mine ? scheme.onPrimary : Colors.black87,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              time,
              style: TextStyle(
                fontSize: 10,
                color: mine ? Colors.white70 : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
