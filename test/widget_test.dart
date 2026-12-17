import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vaani/data/app_state.dart';
import 'package:vaani/data/plan.dart';
import 'package:vaani/main.dart';

import 'fixtures/helpers.dart';

Future<void> pumpApp(WidgetTester tester, AppState state) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(VaaniApp(state: state, useGoogleFonts: false));
  await tester.pumpAndSettle();
}

Future<void> openClientCall(WidgetTester tester) async {
  final card = find.text('Client call – Rahul Mehta');
  await tester.scrollUntilVisible(card, 300, scrollable: find.byType(Scrollable).first);
  await tester.tap(card);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Home shows user, quota, tasks and the conversation', (tester) async {
    await pumpApp(tester, seededState());

    expect(find.textContaining('Arjun'), findsOneWidget);
    expect(find.textContaining('of 3 hrs used'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Client call – Rahul Mehta'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Client call – Rahul Mehta'), findsOneWidget);
    expect(find.text('Record'), findsOneWidget);
  });

  testWidgets('Conversation opens with matching task count and transcript', (tester) async {
    await pumpApp(tester, seededState());
    await openClientCall(tester);
    expect(find.text('Key points'), findsOneWidget);
    expect(find.text('Tasks (3)'), findsOneWidget);

    await tester.tap(find.text('Transcript'));
    await tester.pumpAndSettle();
    expect(find.textContaining('may be wrong'), findsOneWidget);

    await tester.tap(find.text('Tasks (3)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('From 01:05'));
    await tester.pumpAndSettle();
    expect(find.text('Rahul'), findsWidgets);
  });

  testWidgets('WhatsApp is gated on Free plan', (tester) async {
    final state = seededState();
    expect(state.plan.has(PlanFeature.whatsappSummaries), isFalse);
    await pumpApp(tester, state);
    await openClientCall(tester);
    await tester.tap(find.text('Send to WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp summaries is on Pro'), findsOneWidget);
  });

  test('Quota math is consistent', () {
    final s = seededState(now: DateTime(2026, 12, 17, 18));
    expect(s.usedHoursThisMonth + s.hoursLeft, closeTo(Plan.free.monthlyHours, 0.001));
  });

  testWidgets('New user sees the empty state', (tester) async {
    await pumpApp(tester, emptyState());
    expect(find.text('Record your first conversation'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
}
