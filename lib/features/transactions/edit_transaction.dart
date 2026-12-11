import 'package:flutter/material.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/parsed_document.dart';
import '../income/income_page.dart';
import '../preview/preview_page.dart';
import '../shared/amount_dialog.dart';

/// Opens the right editor: a small amount dialog for an opening balance, the
/// income form for money in, otherwise the review screen.
void editTransaction(BuildContext context, TxRecord t) {
  if (t.doc.settlesBillId != null || TransactionRepository.instance.billPayments(t.id).isNotEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Remove linked payments before changing this entry.')));
    return;
  }
  if (t.doc.isOpening) {
    _editOpening(context, t);
    return;
  }
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => t.doc.isIncome
        ? IncomeForm(editing: t)
        : PreviewPage(doc: t.doc.copy(), editingId: t.id, initialMethod: t.method),
  ));
}

Future<void> _editOpening(BuildContext context, TxRecord t) async {
  final messenger = ScaffoldMessenger.of(context);
  final amount = await showAmountDialog(
    context,
    title: 'Opening ${t.method.name} balance',
    initialSen: t.doc.total,
  );
  if (amount == null) return;
  if (amount <= 0) {
    messenger.showSnackBar(const SnackBar(content: Text('Enter an amount above RM 0.00')));
    return;
  }
  try {
    final doc = t.doc.copy();
    final first = doc.items.first;
    doc.items = [ParsedItem(name: first.name, amount: amount, account: first.account)];
    await TransactionRepository.instance.update(t.id, doc, t.method);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
  }
}