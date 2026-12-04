import 'package:Telehealth/features/profile/presentation/pages/profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets('Menu Tentang Aplikasi membuka info pada $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
      final menu = find.text('Tentang Aplikasi');
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();

      expect(find.byType(AboutDialog), findsOneWidget);
      expect(find.text('Telehealth App'), findsOneWidget);
      expect(find.text('0.1.0'), findsOneWidget);
      expect(find.textContaining('Telehealth membantu pasien'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
