import 'package:flutter/material.dart';
import '../features/add/add_page.dart';
import '../features/plan/plan_page.dart';
import '../features/plan/smart_budget_page.dart';
import '../features/reports/reports_page.dart';
import '../features/transactions/transactions_page.dart';
import 'tab_index.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: tabIndex,
      builder: (context, index, _) => Scaffold(
        body: IndexedStack(
          index: index,
          children: const [
            AddPage(),
            TransactionsPage(),
            PlanPage(),
            SmartBudgetPage(),
            ReportsPage(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) => tabIndex.value = i,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'Add'),
            NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Records'),
            NavigationDestination(icon: Icon(Icons.insights_outlined), label: 'Plan'),
            NavigationDestination(
              icon: Icon(Icons.pie_chart_outline),
              selectedIcon: Icon(Icons.pie_chart),
              label: 'Budget',
            ),
            NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Reports'),
          ],
        ),
      ),
    );
  }
}
