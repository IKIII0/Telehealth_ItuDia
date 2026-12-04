import 'dart:async';
import 'dart:convert';

import 'package:Telehealth/data/models/user.dart';
import 'package:Telehealth/data/repositories/auth_repository.dart';
import 'package:Telehealth/data/repositories/patient_profile_repository.dart';
import 'package:Telehealth/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final original = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgYGAAAAAEAAH2FzhVAAAAAElFTkSuQmCC',
  );
  final replacement = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
  );
  final avatar = find.byWidgetPredicate(
    (widget) => widget is Image && widget.image is MemoryImage,
  );
  const patient = AppUser(
    id: 'patient-1',
    name: 'Pasien Uji',
    email: 'patient@example.com',
    role: UserRole.patient,
  );
  const otherPatient = AppUser(
    id: 'patient-2',
    name: 'Akun Lain',
    email: 'other@example.com',
    role: UserRole.patient,
  );

  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets(
      'Home memakai foto akun aktif dan mengikuti perubahan pada $size',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        final auth = AuthRepository.instance..updateCurrentUser(patient);
        addTearDown(auth.restoreSession);
        final client = SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            final path = request.url.path;
            if (path.endsWith('/patient-avatars/patient-1/avatar')) {
              return switch (request.method) {
                'GET' => http.Response.bytes(original, 200),
                'POST' => http.Response(
                  '{"Key":"patient-avatars/patient-1/avatar"}',
                  200,
                ),
                _ => throw StateError('Unexpected request: $request'),
              };
            }
            expect(path, endsWith('/patient-avatars/patient-2/avatar'));
            expect(request.method, 'GET');
            return http.Response('{"message":"Not found"}', 404);
          }),
        );
        addTearDown(() => unawaited(client.dispose()));
        final repository = PatientProfileRepository(avatarClient: client);

        await tester.pumpWidget(
          MaterialApp(home: DashboardPage(profileRepository: repository)),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(avatar, findsOneWidget);
        expect(
          (tester.widget<Image>(avatar).image as MemoryImage).bytes,
          original,
        );

        await repository.saveAvatar(replacement, accountId: patient.id);
        await tester.pump();
        expect(
          (tester.widget<Image>(avatar).image as MemoryImage).bytes,
          replacement,
        );
        expect(tester.takeException(), isNull);

        auth.updateCurrentUser(otherPatient);
        await tester.pump();
        await tester.pumpAndSettle();
        expect(avatar, findsNothing);
        expect(find.text('AL'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
