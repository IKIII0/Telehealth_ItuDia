import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:Telehealth/features/profile/presentation/pages/profile_photo_crop_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets('Pratinjau dan hasil potong pada $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.blue, BlendMode.src);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(240, 400);
      addTearDown(image.dispose);
      addTearDown(picture.dispose);
      Uint8List? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<Uint8List>(
                      MaterialPageRoute(
                        builder: (_) => ProfilePhotoCropPage(image: image),
                      ),
                    );
                  },
                  child: const Text('Buka editor'),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('Buka editor'));
      await tester.pumpAndSettle();
      final preview = find.byKey(const Key('profile_crop_preview'));
      final initial = tester.widget<CustomPaint>(preview).painter!;
      tester.widget<Slider>(find.byType(Slider)).onChanged!(2);
      await tester.pump();
      final zoomed = tester.widget<CustomPaint>(preview).painter!;
      expect(zoomed.shouldRepaint(initial), isTrue);
      await tester.drag(preview, const Offset(45, 0));
      await tester.pump();
      expect(
        tester.widget<CustomPaint>(preview).painter!.shouldRepaint(zoomed),
        isTrue,
      );
      final accept = find.text('Gunakan foto');
      await tester.ensureVisible(accept);
      await tester.runAsync(() async {
        await tester.tap(accept);
        for (var i = 0; i < 50 && result == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      final bytes = result!;
      expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      final header = ByteData.sublistView(bytes);
      expect(header.getUint32(16), 512);
      expect(header.getUint32(20), 512);
      expect(tester.takeException(), isNull);
    });
  }
}
