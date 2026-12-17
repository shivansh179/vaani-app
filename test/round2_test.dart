import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vaani/data/app_state.dart';
import 'package:vaani/data/models.dart';
import 'package:vaani/data/store.dart';
import 'package:vaani/main.dart';
import 'package:vaani/services/auth_service.dart';

void main() {
  test('Data survives a save and reload', () async {
    final dir = await Directory.systemTemp.createTemp('vaani');
    final store = Store(File('${dir.path}/data.json'));

    final a = await AppState.load(store);
    expect(a.signedIn, isFalse);
    a.completeOnboarding(phone: '9876543210', name: 'Meera Iyer', defaultMode: Mode.doctor);
    a.loadSampleData();
    final task = a.openTasks.first;
    a.toggleTask(task);
    await store.write(a.toJson());

    final b = await AppState.load(store);
    expect(b.account?.name, 'Meera Iyer');
    expect(b.account?.defaultMode, Mode.doctor);
    expect(b.me.name, 'Meera Iyer');
    expect(b.conversations.length, 3);
    expect(b.doneTasks.any((t) => t.id == task.id), isTrue);
    final call = b.conversation('c_client')!;
    expect(call.transcript.first.text, contains('50 units'));
    expect(call.transcript[2].lowConfidenceWord, 'Acme');
    a.dispose();
    b.dispose();
    await dir.delete(recursive: true);
  });

  test('Corrupt file starts fresh instead of crashing', () async {
    final dir = await Directory.systemTemp.createTemp('vaani');
    final f = File('${dir.path}/data.json')..writeAsStringSync('{not json');
    final s = await AppState.load(Store(f));
    expect(s.signedIn, isFalse);
    await dir.delete(recursive: true);
  });

  test('Sample data can be removed without touching the user', () {
    final s = AppState(seed: false);
    s.loadSampleData();
    expect(s.hasSampleData, isTrue);
    s.removeSampleData();
    expect(s.conversations, isEmpty);
    expect(s.openTasks, isEmpty);
    expect(s.me.name, 'Arjun Shah');
  });

  test('Phone validation', () {
    expect(isValidIndianMobile('9876543210'), isTrue);
    expect(isValidIndianMobile('1234567890'), isFalse);
    expect(isValidIndianMobile('98765'), isFalse);
  });

  testWidgets('Onboarding: welcome → phone → OTP → profile → consent → home', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState(seed: false, signedIn: false);
    await tester.pumpWidget(VaaniApp(state: state, useGoogleFonts: false));
    await tester.pumpAndSettle();

    expect(find.text('Never forget a conversation'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('Step 1 of 4'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '9876543210');
    await tester.pump();
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    expect(find.text('Enter the code'), findsOneWidget);
    final verify = find.widgetWithText(FilledButton, 'Verify');
    expect(tester.widget<FilledButton>(verify).onPressed, isNull); // disabled until 6 digits
    await tester.enterText(find.byType(TextField), '123456'); // auto-submits
    await tester.pumpAndSettle();

    expect(find.text('What should we call you?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Meera Iyer');
    await tester.tap(find.text('Doctor'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    final start = find.widgetWithText(FilledButton, 'Start using Vaani');
    expect(tester.widget<FilledButton>(start).onPressed, isNull); // consent starts unticked
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(start);
    await tester.pumpAndSettle();

    expect(find.textContaining('Meera'), findsOneWidget);
    expect(find.text('Record your first conversation'), findsOneWidget);
    expect(state.account?.defaultMode, Mode.doctor);
    await tester.pump(const Duration(seconds: 1)); // let the OTP resend timer settle
  });
}
