import 'package:capstone_project/data/repositories/transaction_repository.dart';
import 'package:capstone_project/domain/models/trial_balance_row.dart';
import 'package:flutter/material.dart';
import 'package:capstone_project/features/trial_balance/trial_balance_page.dart';
import 'package:capstone_project/domain/accounting/journal_builder.dart';
import 'package:capstone_project/domain/models/parsed_document.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReportRepository extends ChangeNotifier implements TransactionRepository {
  @override
  List<TrialBalanceRow> trialBalance({DateTime? from, DateTime? to}) =>
      [const TrialBalanceRow('Cash', 10000, 3000)];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('cash activity and balance are visible together on a phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: TrialBalancePage(repository: _ReportRepository())));
    double? rightEdge;
    double previousBottom = 0;
    for (final (label, amount) in [
      ('Money left', 'RM 70.00'),
      ('Money in', 'RM 100.00'),
      ('Money out', 'RM 30.00'),
    ]) {
      final row = find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
      final value = tester.getRect(find.descendant(of: row, matching: find.text(amount)));
      final name = tester.getRect(find.text(label));
      expect(value.left, greaterThan(name.right));
      expect(value.right, lessThanOrEqualTo(320));
      expect(value.top, greaterThan(previousBottom));
      rightEdge ??= value.right;
      expect(value.right, rightEdge);
      previousBottom = value.bottom;
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('trial balance opens with closing balances and can show period movements', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: TrialBalancePage()));
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('Net changes during this period'), findsOneWidget);
  });

  test('cash payment credits Cash and debits the expense', () {
    final lines = buildJournal(
      ParsedDocument(
        vendor: 'Cafe',
        date: DateTime(2026, 12, 1),
        account: 'Food & Drinks Expense',
        items: [ParsedItem(name: 'Lunch', amount: 3000)],
      ),
      PaymentMethod.cash,
    );
    expect(lines.singleWhere((l) => l.account == 'Cash').credit, 3000);
    expect(lines.singleWhere((l) => l.account == 'Food & Drinks Expense').debit, 3000);
  });
}
