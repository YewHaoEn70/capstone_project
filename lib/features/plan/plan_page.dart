import 'package:flutter/material.dart';
import '../../app/ui.dart';
import '../../core/constants.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../../data/ai_coach_service.dart';
import '../../data/repositories/profile_repository.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/affordability/affordability.dart';
import '../../domain/affordability/instalment_check.dart';
import '../shared/amount_dialog.dart';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// [d] plus [n] months, keeping the day (or the month's last day if it is shorter).
DateTime _addMonths(DateTime d, int n) {
  final m = d.month + n;
  final last = DateTime(d.year, m + 1, 0).day;
  return DateTime(d.year, m, d.day < last ? d.day : last);
}

class _Summary {
  final int spent, income, needs, wants, other;
  final List<MapEntry<String, int>> top;
  const _Summary(this.spent, this.income, this.needs, this.wants, this.other, this.top);
}

/// "Can I afford it?" (in full or on instalments) plus a short spending
/// summary. Every number is calculated from the user's own records, and
/// nothing here is saved: it only informs and suggests.
class PlanPage extends StatefulWidget {
  const PlanPage({super.key});

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  final tx = TransactionRepository.instance;
  final recurring = RecurringRepository.instance;
  final profile = ProfileRepository.instance;

  final _what = TextEditingController();
  final _price = TextEditingController();
  final _inst = TextEditingController();
  final _count = TextEditingController();
  final _fee = TextEditingController();
  bool _isWant = false;
  bool _instalments = false; // the "How will you pay?" switch
  DateTime _buyDate = _today();

  String? _checkedPurchase;
  late Map<String, dynamic> _coachFacts;
  int _requestId = 0;
  bool _loading = false;
  String? _reply;

