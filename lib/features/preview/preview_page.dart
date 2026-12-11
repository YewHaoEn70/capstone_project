import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../app/tab_index.dart';
import '../../app/report_period.dart';
import '../../app/selected_day.dart';
import '../../core/constants.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/accounting/journal_builder.dart';
import '../../domain/models/parsed_document.dart';

class PreviewPage extends StatefulWidget {
  final ParsedDocument doc;
  final String? originalOcr;
  final bool manualEntry;
  final int? editingId; // set when editing a saved transaction
  final PaymentMethod? initialMethod;
  final String? title; // overrides the app bar title
  const PreviewPage({
    super.key,
    required this.doc,
    this.originalOcr,
    this.manualEntry = false,
    this.editingId,
    this.initialMethod,
    this.title,
  });

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  late final ParsedDocument doc = widget.doc;
  late PaymentMethod method = widget.initialMethod ??
      (widget.doc.isBill ? PaymentMethod.credit : PaymentMethod.cash);

  String _previousBalance = '';
  bool get _manualBill => widget.manualEntry;
  bool get _billFlow => _manualBill || (doc.isBill && _due > 0);
  int get _due => _manualBill ? doc.total + parseSen(_previousBalance) : doc.amountDue ?? doc.total;
  int get _prior => _due - doc.total;
  late final int _initialPaid = doc.paidOnBill ??
      (widget.initialMethod != null && method != PaymentMethod.credit ? doc.total : 0);
  late String _choice = widget.manualEntry ? 'Paid in full' : _initialPaid == 0 ? 'Unpaid' :
      _initialPaid == _due ? 'Paid in full' : 'Partially paid';
  late String _entered = _initialPaid == 0 ? '' : (_initialPaid / 100).toStringAsFixed(2);
  late bool? _bringForward = widget.editingId == null ? null : doc.openingPayable != 0;
  late PaymentMethod _source = method == PaymentMethod.cash ? PaymentMethod.cash : PaymentMethod.bank;
  int? get _paid {
    if (_choice == 'Unpaid') return 0;
    if (_choice == 'Paid in full') return _due;
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(_entered.trim())) return null;
    final amount = parseSen(_entered);
    return amount > 0 && amount < _due ? amount : null;
  }

  bool get _editing => widget.editingId != null;

  late final TextEditingController _taxCtl =
      TextEditingController(text: (widget.doc.tax / 100).toStringAsFixed(2));

  @override
  void dispose() {
    _taxCtl.dispose();
    super.dispose();
  }

  Widget _scanText(String title, String text) => ExpansionTile(
              title: Text(title),
              children: [
                SelectableText(text),
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: text));
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('Copied')));
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy'),
                ),
              ],
            );

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: doc.date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => doc.date = d);
  }

  bool _saving = false;

  Future<void> _confirm() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_saving) return;
    if (doc.total <= 0) {
      messenger.showSnackBar(const SnackBar(content: Text('Total must be above RM 0.00')));
      return;
    }
    if (_billFlow) {
      if (_manualBill && _previousBalance.isNotEmpty &&
          !RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(_previousBalance)) {
        messenger.showSnackBar(const SnackBar(content: Text('Enter the previous unpaid balance in RM.')));
        return;
      }
      final paid = _paid;
      if (paid == null || (_prior != 0 && _bringForward == null)) {
        messenger.showSnackBar(SnackBar(content: Text(paid == null
            ? 'Enter a partial payment above zero and below the total.'
            : 'Choose whether the previous balance is already in Records.')));
        return;
      }
      final trackBalance = !widget.manualEntry || paid < _due || _prior != 0;
      if (widget.manualEntry) {
        doc.isBill = trackBalance;
        doc.amountDue = trackBalance ? _due : null;
      }
      doc.paidOnBill = trackBalance ? paid : null;
      doc.openingPayable = _bringForward == true ? _prior : 0;
      method = paid == 0 ? PaymentMethod.credit : _source;
    }
    setState(() => _saving = true);
    try {
      final repo = TransactionRepository.instance;
      if (_editing) {
        await repo.update(widget.editingId!, doc, method);
      } else {
        await repo.confirm(doc, method);
      }
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
      return;
    }
    if (!mounted) return;
    // Open Records and the reports on the day of this transaction.
    final day = DateTime(doc.date.year, doc.date.month, doc.date.day);
    selectedDay.value = day;
    reportPeriod.value = ReportPeriod(reportPeriod.value.type, day);
    if (_editing) {
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('Transaction updated')));
    } else {
      tabIndex.value = 1; // jump to Records
      Navigator.of(context).popUntil((r) => r.isFirst);
      messenger.showSnackBar(const SnackBar(content: Text('Transaction recorded')));
    }
  }

  Widget _line(String label, String value, {bool bold = false}) {
    final style = bold ? Theme.of(context).textTheme.titleLarge : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Text(value, style: style),
        ],
      ),
    );
  }

  Widget _billPayment() {
    final paid = _paid;
    return Card(child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_manualBill) ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Previous balance (optional)'),
          children: [TextFormField(
          initialValue: _previousBalance,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Previous unpaid balance (RM, optional)'),
          onChanged: (v) => setState(() => _previousBalance = v.trim()),
          )],
        ),
        _line(_manualBill ? 'Total due' : 'Total due on bill', formatRM(_due), bold: true),
        if (_prior != 0) _line('Balance brought forward', formatRM(_prior)),
        if (!_manualBill || _prior != 0) _line('Current charges', formatRM(doc.total)),
        if (_prior != 0) DropdownButtonFormField<bool>(
          initialValue: _bringForward, isExpanded: true,
          decoration: const InputDecoration(labelText: 'Previous balance in Records?'),
          items: const [
            DropdownMenuItem(value: false, child: Text('Already recorded')),
            DropdownMenuItem(value: true, child: Text('Bring it in as an opening balance')),
          ],
          onChanged: (v) => setState(() => _bringForward = v),
        ),
        const SizedBox(height: 16),
        Text('How much have you paid?', style: Theme.of(context).textTheme.titleMedium),
        Wrap(spacing: 6, children: [
          for (final option in ['Paid in full', 'Partially paid', 'Unpaid'])
            ChoiceChip(label: Text(option), selected: _choice == option,
                onSelected: (_) => setState(() => _choice = option)),
        ]),
        if (_choice == 'Partially paid') TextFormField(
          initialValue: _entered, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Amount paid (RM)'),
          onChanged: (v) => setState(() => _entered = v),
        ),
        if (_choice != 'Unpaid') ...[
          const Text('Paid from'),
          SegmentedButton<PaymentMethod>(
            segments: const [
              ButtonSegment(value: PaymentMethod.cash, label: Text('Cash')),
              ButtonSegment(value: PaymentMethod.bank, label: Text('Bank')),
            ],
            selected: {_source}, onSelectionChanged: (s) => setState(() => _source = s.first),
          ),
        ],
        if (paid != null) _line('Left to pay', formatRM(_due - paid), bold: true),
      ]),
    ));
  }

  Widget _summary() {
    final pos = doc.items.where((i) => i.amount > 0).fold<int>(0, (s, i) => s + i.amount);
    final neg = doc.items.where((i) => i.amount < 0).fold<int>(0, (s, i) => s + i.amount);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          _line('Subtotal', formatRM(pos)),
          if (neg != 0) _line('Discounts / adjustments', formatRM(neg)),
          if (doc.tax > 0) _line('Tax (SST)', formatRM(doc.tax)),
          const Divider(),
          _line(doc.amountDue == null ? 'Total' : 'Current charges to record', formatRM(doc.total), bold: true),
          if (doc.amountDue case final due?) _line('Amount due on bill', formatRM(due)),
        ]),
      ),
    );
  }

  Widget _details() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Bill details', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          for (final e in doc.details.entries) _line(e.key, e.value),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? (_editing ? 'Edit transaction' : 'Review details'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            initialValue: doc.vendor,
            decoration: const InputDecoration(labelText: 'Vendor'),
            onChanged: (v) => doc.vendor = v,
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickDate,
            child: InputDecorator(
              decoration: const InputDecoration(
                  labelText: 'Date', suffixIcon: Icon(Icons.calendar_today, size: 18)),
              child: Text(formatDate(doc.date)),
            ),
          ),
          const SizedBox(height: 12),
          if (!doc.splitByItem)
            DropdownButtonFormField<String>(
              initialValue: doc.account,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Expense category'),
              items: [
                for (final a in expenseAccounts) DropdownMenuItem(value: a, child: Text(a)),
              ],
              onChanged: (v) => setState(() => doc.account = v ?? doc.account),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Split by item'),
            subtitle: const Text('Choose a different category for each item'),
            value: doc.splitByItem,
            onChanged: (v) => setState(() => doc.splitByItem = v),
          ),
          const SizedBox(height: 8),
          Text('Items', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final item in doc.items)
            Card(
              key: ObjectKey(item),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: item.name,
                          decoration: const InputDecoration(labelText: 'Item name'),
                          onChanged: (v) => item.name = v,
                        ),
                      ),
                      if (doc.items.length > 1)
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => setState(() => doc.items.remove(item)),
                        ),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      SizedBox(
                        width: 110,
                        child: TextFormField(
                          initialValue: (item.amount / 100).toStringAsFixed(2),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'RM'),
                          onChanged: (v) => setState(() => item.amount = parseSen(v)),
                        ),
                      ),
                      if (doc.splitByItem) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: item.account,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Account'),
                            items: [
                              for (final a in expenseAccounts)
                                DropdownMenuItem(value: a, child: Text(a)),
                            ],
                            onChanged: (v) => setState(() => item.account = v ?? item.account),
                          ),
                        ),
                      ],
                    ]),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => doc.items.add(ParsedItem(name: '', amount: 0))),
              icon: const Icon(Icons.add),
              label: const Text('Add item'),
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _taxCtl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'SST / tax (RM)'),
            onChanged: (v) => setState(() => doc.tax = parseSen(v)),
          ),
          const SizedBox(height: 20),
          if (_billFlow) _billPayment() else ...[
          Text('Paid by', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<PaymentMethod>(
            segments: [
              for (final m in PaymentMethod.values)
                ButtonSegment(value: m, label: Text(m.label)),
            ],
            selected: {method},
            onSelectionChanged: (s) => setState(() => method = s.first),
          ),
          const SizedBox(height: 20),
          ],
          if (widget.originalOcr case final original?)
            _scanText('Original ML Kit text', original),
          if (doc.rawText.isNotEmpty)
            _scanText('Text used by the parser', doc.rawText),
          if (doc.details.isNotEmpty) _details(),
          if (!_billFlow) _summary(),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _confirm,
            child: Text(_editing ? 'Save changes' : 'Confirm'),
          ),
        ],
      ),
    );
  }
}