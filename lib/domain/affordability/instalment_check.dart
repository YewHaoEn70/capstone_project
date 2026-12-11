import 'dart:math' show max;
import 'affordability.dart';

enum Level { pass, warn, fail }

/// "Can I afford it on instalments?" Advisory only: nothing is saved. Plain
/// Dart, so the answer is calculated by code and never guessed. Amounts are sen.
///
/// Two checks, and the verdict is the worse of them:
///  1. First payment (instalment + any fee) against today's free money.
///  2. Each month: income - fixed monthly payments - this instalment, against
///     what the user usually spends on everything else.
/// A want may not use the buffer and must leave the usual spending untouched.
class InstalmentCheck {
  final int free; // free to spend at the buy date (same as the pay-in-full check)
  final int instalment; // each month
  final int count; // number of payments
  final int fee; // one-off fee, paid with the first instalment
  final int price; // cash price, 0 if unknown
  final bool isWant;
  final int monthlyIncome; // 0 if unknown
  final int fixedMonthly; // repeating payments already set up
  final int monthlySpend; // recent average of all spending, 0 if unknown
  final int buffer;

  const InstalmentCheck({
    required this.free,
    required this.instalment,
    required this.count,
    required this.fee,
    required this.price,
    required this.isWant,
    required this.monthlyIncome,
    required this.fixedMonthly,
    required this.monthlySpend,
    required this.buffer,
  });

  int get firstPayment => instalment + fee;
  int get total => instalment * count + fee;
  int? get extraCost => price > 0 ? total - price : null;

  bool get incomeKnown => monthlyIncome > 0;
  int get leftBefore => monthlyIncome - fixedMonthly;
  int get leftAfter => leftBefore - instalment;

  /// What the user usually spends on everything except the fixed payments.
  int get usualFlex => monthlySpend > 0 ? max(0, monthlySpend - fixedMonthly) : 0;

  /// The largest monthly payment that still leaves the usual spending untouched.
  int get affordableInstalment => incomeKnown ? max(0, leftBefore - usualFlex) : 0;

  bool get payInFullFits => price > 0 && price <= free;

  Level get firstLevel {
    if (firstPayment <= free) return Level.pass;
    if (!isWant && firstPayment <= free + buffer) return Level.warn;
    return Level.fail;
  }

  /// Null when the monthly income is not known, so it cannot be judged.
  Level? get monthlyLevel {
    if (!incomeKnown) return null;
    if (leftAfter < 0) return Level.fail;
    if (monthlySpend > 0 && leftAfter < usualFlex) return isWant ? Level.fail : Level.warn;
    return Level.pass;
  }

  Verdict get verdict {
    final levels = [firstLevel, if (monthlyLevel != null) monthlyLevel!];
    if (levels.contains(Level.fail)) return Verdict.no;
    if (levels.contains(Level.warn)) return Verdict.tight;
    return Verdict.yes;
  }
}