import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Telehealth/features/consultation/presentation/pages/consultation_session_page.dart';

/// Regresi: halaman sesi dokter tidak boleh overflow di layar pendek.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final size in [const Size(720, 1280), const Size(640, 1136)]) {
    testWidgets(
      'sesi konsultasi tidak overflow pada ${size.width ~/ 2}x${size.height ~/ 2}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const MaterialApp(home: ConsultationSessionPage(sessionId: 'apt-d1')),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 100));

        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      },
    );
  }
}
