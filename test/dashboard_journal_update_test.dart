import 'package:Telehealth/core/routing/app_routes.dart';
import 'package:Telehealth/data/models/journal.dart';
import 'package:Telehealth/data/repositories/journal_repository.dart';
import 'package:Telehealth/features/dashboard/presentation/pages/dashboard_page.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  for (final size in [const Size(360, 640), const Size(320, 568)]) {
    testWidgets('Grafik beranda berubah setelah simpan jurnal pada $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const DashboardPage()),
          GoRoute(
            name: AppRoutes.patientJournalName,
            path: AppRoutes.patientJournalPath,
            builder: (_, _) => const _JournalSavePage(),
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(() async {
        final repo = JournalRepository.instance;
        final entries = await repo.fetchEntries();
        for (final entry in entries.where(
          (e) => e.note == 'uji pembaruan grafik',
        )) {
          await repo.delete(entry.id);
        }
      });

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('123/81'), findsNothing);
      await tester.tap(find.byKey(const Key('journal_detail_arrow_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan catatan uji'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardPage), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('123/81'), findsOneWidget);
      expect(find.text('123'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

class _JournalSavePage extends StatelessWidget {
  const _JournalSavePage();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () async {
          await JournalRepository.instance.create(
            JournalEntry(
              id: '',
              categoryId: 'cat1',
              value: 123,
              systolic: 123,
              diastolic: 81,
              date: DateTime(2030),
              status: 'Normal',
              note: 'uji pembaruan grafik',
            ),
          );
          if (context.mounted) context.pop();
        },
        child: const Text('Simpan catatan uji'),
      ),
    ),
  );
}
