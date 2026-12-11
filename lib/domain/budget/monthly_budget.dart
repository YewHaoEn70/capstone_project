import 'dart:math' as math;

import '../../core/constants.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../data/repositories/transaction_repository.dart';

class MonthlyBudgetFacts {
  final usual = <String, int>{};
  final spent = <String, int>{};
  final upcoming = <String, int>{};
  int historyMonths = 0;
  int incomeEstimate = 0;

  MonthlyBudgetFacts(
    DateTime today,
    List<TxRecord> records,
    List<RecurringPlan> plans,
    int profileIncome,
  ) {
    final month = DateTime(today.year, today.month);
    final start = DateTime(today.year, today.month - 3);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    var historicIncome = 0, received = 0, expected = 0;
    int incomeMonths = 0;
    for (final t in records) {
      if (t.date.isBefore(start) ||
          !t.date.isBefore(tomorrow) ||
          t.doc.isOpening ||
          t.doc.settlesBillId != null) {
        continue;
      }
      final current = !t.date.isBefore(month);
      final monthsAgo =
          (month.year - t.date.year) * 12 + month.month - t.date.month;
      if (t.doc.isIncome) {
        if (accountType(t.doc.account) != 'income') continue;
        if (current) {
          received += t.total;
        } else {
          historicIncome += t.total;
          incomeMonths = math.max(incomeMonths, monthsAgo);
        }
        continue;
      }
      for (final line in t.lines) {
        if (accountType(line.account) != 'expense') continue;
        final totals = current ? spent : usual;
        totals.update(
          line.account,
          (v) => v + line.debit - line.credit,
          ifAbsent: () => line.debit - line.credit,
        );
        if (!current) historyMonths = math.max(historyMonths, monthsAgo);
      }
    }
    usual.updateAll((_, v) => math.max(0, (v / historyMonths).round()));
    spent.updateAll((_, v) => math.max(0, v));
    for (final p in plans) {
      final index =
          (month.year - p.firstDue.year) * 12 + month.month - p.firstDue.month;
      if (index < p.posted ||
          (p.totalPayments != null && index >= p.totalPayments!)) {
        continue;
      }
      if (p.income) {
        if (accountType(p.account) == 'income') expected += p.amount;
      } else if (expenseAccounts.contains(p.account)) {
        upcoming.update(
          p.account,
          (v) => v + p.amount,
          ifAbsent: () => p.amount,
        );
      }
    }
    final baseline = profileIncome > 0
        ? profileIncome
        : incomeMonths == 0
        ? 0
        : (historicIncome / incomeMonths).round();
    incomeEstimate = math.max(baseline, received + expected);
  }

  int floor(String account) => (spent[account] ?? 0) + (upcoming[account] ?? 0);
  int get committed => expenseAccounts.fold(0, (sum, a) => sum + floor(a));

  Map<String, dynamic> request(int income, int savings) => {
    'kind': 'budget',
    'income': income,
    'savings': savings,
    'historyMonths': historyMonths,
    'categories': [
      for (final a in expenseAccounts)
        {
          'category': a,
          'usual': usual[a] ?? 0,
          'spent': spent[a] ?? 0,
          'upcoming': upcoming[a] ?? 0,
        },
    ],
  };
}

/// Calendar-day share of a monthly limit. Remainders stay in whole sen.
int dailyBudgetShare(int limit, DateTime day) {
  final days = DateTime(day.year, day.month + 1, 0).day;
  return limit * day.day ~/ days - limit * (day.day - 1) ~/ days;
}

Map<String, int> categorySpending(Iterable<TxRecord> records) {
  final totals = <String, int>{};
  for (final t in records) {
    if (t.doc.isIncome || t.doc.isOpening || t.doc.settlesBillId != null) continue;
    for (final line in t.lines) {
      if (accountType(line.account) == 'expense') {
        totals[line.account] = (totals[line.account] ?? 0) + line.debit - line.credit;
      }
    }
  }
  return totals;
}
