import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/core/widgets/app_logo.dart';
import 'package:Telehealth/features/authentication/presentation/pages/splash_screen.dart';
import 'package:Telehealth/mascot/ai_mascot.dart';
import 'package:Telehealth/mascot/mascot_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets('Maskot splash melambai sebelum membuka login pada $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const SplashScreen()),
          GoRoute(
            name: AppRoutes.loginName,
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('Login tujuan')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      final mascot = find.byType(AIMascot);
      expect(find.byType(AppLogo), findsNothing);
      final controller = tester.widget<AIMascot>(mascot).controller!;
      expect(controller.state, MascotState.greeting);
      final drawing = find.descendant(
        of: mascot,
        matching: find.byType(CustomPaint),
      );
      final initial = tester.widget<CustomPaint>(drawing).painter!;
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester.widget<CustomPaint>(drawing).painter!.shouldRepaint(initial),
        isTrue,
      );
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pumpAndSettle();
      expect(find.text('Login tujuan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Maskot idle bergerak singkat berkala dengan jeda', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: AIMascot())),
      ),
    );
    final drawing = find.descendant(
      of: find.byType(AIMascot),
      matching: find.byType(CustomPaint),
    );
    final initial = tester.widget<CustomPaint>(drawing).painter!;
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 150));
    final moving = tester.widget<CustomPaint>(drawing).painter!;
    expect(moving.shouldRepaint(initial), isTrue);
    await tester.pump(const Duration(milliseconds: 500));
    final resting = tester.widget<CustomPaint>(drawing).painter!;
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.widget<CustomPaint>(drawing).painter!.shouldRepaint(resting),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Maskot splash statis ketika pengurangan gerak aktif', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: SplashScreen(),
        ),
      ),
    );
    final drawing = find.descendant(
      of: find.byType(AIMascot),
      matching: find.byType(CustomPaint),
    );
    final initial = tester.widget<CustomPaint>(drawing).painter!;
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<CustomPaint>(drawing).painter!.shouldRepaint(initial),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}
