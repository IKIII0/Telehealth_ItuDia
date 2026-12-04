import 'dart:async';
import 'dart:convert';

import 'package:Telehealth/core/supabase/supabase_config.dart';
import 'package:Telehealth/core/widgets/patient_nav_bar.dart';
import 'package:Telehealth/mascot/ai_mascot.dart';
import 'package:Telehealth/mascot/mascot_controller.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SymptomCheckerPage extends StatefulWidget {
  const SymptomCheckerPage({
    super.key,
    this.showNavBar = false,
    this.testClient,
    this.testTokenProvider,
  });

  final bool showNavBar;
  @visibleForTesting
  final SupabaseClient? testClient;
  @visibleForTesting
  final Future<String?> Function()? testTokenProvider;

  @override
  State<SymptomCheckerPage> createState() => _SymptomCheckerPageState();
}

class _SymptomCheckerPageState extends State<SymptomCheckerPage> {
  static const _maxMessageLength = 1000;
  static const _maxRequestBytes = 4096;
  static const _maxRequestMessages = 12;
  static const _loginError = 'Silakan masuk kembali sebelum mengirim pesan.';
  static const _unavailableError =
      'Asisten sedang tidak tersedia. Coba lagi nanti.';
  final _controller = TextEditingController();
  final _mascot = MascotController()..greet();
  final _chatScroll = ScrollController();
  final _messages = <Map<String, String>>[];
  bool _consent = false;
  bool _loading = false;
  Map<String, String>? _pendingMessage;
  String? _error;
  String? _disclaimer;

  @override
  void dispose() {
    _mascot.dispose();
    _controller.dispose();
    _chatScroll.dispose();
    super.dispose();
  }

  String? _requestBody(Map<String, String> pending) {
    final history = [
      ..._messages.skip(
        (_messages.length - (_maxRequestMessages - 2)).clamp(
          0,
          _messages.length,
        ),
      ),
      pending,
    ];
    while (true) {
      final body = jsonEncode({'messages': history});
      if (utf8.encode(body).length <= _maxRequestBytes) return body;
      if (history.length == 1) return null;
      // Drop a complete turn: the endpoint requires alternating roles.
      history.removeRange(0, 2);
    }
  }

