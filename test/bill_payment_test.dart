import 'package:capstone_project/domain/accounting/journal_builder.dart';
import 'package:capstone_project/domain/models/parsed_document.dart';
import 'package:capstone_project/features/preview/preview_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ParsedDocument bill() => ParsedDocument(vendor: 'Air Selangor', date: DateTime(2021, 2, 5),
    items: [ParsedItem(name: 'Bil Air', amount: 1945)], account: 'Utilities Expense',
    isBill: true, amountDue: 5785);

void main() {
  testWidgets('manual expense can track a bill from any vendor', (tester) async {
    final doc = ParsedDocument(vendor: 'Internet provider', date: DateTime(2026),
      items: [ParsedItem(name: 'Monthly service', amount: 2000)]);
    await tester.pumpWidget(MaterialApp(home: PreviewPage(doc: doc, manualEntry: true)));
    expect(find.text('Bill'), findsNothing);
    final optional = find.text('Previous balance (optional)');
    await tester.scrollUntilVisible(optional, 250, scrollable: find.byType(Scrollable).first);
    await tester.tap(optional);
    await tester.pumpAndSettle();
    final prior = find.widgetWithText(TextFormField, 'Previous unpaid balance (RM, optional)');
    await tester.scrollUntilVisible(prior, 250, scrollable: find.byType(Scrollable).first);
    await tester.enterText(prior, '10.00');
    await tester.pumpAndSettle();
    final row = find.ancestor(of: find.text('Total due'), matching: find.byType(Row)).first;
    expect(find.descendant(of: row, matching: find.text('RM 30.00')), findsOneWidget);
    expect(find.text('Partially paid'), findsOneWidget);
  });

  test('first statement records only current charges at every payment level', () {
    for (final paid in [0, 1945, 3840, 5785]) {
      final doc = bill()..paidOnBill = paid..openingPayable = 3840;
      final lines = buildJournal(doc.copy(), paid == 0 ? PaymentMethod.credit : PaymentMethod.bank);
      int net(String account) => lines.where((l) => l.account == account)
          .fold(0, (s, l) => s + l.debit - l.credit);
      expect(net('Utilities Expense'), 1945);
      expect(net('Bank'), -paid);
      expect(net('Accounts Payable'), paid - 5785);
    }
  });

  test('paying a previously recorded balance reduces the existing liability', () {
    final doc = bill()..paidOnBill = 5785;
    final lines = buildJournal(doc, PaymentMethod.cash);
    expect(lines.singleWhere((l) => l.account == 'Accounts Payable').debit, 3840);
    expect(lines.singleWhere((l) => l.account == 'Cash').credit, 5785);
    expect(lines.any((l) => l.account == "Owner's Capital"), isFalse);
  });

  testWidgets('partial payment updates the remaining amount before saving', (tester) async {
    await tester.pumpWidget(MaterialApp(home: PreviewPage(doc: bill())));
    await tester.scrollUntilVisible(find.text('Partially paid'), 350,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Partially paid'));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextFormField, 'Amount paid (RM)');
    await tester.ensureVisible(field);
    await tester.enterText(field, '38.40');
    await tester.pumpAndSettle();
    final row = find.ancestor(of: find.text('Left to pay'), matching: find.byType(Row)).first;
    expect(find.descendant(of: row, matching: find.text('RM 19.45')), findsOneWidget);
  });
}
