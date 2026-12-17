import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vaani/data/app_state.dart';
import 'package:vaani/data/models.dart';
import 'package:vaani/data/store.dart';
import 'package:vaani/main.dart';
import 'package:vaani/screens/onboarding_screen.dart';
import 'package:vaani/services/api.dart';

/// A tiny in-memory stand-in for the Vaani server (same JSON shapes as backend/app/main.py).
class FakeServer {
  Map<String, dynamic> user = {
    'id': 'u1',
    'phone': '9876543210',
    'name': '',
    'default_mode': 'general',
    'plan': 'free',
    'consent_at': null,
    'plan_hours': 3,
    'used_seconds_this_month': 0,
    'dev_plan_switch': true,
  };
  final convs = <String, Map<String, dynamic>>{};
  final tasks = <Map<String, dynamic>>[];
  bool offline = false;
  int polls = 0;

  late final client = MockClient.streaming((req, body) async {
    if (offline) throw const SocketException('offline');
    final path = req.url.path;
    final bytes = await body.toBytes();
    Map<String, dynamic> json() => jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    http.StreamedResponse ok(Object? o, [int code = 200]) =>
        http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(o))), code, headers: {'content-type': 'application/json'});

    if (path == '/v1/auth/otp') return ok({'sent': true, 'dev_code': '482913'});
    if (path == '/v1/auth/verify') {
      if (json()['code'] != '482913') return ok({'detail': 'That code isn\'t right.'}, 400);
      return ok({'token': 't0k3n', 'is_new': true, 'user': user});
    }
    if (req.headers['Authorization'] != 'Bearer t0k3n') return ok({'detail': 'Please sign in.'}, 401);
    if (path == '/v1/me' && req.method == 'PATCH') {
      final b = json();
      if (b['name'] != null) user['name'] = b['name'];
      if (b['default_mode'] != null) user['default_mode'] = b['default_mode'];
      if (b['consent'] == true) user['consent_at'] = 1766000000.0;
      return ok(user);
    }
    if (path == '/v1/me') return ok(user);
    if (path == '/v1/tasks') return ok(tasks);
    if (path == '/v1/conversations' && req.method == 'POST') {
      // multipart: pull the "meta" field out of the body
      final text = latin1.decode(bytes);
      final m = RegExp(r'name="meta"\r\n\r\n(.*?)\r\n--', dotAll: true).firstMatch(text)!;
      final meta = jsonDecode(utf8.decode(latin1.encode(m.group(1)!))) as Map<String, dynamic>;
      final c = {
        ...meta,
        'status': 'queued',
        'progress': 0,
        'error': null,
        'language': '',
        'speakers': [],
        'transcript': [],
        'key_points': [],
        'decisions': [],
        'updated_at': 0,
      };
      convs[meta['id'] as String] = c;
      return ok(c, 202);
    }
    if (path == '/v1/conversations') return ok(convs.values.toList());
    final id = path.split('/').last;
    final c = convs[id];
    if (c == null) return ok({'detail': 'Conversation not found.'}, 404);
    // Each poll moves processing forward one step.
    polls++;
    if (polls == 1) {
      c
        ..['status'] = 'transcribing'
        ..['progress'] = 0.5;
    } else {
      c
        ..['status'] = 'ready'
        ..['progress'] = 1
        ..['language'] = 'Hinglish'
        ..['title'] = 'Acme quotation follow-up'
        ..['speakers'] = [
          {'id': 'S1', 'name': 'Meera Iyer', 'is_user': true},
          {'id': 'S2', 'name': 'Rahul', 'is_user': false},
        ]
        ..['transcript'] = [
          {'speaker': 'S1', 'at': 0.0, 'text': 'Quotation Friday tak bhej dena.', 'low_confidence_word': null},
          {'speaker': 'S2', 'at': 3.2, 'text': 'Sure, Thursday evening.', 'low_confidence_word': null},
        ]
        ..['key_points'] = ['Rahul will send the quotation by Thursday evening.'];
      tasks.add({
        'id': 'tk1',
        'conversation_id': id,
        'title': 'Send quotation',
        'due': '2026-12-24',
        'done': false,
        'from_ai': true,
        'source_at_sec': 3.2,
        'updated_at': 0,
      });
    }
    return ok(c);
  });
}

