enum Verdict { yes, tight, no }

/// "Can I afford this?" from facts about the user's money. Plain Dart, so the
/// answer is calculated by code and never guessed. All amounts are sen.
///
///   free = cash + income arriving before the purchase
///          - bills already owed - payments due in the next 30 days - buffer
///
///   Yes   : price fits in the free money
///   Tight : only by using the buffer (needs only)
///   No    : otherwise. A want may never use the buffer.
class Affordability {
  final int cash; // Cash + Bank today
  final int incomeBefore; // repeating income arriving before the purchase
  final int owed; // unpaid bills (Accounts Payable)
  final int upcoming; // monthly payments due within 30 days of the purchase
  final int buffer; // money the user wants to keep aside
  final int price;
  final bool isWant;
  final int monthlySpend; // recent average, 0 if there is not enough history

  const Affordability({
    required this.cash,
    required this.incomeBefore,
    required this.owed,
    required this.upcoming,
    required this.buffer,
    required this.price,
    required this.isWant,
    required this.monthlySpend,
  });

  int get free => cash + incomeBefore - owed - upcoming - buffer;

  /// Free money if the buffer may be used as well.
  int get spare => free + buffer;

  Verdict get verdict {
    if (price <= free) return Verdict.yes;
    if (!isWant && price <= spare) return Verdict.tight;
    return Verdict.no;
  }

  /// How much of the buffer a "Tight" purchase uses.
  int get bufferUsed => price > free ? price - free : 0;

  /// How far short a "No" is.
  int get shortBy => isWant ? price - free : price - spare;

  /// Money left after buying, before the buffer, in months of recent spending.
  double? get monthsAfter {
    if (monthlySpend <= 0) return null;
    return (cash + incomeBefore - owed - price) / monthlySpend;
  }
}