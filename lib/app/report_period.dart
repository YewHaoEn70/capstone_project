import 'package:flutter/material.dart';
import '../core/utils/date_utils.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

enum PeriodType { day, week, month, year, all }

/// A reporting period: one day, a Monday-to-Sunday week, a month, a year, or all time.
class ReportPeriod {
  final PeriodType type;
  final DateTime anchor; // any date inside the period (date only)
  const ReportPeriod(this.type, this.anchor);

  DateTime? get start => switch (type) {
        PeriodType.day => anchor,
        PeriodType.week => DateTime(anchor.year, anchor.month, anchor.day - (anchor.weekday - 1)),
        PeriodType.month => DateTime(anchor.year, anchor.month, 1),
        PeriodType.year => DateTime(anchor.year, 1, 1),
        PeriodType.all => null,
      };

  DateTime? get end => switch (type) {
        PeriodType.day => anchor,
        PeriodType.week => DateTime(start!.year, start!.month, start!.day + 6),
        PeriodType.month => DateTime(anchor.year, anchor.month + 1, 0),
        PeriodType.year => DateTime(anchor.year, 12, 31),
        PeriodType.all => null,
      };

  ReportPeriod withType(PeriodType t) => ReportPeriod(t, anchor);

  ReportPeriod shift(int n) => switch (type) {
        PeriodType.day => ReportPeriod(type, DateTime(anchor.year, anchor.month, anchor.day + n)),
        PeriodType.week => ReportPeriod(type, DateTime(anchor.year, anchor.month, anchor.day + 7 * n)),
        PeriodType.month => ReportPeriod(type, DateTime(anchor.year, anchor.month + n, 1)),
        PeriodType.year => ReportPeriod(type, DateTime(anchor.year + n, 1, 1)),
        PeriodType.all => this,
      };

  String get label => switch (type) {
        PeriodType.day => '${_weekdays[anchor.weekday - 1]}, ${formatDate(anchor)}',
        PeriodType.week => '${formatDate(start!)} – ${formatDate(end!)}',
        PeriodType.month => '${_months[anchor.month - 1]} ${anchor.year}',
        PeriodType.year => '${anchor.year}',
        PeriodType.all => 'All time',
      };
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// Shared by the Trial Balance and Cash Flow pages so both show the same period.
final ValueNotifier<ReportPeriod> reportPeriod =
    ValueNotifier<ReportPeriod>(ReportPeriod(PeriodType.month, _today()));

/// Day / Week / Month / Year / All chips, with arrows to move between periods.
class PeriodBar extends StatelessWidget {
  const PeriodBar({super.key});

  static const _names = {
    PeriodType.day: 'Day',
    PeriodType.week: 'Week',
    PeriodType.month: 'Month',
    PeriodType.year: 'Year',
    PeriodType.all: 'All',
  };

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ReportPeriod>(
      valueListenable: reportPeriod,
      builder: (context, p, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final t in PeriodType.values)
                ChoiceChip(
                  label: Text(_names[t]!),
                  selected: p.type == t,
                  onSelected: (_) => reportPeriod.value = p.withType(t),
                ),
            ],
          ),
          if (p.type == PeriodType.all)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('All transactions'),
            )
          else
            Row(children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => reportPeriod.value = p.shift(-1),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: p.anchor,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) {
                      reportPeriod.value = ReportPeriod(p.type, DateTime(d.year, d.month, d.day));
                    }
                  },
                  child: Text(p.label, style: Theme.of(context).textTheme.titleMedium),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: () => reportPeriod.value = p.shift(1),
              ),
            ]),
        ],
      ),
    );
  }
}