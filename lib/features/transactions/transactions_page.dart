import 'package:flutter/material.dart';
import '../../app/selected_day.dart';
import '../../app/ui.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/accounting/journal_builder.dart';
import 'edit_transaction.dart';
import '../shared/amount_dialog.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _weekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
];

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

int _spent(Iterable<TxRecord> txs) =>
    txs.where((t) => !t.doc.isIncome && t.doc.settlesBillId == null).fold<int>(0, (s, t) => s + t.total);
int _earned(Iterable<TxRecord> txs) =>
    txs.where((t) => t.doc.isIncome && !t.doc.isOpening).fold<int>(0, (s, t) => s + t.total);

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({super.key});

  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  final repo = TransactionRepository.instance;
  bool _showMonth = false;
  DateTime get _month => DateTime(selectedDay.value.year, selectedDay.value.month);

  void _step(int direction) {
    final day = selectedDay.value;
    if (_showMonth) {
      final last = DateTime(day.year, day.month + direction + 1, 0);
      selectedDay.value = DateTime(last.year, last.month, day.day.clamp(1, last.day));
    } else {
      selectedDay.value = DateTime(day.year, day.month, day.day + direction);
    }
  }

  Future<void> _jump() async {
    final d = await showDatePicker(
      context: context,
      initialDate: selectedDay.value,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    selectedDay.value = _dateOnly(d);
  }

  void _today() {
    final now = DateTime.now();
    selectedDay.value = _dateOnly(now);
  }

  Widget _header(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
        child: Row(children: [
          IconButton(
            tooltip: _showMonth ? 'Previous month' : 'Previous day',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _step(-1),
          ),
          Expanded(
            child: TextButton(
              onPressed: _jump,
              child: Text(_showMonth ? '${_months[_month.month - 1]} ${_month.year}' : MaterialLocalizations.of(context).formatMediumDate(selectedDay.value),
                  style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
          IconButton(
            tooltip: _showMonth ? 'Next month' : 'Next day',
            icon: const Icon(Icons.chevron_right),
            onPressed: () => _step(1),
          ),
          TextButton(onPressed: _today, child: const Text('Today')),
        ]),
      );

  Widget _weekdayRow() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
            Expanded(child: Center(child: Text(w, style: const TextStyle(fontSize: 12)))),
        ]),
      );

  Widget _dayCell(BuildContext context, DateTime day, int count, DateTime today) {
    final scheme = Theme.of(context).colorScheme;
    final selected = day == _dateOnly(selectedDay.value);
    final isToday = day == today;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        selectedDay.value = day;
        setState(() => _showMonth = false);
      },
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? scheme.primary : null,
              border: isToday && !selected ? Border.all(color: scheme.primary) : null,
            ),
            child: Text(
              '${day.day}',
              style: TextStyle(
                color: selected ? scheme.onPrimary : null,
                fontWeight: count > 0 ? FontWeight.bold : null,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: count > 0 ? scheme.primary : Colors.transparent,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _grid(BuildContext context, Map<DateTime, List<TxRecord>> byDay) {
    final first = DateTime(_month.year, _month.month, 1);
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final today = _dateOnly(DateTime.now());
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: GridView.count(
        crossAxisCount: 7,
        mainAxisExtent: 52,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var i = 0; i < first.weekday - 1; i++) const SizedBox.shrink(),
          for (var d = 1; d <= days; d++)
            _dayCell(
              context,
              DateTime(_month.year, _month.month, d),
              byDay[DateTime(_month.year, _month.month, d)]?.length ?? 0,
              today,
            ),
        ],
      ),
    );
  }

  Widget _row(String left, String right, {String? sub}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(left),
                if (sub != null) Text(sub, style: const TextStyle(fontSize: 12)),
              ]),
            ),
            const SizedBox(width: 12),
            Text(right),
          ],
        ),
      );

  Future<void> _addPayment(TxRecord bill, int remaining) async {
    final amount = await showAmountDialog(context, title: 'Payment today', initialSen: remaining,
        helper: 'Remaining balance ${formatRM(remaining)}');
    if (amount == null || !mounted) return;
    if (amount <= 0 || amount > remaining) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter an amount within the remaining balance')));
      return;
    }
    final source = await showDialog<PaymentMethod>(
      context: context, builder: (ctx) => SimpleDialog(title: const Text('Paid from'), children: [
        for (final m in [PaymentMethod.cash, PaymentMethod.bank])
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, m), child: Text(m.label)),
      ]),
    );
    if (source == null || !mounted) return;
    try {
      await repo.payBill(bill, amount, source);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $e')));
    }
  }

  Widget _tile(BuildContext context, TxRecord t) {
    final d = t.doc;
    final remaining = repo.billRemaining(t);
    final tracked = d.paidOnBill != null || d.isBill;
    final due = d.amountDue ?? d.total;
    final status = remaining == 0 ? 'Paid in full' : remaining == due ? 'Unpaid' : 'Partially paid';
    return ExpansionTile(
      key: ValueKey(t.id),
      title: Text(d.vendor.isEmpty ? '(no vendor)' : d.vendor),
      subtitle: Text(tracked ? '$status · ${formatRM(remaining)} left' : d.settlesBillId != null ? 'Bill payment · ${t.method.label}' : d.isOpening
          ? 'Opening balance · ${t.method.label}'
          : (d.isIncome ? 'Received · ${t.method.label}' : t.method.label)),
      trailing: Text(
        '${d.isIncome ? '+' : ''}${formatRM(d.total)}',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: d.isIncome ? AppColors.good : null,
        ),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      children: [
        if (tracked) ...[
          _row('Total due on bill', formatRM(due)),
          _row('Paid toward bill', formatRM(due - remaining)),
          if (remaining > 0) TextButton(onPressed: () => _addPayment(t, remaining), child: const Text('Add payment')),
        ],
        for (final item in d.items)
          _row(
            item.name.isEmpty ? '(unnamed item)' : item.name,
            formatRM(item.amount),
            sub: d.splitByItem ? item.account : null,
          ),
        if (!d.isIncome && d.tax > 0) _row('Tax (SST)', formatRM(d.tax)),
        if (d.details['Recurring'] != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(d.details['Recurring']!, style: const TextStyle(fontSize: 12)),
          ),
        const Divider(),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            '${d.isIncome ? 'Type' : 'Category'}: ${d.splitByItem ? 'Split by item' : d.account}',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              onPressed: () => editTransaction(context, t),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit'),
            ),
            TextButton.icon(
              onPressed: () async {
                try {
                  await repo.delete(t.id);
                } catch (err) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('Could not delete: $err')));
                  }
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Records')),
      body: AnimatedBuilder(
        animation: Listenable.merge([repo, selectedDay]),
        builder: (context, _) {
          final all = repo.transactions;
          final byDay = <DateTime, List<TxRecord>>{};
          for (final t in all) {
            byDay.putIfAbsent(_dateOnly(t.date), () => []).add(t);
          }
          final day = _dateOnly(selectedDay.value);
          final dayTxs = byDay[day] ?? const <TxRecord>[];
          final monthTxs = all
              .where((t) => t.date.year == _month.year && t.date.month == _month.month)
              .toList();
          final n = monthTxs.length;
          final dayEarned = _earned(dayTxs);
          final daySpent = _spent(dayTxs);

          return ListView(
            padding: kPage,
            children: [
              AppCard(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: Column(children: [
                  _header(context),
                  if (_showMonth) ...[_weekdayRow(), _grid(context, byDay)],
                  TextButton.icon(
                    onPressed: () => setState(() => _showMonth = !_showMonth),
                    icon: Icon(_showMonth ? Icons.expand_less : Icons.calendar_month_outlined, size: 18),
                    label: Text(_showMonth ? 'Hide calendar' : 'Show calendar'),
                  ),
                ]),
              ),
              kGap,
              SectionTitle('${_months[_month.month - 1]} overview'),
              AppCard(child: Column(children: [
                InfoRow('Spent', formatRM(_spent(monthTxs)), bold: true),
                InfoRow('Income', formatRM(_earned(monthTxs))),
                InfoRow('Transactions', '$n', muted: true),
              ])),
              kGap,
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(
                    child: Text(
                      '${_weekdays[day.weekday - 1]}, ${formatDate(day)}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (dayTxs.isNotEmpty)
                    Text(
                      [
                        if (dayEarned > 0) '+${formatRM(dayEarned)}',
                        if (daySpent > 0) '-${formatRM(daySpent)}',
                      ].join('  '),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                ]),
              ),
              if (dayTxs.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('No transactions on this day.')),
                )
              else
                for (final t in dayTxs) _tile(context, t),
            ],
          );
        },
      ),
    );
  }
}