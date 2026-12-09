import 'package:Telehealth/data/models/doctor.dart';
import 'package:Telehealth/features/consultation/presentation/pages/consultation_checkout_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets('Checkout tanpa pemilih profil pada $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: ConsultationCheckoutPage(
            doctorId: 'doctor-test',
            doctor: Doctor(
              id: 'doctor-test',
              name: 'Dokter Uji',
              specialization: 'Dokter Umum',
              experience: 5,
              rating: 0,
              price: 50000,
              available: true,
              hospital: 'Klinik Uji',
              bio: '',
              education: '',
            ),
          ),
        ),
      );

      expect(find.text('Pilih profil pasien'), findsNothing);
      expect(
        find.byKey(const Key('consultation_complaint_field')),
        findsOneWidget,
      );
      expect(find.text('Metode pembayaran'), findsOneWidget);
      expect(
        find.text('Bayar & Mulai Konsultasi').hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
