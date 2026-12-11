import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/accounting/journal_builder.dart';
import '../../domain/models/parsed_document.dart';
import '../../domain/models/trial_balance_row.dart';

/// A confirmed transaction. It keeps the document (items, tax, category) and
/// the payment method; the journal lines are derived from them, so editing a
/// transaction updates every report automatically.
class TxRecord {
  final int id;
  final ParsedDocument doc;
  final PaymentMethod method;
  const TxRecord({required this.id, required this.doc, required this.method});

  String get vendor => doc.vendor;
  DateTime get date => doc.date;
  int get total => doc.total;
  List<JournalLine> get lines => buildJournal(doc, method);

  /// Net change in cash/bank caused by this transaction.
  int get cashChange => lines
      .where((l) => cashAccounts.contains(l.account))
      .fold(0, (s, l) => s + l.debit - l.credit);
}

/// Saved in Supabase (PostgreSQL). All of the user's transactions are loaded
/// once after login and kept in memory, so the screens stay instant; every
/// change is written to the database first and the memory copy follows.
class TransactionRepository extends ChangeNotifier {
  TransactionRepository._();
  static final instance = TransactionRepository._();

  SupabaseClient get _db => Supabase.instance.client;
  final List<TxRecord> _txs = [];

  List<TxRecord> get transactions {
    final list = [..._txs];
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  /// Fetch this user's transactions (row-level security returns only theirs).
  Future<void> load() async {
    final rows = await _db
        .from('transactions')
        .select('*, transaction_items(*)')
        .order('tx_date', ascending: false)
        .order('id', ascending: false);
    _txs
      ..clear()
      ..addAll(rows.map(_fromRow));
    notifyListeners();
  }

  /// Forget everything in memory (on logout).
  void clear() => _txs.clear();

  Future<void> confirm(ParsedDocument doc, PaymentMethod method) async {
    final saved = doc.copy();
    final id = await _save(saved, method, null);
    _txs.add(TxRecord(id: id, doc: saved, method: method));
    notifyListeners();
  }

  Future<void> update(int id, ParsedDocument doc, PaymentMethod method) async {
    final i = _txs.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final saved = doc.copy();
    await _save(saved, method, id);
    _txs[i] = TxRecord(id: id, doc: saved, method: method);
    notifyListeners();
  }

  Iterable<TxRecord> billPayments(int id) => _txs.where((t) => t.doc.settlesBillId == id);

  int billRemaining(TxRecord bill) => (bill.doc.amountDue ?? bill.total) -
      (bill.doc.paidOnBill ?? (bill.method == PaymentMethod.credit ? 0 : bill.total)) -
      billPayments(bill.id).fold<int>(0, (sum, payment) => sum + payment.total);

  final _paying = <int>{};
  Future<void> payBill(TxRecord bill, int amount, PaymentMethod source) async {
    if (!_paying.add(bill.id)) throw StateError('Payment already in progress');
    try {
      if (amount <= 0 || amount > billRemaining(bill) || source == PaymentMethod.credit) {
        throw StateError('Enter an amount within the remaining balance');
      }
      await confirm(ParsedDocument(
        vendor: bill.vendor, date: DateTime.now(), settlesBillId: bill.id,
        account: 'Accounts Payable',
        items: [ParsedItem(name: 'Bill payment', amount: amount, account: 'Accounts Payable')],
      ), source);
    } finally {
      _paying.remove(bill.id);
    }
  }

  Future<void> delete(int id) async {
    if (billPayments(id).isNotEmpty) throw StateError('Remove linked payments first');
    await _db.from('transactions').delete().eq('id', id); // items and lines cascade
    _txs.removeWhere((t) => t.id == id);
    notifyListeners();
  }

  /// One database call saves the transaction, its items and its journal lines
  /// together, and the database refuses an unbalanced entry.
  Future<int> _save(ParsedDocument d, PaymentMethod m, int? id) async {
    final lines = buildJournal(d, m); // throws if unbalanced, before anything is sent
    final res = await _db.rpc('save_transaction', params: {
      'p': {
        'id': id,
        'tx_date': isoDate(d.date),
        'vendor': d.vendor,
        'method': m.name,
        'is_income': d.isIncome,
        'is_bill': d.isBill,
        'category': d.account,
        'split_by_item': d.splitByItem,
        'tax': d.tax,
        'details': {
          ...d.details,
          if (d.amountDue != null) '_billDueSen': d.amountDue.toString(),
          if (d.paidOnBill != null) '_billPaidSen': d.paidOnBill.toString(),
          if (d.openingPayable != 0) '_openingPayableSen': d.openingPayable.toString(),
          if (d.settlesBillId != null) '_settlesBill': d.settlesBillId.toString(),
        },
        'raw_text': d.rawText,
        'items': [
          for (final i in d.items) {'name': i.name, 'amount': i.amount, 'account': i.account},
        ],
        'lines': [
          for (final l in lines) {'account': l.account, 'debit': l.debit, 'credit': l.credit},
        ],
      },
    });
    return (res as num).toInt();
  }

  TxRecord _fromRow(Map<String, dynamic> r) {
    final items = (r['transaction_items'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList()
      ..sort((a, b) => (a['position'] as num).compareTo(b['position'] as num));
    final details = Map<String, String>.from(r['details'] as Map? ?? {});
    int? readNumber(String key) => int.tryParse(details.remove(key) ?? '');
    final doc = ParsedDocument(
      vendor: r['vendor'] as String? ?? '',
      date: DateTime.parse(r['tx_date'] as String),
      items: [
        for (final i in items)
          ParsedItem(
            name: i['name'] as String? ?? '',
            amount: (i['amount'] as num).toInt(),
            account: i['account'] as String? ?? 'Other Expense',
          ),
      ],
      tax: (r['tax'] as num).toInt(),
      account: r['category'] as String? ?? 'Other Expense',
      splitByItem: r['split_by_item'] as bool? ?? false,
      isBill: r['is_bill'] as bool? ?? false,
      isIncome: r['is_income'] as bool? ?? false,
      rawText: r['raw_text'] as String? ?? '',
      amountDue: readNumber('_billDueSen'),
      paidOnBill: readNumber('_billPaidSen'),
      openingPayable: readNumber('_openingPayableSen') ?? 0,
      settlesBillId: readNumber('_settlesBill'),
      details: details,
    );
    return TxRecord(
      id: (r['id'] as num).toInt(),
      doc: doc,
      method: PaymentMethod.values.byName(r['method'] as String),
    );
  }

  /// Transactions dated within [from]..[to] (inclusive; either may be null).
  List<TxRecord> inRange(DateTime? from, DateTime? to) => [
        for (final t in transactions)
          if (_within(t.date, from, to)) t,
      ];

  static bool _within(DateTime d, DateTime? from, DateTime? to) {
    final day = DateTime(d.year, d.month, d.day);
    if (from != null && day.isBefore(DateTime(from.year, from.month, from.day))) return false;
    if (to != null && day.isAfter(DateTime(to.year, to.month, to.day))) return false;
    return true;
  }

  /// Transactions that touched [account], newest first, each with the net
  /// amount posted to it (positive = debit, negative = credit).
  List<MapEntry<TxRecord, int>> entriesFor(String account, {DateTime? from, DateTime? to}) {
    final out = <MapEntry<TxRecord, int>>[];
    for (final t in inRange(from, to)) {
      final net = t.lines
          .where((l) => l.account == account)
          .fold<int>(0, (s, l) => s + l.debit - l.credit);
      if (net != 0) out.add(MapEntry(t, net));
    }
    return out;
  }

  /// Calculated from the journal lines. Optionally limited to a period.
  List<TrialBalanceRow> trialBalance({DateTime? from, DateTime? to}) {
    final totals = <String, TrialBalanceRow>{};
    for (final t in inRange(from, to)) {
      for (final line in t.lines) {
        final previous = totals[line.account];
        totals[line.account] = TrialBalanceRow(
          line.account,
          (previous?.debitEntries ?? 0) + line.debit,
          (previous?.creditEntries ?? 0) + line.credit,
        );
      }
    }
    return totals.values.toList()..sort((a, b) => a.account.compareTo(b.account));
  }
}
