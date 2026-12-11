import 'package:flutter/material.dart';
import '../../core/utils/currency_utils.dart';

/// Asks for an amount in RM. Returns the amount in sen, or null if cancelled.
///
/// The dialog owns its text box and disposes it only after the dialog has
/// fully closed. Disposing it right after `showDialog` returns, while the
/// dialog is still fading out, crashes with a red error screen.
Future<int?> showAmountDialog(
  BuildContext context, {
  required String title,
  required int initialSen,
  String? helper,
}) {
  return showDialog<int>(
    context: context,
    builder: (_) => _AmountDialog(title: title, initialSen: initialSen, helper: helper),
  );
}

class _AmountDialog extends StatefulWidget {
  final String title;
  final int initialSen;
  final String? helper;
  const _AmountDialog({required this.title, required this.initialSen, this.helper});

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: (widget.initialSen / 100).toStringAsFixed(2));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: 'Amount (RM)', helperText: widget.helper),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(context, parseSen(_controller.text)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}