void main() {
  test('Phone validation', () {
    expect(isValidIndianMobile('9876543210'), isTrue);
    expect(isValidIndianMobile('1234567890'), isFalse);
    expect(isValidIndianMobile('98765'), isFalse);
  });

  test('Corrupt saved file starts fresh instead of crashing', () async {
    final dir = await Directory.systemTemp.createTemp('vaani');
    final f = File('${dir.path}/data.json')..writeAsStringSync('{not json');
    final s = await AppState.load(Store(f), api: Api(client: FakeServer().client));
    expect(s.signedIn, isFalse);
    await dir.delete(recursive: true);
  });

  test('Sign in, record, upload, process, and survive a restart', () async {
    final dir = await Directory.systemTemp.createTemp('vaani');
    final store = Store(File('${dir.path}/data.json'));
    final server = FakeServer();
    final audio = File('${dir.path}/seg0.m4a')..writeAsBytesSync([1, 2, 3]);

    final a = await AppState.load(store, api: Api(client: server.client));
    expect(await a.requestOtp('9876543210'), '482913');
    await expectLater(a.verifyOtp('9876543210', '000000'), throwsA(isA<ApiException>()));
    expect(await a.verifyOtp('9876543210', '482913'), isFalse); // new user → finish setup
    expect(a.signedIn, isFalse);
    await a.completeOnboarding(name: 'Meera Iyer', defaultMode: Mode.doctor);
    expect(a.signedIn, isTrue);
    expect(a.account!.defaultMode, Mode.doctor);

    Conversation? readyConv;
    a.onReady = (c) => readyConv = c;
    final c = a.saveRecording(
      title: 'Doctor visit',
      titleAuto: true,
      mode: Mode.doctor,
      startedAt: DateTime.now(),
      length: const Duration(seconds: 6),
      peopleIds: const [],
      moments: [Moment(at: const Duration(seconds: 2), label: 'dose')],
      audioPaths: [audio.path],
      micLabel: 'Phone mic',
    );
    expect(c.stage, ProcessingStage.uploading);
    await Future.delayed(const Duration(milliseconds: 50));
    expect(a.conversation(c.id)!.uploaded, isTrue);
    expect(server.convs[c.id]!['moments'], [
      {'at': 2.0, 'label': 'dose'},
    ]);

    // The app polls every 2 s until the server says it's ready.
    await Future.delayed(const Duration(milliseconds: 4500));
    final done = a.conversation(c.id)!;
    expect(done.isReady, isTrue);
    expect(readyConv?.id, c.id);
    expect(done.title, 'Acme quotation follow-up');
    expect(done.transcript.first.text, contains('Friday'));
    expect(a.person(done.transcript.first.speakerId).isMe, isTrue);
    expect(a.person(done.transcript[1].speakerId).name, 'Rahul');
    expect(a.tasksFor(c.id).single.title, 'Send quotation');
    await store.write(a.toJson());
    a.dispose();

    // Restart: opens from the saved copy, still signed in.
    final b = await AppState.load(store, api: Api(client: server.client));
    expect(b.signedIn, isTrue);
    expect(b.conversation(c.id)!.keyPoints.single, contains('Thursday'));
    b.dispose();
    await dir.delete(recursive: true);
  });

  test('Upload without a connection keeps the recording and can be retried', () async {
    final dir = await Directory.systemTemp.createTemp('vaani');
    final server = FakeServer()
      ..user['name'] = 'Meera'
      ..user['consent_at'] = 1.0;
    final a = await AppState.load(Store(File('${dir.path}/d.json')), api: Api(client: server.client));
    await a.requestOtp('9876543210');
    await a.verifyOtp('9876543210', '482913');
    final audio = File('${dir.path}/seg0.m4a')..writeAsBytesSync([1]);
    server.offline = true;
    final c = a.saveRecording(
      title: 'Recording',
      titleAuto: true,
      mode: Mode.general,
      startedAt: DateTime.now(),
      length: const Duration(seconds: 3),
      peopleIds: const [],
      moments: const [],
      audioPaths: [audio.path],
      micLabel: '',
    );
    await Future.delayed(const Duration(milliseconds: 50));
    expect(c.stage, ProcessingStage.failed);
    expect(c.error, contains('safe on this phone'));
    server.offline = false;
    await a.retry(c);
    expect(a.conversation(c.id)!.uploaded, isTrue);
    a.dispose();
    await dir.delete(recursive: true);
  });

  testWidgets('Onboarding with the server: phone → code → profile → consent → home', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('vaani');
    final server = FakeServer();
    late AppState state;
    await tester.runAsync(() async {
      state = await AppState.load(Store(File('${dir.path}/d.json')), api: Api(client: server.client));
    });
    await tester.pumpWidget(VaaniApp(state: state, useGoogleFonts: false));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Send code'));
      await Future.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('Enter the code'), findsOneWidget);
    expect(find.text('Test server: no SMS is sent. Your code is 482913'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.enterText(find.byType(TextField), '482913'); // auto-submits at 6 digits
      await Future.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('What should we call you?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Meera Iyer');
    await tester.tap(find.text('Doctor'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('I\'ll tell people before I record them'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Start using Vaani'));
      await Future.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Meera'), findsWidgets);
    expect(find.text('Record your first conversation'), findsOneWidget);
    expect(server.user['default_mode'], 'doctor');
    expect(server.user['consent_at'], isNotNull);
    state.dispose();
  });
}
