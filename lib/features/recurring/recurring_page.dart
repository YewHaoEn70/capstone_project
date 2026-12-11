import 'package:flutter/material.dart';
import '../../app/ui.dart';
import '../../core/constants.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../domain/accounting/journal_builder.dart';

class RecurringPage extends StatelessWidget {
  const RecurringPage({super.key});

  String _summary(RecurringPlan p) {
    final progress = p.totalPayments == null
        ? '${p.posted} recorded'
        : '${p.posted} of ${p.totalPayments} recorded';
    final next = p.finished ? 'Finished' : 'Next: ${formatDate(p.nextDue!)}';
    return 'Day ${p.firstDue.day} each month · $progress\n$next';
  }

  @override
  Widget build(BuildContext context) {
    final repo = RecurringRepository.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Monthly payments')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const RecurringForm())),
        icon: const Icon(Icons.add),
        label: const Text('Add payment'),
      ),
      body: AnimatedBuilder(
        animation: repo,
        builder: (context, _) {
          final plans = repo.plans;
          if (plans.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Add rent, a car loan or any fixed monthly payment. '
                  'Each one is recorded automatically on its due date.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            children: [
              for (final p in plans)
                Card(
                  child: ListTile(
                    isThreeLine: true,
                    title: Text(p.name),
                    subtitle: Text(_summary(p)),
                    trailing: Text(
                      '${p.income ? '+' : ''}${formatRM(p.amount)}',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, color: p.income ? AppColors.good : null),
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => RecurringForm(plan: p)),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class RecurringForm extends StatefulWidget {
  final RecurringPlan? plan; // null = adding a new one
  const RecurringForm({super.key, this.plan});

  @override
  State<RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends State<RecurringForm> {
  final repo = RecurringRepository.instance;
  late final TextEditingController _name =
      TextEditingController(text: widget.plan?.name ?? '');
  late final TextEditingController _amount = TextEditingController(
      text: widget.plan == null ? '' : (widget.plan!.amount / 100).toStringAsFixed(2));
  late final TextEditingController _count =
      TextEditingController(text: widget.plan?.totalPayments?.toString() ?? '');
  final _principal = TextEditingController();
  final _rate = TextEditingController();
  final _months = TextEditingController();

  late DateTime _first = widget.plan?.firstDue ?? _today();
  late String _account = widget.plan?.account ?? 'Other Expense';
  late PaymentMethod _method = widget.plan?.method ?? PaymentMethod.bank;
  late bool _income = widget.plan?.income ?? false;
  late bool _hasEnd = widget.plan?.totalPayments != null;
  String? _loanNote;

  String _categoryLabel(String account) => switch (account) {
    'Accommodation Expense' => 'Rent or housing',
    'Loan Instalment Expense' => 'Loan repayments',
    _ => account.replaceFirst(RegExp(r' Expense$'), ''),
  };

  bool get _editing => widget.plan != null;
  bool get _dateLocked => _editing && widget.plan!.posted > 0;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void dispose() {
    for (final c in [_name, _amount, _count, _principal, _rate, _months]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Flat-rate loan (how most Malaysian car loans are quoted):
  /// interest = loan x rate x years, spread evenly over the months.
  void _calculate() {
    final p = parseSen(_principal.text);
    final r = double.tryParse(_rate.text.trim()) ?? 0;
    final n = int.tryParse(_months.text.trim()) ?? 0;
    if (p <= 0 || n <= 0) {
      _snack('Enter the loan amount and the number of months');
      return;
    }
    final interest = (p * r / 100 * n / 12).round();
    final monthly = ((p + interest) / n).round();
    setState(() {
      _amount.text = (monthly / 100).toStringAsFixed(2);
      _hasEnd = true;
      _count.text = '$n';
      _account = 'Loan Instalment Expense';
      _loanNote = 'Interest ${formatRM(interest)} · total to pay ${formatRM(p + interest)}';
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _first,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _first = DateTime(d.year, d.month, d.day));
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final amount = parseSen(_amount.text);
    final count = _hasEnd ? int.tryParse(_count.text.trim()) : null;
    if (_hasEnd && (count == null || count < 1)) {
      _snack('Enter how many monthly payments to record');
      return;
    }
    if (name.isEmpty || amount <= 0) {
      _snack('Enter a name and an amount above RM 0.00');
      return;
    }
    final p = widget.plan;
    if (p != null && count != null && count < p.posted) {
      _snack('${p.posted} payments are already recorded');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    var recorded = 0;
    try {
      if (p == null) {
        recorded = await repo.add(
          name: name,
          amount: amount,
          firstDue: _first,
          totalPayments: count,
          account: _account,
          method: _method,
          income: _income,
        );
      } else {
        p.name = name;
        p.amount = amount;
        p.totalPayments = count;
        p.account = _account;
        p.method = _method;
        if (p.posted == 0) p.firstDue = _first;
        recorded = await repo.save(p);
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    if (recorded > 0) {
      messenger.showSnackBar(SnackBar(
        content: Text('Recorded $recorded payment${recorded == 1 ? '' : 's'} already due'),
      ));
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this plan?'),
        content: const Text('Payments already recorded stay in your transactions.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        await repo.delete(widget.plan!.id);
      } catch (e) {
        _snack('Could not delete: $e');
        return;
      }
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing
            ? (_income ? 'Edit monthly income' : 'Edit monthly payment')
            : (_income ? 'New monthly income' : 'New monthly payment')),
        actions: [
          if (_editing)
            IconButton(icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: _income ? 'Income source' : 'What is this payment for?',
              hintText: _income ? 'e.g. Monthly allowance' : 'e.g. Room rent, car loan, keyboard',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount each month (RM)'),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: _dateLocked ? null : _pickDate,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: _income ? 'First date received' : 'First payment date',
                helperText: _dateLocked
                    ? 'Cannot change once payments are recorded'
                    : 'The same day repeats every month',
                suffixIcon: const Icon(Icons.calendar_today, size: 18),
              ),
              child: Text(formatDate(_first)),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<bool>(
            key: ValueKey(_hasEnd),
            initialValue: _hasEnd,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'When does it stop?'),
            items: const [
              DropdownMenuItem(value: false, child: Text('Until I stop it')),
              DropdownMenuItem(value: true, child: Text('After a set number of payments')),
            ],
            onChanged: (v) => setState(() => _hasEnd = v ?? _hasEnd),
          ),
          if (_hasEnd)
            TextField(
              controller: _count,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'How many monthly payments?'),
            ),
          const SizedBox(height: 16),
          Text(_income ? 'Received in' : 'Paid from'),
          const SizedBox(height: 8),
          SegmentedButton<PaymentMethod>(
            segments: [
              for (final m in [PaymentMethod.cash, PaymentMethod.bank])
                ButtonSegment(value: m, label: Text(m.label)),
            ],
            selected: {_method},
            onSelectionChanged: (s) => setState(() => _method = s.first),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey(_account),
            initialValue: _account,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: _income ? 'Type of income' : 'Expense category',
            ),
            items: [
              for (final a in (_income ? incomeAccounts : [
                'Accommodation Expense',
                'Loan Instalment Expense',
                ...expenseAccounts.where((a) => a != 'Accommodation Expense' && a != 'Loan Instalment Expense'),
              ]))
                DropdownMenuItem(value: a, child: Text(_categoryLabel(a))),
            ],
            onChanged: (v) => setState(() => _account = v ?? _account),
          ),
          if (!_income && _account == 'Loan Instalment Expense')
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Estimate my monthly payment'),
            subtitle: const Text('For flat-rate loans'),
            childrenPadding: const EdgeInsets.only(bottom: 12),
            children: [
              TextField(
                controller: _principal,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Loan amount (RM)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _rate,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Interest rate (% per year, flat)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _months,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Number of months'),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonal(
                    onPressed: _calculate, child: const Text('Calculate and fill in')),
              ),
              if (_loanNote != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_loanNote!, style: const TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: Text(_editing ? 'Save changes' : (_income ? 'Save monthly income' : 'Save monthly payment'))),
        ],
      ),
    );
  }
}