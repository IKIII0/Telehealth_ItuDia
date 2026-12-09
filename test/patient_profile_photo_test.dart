import 'package:Telehealth/features/profile/presentation/pages/profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets('Foto profil pada layar $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
      await tester.pump();

      final button = find.widgetWithIcon(
        IconButton,
        Icons.photo_camera_outlined,
      );
      expect(button.hitTestable(), findsOneWidget);
      expect(tester.widget<IconButton>(button).tooltip, 'Ganti foto profil');
      expect(tester.widget<IconButton>(button).onPressed, isNull);
      expect(find.text('Ganti foto profil'), findsNothing);
      expect(
        tester.widget<CircleAvatar>(find.byType(CircleAvatar)).foregroundImage,
        isNull,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
