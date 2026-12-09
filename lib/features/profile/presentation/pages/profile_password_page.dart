import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

class ProfilePasswordPage extends StatefulWidget {
  const ProfilePasswordPage({
    super.key,
    required this.accountId,
    this.onChange,
  });

  final String? accountId;
  @visibleForTesting
  final Future<void> Function(String current, String replacement)? onChange;

  @override
  State<ProfilePasswordPage> createState() => _ProfilePasswordPageState();
}

class _ProfilePasswordPageState extends State<ProfilePasswordPage> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _replacement = TextEditingController();
  final _confirmation = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _replacement.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _changeWithFirebase(String current, String replacement) async {
    final auth = Firebase.apps.isEmpty ? null : FirebaseAuth.instance;
    final user = auth?.currentUser;
    final email = user?.email;
    if (user == null || user.uid != widget.accountId) {
      throw FirebaseAuthException(code: 'no-active-session');
    }
    if (email == null ||
        !user.providerData.any((p) => p.providerId == 'password')) {
      throw FirebaseAuthException(code: 'no-password-provider');
    }
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: current),
    );
    if (auth?.currentUser?.uid != user.uid) {
      throw FirebaseAuthException(code: 'no-active-session');
    }
    await user.updatePassword(replacement);
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      await (widget.onChange ?? _changeWithFirebase)(
        _current.text,
        _replacement.text,
      );
    } on FirebaseAuthException catch (exception) {
      error = switch (exception.code) {
        'wrong-password' ||
        'invalid-credential' ||
        'invalid-login-credentials' => 'Password saat ini tidak cocok.',
        'weak-password' || 'password-does-not-meet-requirements' =>
          'Password baru belum memenuhi aturan keamanan akun.',
        'too-many-requests' => 'Terlalu banyak percobaan. Coba lagi nanti.',
        'network-request-failed' => 'Periksa koneksi, lalu coba lagi.',
        'no-password-provider' =>
          'Akun ini tidak memakai login dengan password.',
        'no-active-session' ||
        'user-token-expired' ||
        'requires-recent-login' =>
          'Silakan masuk kembali untuk mengganti password.',
        _ => 'Password belum berhasil diganti. Coba lagi.',
      };
    } catch (_) {
      error = 'Password belum berhasil diganti. Coba lagi.';
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Ganti Password')),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _field(
                  _current,
                  'Password saat ini',
                  (value) => value == null || value.isEmpty
                      ? 'Masukkan password saat ini.'
                      : null,
                ),
                const SizedBox(height: 16),
                _field(_replacement, 'Password baru', (value) {
                  if (value == null || value.trim().length < 6) {
                    return 'Gunakan minimal 6 karakter.';
                  }
                  if (value == _current.text) {
                    return 'Gunakan password yang berbeda.';
                  }
                  return null;
                }),
                const SizedBox(height: 16),
                _field(
                  _confirmation,
                  'Ulangi password baru',
                  (value) => value != _replacement.text
                      ? 'Konfirmasi password tidak cocok.'
                      : null,
                ),
                if (_error case final message?) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(message, style: TextStyle(color: scheme.error)),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Menyimpan…' : 'Simpan password'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    FormFieldValidator<String> validator,
  ) {
    return TextFormField(
      controller: controller,
      enabled: !_saving,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.visiblePassword,
      decoration: InputDecoration(
        labelText: label,
        errorMaxLines: 2,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      validator: validator,
    );
  }
}
