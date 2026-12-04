import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/core/widgets/patient_assistant_shortcut.dart';
import 'package:Telehealth/core/widgets/patient_shell_scaffold.dart';
import 'package:Telehealth/mascot/ai_mascot.dart';
import 'package:Telehealth/features/dashboard/presentation/pages/dashboard_page.dart';

void main() {
  for (final size in [const Size(360, 640), const Size(320, 568)]) {
    testWidgets(
      'Pintasan asisten tetap terlihat dan membuka chatbot pada $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final router = GoRouter(
          initialLocation: '/',
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (context, state, shell) =>
                  PatientShellScaffold(navigationShell: shell),
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/',
                      builder: (context, state) =>
                          const DashboardPage(showAssistantShortcut: false),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/chat',
                      builder: (context, state) =>
                          const Scaffold(body: Text('Daftar percakapan')),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/profile',
                      builder: (context, state) =>
                          const Scaffold(body: Text('Profil pasien')),
                    ),
                  ],
                ),
              ],
            ),
            GoRoute(
              name: AppRoutes.patientSymptomCheckerName,
              path: AppRoutes.patientSymptomCheckerPath,
              builder: (context, state) =>
                  const Scaffold(body: Text('Chatbot')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);

        final shortcut = find.byKey(const Key('dashboard_assistant_shortcut'));
        expect(shortcut, findsOneWidget);
        expect(find.byTooltip('Buka asisten Cek Gejala'), findsOneWidget);
        expect(find.text('Tanya asisten kesehatan'), findsNothing);
        expect(tester.getSize(shortcut).width, lessThan(64));
        final quickAction = find.byKey(const Key('symptom_checker_button'));
        expect(
          find.descendant(of: quickAction, matching: find.byType(AIMascot)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: quickAction, matching: find.byType(Image)),
          findsNothing,
        );

        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -300),
        );
        await tester.pump();
        expect(tester.getRect(shortcut).bottom, lessThanOrEqualTo(size.height));
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Chat'));
        await tester.pumpAndSettle();
        expect(find.text('Daftar percakapan'), findsOneWidget);
        expect(shortcut, findsOneWidget);
        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();
        expect(find.text('Profil pasien'), findsOneWidget);
        expect(shortcut, findsOneWidget);
        await tester.tap(shortcut);
        await tester.pumpAndSettle();
        expect(find.text('Chatbot'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(find.text('Profil pasien'), findsOneWidget);
        expect(shortcut, findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      },
    );
  }

  testWidgets('Maskot vektor bergerak lalu berhenti setelah menyapa', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(bottomNavigationBar: PatientAssistantShortcut()),
      ),
    );
    final paint = find.descendant(
      of: find.byType(AIMascot),
      matching: find.byType(CustomPaint),
    );
    final initial = tester.widget<CustomPaint>(paint).painter!;
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<CustomPaint>(paint).painter!.shouldRepaint(initial),
      isTrue,
    );
    await tester.pump(const Duration(seconds: 2));
    final settled = tester.widget<CustomPaint>(paint).painter!;
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<CustomPaint>(paint).painter!.shouldRepaint(settled),
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reduced motion menonaktifkan animasi masuk', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const Scaffold(
            bottomNavigationBar: PatientAssistantShortcut(),
          ),
        ),
      ),
    );
    final paint = find.descendant(
      of: find.byType(AIMascot),
      matching: find.byType(CustomPaint),
    );
    final initial = tester.widget<CustomPaint>(paint).painter!;
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.widget<CustomPaint>(paint).painter!.shouldRepaint(initial),
      isFalse,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
