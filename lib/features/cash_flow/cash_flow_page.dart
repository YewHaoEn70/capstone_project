import 'package:flutter/material.dart';
import '../../app/ui.dart';
import '../../app/report_period.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/transaction_repository.dart';

class CashFlowPage extends StatelessWidget {
  const CashFlowPage({super.key});

  Widget _stat(String label, int sen, Color color) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 4),
              Text(formatRM(sen), style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final repo = TransactionRepository.instance;
    return Scaffold(
      body: AnimatedBuilder(
        animation: Listenable.merge([repo, reportPeriod]),
        builder: (context, _) {
          final p = reportPeriod.value;
          final rows = repo.inRange(p.start, p.end).where((t) => t.cashChange != 0 && !t.doc.isOpening).toList();
          final inflow = rows.where((t) => t.cashChange > 0).fold(0, (s, t) => s + t.cashChange);
          final outflow = rows.where((t) => t.cashChange < 0).fold(0, (s, t) => s - t.cashChange);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const PeriodBar(),
              const SizedBox(height: 8),
              Row(children: [
                _stat('Cash in', inflow, AppColors.good),
                _stat('Cash out', outflow, AppColors.bad),
                _stat('Net', inflow - outflow, Theme.of(context).colorScheme.primary),
              ]),
              const SizedBox(height: 8),
              const Text('Unpaid bills appear here only once they are paid.',
                  style: TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: Center(child: Text('No cash movements in this period.')),
                ),
              for (final t in rows)
                ListTile(
                  title: Text(t.vendor.isEmpty ? '(no vendor)' : t.vendor),
                  subtitle: Text(formatDate(t.date)),
                  trailing: Text(
                    '${t.cashChange > 0 ? '+' : '-'}${formatRM(t.cashChange.abs())}',
                    style: TextStyle(
                        color: t.cashChange > 0 ? AppColors.good : AppColors.bad,
                        fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}