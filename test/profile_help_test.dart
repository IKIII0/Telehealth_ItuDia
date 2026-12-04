import 'package:Telehealth/features/profile/presentation/pages/profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets('Menu Bantuan membuka panduan pada $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
      final menu = find.text('Bantuan');
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();

      expect(find.text('Pertanyaan umum'), findsOneWidget);
      await tester.tap(find.text('Bagaimana cara memulai konsultasi?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Profil → Konsultasi Saya'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
