import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/profile_repository.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/accounting/journal_builder.dart';
import '../../domain/models/parsed_document.dart';

/// Shown once after the first login: the money you start with, the money that
/// arrives each month, and a buffer to keep aside.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final _cash = TextEditingController();
  final _bank = TextEditingController();
  final _income = TextEditingController();
  final _day = TextEditingController();
  final _buffer = TextEditingController();

  DateTime _asAt = _today();
  String _incomeType = incomeAccounts.first;
  bool _saving = false;
  bool _openingDone = false; // so a retry never saves the same step twice
  bool _planDone = false;
  String? _error;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void dispose() {
    for (final c in [_cash, _bank, _income, _day, _buffer]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _asAt,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _asAt = DateTime(d.year, d.month, d.day));
  }

  /// The next date after today that falls on [day] of a month that has that day.
  DateTime _nextOccurrence(int day) {
    final today = _today();
    for (var m = 0; m < 13; m++) {
      final base = DateTime(today.year, today.month + m, 1);
      final last = DateTime(base.year, base.month + 1, 0).day;
      if (day > last) continue;
      final d = DateTime(base.year, base.month, day);
      if (d.isAfter(today)) return d;
    }
    return DateTime(today.year, today.month + 1, 1);
  }

  /// An opening balance is booked as: Dr Cash or Bank, Cr Owner's Capital.
  ParsedDocument _opening(String name, int amount) => ParsedDocument(
        vendor: 'Opening balance',
        date: _asAt,
        items: [ParsedItem(name: name, amount: amount, account: "Owner's Capital")],
        account: "Owner's Capital",
        isIncome: true,
        details: {'Opening': 'balance'},
      );

  Future<void> _save() async {
    final cash = parseSen(_cash.text);
    final bank = parseSen(_bank.text);
    final income = parseSen(_income.text);
    final buffer = parseSen(_buffer.text);
    final day = int.tryParse(_day.text.trim());
    if (income > 0 && (day == null || day < 1 || day > 31)) {
      setState(() => _error = 'Enter the day of the month the money arrives (1 to 31)');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final tx = TransactionRepository.instance;
      if (!_openingDone) {
        if (cash > 0) await tx.confirm(_opening('Opening cash balance', cash), PaymentMethod.cash);
        if (bank > 0) await tx.confirm(_opening('Opening bank balance', bank), PaymentMethod.bank);
        _openingDone = true;
      }
      if (!_planDone && income > 0) {
        await RecurringRepository.instance.add(
          name: 'Monthly ${_incomeType.replaceAll(' Income', '')}',
          amount: income,
          firstDue: _nextOccurrence(day!),
          account: _incomeType,
          method: PaymentMethod.bank,
          income: true,
        );
        _planDone = true;
      }
      // Saved last: once this succeeds the app opens.
      await ProfileRepository.instance.saveSetup(
        buffer: buffer,
        monthlyIncome: income,
        incomeDay: income > 0 ? day : null,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Set up your money')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Your starting point', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text(
            'This takes a minute and makes every report and check correct. '
            'If you are not sure about something, leave it empty.',
          ),
          const SizedBox(height: 20),
          Text('Money you have today', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _cash,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Cash in hand (RM)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bank,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Bank and e-wallet balance (RM)'),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickDate,
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Balances as at',
                helperText: 'Use a date before your first receipt',
                suffixIcon: Icon(Icons.calendar_today, size: 18),
              ),
              child: Text(formatDate(_asAt)),
            ),
          ),
          const SizedBox(height: 24),
          Text('Money that arrives every month', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text('Optional. Recorded automatically on its day, into your bank.',
              style: TextStyle(fontSize: 12)),
          const SizedBox(height: 8),
          TextField(
            controller: _income,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount each month (RM)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _day,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Day of the month it arrives',
              helperText: 'For example 1 for the 1st',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _incomeType,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Type of income'),
            items: [
              for (final a in incomeAccounts) DropdownMenuItem(value: a, child: Text(a)),
            ],
            onChanged: (v) => setState(() => _incomeType = v ?? _incomeType),
          ),
          const SizedBox(height: 24),
          Text('Money to keep aside', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _buffer,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Buffer (RM)',
              helperText: 'The affordability check will not spend this',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save and continue'),
          ),
          TextButton(
            onPressed: _saving ? null : ProfileRepository.instance.skipSetup,
            child: const Text('Skip for now'),
          ),
        ],
      ),
    );
  }
}