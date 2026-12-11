import '../models/parsed_document.dart';

enum PaymentMethod { cash, bank, credit }

extension PaymentMethodX on PaymentMethod {
  String get label => switch (this) {
        PaymentMethod.cash => 'Cash',
        PaymentMethod.bank => 'Bank',
        PaymentMethod.credit => 'Unpaid',
      };

  String get creditAccount => switch (this) {
        PaymentMethod.cash => 'Cash',
        PaymentMethod.bank => 'Bank',
        PaymentMethod.credit => 'Accounts Payable',
      };
}

class JournalLine {
  final String account;
  final int debit;
  final int credit;
  const JournalLine(this.account, {this.debit = 0, this.credit = 0});
}

/// Turns a confirmed document into balanced debit/credit lines, one line per
/// account (a discount nets against its account).
///  - Spending: Dr expense (and SST), Cr Cash / Bank / Accounts Payable.
///  - Income:   Dr Cash / Bank, Cr the income account.
/// The Cash / Bank / Accounts Payable line is the one `method.creditAccount` names.
List<JournalLine> buildJournal(ParsedDocument doc, PaymentMethod method) {
  final byAccount = <String, int>{};
  for (final i in doc.items) {
    final a = doc.accountOf(i);
    byAccount[a] = (byAccount[a] ?? 0) + i.amount;
  }
  final lines = <JournalLine>[];
  if (doc.isIncome) {
    lines.add(JournalLine(method.creditAccount, debit: doc.total));
    for (final e in byAccount.entries) {
      if (e.value > 0) {
        lines.add(JournalLine(e.key, credit: e.value));
      } else if (e.value < 0) {
        lines.add(JournalLine(e.key, debit: -e.value));
      }
    }
  } else {
    for (final e in byAccount.entries) {
      if (e.value > 0) {
        lines.add(JournalLine(e.key, debit: e.value));
      } else if (e.value < 0) {
        lines.add(JournalLine(e.key, credit: -e.value));
      }
    }
    if (doc.tax > 0) lines.add(JournalLine('SST Input Tax', debit: doc.tax));
    final paid = doc.paidOnBill;
    if (paid == null) {
      lines.add(JournalLine(method.creditAccount, credit: doc.total));
    } else {
      if (paid < 0 || paid > (doc.amountDue ?? doc.total) ||
          (paid > 0 && method == PaymentMethod.credit)) {
        throw StateError('Invalid bill payment');
      }
      final opening = doc.openingPayable;
      if (opening > 0) lines.add(JournalLine("Owner's Capital", debit: opening));
      if (opening < 0) lines.add(JournalLine("Owner's Capital", credit: -opening));
      final change = doc.total + opening - paid;
      if (change > 0) lines.add(JournalLine('Accounts Payable', credit: change));
      if (change < 0) lines.add(JournalLine('Accounts Payable', debit: -change));
      if (paid > 0) lines.add(JournalLine(method.creditAccount, credit: paid));
    }
  }
  final d = lines.fold<int>(0, (s, l) => s + l.debit);
  final c = lines.fold<int>(0, (s, l) => s + l.credit);
  if (d != c) throw StateError('Unbalanced entry: debit $d, credit $c');
  return lines;
}