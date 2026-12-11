import 'package:flutter/foundation.dart';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// The day shown on the Transactions page. Other screens set it so the page
/// opens on the day of the transaction that was just saved.
final ValueNotifier<DateTime> selectedDay = ValueNotifier<DateTime>(_today());