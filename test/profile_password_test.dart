import 'package:Telehealth/features/profile/presentation/pages/profile_page.dart';
import 'package:Telehealth/features/profile/presentation/pages/profile_password_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets('Menu profil membuka form password pada $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
      final menu = find.text('Ganti Password');
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();

      expect(find.byType(ProfilePasswordPage), findsOneWidget);
      await tester.tap(find.text('Simpan password'));
      await tester.pumpAndSettle();
      expect(find.text('Masukkan password saat ini.'), findsOneWidget);
      expect(find.text('Gunakan minimal 6 karakter.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Konfirmasi harus cocok dan penolakan tetap di form', (
    tester,
  ) async {
    final attempts = <(String, String)>[];
    bool? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () async {
                  changed = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => ProfilePasswordPage(
                        accountId: 'patient-test',
                        onChange: (current, replacement) async {
                          attempts.add((current, replacement));
                          if (attempts.length == 1)
                            throw FirebaseAuthException(
                              code: 'invalid-credential',
                            );
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Buka form'),
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Buka form'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'lama-test');
    await tester.enterText(fields.at(1), 'baru-test');
    await tester.enterText(fields.at(2), 'tidak cocok');
    final save = find.text('Simpan password');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Konfirmasi password tidak cocok.'), findsOneWidget);
    expect(attempts, isEmpty);

    await tester.enterText(fields.at(2), 'baru-test');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Password saat ini tidak cocok.'), findsOneWidget);
    expect(changed, isNull);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(attempts, [('lama-test', 'baru-test'), ('lama-test', 'baru-test')]);
    expect(changed, isTrue);
    expect(tester.takeException(), isNull);
  });
}
