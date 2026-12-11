import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/ui.dart';
import '../../core/constants.dart';
import '../../core/utils/currency_utils.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/profile_repository.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/budget/monthly_budget.dart';
import '../shared/amount_dialog.dart';

enum _Period { daily, monthly, yearly }

class SmartBudgetPage extends StatefulWidget {
  const SmartBudgetPage({super.key});
  @override
  State<SmartBudgetPage> createState() => _SmartBudgetPageState();
}

class _SmartBudgetPageState extends State<SmartBudgetPage> {
  final db = Supabase.instance.client;
  final tx = TransactionRepository.instance;
  final recurring = RecurringRepository.instance;
  final profile = ProfileRepository.instance;
  final opened = DateTime.now();
  late final month = DateTime(opened.year, opened.month);
  late final user = db.auth.currentUser!.id;
  int? incomeOverride;
  int savings = 0;
  _Period period = _Period.monthly;
  final savedMonths = <String, Map<String, int>>{};
  Map<String, int>? limits;
  bool busy = false, dirty = false;
  String? loadError, message, explanation;
  MonthlyBudgetFacts get facts => MonthlyBudgetFacts(
    DateTime.now(),
    tx.transactions,
    recurring.plans,
    profile.monthlyIncome,
  );

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final rows = await db
          .from('monthly_budgets')
          .select()
          .eq('user_id', user)
          .gte('month', isoDate(DateTime(month.year)))
          .lt('month', isoDate(DateTime(month.year + 1)));
      if (!mounted) return;
      savedMonths.clear();
      for (final saved in rows) {
        savedMonths[saved['month'] as String] = Map<String, int>.from(saved['limits'] as Map);
        if (dirty || saved['month'] != isoDate(month)) continue;
        incomeOverride = saved['income'] as int;
        savings = saved['savings'] as int;
        limits = Map<String, int>.from(saved['limits'] as Map);
      }
      loadError = null;
    } on PostgrestException catch (e) {
      loadError = switch (e.code) {
        'PGRST205' || '42P01' => 'Budget storage has not been set up yet.',
        '42501' => 'Your account could not access saved budgets.',
        _ => 'Saved budgets are unavailable. Please retry.',
      };
    } catch (_) {
      loadError = 'Could not reach saved budgets. Please retry.';

    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  int get allocated => limits?.values.fold<int>(0, (s, v) => s + v) ?? 0;

  Future<void> generate(MonthlyBudgetFacts snapshot, int income) async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final res = await db.functions
          .invoke('coach', body: snapshot.request(income, savings))
          .timeout(const Duration(seconds: 60));
      final data = res.data;
      if (data is! Map || data['ok'] != true || data['limits'] is! Map) {
        throw const FormatException(
          'Could not generate a budget that fits. Try again.',
        );
      }
      final proposed = Map<String, int>.from(data['limits'] as Map);
      if (proposed.entries.any(
            (e) => !expenseAccounts.contains(e.key) || e.value < 0,
          ) ||
          expenseAccounts.any((a) => (proposed[a] ?? 0) < snapshot.floor(a)) ||
          proposed.values.fold<int>(savings, (s, v) => s + v) > income) {
        throw const FormatException(
          'The suggested limits exceed your budget. Try again.',
        );
      }
      if (!mounted) return;
      limits = proposed;
      incomeOverride = income;
      explanation = data['comment'] as String?;
      dirty = true;
    } on FunctionException catch (e) {
      final details = e.details;
      message = details is Map && details['error'] is String
          ? details['error']
          : 'Your AI coach is unavailable. Try again.';
    } on FormatException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'Your AI coach could not finish the budget. Try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(int income) async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await db.from('monthly_budgets').upsert({
        'user_id': user,
        'month': isoDate(month),
        'income': income,
        'savings': savings,
        'limits': limits,
      }, onConflict: 'user_id,month');
      savedMonths[isoDate(month)] = Map.of(limits!);
      dirty = false;
      message = 'Monthly budget saved.';
    } catch (_) {
      message = 'Could not save. Your edits are still here.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(String label, int initial, void Function(int) apply) async {
    final value = await showAmountDialog(
      context,
      title: label,
      initialSen: initial,
    );
    if (!mounted || value == null) return;
    if (value < 0 || value > 1000000000) {
      setState(
        () => message = 'Enter an amount between RM 0 and RM 10,000,000.',
      );
      return;
    }
    setState(() {
      apply(value);
      dirty = true;
      message = null;
      explanation = null;
    });
  }

  Widget editable(String label, int amount, void Function(int) apply) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text(formatRM(amount)),
        trailing: const Icon(Icons.edit_outlined),
        onTap: busy ? null : () => edit(label, amount, apply),
      );

  Widget summaryCard(String periodLabel, String label, int amount, {bool shortfall = false}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = shortfall ? colors.onErrorContainer : colors.onPrimary;
    return AppCard(
      color: shortfall ? colors.errorContainer : colors.primary,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.calendar_today_outlined, size: 16, color: ink),
            const SizedBox(width: 8),
            Expanded(child: Text(periodLabel, style: theme.textTheme.labelLarge?.copyWith(color: ink))),
          ]),
          kGap,
          Text(label, style: theme.textTheme.bodyLarge?.copyWith(color: ink)),
          Text(formatRM(amount), style: theme.textTheme.headlineMedium?.copyWith(color: ink, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget periodOverview() {
    final daily = period == _Period.daily;
    final today = DateTime(opened.year, opened.month, opened.day);
    final start = daily ? today : DateTime(today.year);
    final spent = categorySpending(tx.inRange(start, today));
    final targets = <String, int>{};
    if (daily && limits != null) {
      for (final entry in limits!.entries) {
        targets[entry.key] = dailyBudgetShare(entry.value, today);
      }
    } else if (!daily) {
      for (final saved in savedMonths.values) {
        for (final entry in saved.entries) {
          targets[entry.key] = (targets[entry.key] ?? 0) + entry.value;
        }
      }
    }
    final hasBudget = daily ? limits != null : savedMonths.isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      summaryCard(daily ? formatDate(today) : '${today.year} through ${formatDate(today)}',
          daily ? 'Spent today' : 'Spent this year', spent.values.fold<int>(0, (sum, amount) => sum + amount)),
      kGap,
      Text(daily
          ? (hasBudget ? 'Daily guide divides each monthly limit across the calendar days.' : 'Generate a monthly budget to see daily guides.')
          : 'Year-to-date spending. Budget totals cover ${savedMonths.length} saved monthly plans.'),
      kGapSm,
      for (final a in expenseAccounts)
        if (spent.containsKey(a) || (targets[a] ?? 0) > 0) ...[
          AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.replaceFirst(RegExp(r' Expense$'), ''), style: Theme.of(context).textTheme.titleMedium),
            InfoRow(daily ? 'Spent today' : 'Spent this year', formatRM(spent[a] ?? 0)),
            if (hasBudget) InfoRow(daily ? 'Daily guide' : 'Saved budget', formatRM(targets[a] ?? 0)),
          ])),
          kGapSm,
        ],
      if (spent.isEmpty && targets.values.every((v) => v == 0))
        const Text('No category activity in this period.'),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Smart budget')),
    body: AnimatedBuilder(
      animation: Listenable.merge([tx, recurring, profile]),
      builder: (context, _) {
        final f = facts;
        final income = incomeOverride ?? f.incomeEstimate;
        final belowCommitments =
            limits != null &&
            expenseAccounts.any((a) => (limits![a] ?? 0) < f.floor(a));
        final room = income - savings - f.committed;
        final monthName = MaterialLocalizations.of(
          context,
        ).formatMonthYear(month);
        return ListView(
          padding: kPage,
          children: [
            SegmentedButton<_Period>(
              segments: const [
                ButtonSegment(value: _Period.daily, label: Text('Daily')),
                ButtonSegment(value: _Period.monthly, label: Text('Monthly')),
                ButtonSegment(value: _Period.yearly, label: Text('Yearly')),
              ],
              selected: {period},
              onSelectionChanged: (selection) => setState(() => period = selection.first),
            ),
            kGap,
            if (period != _Period.monthly) ...[
              if (busy) const LinearProgressIndicator() else periodOverview(),
            ] else ...[
              summaryCard(monthName, room < 0 ? 'Monthly shortfall' : 'Left after commitments',
                  room.abs(), shortfall: room < 0),
              kGap,
              const SectionTitle('Monthly breakdown'),
              AppCard(child: Column(children: [
                editable('Expected income this month', income, (v) => incomeOverride = v),
                editable('Savings goal this month', savings, (v) => savings = v),
                const Divider(),
                InfoRow('Already spent', formatRM(f.spent.values.fold<int>(0, (s, v) => s + v))),
                InfoRow('Payments still due', formatRM(f.upcoming.values.fold<int>(0, (s, v) => s + v))),
              ])),
              kGapSm,
              Text(
                f.historyMonths == 0
                    ? 'No previous spending history yet. Your first suggestion will be a starter budget.'
                    : 'Suggestions use your category averages across the last ${f.historyMonths} completed ${f.historyMonths == 1 ? 'month' : 'months'} of records.',
              ),
              if (income == 0)
                const Text('Enter expected income to generate your budget.'),
              if (room < 0)
                Text(
                  'Spending, scheduled payments and savings exceed income by ${formatRM(-room)}.',
                ),
              kGapSm,
              FilledButton.icon(
                onPressed: busy || income <= 0 || room < 0
                    ? null
                    : () => generate(f, income),
                icon: const Icon(Icons.auto_awesome),
                label: Text(
                  limits == null ? 'Generate my budget' : 'Regenerate budget',
                ),
              ),
              if (busy) const LinearProgressIndicator(),
              if (message != null) Padding(padding: const EdgeInsets.only(top: 8), child: Callout(
                icon: Icons.info_outline, text: message!, color: Theme.of(context).colorScheme.primary,
              )),
              if (limits == null && f.spent.isNotEmpty) ...[
                kGap, const SectionTitle('Spent by category'),
                AppCard(child: Column(children: [
                  for (final entry in f.spent.entries)
                    InfoRow(entry.key.replaceFirst(RegExp(r' Expense$'), ''), formatRM(entry.value)),
                ])),
              ],
              if (limits != null) ...[
                kGap,
                const SectionTitle('Category limits'),
                if (explanation != null) Text(explanation!),
                for (final a in expenseAccounts)
                  if ((limits![a] ?? 0) > 0 ||
                      f.floor(a) > 0 ||
                      (f.usual[a] ?? 0) > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(children: [
                              Expanded(child: Text(
                                a.replaceFirst(RegExp(r' Expense$'), ''),
                                style: Theme.of(context).textTheme.titleMedium,
                              )),
                              IconButton(
                                tooltip: 'Edit category limit',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: busy ? null : () => edit(
                                  a, limits![a] ?? 0, (v) => limits![a] = v,
                                ),
                              ),
                            ]),
                            InfoRow('Budget', formatRM(limits![a] ?? 0), bold: true),
                            InfoRow('Spent', formatRM(f.spent[a] ?? 0)),
                            InfoRow('Usual', formatRM(f.usual[a] ?? 0), muted: true),
                          ],
                        ),
                      ),
                    ),
                if (expenseAccounts.any((a) => (limits![a] ?? 0) == 0))
                  DropdownButton<String>(
                    hint: const Text('Add a category limit'),
                    isExpanded: true,
                    items: [
                      for (final a in expenseAccounts)
                        if ((limits![a] ?? 0) == 0)
                          DropdownMenuItem(
                            value: a,
                            child: Text(
                              a.replaceFirst(RegExp(r' Expense$'), ''),
                            ),
                          ),
                    ],
                    onChanged: busy
                        ? null
                        : (a) {
                            if (a != null) edit(a, 0, (v) => limits![a] = v);
                          },
                  ),
                InfoRow(
                  'Unallocated after savings',
                  formatRM(income - savings - allocated),
                  bold: true,
                ),
                if (income - savings < allocated)
                  const Text(
                    'Reduce category limits or adjust your income or savings goal before saving.',
                  ),
                if (belowCommitments)
                  const Text(
                    'One or more categories exceed their limit after recorded spending and scheduled payments. Adjust the limits before saving.',
                  ),
                FilledButton(
                  onPressed:
                      busy ||
                          loadError != null ||
                          belowCommitments ||
                          !dirty ||
                          income <= 0 ||
                          income - savings < allocated
                      ? null
                      : () => save(income),
                  child: const Text('Save monthly budget'),
                ),
              ],
            ],
            if (loadError != null) ...[
              kGap,
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(loadError!),
                TextButton.icon(onPressed: busy ? null : load,
                    icon: const Icon(Icons.refresh), label: const Text('Retry')),
              ])),
            ],
          ],
        );
      },
    ),
  );
}
