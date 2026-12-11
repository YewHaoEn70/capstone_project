import 'package:capstone_project/features/recurring/recurring_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('payment type and schedule reveal only relevant fields', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RecurringForm()));
    expect(find.text('What is this payment for?'), findsOneWidget);
    expect(find.text('Until I stop it'), findsOneWidget);
    expect(find.text('Estimate my monthly payment'), findsNothing);
    expect(find.text('How many monthly payments?'), findsNothing);
    await tester.ensureVisible(find.byType(DropdownButtonFormField<String>));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    final loan = find.text('Loan repayments');
    await tester.scrollUntilVisible(loan, -150, scrollable: find.byType(Scrollable).last);
    await tester.tap(loan);
    await tester.pumpAndSettle();
    expect(find.text('Estimate my monthly payment'), findsOneWidget);
    await tester.ensureVisible(find.byType(DropdownButtonFormField<bool>));
    await tester.tap(find.byType(DropdownButtonFormField<bool>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('After a set number of payments').last);
    await tester.pumpAndSettle();
    expect(find.text('How many monthly payments?'), findsOneWidget);
  });
}
