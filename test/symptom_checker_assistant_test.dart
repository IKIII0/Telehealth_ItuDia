import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// The Supabase test client uses its existing transitive HTTP dependency.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:Telehealth/features/symptom_checker/presentation/pages/symptom_checker_page.dart';
import 'package:Telehealth/mascot/ai_mascot.dart';
import 'package:Telehealth/mascot/mascot_state.dart';

List<dynamic> requestMessages(http.Request request) =>
    (jsonDecode(request.body) as Map<String, dynamic>)['messages']
        as List<dynamic>;

MascotState mascotState(WidgetTester tester, String location) => tester
    .widget<AIMascot>(find.byKey(Key('assistant_${location}_mascot')))
    .controller!
    .state;

void main() {
  Future<void> consent(WidgetTester tester) async {
    final checkbox = find.byType(Checkbox);
    await tester.ensureVisible(checkbox);
    await tester.pump();
    await tester.tap(checkbox);
    await tester.pump();
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byTooltip('Kirim'));
    await tester.pump();
    // FunctionsClient decodes JSON outside the widget test's fake clock.
    final loading = find.text('MediBot sedang menyiapkan jawaban…');
    for (var i = 0; i < 40 && loading.evaluate().isNotEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(loading, findsNothing);
  }

  testWidgets('Persetujuan, token, kontrak chat dan riwayat', (tester) async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'reply': 'Jawaban server',
            'disclaimer': 'Disclaimer server',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(() => unawaited(client.dispose()));
    await tester.pumpWidget(
      MaterialApp(
        home: SymptomCheckerPage(
          testClient: client,
          testTokenProvider: () async => 'firebase-token',
        ),
      ),
    );
    expect(find.text('MediBot'), findsOneWidget);
    expect(find.text('Halo! Ceritakan keluhanmu.'), findsOneWidget);
    expect(find.text('Asisten gejala'), findsNothing);
    expect(find.textContaining('layanan AI pihak ketiga'), findsNothing);
    expect(find.textContaining('Supabase'), findsNothing);
    expect(find.textContaining('Google Gemini'), findsNothing);
    expect(find.text('Setuju pesan diproses AI'), findsOneWidget);
    expect(find.textContaining('bukan diagnosis'), findsNothing);
    expect(find.byType(AIMascot), findsNWidgets(2));
    expect(mascotState(tester, 'intro'), MascotState.greeting);
    await tester.enterText(find.byType(TextField), 'Sakit kepala');
    await tester.pump();
    expect(
      tester
          .widget<IconButton>(
            find
                .ancestor(
                  of: find.byTooltip('Kirim'),
                  matching: find.byType(IconButton),
                )
                .first,
          )
          .onPressed,
      isNull,
    );
    expect(requests, isEmpty);
    expect(mascotState(tester, 'intro'), MascotState.listening);
    await consent(tester);
    await send(tester, 'Sakit kepala');
    expect(requests, hasLength(1));
    expect(requests.first.headers['authorization'], 'Bearer firebase-token');
    expect(
      requests.first.headers['content-type'],
      startsWith('application/json'),
    );
    expect(requests.first.url.path, '/functions/v1/symptom-summary');
    expect(jsonDecode(requests.first.body), {
      'messages': [
        {'role': 'user', 'content': 'Sakit kepala'},
      ],
    });
    expect(find.text('Jawaban server'), findsOneWidget);
    expect(find.text('Disclaimer server'), findsNothing);
    expect(mascotState(tester, 'header'), MascotState.speaking);
    final replyMascot = find.byKey(const Key('assistant_reply_mascot'));
    expect(replyMascot, findsOneWidget);
    expect(
      tester.widget<AIMascot>(replyMascot).controller?.state,
      MascotState.speaking,
    );
    await tester.pump(const Duration(milliseconds: 850));
    expect(mascotState(tester, 'header'), MascotState.idle);
    expect(
      tester.widget<AIMascot>(replyMascot).controller?.state,
      MascotState.idle,
    );
    await send(tester, 'Sejak kemarin');
    expect(jsonDecode(requests.last.body), {
      'messages': [
        {'role': 'user', 'content': 'Sakit kepala'},
        {'role': 'assistant', 'content': 'Jawaban server'},
        {'role': 'user', 'content': 'Sejak kemarin'},
      ],
    });
    await tester.tap(find.byTooltip('Percakapan baru'));
    await tester.pumpAndSettle();
    expect(find.text('Jawaban server'), findsNothing);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Respons tidak valid mempertahankan pesan untuk dicoba lagi', (
    tester,
  ) async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({'reply': 'Tidak lengkap'}),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    addTearDown(() => unawaited(client.dispose()));
    await tester.pumpWidget(
      MaterialApp(
        home: SymptomCheckerPage(
          testClient: client,
          testTokenProvider: () async => 'token',
        ),
      ),
    );
    await consent(tester);
    await send(tester, 'Keluhan');
    expect(
      find.textContaining('Balasan server tidak bisa dibaca'),
      findsOneWidget,
    );
    expect(find.text('Keluhan'), findsOneWidget);
    expect(find.text('Tidak lengkap'), findsNothing);
    expect(mascotState(tester, 'intro'), MascotState.error);
  });

  for (final status in [400, 404, 429, 503]) {
    testWidgets('Menampilkan status HTTP $status tanpa isi error server', (
      tester,
    ) async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(
          (request) async => http.Response(
            '{"error":"detail internal server"}',
            status,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      addTearDown(() => unawaited(client.dispose()));
      await tester.pumpWidget(
        MaterialApp(
          home: SymptomCheckerPage(
            testClient: client,
            testTokenProvider: () async => 'token',
          ),
        ),
      );
      await consent(tester);
      await send(tester, 'Keluhan fiktif');
      if (status == 429) {
        expect(
          find.text('Batas chat tercapai. Silakan coba lagi nanti.'),
          findsOneWidget,
        );
        expect(find.textContaining('HTTP 429'), findsNothing);
      } else {
        expect(find.textContaining('HTTP $status'), findsOneWidget);
      }
      expect(find.text('Keluhan fiktif'), findsOneWidget);
      expect(find.textContaining('detail internal server'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Halaman ditutup sebelum token siap tidak mengirim', (
    tester,
  ) async {
    final token = Completer<String?>();
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('{}', 200);
      }),
    );
    addTearDown(() => unawaited(client.dispose()));
    await tester.pumpWidget(
      MaterialApp(
        home: SymptomCheckerPage(
          testClient: client,
          testTokenProvider: () => token.future,
        ),
      ),
    );
    await consent(tester);
    await tester.enterText(find.byType(TextField), 'Keluhan');
    await tester.pump();
    await tester.tap(find.byTooltip('Kirim'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(mascotState(tester, 'header'), MascotState.thinking);
    final mascot = find.byKey(const Key('assistant_header_mascot'));
    final drawing = find.descendant(
      of: mascot,
      matching: find.byType(CustomPaint),
    );
    final initialPainter = tester.widget<CustomPaint>(drawing).painter!;
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester
          .widget<CustomPaint>(drawing)
          .painter!
          .shouldRepaint(initialPainter),
      isTrue,
    );
    expect(find.text('Keluhan'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    token.complete('token');
    await tester.pump();
    expect(requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Riwayat panjang dibatasi berdasarkan jumlah dan byte JSON', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({
            'reply': requests.length <= 7
                ? 'Jawaban pendek'
                : '${'é ' * 499}é!',
            'disclaimer': 'Informasi umum',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(() => unawaited(client.dispose()));
    await tester.pumpWidget(
      MaterialApp(
        home: SymptomCheckerPage(
          testClient: client,
          testTokenProvider: () async => 'token',
        ),
      ),
    );
    await consent(tester);
    for (var i = 0; i < 12; i++) {
      await send(tester, i < 7 ? 'Pesan $i' : 'Pesan $i ${'漢 ' * 150}');
    }
    expect(requests, hasLength(12));
    for (final request in requests) {
      expect(request.bodyBytes.length, lessThanOrEqualTo(4096));
      final messages = requestMessages(request);
      expect(messages.length, lessThanOrEqualTo(12));
      expect(messages.length.isOdd, isTrue);
      for (var i = 0; i < messages.length; i++) {
        final message = messages[i] as Map<String, dynamic>;
        expect(message['role'], i.isEven ? 'user' : 'assistant');
        expect((message['content'] as String).length, lessThanOrEqualTo(1000));
      }
    }
    expect(requestMessages(requests[6]), hasLength(11));
    expect(requests[6].body, isNot(contains('Pesan 0')));
    expect(requests[6].body, contains('Pesan 1'));
    expect(requestMessages(requests.last), hasLength(3));
    expect(requests.last.body, contains('Pesan 11'));
    expect(requests.last.body, contains('漢'));
    expect(find.text('${'é ' * 499}é!'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Draft yang melebihi 4096 byte tidak dikirim dan bisa diperbaiki',
    (tester) async {
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            '{"reply":"Jawaban","disclaimer":"Informasi umum"}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(() => unawaited(client.dispose()));
      await tester.pumpWidget(
        MaterialApp(
          home: SymptomCheckerPage(
            testClient: client,
            testTokenProvider: () async => 'token',
          ),
        ),
      );
      await consent(tester);
      final draft = 'Awal ${'\u0001' * 900} akhir';
      await send(tester, draft);
      expect(requests, isEmpty);
      expect(find.textContaining('Pesan terlalu panjang'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        draft,
      );
      await send(tester, 'Keluhan singkat');
      expect(requests, hasLength(1));
      expect(find.text('Jawaban'), findsOneWidget);
    },
  );

  testWidgets('Token kosong tidak mengirim dan pesan tetap tersedia', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('{}', 200);
      }),
    );
    addTearDown(() => unawaited(client.dispose()));
    await tester.pumpWidget(
      MaterialApp(
        home: SymptomCheckerPage(
          testClient: client,
          testTokenProvider: () async => null,
        ),
      ),
    );
    await consent(tester);
    await send(tester, 'Keluhan');
    expect(requests, isEmpty);
    expect(find.textContaining('Silakan masuk kembali'), findsOneWidget);
    expect(find.text('Keluhan'), findsOneWidget);
  });

  testWidgets('Reduced motion menampilkan status statis saat memuat', (
    tester,
  ) async {
    final token = Completer<String?>();
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(() => unawaited(client.dispose()));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SymptomCheckerPage(
            testClient: client,
            testTokenProvider: () => token.future,
          ),
        ),
      ),
    );
    await consent(tester);
    await tester.enterText(find.byType(TextField), 'Keluhan');
    await tester.pump();
    await tester.tap(find.byTooltip('Kirim'));
    await tester.pump();
    expect(find.byIcon(Icons.hourglass_empty_rounded), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    token.complete(null);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(360, 640), const Size(320, 568)]) {
    testWidgets('Tampilan dan peringatan darurat pada $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: SymptomCheckerPage()));
      expect(find.byTooltip('Bantuan darurat'), findsOneWidget);
      await tester.tap(find.byTooltip('Bantuan darurat'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Jangan menunggu balasan MediBot'),
        findsOneWidget,
      );
      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();
      final mascot = find.byKey(const Key('assistant_intro_mascot'));
      expect(tester.getSize(mascot), const Size.square(40));
      expect(
        find.descendant(of: mascot, matching: find.byType(CustomPaint)),
        findsOneWidget,
      );
      expect(find.byType(Checkbox).hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('Info privasi'));
      await tester.pumpAndSettle();
      expect(find.textContaining('diproses layanan AI'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      await consent(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.resetViewInsets);
      await tester.enterText(
        find.byType(TextField),
        'Keluhan\nBaris kedua\nBaris ketiga',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byTooltip('Kirim').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
