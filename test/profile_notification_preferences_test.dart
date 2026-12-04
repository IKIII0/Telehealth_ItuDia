import 'package:Telehealth/data/repositories/patient_notification_preferences.dart';
import 'package:Telehealth/features/profile/presentation/pages/profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    testWidgets('Preferensi profil pada $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
      final preferences = find.byType(SwitchListTile);
      expect(preferences, findsNWidgets(2));
      expect(find.text('Email Promosi'), findsNothing);
      await tester.ensureVisible(find.text('Pengingat Chat Dokter'));
      await tester.pump();
      expect(find.text('Pengingat Chat Dokter').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Izin perangkat hanya diminta secara eksplisit',
    (tester) async {
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      var requests = 0;
      var allowed = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        return switch (call.method) {
          'initialize' => true,
          'areNotificationsEnabled' => allowed,
          'requestNotificationsPermission' =>
            ++requests > 1 ? (allowed = true) : false,
          _ => throw StateError(call.method),
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final preferences = PatientNotificationPreferences.instance;
      expect(await preferences.permission(), isFalse);
      expect(requests, 0);
      expect(await preferences.permission(request: true), isFalse);
      expect(await preferences.permission(request: true), isTrue);
      expect(await preferences.permission(request: true), isTrue);
      expect(requests, 2);
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );
}