  Future<String?> _idToken() async {
    final provider = widget.testTokenProvider;
    if (provider != null) return provider();
    if (Firebase.apps.isEmpty) return null;
    return FirebaseAuth.instance.currentUser?.getIdToken();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (!_consent || _loading || text.isEmpty) return;
    final pending = {'role': 'user', 'content': text};
    final body = text.length > _maxMessageLength ? null : _requestBody(pending);
    if (body == null) {
      setState(
        () => _error = 'Pesan terlalu panjang. Persingkat pesan dan coba lagi.',
      );
      _mascot.error();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _pendingMessage = pending;
      _error = null;
      _controller.clear();
    });
    _mascot.think();
    _scrollToLatest();
    try {
      final client = widget.testClient ?? SupabaseConfig.firebaseAuthClient;
      if (client == null) {
        _reportSendFailure('supabase-not-configured', _unavailableError);
        return;
      }
      final token = await _idToken().timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (token == null || token.trim().isEmpty) {
        _reportSendFailure('firebase-token-missing', _loginError);
        return;
      }
      final response = await client.functions
          .invoke(
            'symptom-summary',
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json; charset=utf-8',
            },
            body: body,
          )
          .timeout(const Duration(seconds: 30));
      if (!mounted) return;
      final data = response.data;
      if (response.status != 200 ||
          data is! Map ||
          data['reply'] is! String ||
          (data['reply'] as String).trim().isEmpty ||
          data['disclaimer'] is! String ||
          (data['disclaimer'] as String).trim().isEmpty ||
          (data['reply'] as String).length > _maxMessageLength ||
          (data['disclaimer'] as String).length > 1000) {
        throw const FormatException('Respons tidak valid');
      }
      setState(() {
        _messages.add(pending);
        _messages.add({
          'role': 'assistant',
          'content': data['reply'] as String,
        });
        _disclaimer = data['disclaimer'] as String;
        _pendingMessage = null;
      });
      _scrollToLatest();
    } on FunctionException catch (error) {
      if (!mounted) return;
      _reportSendFailure('HTTP ${error.status}', switch (error.status) {
        400 || 415 =>
          'Layanan menolak format pesan. Coba perbarui aplikasi (HTTP ${error.status}).',
        401 || 403 => '$_loginError (HTTP ${error.status})',
        404 => 'Layanan Cek Gejala belum tersedia di server (HTTP 404).',
        429 => 'Batas permintaan tercapai. Coba lagi nanti (HTTP 429).',
        502 || 503 => '$_unavailableError (HTTP ${error.status})',
        _ => 'Pesan tidak dapat dikirim (HTTP ${error.status}). Coba lagi.',
      });
    } on FirebaseAuthException {
      _reportSendFailure('auth', _loginError);
    } on TimeoutException {
      _reportSendFailure(
        'timeout',
        'Waktu tunggu habis. Periksa koneksi dan coba lagi.',
      );
    } on FormatException {
      _reportSendFailure(
        'response-format',
        'Balasan server tidak bisa dibaca. Coba lagi nanti.',
      );
    } catch (error) {
      _reportSendFailure(
        error.runtimeType.toString(),
        'Pesan tidak dapat dikirim. Periksa koneksi dan coba lagi.',
      );
    } finally {
      if (mounted) {
        setState(() {
          if (_pendingMessage != null) {
            _controller.value = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          }
          _pendingMessage = null;
          _loading = false;
        });
        if (_error == null) {
          _mascot.speak();
        } else {
          _mascot.error();
        }
      }
    }
  }

  void _reportSendFailure(String code, String message) {
    if (!mounted) return;
    if (kDebugMode) debugPrint('[Cek Gejala] $code');
    setState(() => _error = message);
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _chatScroll.hasClients) _chatScroll.jumpTo(0);
    });
  }

  void _resetChat() {
    FocusScope.of(context).unfocus();
    setState(() {
      _messages.clear();
      _controller.clear();
      _disclaimer = null;
      _error = null;
      _consent = false;
    });
    _mascot.greet();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final media = MediaQuery.of(context);
    final keyboardVisible = media.viewInsets.bottom > 0;
    final reduceMotion = media.disableAnimations || media.accessibleNavigation;
    final status =
        _error ?? (_loading ? 'Asisten sedang menyiapkan jawaban…' : null);
    final draftLength = _controller.text.trim().length;
    final outline = OutlineInputBorder(borderRadius: BorderRadius.circular(14));
    final pending = _pendingMessage;
    final disclaimer = _disclaimer;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            AIMascot(
              key: const Key('assistant_header_mascot'),
              size: 40,
              controller: _messages.isNotEmpty || pending != null
                  ? _mascot
                  : null,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Cek Gejala', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Percakapan baru',
            onPressed: _loading ? null : _resetChat,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      bottomNavigationBar: widget.showNavBar
          ? const PatientNavBar(currentIndex: 1)
          : null,
      body: SafeArea(
        child: Column(
          children: [
            ColoredBox(
              color: scheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        keyboardVisible
                            ? 'Darurat: segera hubungi layanan darurat atau ke IGD. Jangan tunggu chat.'
                            : 'Darurat: jika sesak berat, nyeri dada berat, atau nyawa terancam, segera hubungi layanan darurat atau ke IGD. Jangan tunggu balasan chat.',
                        style: TextStyle(
                          color: scheme.onErrorContainer,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _messages.isEmpty && pending == null
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                      children: [
                        Center(
                          child: AIMascot(
                            key: const Key('assistant_intro_mascot'),
                            size: 104,
                            controller: _mascot,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Asisten gejala',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Ceritakan apa yang Anda rasakan dan sejak kapan. Jawaban AI bukan diagnosis atau pengganti pemeriksaan dokter.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 16),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            border: Border.all(color: scheme.outlineVariant),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Sebelum mulai',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Jangan sertakan nama, alamat, nomor telepon, atau data yang bisa mengenali Anda. Dalam chat panjang, hanya pesan terbaru yang dikirim sebagai konteks.',
                                  style: TextStyle(fontSize: 13),
                                ),
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  value: _consent,
                                  onChanged: _loading
                                      ? null
                                      : (value) => setState(
                                          () => _consent = value ?? false,
                                        ),
                                  title: const Text(
                                    'Saya setuju teks percakapan dikirim ke Supabase dan Google Gemini untuk diproses.',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      controller: _chatScroll,
                      reverse: true,
                      padding: const EdgeInsets.all(16),
                      itemCount:
                          _messages.length +
                          (pending != null || disclaimer != null ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          if (pending != null) {
                            return _MessageBubble(message: pending);
                          }
                          if (disclaimer != null) {
                            return Text(
                              disclaimer,
                              style: TextStyle(
                                fontSize: 13,
                                color: scheme.onSurfaceVariant,
                              ),
                            );
                          }
                        }
                        return _MessageBubble(
                          message: _messages[_messages.length - index],
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            if (status != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      status,
                      style: TextStyle(
                        color: _error == null
                            ? scheme.onSurfaceVariant
                            : scheme.error,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      enabled: !_loading,
                      maxLength: _maxMessageLength,
                      minLines: 1,
                      maxLines: keyboardVisible ? 2 : 3,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'Tulis keluhan Anda',
                        counterText: '',
                        border: outline,
                        enabledBorder: outline.copyWith(
                          borderSide: BorderSide(color: scheme.outlineVariant),
                        ),
                        filled: true,
                        fillColor: scheme.surfaceContainerLow,
                      ),
                      onChanged: (draft) {
                        setState(() => _error = null);
                        if (draft.trim().isEmpty) {
                          _mascot.idle();
                        } else {
                          _mascot.listen();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: IconButton.filled(
                      tooltip: 'Kirim',
                      onPressed: _consent && !_loading && draftLength > 0
                          ? _send
                          : null,
                      icon: _loading && reduceMotion
                          ? const Icon(
                              Icons.hourglass_empty_rounded,
                              semanticLabel: 'Mengirim',
                            )
                          : _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                semanticsLabel: 'Mengirim',
                              ),
                            )
                          : const Icon(Icons.send_rounded),
                    ),
                  ),
                ],
              ),
            ),
            if (draftLength > 0)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    '$draftLength / $_maxMessageLength',
                    style: TextStyle(
                      fontSize: 12,
                      color: draftLength > _maxMessageLength
                          ? scheme.error
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});
  final Map<String, String> message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isUser = message['role'] == 'user';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          if (!isUser) ...[const AIMascot(size: 36), const SizedBox(width: 8)],
          Flexible(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isUser ? scheme.primary : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                message['content']!,
                style: TextStyle(
                  color: isUser ? scheme.onPrimary : scheme.onSurface,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
