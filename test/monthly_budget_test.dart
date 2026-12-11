import 'package:capstone_project/data/repositories/recurring_repository.dart';
import 'package:capstone_project/data/repositories/transaction_repository.dart';
import 'package:capstone_project/domain/accounting/journal_builder.dart';
import 'package:capstone_project/domain/budget/monthly_budget.dart';
import 'package:capstone_project/domain/models/parsed_document.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('daily guides add up to the exact monthly limit, including leap months', () {
    for (final days in [28, 29, 30, 31]) {
      final month = {28: DateTime(2025, 2), 29: DateTime(2024, 2), 30: DateTime(2025, 4), 31: DateTime(2025, 1)}[days]!;
      var total = 0;
      for (var d = 1; d <= days; d++) {
        total += dailyBudgetShare(10005, DateTime(month.year, month.month, d));
      }
      expect(total, 10005);
    }
  });

  TxRecord entry(
    int month,
    int amount, {
    int? settles,
    String category = 'Groceries Expense',
  }) => TxRecord(
    id: month,
    method: PaymentMethod.bank,
    doc: ParsedDocument(
      vendor: 'Shop',
      date: DateTime(2026, month, 1),
      account: category,
      settlesBillId: settles,
      items: [ParsedItem(name: 'Entry', amount: amount)],
    ),
  );
  test(
    'averages include gaps and skip settlements; upcoming commitments counted once',
    () {
      final rent = RecurringPlan(
        id: 1,
        name: 'Rent',
        amount: 40000,
        firstDue: DateTime(2026, 11, 12),
        totalPayments: 2,
        account: 'Accommodation Expense',
        method: PaymentMethod.bank,
        income: false,
        posted: 1,
      );
      final f = MonthlyBudgetFacts(
        DateTime(2026, 12, 3),
        [
          entry(9, 12000),
          entry(11, 6000),
          entry(12, 2000),
          entry(12, 3000, settles: 1, category: 'Accounts Payable'),
        ],
        [rent],
        90000,
      );
      expect(f.historyMonths, 3);
      expect(f.usual['Groceries Expense'], 6000);
      expect(f.spent['Groceries Expense'], 2000);
      expect(f.committed, 42000);
      rent.posted = 2;
      expect(
        MonthlyBudgetFacts(DateTime(2026, 12, 15), [], [rent], 0).committed,
        0,
      );
    },
  );
  test('empty history has no invented amounts', () {
    final f = MonthlyBudgetFacts(DateTime(2026, 12, 3), [], [], 0);
    expect(f.historyMonths, 0);
    expect(f.committed, 0);
    expect(f.incomeEstimate, 0);
  });
}
