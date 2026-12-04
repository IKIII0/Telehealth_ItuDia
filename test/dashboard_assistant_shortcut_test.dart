import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/core/widgets/patient_assistant_shortcut.dart';
import 'package:Telehealth/core/widgets/patient_shell_scaffold.dart';
import 'package:Telehealth/features/chat/presentation/pages/conversation_list_page.dart';
import 'package:Telehealth/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:Telehealth/features/profile/presentation/pages/profile_page.dart';
import 'package:Telehealth/mascot/ai_mascot.dart';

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
                      builder: (context, state) => const DashboardPage(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/chat',
                      builder: (context, state) => const ConversationListPage(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/profile',
                      builder: (context, state) => const ProfilePage(),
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
        expect(tester.getSize(shortcut), const Size.square(56));
        final navbar = find.byType(NavigationBar);
        final header = find.byType(AppBar);
        final beforeDrag = tester.getRect(shortcut);
        expect(beforeDrag.bottom, lessThan(tester.getTopLeft(navbar).dy));
        await tester.drag(shortcut, const Offset(-700, -700));
        await tester.pump();
        final afterDrag = tester.getRect(shortcut);
        expect(afterDrag.left, closeTo(12, 0.1));
        expect(
          afterDrag.top,
          closeTo(tester.getBottomLeft(header).dy + 12, 0.1),
        );
        expect(find.text('Chatbot'), findsNothing);
        final quickAction = find.byKey(const Key('symptom_checker_button'));
        expect(
          find.descendant(of: quickAction, matching: find.byType(AIMascot)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: quickAction, matching: find.byType(Image)),
          findsNothing,
        );

        await tester.drag(shortcut, const Offset(700, 700));
        await tester.pump();
        final lowerRight = tester.getRect(shortcut);
        expect(lowerRight.right, closeTo(size.width - 12, 0.1));
        expect(
          lowerRight.bottom,
          closeTo(tester.getTopLeft(navbar).dy - 12, 0.1),
        );
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -300),
        );
        await tester.pump();
        expect(tester.getRect(shortcut), lowerRight);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Chat'));
        await tester.pumpAndSettle();
        expect(find.byType(ConversationListPage), findsOneWidget);
        expect(shortcut, findsOneWidget);
        expect(tester.takeException(), isNull);
        final chatStart = tester.getRect(shortcut);
        expect(chatStart.left, closeTo(12, 0.1));
        expect(
          chatStart.overlaps(tester.getRect(find.byType(FloatingActionButton))),
          isFalse,
        );
        await tester.drag(shortcut, const Offset(90, -90));
        await tester.pump();
        final chatAfterDrag = tester.getRect(shortcut);
        expect(chatAfterDrag.left, greaterThan(chatStart.left));
        expect(chatAfterDrag.top, lessThan(chatStart.top));
        expect(chatAfterDrag.top, greaterThan(tester.getBottomLeft(header).dy));
        expect(find.text('Chatbot'), findsNothing);
        await tester.tap(
          find.descendant(of: navbar, matching: find.text('Profil')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ProfilePage), findsOneWidget);
        expect(shortcut, findsOneWidget);
        expect(tester.takeException(), isNull);
        final profileStart = tester.getRect(shortcut);
        await tester.drag(shortcut, const Offset(-700, -700));
        await tester.pump();
        final profileAfterDrag = tester.getRect(shortcut);
        expect(profileAfterDrag.left, lessThan(profileStart.left));
        expect(
          profileAfterDrag.top,
          closeTo(tester.getBottomLeft(header).dy + 12, 0.1),
        );
        expect(find.text('Chatbot'), findsNothing);
        await tester.tap(shortcut);
        await tester.pumpAndSettle();
        expect(find.text('Chatbot'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(ProfilePage), findsOneWidget);
        expect(tester.getRect(shortcut), profileAfterDrag);
        await tester.tap(
          find.descendant(of: navbar, matching: find.text('Chat')),
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(shortcut), chatAfterDrag);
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
        home: Scaffold(body: PatientAssistantBubble(child: SizedBox.shrink())),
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
            body: PatientAssistantBubble(child: SizedBox.shrink()),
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
