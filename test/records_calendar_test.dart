import 'package:capstone_project/app/selected_day.dart';
import 'package:capstone_project/app/theme.dart';
import 'package:capstone_project/features/transactions/transactions_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Records starts compact and follows the selected day across months', (tester) async {
    final original = selectedDay.value;
    addTearDown(() => selectedDay.value = original);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    selectedDay.value = DateTime(2026, 1, 31);
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: const TransactionsPage()));
    expect(find.byType(GridView), findsNothing);
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();
    expect(selectedDay.value, DateTime(2026, 2, 1));
    await tester.tap(find.text('Show calendar'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(selectedDay.value, DateTime(2026, 1, 1));
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    expect(selectedDay.value, DateTime(2026, 1, 15));
    expect(find.byType(GridView), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
