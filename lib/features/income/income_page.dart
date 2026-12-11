import 'package:flutter/material.dart';
import '../../app/report_period.dart';
import '../../app/selected_day.dart';
import '../../app/tab_index.dart';
import '../../core/constants.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/accounting/journal_builder.dart';
import '../../domain/models/parsed_document.dart';

/// Add or edit money coming in: allowance, salary, scholarship, freelance...
/// A new entry can repeat every month ("Repeat every month").
class IncomeForm extends StatefulWidget {
  final TxRecord? editing; // null = adding new income
  const IncomeForm({super.key, this.editing});

  @override
  State<IncomeForm> createState() => _IncomeFormState();
}

class _IncomeFormState extends State<IncomeForm> {
  final repo = TransactionRepository.instance;
  late final TextEditingController _source =
      TextEditingController(text: widget.editing?.doc.vendor ?? '');
  late final TextEditingController _amount = TextEditingController(
      text: widget.editing == null
          ? ''
          : (widget.editing!.doc.total / 100).toStringAsFixed(2));
  final _count = TextEditingController();
  late DateTime _date = widget.editing?.doc.date ?? selectedDay.value;
  late String _account = widget.editing?.doc.account ?? incomeAccounts.first;
  late PaymentMethod _method = widget.editing?.method == PaymentMethod.cash
      ? PaymentMethod.cash
      : PaymentMethod.bank;
  bool _repeat = false;

  bool get _editing => widget.editing != null;

  @override
  void dispose() {
    _source.dispose();
    _amount.dispose();
    _count.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day));
  }

  bool _saving = false;

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_saving) return;
    final name = _source.text.trim();
    final amount = parseSen(_amount.text);
    if (name.isEmpty || amount <= 0) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Enter where it came from and an amount above RM 0.00')),
      );
      return;
    }

    var message = 'Income recorded';
    var showRecords = true;
    final e = widget.editing;
    setState(() => _saving = true);
    try {
      if (e == null && _repeat) {
        final n = int.tryParse(_count.text.trim());
        final recorded = await RecurringRepository.instance.add(
          name: name,
          amount: amount,
          firstDue: _date,
          totalPayments: (n != null && n > 0) ? n : null,
          account: _account,
          method: _method,
          income: true,
        );
        if (recorded > 0) {
          message = 'Repeating income set up. $recorded recorded so far.';
        } else {
          message = 'Repeating income set up. The first one is recorded on ${formatDate(_date)}.';
          showRecords = false;
        }
      } else {
        final doc = ParsedDocument(
          vendor: name,
          date: _date,
          items: [ParsedItem(name: name, amount: amount, account: _account)],
          account: _account,
          isIncome: true,
        );
        if (e == null) {
          await repo.confirm(doc, _method);
        } else {
          await repo.update(e.id, doc, _method);
          message = 'Income updated';
        }
      }
    } catch (err) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text('Could not save: $err')));
      return;
    }
    if (!mounted) return;

    // Open Records and the reports on the day of this income.
    selectedDay.value = _date;
    reportPeriod.value = ReportPeriod(reportPeriod.value.type, _date);
    if (!_editing && showRecords) tabIndex.value = 1;
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Edit income' : 'Add income')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _source,
            decoration: const InputDecoration(
              labelText: 'Where from (e.g. Monthly allowance, Part-time job)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount (RM)'),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickDate,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: _repeat ? 'First date received' : 'Date received',
                suffixIcon: const Icon(Icons.calendar_today, size: 18),
              ),
              child: Text(formatDate(_date)),
            ),
          ),
          if (!_editing) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Repeat every month'),
              subtitle: const Text('Recorded automatically on the same day each month'),
              value: _repeat,
              onChanged: (v) => setState(() => _repeat = v),
            ),
            if (_repeat)
              TextField(
                controller: _count,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Number of months',
                  helperText: 'Leave empty if it never ends, like an allowance',
                ),
              ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _account,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Type of income'),
            items: [
              for (final a in incomeAccounts) DropdownMenuItem(value: a, child: Text(a)),
            ],
            onChanged: (v) => setState(() => _account = v ?? _account),
          ),
          const SizedBox(height: 16),
          const Text('Received in'),
          const SizedBox(height: 8),
          SegmentedButton<PaymentMethod>(
            segments: [
              for (final m in [PaymentMethod.cash, PaymentMethod.bank])
                ButtonSegment(value: m, label: Text(m.label)),
            ],
            selected: {_method},
            onSelectionChanged: (s) => setState(() => _method = s.first),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_editing ? 'Save changes' : (_repeat ? 'Save repeating income' : 'Save income')),
          ),
        ],
      ),
    );
  }
}