  @override
  void dispose() {
    for (final c in [_what, _price, _inst, _count, _fee]) {
      c.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ the facts

  /// Sum of repeating payments (or income) due after [from] up to and including [to].
  int _recurringSum(DateTime from, DateTime to, {required bool income}) {
    var sum = 0;
    for (final p in recurring.plans) {
      if (p.income != income) continue;
      var n = p.posted;
      while ((p.totalPayments == null || n < p.totalPayments!) && n < p.posted + 400) {
        final d = p.dueDate(n);
        if (d.isAfter(to)) break;
        if (d.isAfter(from)) sum += p.amount;
        n++;
      }
    }
    return sum;
  }

  /// Average per month of [txs] over roughly the last 90 days (at least one month's worth).
  int _avgPerMonth(List<TxRecord> txs, DateTime today) {
    if (txs.isEmpty) return 0;
    final earliest = txs.map((t) => t.date).reduce((a, b) => a.isBefore(b) ? a : b);
    final days = today.difference(DateTime(earliest.year, earliest.month, earliest.day)).inDays + 1;
    final months = days / 30 < 1 ? 1.0 : days / 30;
    return (txs.fold<int>(0, (s, t) => s + t.total) / months).round();
  }

  List<TxRecord> _recent(DateTime today, bool Function(TxRecord) test) {
    final start = today.subtract(const Duration(days: 90));
    return tx.transactions
        .where((t) => test(t) && !t.date.isBefore(start) && !t.date.isAfter(today))
        .toList();
  }

  int _monthlySpend(DateTime today) =>
      _avgPerMonth(_recent(today, (t) => !t.doc.isIncome && t.doc.settlesBillId == null), today);

  int _monthlyIncomeFromRecords(DateTime today) =>
      _avgPerMonth(_recent(today, (t) => t.doc.isIncome && !t.doc.isOpening), today);

  _Summary _summary(DateTime today) {
    final byAccount = <String, int>{};
    var income = 0;
    for (final t in tx.transactions) {
      if (t.date.year != today.year || t.date.month != today.month) continue;
      if (t.doc.isIncome) {
        if (!t.doc.isOpening) income += t.total;
        continue;
      }
      for (final l in t.lines) {
        if (accountType(l.account) != 'expense') continue;
        byAccount[l.account] = (byAccount[l.account] ?? 0) + l.debit - l.credit;
      }
    }
    var wants = 0, other = 0, needs = 0;
    byAccount.forEach((a, v) {
      if (wantAccounts.contains(a)) {
        wants += v;
      } else if (a == 'Other Expense') {
        other += v;
      } else {
        needs += v;
      }
    });
    final top = byAccount.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return _Summary(needs + wants + other, income, needs, wants, other, top.take(3).toList());
  }

  Affordability _check(DateTime today, int price, {DateTime? buy}) {
    final when = buy ?? _buyDate;
    final rows = tx.trialBalance(to: today);
    var cash = 0, owed = 0;
    for (final r in rows) {
      if (cashAccounts.contains(r.account)) cash += r.debit - r.credit;
      if (r.account == 'Accounts Payable') owed += r.credit - r.debit;
    }
    return Affordability(
      cash: cash,
      incomeBefore: _recurringSum(today, when, income: true),
      owed: owed < 0 ? 0 : owed,
      upcoming: _recurringSum(today, when.add(const Duration(days: 30)), income: false),
      buffer: profile.buffer,
      price: price,
      isWant: _isWant,
      monthlySpend: _monthlySpend(today),
    );
  }

  InstalmentCheck _instalmentCheck(DateTime today, int amount, int count) {
    final base = _check(today, 0);
    final active = recurring.plans.where((p) => !p.finished).toList();
    final fixed = active.where((p) => !p.income).fold<int>(0, (s, p) => s + p.amount);
    var income = active.where((p) => p.income).fold<int>(0, (s, p) => s + p.amount);
    if (income == 0) income = _monthlyIncomeFromRecords(today);
    return InstalmentCheck(
      free: base.free,
      instalment: amount,
      count: count,
      fee: parseSen(_fee.text),
      price: parseSen(_price.text),
      isWant: _isWant,
      monthlyIncome: income,
      fixedMonthly: fixed,
      monthlySpend: base.monthlySpend,
      buffer: base.buffer,
    );
  }

  // ------------------------------------------------------------- actions

  void _submit() {
    final messenger = ScaffoldMessenger.of(context);
    if (_instalments) {
      final a = parseSen(_inst.text);
      final n = int.tryParse(_count.text.trim()) ?? 0;
      if (a <= 0 || n < 1) {
        messenger.showSnackBar(const SnackBar(
            content: Text('Enter the instalment amount and the number of payments')));
        return;
      }
      final result = _instalmentCheck(_today(), a, n);
      _checkedPurchase = '${formatRM(a)} × $n';
      _coachFacts = _instalmentPayload(result);
    } else {
      final price = parseSen(_price.text);
      if (price <= 0) {
        messenger.showSnackBar(const SnackBar(content: Text('Enter the price, above RM 0.00')));
        return;
      }
      final result = _check(_today(), price);
      _checkedPurchase = formatRM(price);
      _coachFacts = _affordPayload(result);
    }
    FocusScope.of(context).unfocus();
    final label = _what.text.trim();
    if (label.isNotEmpty) _checkedPurchase = '$label · $_checkedPurchase';
    _requestAdvice();
  }

  Future<void> _requestAdvice() async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _reply = null;
    });
    String? reply;
    try {
      reply = await AiCoachService.explain(_coachFacts);
    } on Exception {
      // The result card offers a retry for this same check.
    }
    if (!mounted || id != _requestId) return;
    setState(() {
      _reply = reply;
      _loading = false;
    });
  }

  Future<void> _pickDate() async {
    final today = _today();
    final d = await showDatePicker(
      context: context,
      initialDate: _buyDate,
      firstDate: today,
      lastDate: DateTime(today.year + 2, today.month, today.day),
    );
    if (d != null) setState(() => _buyDate = DateTime(d.year, d.month, d.day));
  }

  Future<void> _editBuffer() async {
    final messenger = ScaffoldMessenger.of(context);
    final value = await showAmountDialog(
      context,
      title: 'Buffer',
      initialSen: profile.buffer,
      helper: 'Money to keep aside. The check will not spend it.',
    );
    if (value == null) return;
    try {
      await profile.saveBuffer(value);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
  }

  Map<String, dynamic> _affordPayload(Affordability a) => {
        'kind': 'afford',
        'verdict': a.verdict.name,
        'isWant': a.isWant,
        'price': a.price,
        'cash': a.cash,
        'shortBy': a.verdict == Verdict.no ? a.shortBy : 0,
        'bufferUsed': a.verdict == Verdict.tight ? a.bufferUsed : 0,
        'owed': a.owed,
        'upcoming': a.upcoming,
        'incomeBefore': a.incomeBefore,
        'buffer': a.buffer,
        'free': a.free,
        'monthsAfter': a.monthsAfter,
        'monthlySpend': a.monthlySpend,
      };

  Map<String, dynamic> _instalmentPayload(InstalmentCheck c) => {
        'kind': 'instalment',
        'lastPaymentDate': _addMonths(_buyDate, c.count - 1).toIso8601String().split('T').first,
        'verdict': c.verdict.name,
        'isWant': c.isWant,
        'instalment': c.instalment,
        'count': c.count,
        'fee': c.fee,
        'price': c.price,
        'firstPayment': c.firstPayment,
        'total': c.total,
        'extraCost': c.extraCost,
        'free': c.free,
        'buffer': c.buffer,
        'monthlyIncome': c.incomeKnown ? c.monthlyIncome : null,
        'fixedMonthly': c.fixedMonthly,
        'leftBefore': c.incomeKnown ? c.leftBefore : null,
        'leftAfter': c.incomeKnown ? c.leftAfter : null,
        'usualFlex': c.monthlySpend > 0 ? c.usualFlex : null,
        'affordableInstalment': c.incomeKnown ? c.affordableInstalment : null,
        'firstLevel': c.firstLevel.name,
        'monthlyLevel': c.monthlyLevel?.name,
      };

  Widget _aiSection() {
    if (_loading) {
      return const Row(children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 12),
        Text('Checking with your AI coach…'),
      ]);
    }
    final reply = _reply;
    if (reply == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Your AI coach could not complete this check.'),
        TextButton(onPressed: _requestAdvice, child: const Text('Try again')),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('AI coach', style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 4),
      SelectableText(reply),
    ]);
  }

  Widget _hero(Affordability a) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final negative = a.free < 0;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Free to spend',
            style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        Text(
          formatRM(a.free),
          style: theme.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: negative ? AppColors.bad : scheme.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'After bills, payments due in 30 days and your buffer',
          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Collapsible(title: 'How is this worked out?', children: [
          InfoRow('Cash and bank today', formatRM(a.cash)),
          InfoRow('Bills already owed', '-${formatRM(a.owed)}'),
          InfoRow('Monthly payments due within 30 days', '-${formatRM(a.upcoming)}'),
          InfoRow('Buffer you keep aside', '-${formatRM(a.buffer)}'),
        ]),
        const Divider(height: 16),
        InkWell(
          onTap: _editBuffer,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              const Icon(Icons.savings_outlined, size: 18),
              const SizedBox(width: 8),
              const Expanded(child: Text('Buffer')),
              Text(formatRM(a.buffer), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Icon(Icons.edit_outlined, size: 18, color: scheme.onSurfaceVariant),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _checkCard(DateTime today) {
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: TextField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: _instalments ? 'Price (RM, optional)' : 'Price (RM)',
              ),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(onPressed: _submit, child: const Text('Check')),
        ]),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('A need')),
            ButtonSegment(value: true, label: Text('A want')),
          ],
          selected: {_isWant},
          onSelectionChanged: (s) => setState(() => _isWant = s.first),
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Pay in full')),
            ButtonSegment(value: true, label: Text('Instalments')),
          ],
          selected: {_instalments},
          onSelectionChanged: (s) => setState(() => _instalments = s.first),
        ),
        if (_instalments) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _inst,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Each month (RM)'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _count,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Payments'),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _fee,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Fee (RM, optional)',
              helperText: 'Any one-off or processing fee, paid with the first payment',
            ),
          ),
        ],
        Collapsible(title: 'More details', children: [
          const SizedBox(height: 4),
          TextField(
            controller: _what,
            decoration: const InputDecoration(
              labelText: 'What is it?',
              hintText: 'e.g. Laptop',
            ),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickDate,
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'When will you buy it?',
                suffixIcon: Icon(Icons.calendar_today, size: 18),
              ),
              child: Text(_buyDate == today ? 'Today' : formatDate(_buyDate)),
            ),
          ),
          const SizedBox(height: 8),
        ]),
      ]),
    );
  }

  Widget _stat(String label, int value) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: theme.textTheme.labelMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      const SizedBox(height: 2),
      Text(formatRM(value),
          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
    ]);
  }

  Widget _spendingCard(_Summary s) {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: _stat('Spent', s.spent)),
          Expanded(child: _stat('Income', s.income)),
        ]),
        if (s.spent > 0) ...[
          const SizedBox(height: 16),
          ShareBar(parts: [
            (label: 'Needs', value: s.needs, color: scheme.primary),
            (label: 'Wants', value: s.wants, color: scheme.tertiary),
            (label: 'Other', value: s.other, color: scheme.outline),
          ]),
          const SizedBox(height: 8),
          Collapsible(title: 'Biggest categories', children: [
            for (final e in s.top) InfoRow(e.key.replaceAll(' Expense', ''), formatRM(e.value)),
          ]),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('No spending recorded this month.',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Plan')),
      body: AnimatedBuilder(
        animation: Listenable.merge([tx, recurring, profile]),
        builder: (context, _) {
          final today = _today();
          return ListView(
            padding: kPage,
            children: [
              if (!profile.setupDone) ...[
                const Callout(
                  icon: Icons.info_outline,
                  text: 'Setup was skipped, so your balances start from RM 0.00 and these '
                      'answers may be wrong. You will be asked again at your next login.',
                ),
                kGap,
              ],
              _hero(_check(today, 0, buy: today)),
              kGap,
              const SectionTitle('Can I afford it?'),
              _checkCard(today),
              if (_checkedPurchase case final purchase?) ...[
                kGapSm,
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(purchase, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    _aiSection(),
                  ]),
                ),
              ],
              kGap,
              const SectionTitle('This month'),
              _spendingCard(_summary(today)),
            ],
          );
        },
      ),
    );
  }
}
