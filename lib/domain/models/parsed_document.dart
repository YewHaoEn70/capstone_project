/// An amount found in the scan, with the text that came before it.
class AmountCandidate {
  final String label;
  final int amount; // sen
  const AmountCandidate(this.label, this.amount);
}

class ParsedItem {
  String name;
  int amount; // sen
  String account; // used only when the document is split by item
  ParsedItem({required this.name, required this.amount, this.account = 'Other Expense'});
}

class ParsedDocument {
  String vendor;
  DateTime date;
  List<ParsedItem> items;
  int tax; // sen
  String account; // one expense category for the whole document
  bool splitByItem; // true: each item uses its own account
  bool isBill; // utility bill still owing: defaults to Unpaid
  bool isIncome; // money coming in (Dr Cash/Bank, Cr income account)
  int? amountDue; // sen: what the bill says is still owed (bills only)
  int? paidOnBill; // initial payment in sen; null for legacy transactions
  int openingPayable; // previously unrecorded balance brought into the ledger
  int? settlesBillId; // subsequent payment recorded on its own transaction date

  bool needsReview; // the parser could not find a total
  String rawText; // OCR output, kept for debugging and re-parsing
  final List<AmountCandidate> candidates; // every amount found, for tap-to-pick
  final Map<String, String> details; // read-only extra info for the preview

  ParsedDocument({
    required this.vendor,
    required this.date,
    required this.items,
    this.tax = 0,
    this.account = 'Other Expense',
    this.splitByItem = false,
    this.isBill = false,
    this.isIncome = false,
    this.amountDue,
    this.paidOnBill,
    this.openingPayable = 0,
    this.settlesBillId,
    this.needsReview = false,
    this.rawText = '',
    List<AmountCandidate>? candidates,
    Map<String, String>? details,
  })  : candidates = candidates ?? const [],
        details = details ?? {};

  int get total => items.fold(0, (s, i) => s + i.amount) + tax;

  /// A deep copy, so editing one never changes the other.
  ParsedDocument copy() => ParsedDocument(
        vendor: vendor,
        date: date,
        tax: tax,
        account: account,
        splitByItem: splitByItem,
        isBill: isBill,
        isIncome: isIncome,
        amountDue: amountDue,
        paidOnBill: paidOnBill,
        openingPayable: openingPayable,
        settlesBillId: settlesBillId,
        needsReview: needsReview,
        rawText: rawText,
        candidates: candidates,
        details: Map.of(details),
        items: [
          for (final i in items) ParsedItem(name: i.name, amount: i.amount, account: i.account),
        ],
      );

  /// An opening balance is saved like income, but it is not earnings or cash flow.
  bool get isOpening => details.containsKey('Opening');

  /// The account an item is booked to.
  String accountOf(ParsedItem i) => splitByItem ? i.account : account;
}