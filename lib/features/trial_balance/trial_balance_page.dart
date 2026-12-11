import 'package:flutter/material.dart';
import '../../app/ui.dart';
import '../../app/report_period.dart';
import '../../core/constants.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/accounting/journal_builder.dart';
import '../../domain/models/trial_balance_row.dart';
import '../transactions/edit_transaction.dart';

const _groupOrder = ['asset', 'liability', 'equity', 'income', 'expense', 'other'];
const _groupTitle = {
  'asset': 'Assets',
  'liability': 'Liabilities',
  'equity': 'Equity',
  'income': 'Income',
  'expense': 'Expenses',
  'other': 'Other',
};

// Labels describe changes to this account, including non-cash entries.
(String, String) _entryLabels(String account) {
  if (cashAccounts.contains(account)) return ('Money in', 'Money out');
  return switch (accountType(account)) {
    'liability' => ('Debt reduced', 'Debt added'),
    'income' => ('Income reductions', 'Income recorded'),
    'expense' => ('Expenses recorded', 'Expense reductions'),
    'equity' => ('Capital removed', 'Capital added'),
    'asset' => ('Value added', 'Value removed'),
    _ => ('Debit entries', 'Credit entries'),
  };
}

int _accountAmount(String type, int net) =>
    const {'liability', 'income', 'equity'}.contains(type) ? -net : net;

/// Assets and expenses normally sit on the debit side; the rest on the credit side.
bool _isUnusual(TrialBalanceRow r) {
  final normalDebit = const {'asset', 'expense'}.contains(accountType(r.account));
  return normalDebit ? r.credit > 0 : r.debit > 0;
}

class TrialBalancePage extends StatefulWidget {
  final TransactionRepository? repository;
  const TrialBalancePage({super.key, this.repository});

  @override
  State<TrialBalancePage> createState() => _TrialBalancePageState();
}

class _TrialBalancePageState extends State<TrialBalancePage> {
  TransactionRepository get repo => widget.repository ?? TransactionRepository.instance;
  bool _cumulative = true;

  String _drCr(int net) => net == 0 ? formatRM(0) : net > 0 ? 'Dr ${formatRM(net)}' : 'Cr ${formatRM(-net)}';

  Widget _line(String left, String right, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(left, style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null)),
          const SizedBox(width: 12),
          Flexible(fit: FlexFit.loose, child: Align(alignment: Alignment.centerRight,
              child: Text(right, textAlign: TextAlign.end, style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null))),
        ]),
      );

  Widget _entryTile(BuildContext sheetContext, TxRecord t, int net) {
    final d = t.doc;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      title: Text(d.vendor.isEmpty ? '(no vendor)' : d.vendor),
      subtitle: Text('${formatDate(d.date)} · ${t.method.label}'),
      trailing: Text(_drCr(net), style: const TextStyle(fontWeight: FontWeight.bold)),
      children: [
        for (final item in d.items)
          _line(item.name.isEmpty ? '(unnamed item)' : item.name, formatRM(item.amount)),
        if (d.tax > 0) _line('Tax (SST)', formatRM(d.tax)),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () {
              Navigator.of(sheetContext).pop();
              editTransaction(context, t);
            },
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit'),
          ),
        ),
      ],
    );
  }

  /// Pop-up list of the transactions behind one account's balance. It uses the
  /// same period and "include earlier" setting as the table, so it adds up.
  void _showAccount(TrialBalanceRow row, DateTime? from, DateTime? to) {
    final entries = repo.entriesFor(row.account, from: from, to: to);
    final n = entries.length;
    final (debitLabel, creditLabel) = _entryLabels(row.account);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.95,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(row.account, style: Theme.of(context).textTheme.titleLarge),
            Text(
              '$n transaction${n == 1 ? '' : 's'} · ${_drCr(row.net)}',
              style: const TextStyle(fontSize: 12),
            ),
            _line('$debitLabel (debit)', formatRM(row.debitEntries)),
            _line('$creditLabel (credit)', formatRM(row.creditEntries)),
            const Divider(),
            if (entries.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('No transactions for this account.')),
              ),
            for (final e in entries) _entryTile(sheetContext, e.key, e.value),
          ],
        ),
      ),
    );
  }

  Widget _balanceTotals(String label, int debit, int credit) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Column(children: [
        _line('Debit balances', formatRM(debit)),
        _line('Credit balances', formatRM(credit)),
      ]),
    );
  }

  Iterable<Widget> _accountGroups(List<TrialBalanceRow> rows, DateTime? from, DateTime? to) sync* {
    for (final type in _groupOrder) {
      final group = rows.where((r) => accountType(r.account) == type).toList();
      if (group.isEmpty) continue;
      final title = _groupTitle[type]!;
      yield ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Padding(padding: const EdgeInsets.all(8), child: Text(title)),
      );
      for (final r in group) {
        final (debitLabel, creditLabel) = _entryLabels(r.account);
        final balanceLabel = from != null ? 'Change this period'
            : cashAccounts.contains(r.account) ? 'Money left'
            : type == 'liability' ? 'Amount owed' : 'Balance';
        final amount = type == 'other' ? _drCr(r.net) : formatRM(_accountAmount(type, r.net));
        yield ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: () => _showAccount(r, from, to),
          title: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(r.account),
            if (from == null && _isUnusual(r))
              const Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.warn),
          ]),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 6),
            _line(balanceLabel, amount, bold: true),
            _line(debitLabel, formatRM(r.debitEntries)),
            _line(creditLabel, formatRM(r.creditEntries)),
            const SizedBox(height: 6),
          ]),
        );
        yield const Divider(height: 1);
      }
      final net = group.fold<int>(0, (sum, r) => sum + r.net);
      yield _line('Total ${title.toLowerCase()}', type == 'other' ? _drCr(net) : formatRM(_accountAmount(type, net)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: Listenable.merge([repo, reportPeriod]),
        builder: (context, _) {
          final p = reportPeriod.value;
          final cumulative = _cumulative && p.type != PeriodType.all;
          final from = cumulative ? null : p.start;
          final to = p.end;
          final rows = repo.trialBalance(from: from, to: to);
          final totalDr = rows.fold(0, (s, r) => s + r.debit);
          final totalCr = rows.fold(0, (s, r) => s + r.credit);
          final balanced = totalDr == totalCr;
          final closingBalances = from == null;
          final anyUnusual = closingBalances && rows.any(_isUnusual);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const PeriodBar(),
              if (p.type != PeriodType.all)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Include earlier transactions'),
                  subtitle: Text(cumulative
                      ? 'Balances as at ${formatDate(p.end!)}'
                      : 'Net changes during this period'),
                  value: _cumulative,
                  onChanged: (v) => setState(() => _cumulative = v),
                ),
              const SizedBox(height: 8),
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: Center(child: Text('No transactions in this period.')),
                )
              else ...[
                ..._accountGroups(rows, from, to),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Accounting totals'),
                  children: [_balanceTotals('Across all accounts', totalDr, totalCr)],
                ),
                const Text('Tap an account to see its transactions.', style: TextStyle(fontSize: 12)),
                if (anyUnusual)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.warn),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'A flagged account has an unexpected balance. Tap it to check the opening amount and transactions.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    avatar: Icon(balanced ? Icons.check_circle : Icons.error,
                        color: balanced ? AppColors.good : AppColors.bad),
                    label: Text(balanced ? 'Balanced' : 'Out of balance'),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}