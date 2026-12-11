import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/accounting/journal_builder.dart';
import '../../domain/models/parsed_document.dart';
import 'transaction_repository.dart';

/// A fixed monthly payment such as rent or a car loan instalment,
/// or repeating income such as an allowance.
class RecurringPlan {
  final int id;
  String name;
  int amount; // sen per payment
  DateTime firstDue; // date only; its day of the month repeats every month
  int? totalPayments; // null = keeps going (e.g. rent)
  String account;
  PaymentMethod method; // Cash or Bank
  bool income; // true = money coming in
  int posted; // how many payments are already recorded

  RecurringPlan({
    required this.id,
    required this.name,
    required this.amount,
    required this.firstDue,
    this.totalPayments,
    required this.account,
    required this.method,
    this.income = false,
    this.posted = 0,
  });

  /// Due date of payment number [n] (0 = the first). A day that does not exist
  /// in a short month (the 31st) moves to that month's last day.
  DateTime dueDate(int n) {
    final m = firstDue.month + n;
    final last = DateTime(firstDue.year, m + 1, 0).day;
    return DateTime(firstDue.year, m, firstDue.day < last ? firstDue.day : last);
  }

  bool get finished => totalPayments != null && posted >= totalPayments!;
  DateTime? get nextDue => finished ? null : dueDate(posted);
}

/// Saved in Supabase. [postDue] turns every payment that has fallen due into a
/// normal transaction, so Records, the Trial Balance and Cash Flow pick it up.
class RecurringRepository extends ChangeNotifier {
  RecurringRepository._();
  static final instance = RecurringRepository._();

  SupabaseClient get _db => Supabase.instance.client;
  final List<RecurringPlan> _plans = [];
  bool _posting = false;

  List<RecurringPlan> get plans => List.unmodifiable(_plans);

  Future<void> load() async {
    final rows = await _db.from('recurring_plans').select().order('id');
    _plans
      ..clear()
      ..addAll(rows.map(_fromRow));
    notifyListeners();
  }

  /// Forget everything in memory (on logout).
  void clear() => _plans.clear();

  RecurringPlan _fromRow(Map<String, dynamic> r) => RecurringPlan(
        id: (r['id'] as num).toInt(),
        name: r['name'] as String,
        amount: (r['amount'] as num).toInt(),
        firstDue: DateTime.parse(r['first_due'] as String),
        totalPayments: (r['total_payments'] as num?)?.toInt(),
        account: r['account'] as String,
        method: PaymentMethod.values.byName(r['method'] as String),
        income: r['is_income'] as bool? ?? false,
        posted: (r['posted'] as num?)?.toInt() ?? 0,
      );

  /// Adds a plan and records any payments already due. Returns how many were recorded.
  Future<int> add({
    required String name,
    required int amount,
    required DateTime firstDue,
    int? totalPayments,
    required String account,
    required PaymentMethod method,
    bool income = false,
  }) async {
    final first = DateTime(firstDue.year, firstDue.month, firstDue.day);
    final row = await _db.from('recurring_plans').insert({
      'name': name,
      'amount': amount,
      'first_due': isoDate(first),
      'total_payments': totalPayments,
      'account': account,
      'method': method.name,
      'is_income': income,
    }).select().single();
    _plans.add(_fromRow(row));
    notifyListeners();
    return postDue();
  }

  /// Saves a plan you changed, then records anything that is now due.
  Future<int> save(RecurringPlan p) async {
    await _db.from('recurring_plans').update({
      'name': p.name,
      'amount': p.amount,
      'first_due': isoDate(p.firstDue),
      'total_payments': p.totalPayments,
      'account': p.account,
      'method': p.method.name,
    }).eq('id', p.id);
    notifyListeners();
    return postDue();
  }

  Future<void> delete(int id) async {
    await _db.from('recurring_plans').delete().eq('id', id);
    _plans.removeWhere((p) => p.id == id);
    notifyListeners();
  }

  /// Records every payment due on or before today that is not recorded yet.
  /// A payment you delete later is not recreated.
  Future<int> postDue([DateTime? today]) async {
    if (_posting) return 0;
    _posting = true;
    try {
      final now = today ?? DateTime.now();
      final end = DateTime(now.year, now.month, now.day);
      final tx = TransactionRepository.instance;
      var count = 0;
      for (final p in _plans) {
        while (!p.finished && !p.dueDate(p.posted).isAfter(end) && count < 600) {
          final n = p.posted;
          final of = p.totalPayments == null ? '' : ' of ${p.totalPayments}';
          await tx.confirm(
            ParsedDocument(
              vendor: p.name,
              date: p.dueDate(n),
              items: [ParsedItem(name: p.name, amount: p.amount, account: p.account)],
              account: p.account,
              isIncome: p.income,
              details: {'Recurring': 'Auto-recorded, payment ${n + 1}$of'},
            ),
            p.method,
          );
          p.posted++;
          await _db.from('recurring_plans').update({'posted': p.posted}).eq('id', p.id);
          count++;
        }
      }
      if (count > 0) notifyListeners();
      return count;
    } finally {
      _posting = false;
    }
  }
}