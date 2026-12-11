import 'package:flutter/material.dart';
import '../cash_flow/cash_flow_page.dart';
import '../trial_balance/trial_balance_page.dart';

/// Trial balance and cash flow in one tab. Both use the same period selector.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                      value: 0, label: Text('Trial balance'), icon: Icon(Icons.balance_outlined)),
                  ButtonSegment(
                      value: 1, label: Text('Cash flow'), icon: Icon(Icons.swap_vert)),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: const [TrialBalancePage(), CashFlowPage()],
            ),
          ),
        ],
      ),
    );
  }
}