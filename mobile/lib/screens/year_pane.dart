// The Yearly Report tab: the project's year at a glance, worked out from the daily logs (see year_report.dart).
// Fields always show; Overtime, Attendance and Training can each be left out of the report. Overtime days can
// be added by hand. Export makes a PDF or an Excel file.
import 'package:flutter/material.dart';

import '../data/fmt.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../data/year_report.dart';
import '../export/export.dart';
import '../ui/common.dart';
import '../ui/theme.dart';

class YearPane extends StatefulWidget {
  final Project project;

  const YearPane({super.key, required this.project});

  @override
  State<YearPane> createState() => _YearPaneState();
}

class _YearPaneState extends State<YearPane> {
  Store get store => Store.instance;
  Project get p => widget.project;
  int? _year;
  PeriodKind _kind = PeriodKind.year;
  int _month = DateTime.now().month;
  DateTime? _week;

  YearSettings get settings => p.year;

  void _export(ReportPeriod period) {
    final word = switch (period.kind) {
      PeriodKind.year => 'yearly',
      PeriodKind.month => 'monthly',
      PeriodKind.week => 'weekly',
    };
    menu(context, period.title, [
      SheetItem(Icons.picture_as_pdf_outlined, 'Export $word report to PDF', () => Export.year(context, p, period)),
      SheetItem(Icons.grid_on, 'Export $word report to Excel', () => Export.year(context, p, period, excel: true)),
    ]);
  }

  Widget _dropdown<T>(T value, List<(T, String)> items, ValueChanged<T> onChanged) => DropdownButton<T>(
    value: value,
    items: [
      for (final (v, label) in items)
        DropdownMenuItem(
          value: v,
          child: Text(label, style: const TextStyle(fontSize: 18)),
        ),
    ],
    onChanged: (v) {
      if (v != null) setState(() => onChanged(v));
    },
  );

  Future<void> _addOvertime(ReportPeriod period) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var date = today.isBefore(period.from) ? period.from : (today.isAfter(period.to) ? period.to : today);
    final people = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Add an overtime day'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(Fmt.longDay(Fmt.isoOf(date)), style: const TextStyle(fontSize: 16)),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: c,
                    initialDate: date,
                    firstDate: period.from,
                    lastDate: period.to,
                  );
                  if (d != null) set(() => date = d);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: people,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'How many people'),
              ),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
          ],
        ),
      ),
    );
    final n = int.tryParse(people.text.trim()) ?? 0;
    final text = note.text.trim();
    // Not disposed here: the dialog is still closing and using them.
    if (ok != true || !mounted) return;
    if (n <= 0) {
      toast(context, 'Type how many people worked that day');
      return;
    }
    settings.extraOvertime.add(
      OvertimeDay()
        ..date = Fmt.isoOf(date)
        ..people = n
        ..note = text,
    );
    store.save();
    setState(() {});
  }

  void _removeOvertime(YearOvertime o) {
    confirm(
      context,
      'Remove this overtime day?',
      '${Fmt.longDay(o.date)}: ${Fmt.plural(o.people, 'person', 'people')}',
      'Remove',
      () {
        settings.extraOvertime.removeWhere((x) => x.date == o.date && x.people == o.people && x.note == o.note);
        store.save();
        if (mounted) setState(() {});
      },
    );
  }

  // ----- pieces -----

  Widget _card(String title, List<Widget> children, {bool? include, ValueChanged<bool>? onInclude}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: C.cardStroke),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(color: C.navy, fontSize: 20, fontWeight: FontWeight.bold),
            ),
            if (include != null)
              InkWell(
                onTap: () => onInclude!(!include),
                child: Row(
                  children: [
                    Checkbox(value: include, onChanged: (v) => onInclude!(v ?? false)),
                    const Expanded(child: Text('Include in the yearly report', style: TextStyle(fontSize: 16))),
                  ],
                ),
              ),
            if (include != false) ...[const SizedBox(height: 6), ...children],
          ],
        ),
      ),
    ),
  );

  Widget _stat(String label, String value, {Color color = C.text}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(fontSize: 16, color: C.text)),
        ),
        Text(
          value,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    ),
  );

  static const _cellStyle = TextStyle(fontSize: 14, color: C.text);
  static const _headStyle = TextStyle(fontSize: 14, color: C.navy, fontWeight: FontWeight.bold);

  Widget _table(List<String> head, List<List<String>> rows) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Table(
      defaultColumnWidth: const IntrinsicColumnWidth(),
      border: const TableBorder(horizontalInside: BorderSide(color: C.divider)),
      children: [
        TableRow(
          decoration: const BoxDecoration(color: C.sky),
          children: [
            for (final h in head)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
                child: Text(h, style: _headStyle),
              ),
          ],
        ),
        for (final r in rows)
          TableRow(
            children: [
              for (final c in r)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 7, 12, 7),
                  child: Text(
                    c,
                    style: c.startsWith('Completed')
                        ? _cellStyle.copyWith(color: C.green, fontWeight: FontWeight.bold)
                        : c.startsWith('In progress')
                        ? _cellStyle.copyWith(color: const Color(0xFFA15C00), fontWeight: FontWeight.bold)
                        : c.startsWith('Failed')
                        ? _cellStyle.copyWith(color: C.red, fontWeight: FontWeight.bold)
                        : _cellStyle,
                  ),
                ),
            ],
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final years = YearReport.years(p);
    final year = _year != null && years.contains(_year) ? _year! : years.first;
    final weeks = YearReport.weeks(p, year);
    final week = _week != null && weeks.contains(_week)
        ? _week!
        : (weeks.isNotEmpty
              ? weeks.first
              : ReportPeriod.mondayOf(DateTime(year, DateTime.now().month, DateTime.now().day)));
    final period = switch (_kind) {
      PeriodKind.year => ReportPeriod.year(year),
      PeriodKind.month => ReportPeriod.month(year, _month),
      PeriodKind.week => ReportPeriod.week(week),
    };
    final r = YearReport.forPeriod(p, period);
    final parts = r.breakdown();
    final trends = r.trends();
    final missDays = r.missedWeekdaysShown;
    final missed = [
      for (final x in r.people)
        if (x.missed > 0) x,
    ];
    final avg = r.averageCompletion;
    final bands = r.bandCounts;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Row(
          children: [
            Expanded(
              child: SegmentedButton<PeriodKind>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: PeriodKind.year, label: Text('Year')),
                  ButtonSegment(value: PeriodKind.month, label: Text('Month')),
                  ButtonSegment(value: PeriodKind.week, label: Text('Week')),
                ],
                selected: {_kind},
                onSelectionChanged: (k) => setState(() => _kind = k.first),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: () => _export(period),
              icon: const Icon(Icons.ios_share),
              label: const Text('Export'),
            ),
          ],
        ),
        Wrap(
          spacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _dropdown<int>(year, [for (final y in years) (y, '$y')], (y) => _year = y),
            if (_kind == PeriodKind.month)
              _dropdown<int>(_month, [for (var m = 1; m <= 12; m++) (m, monthNames[m - 1])], (m) => _month = m),
            if (_kind == PeriodKind.week)
              _dropdown<DateTime>(week, [
                for (final w in weeks.isEmpty ? [week] : weeks)
                  (w, ReportPeriod.weekRange(w, DateTime(w.year, w.month, w.day + 6))),
              ], (w) => _week = w),
          ],
        ),
        const SizedBox(height: 6),
        if (trends.isNotEmpty)
          _card('Trends', [
            for (final t in trends)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  ', style: TextStyle(fontSize: 16, color: C.navy)),
                    Expanded(
                      child: Text(t, style: const TextStyle(fontSize: 16, color: C.text)),
                    ),
                  ],
                ),
              ),
          ]),
        if (!r.isEmpty)
          _card(period.breakdownTitle, [
            _table(
              [
                period.partWord,
                'Days',
                'Done %',
                'Carried',
                'Delays',
                if (settings.overtime) 'OT days',
                if (settings.attendance) ...['Attend. %', 'Call-ins', 'AWOL'],
              ],
              [
                for (final x in parts)
                  [
                    x.label,
                    '${x.days.length}',
                    x.averageCompletion == null ? '–' : '${x.averageCompletion}%',
                    '${x.carried}',
                    '${x.delays}',
                    if (settings.overtime) '${x.overtimeDays}',
                    if (settings.attendance) ...[
                      x.averageAttendance == null ? '–' : '${x.averageAttendance}%',
                      '${x.calledIn}',
                      '${x.awol}',
                    ],
                  ],
              ],
            ),
          ]),
        _card('Fields', [
          _stat('Days logged', '${r.days.length}'),
          _stat(
            'Average completion per day',
            avg == null ? '–' : '$avg%',
            color: avg == null
                ? C.text
                : (avg >= 80
                      ? C.green
                      : avg >= 50
                      ? C.text
                      : C.red),
          ),
          _stat('Fields completed', '${r.fieldsDone} of ${r.fieldsTotal}'),
          _stat('Carried over to the next day', '${r.carried}'),
          _stat('Left unfinished', '${r.unfinished}'),
          _stat('Delays recorded', '${r.delays}'),
          if (r.days.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Each day', style: TextStyle(fontSize: 16, color: C.blue)),
                children: [
                  _table(
                    const ['Day', 'Completed', '%', 'Carried over', 'Delays'],
                    [
                      for (final d in r.days)
                        [
                          Fmt.longDay(d.date),
                          '${d.done}/${d.total}',
                          d.percent == null ? '–' : '${d.percent}%',
                          '${d.carried}',
                          '${d.delays}',
                        ],
                    ],
                  ),
                ],
              ),
            ),
        ]),
        _card(
          'Overtime',
          [
            _stat('Overtime days', '${r.overtimeDays}'),
            _stat('People on overtime (all days added up)', '${r.overtimePeopleDays}'),
            const SizedBox(height: 6),
            if (r.overtime.isNotEmpty)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Each overtime day', style: TextStyle(fontSize: 16, color: C.blue)),
                  children: [
                    for (final o in r.overtime)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${Fmt.longDay(o.date)} · ${Fmt.plural(o.people, 'person', 'people')}'
                                '${o.byHand ? ' · added by hand' : ''}${o.note.isEmpty ? '' : ' · ${o.note}'}',
                                style: _cellStyle,
                              ),
                            ),
                            if (o.byHand)
                              IconButton(
                                tooltip: 'Remove',
                                icon: const Icon(Icons.close, size: 20, color: C.grey),
                                onPressed: () => _removeOvertime(o),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            if (r.overtime.isEmpty)
              const Text(
                'No overtime yet. Days come from each weekend\'s Overtime sheet (confirmed people who said Yes).',
                style: TextStyle(color: C.grey, fontSize: 14),
              ),
            TextButton.icon(
              onPressed: () => _addOvertime(period),
              icon: const Icon(Icons.add),
              label: const Text('Add an overtime day', style: TextStyle(fontSize: 16)),
            ),
          ],
          include: settings.overtime,
          onInclude: (v) {
            settings.overtime = v;
            store.save();
            setState(() {});
          },
        ),
        _card(
          'Attendance',
          [
            _stat('Days with attendance taken', '${r.attendance.length}'),
            for (var i = 0; i < attendanceBands.length; i++)
              _stat(
                attendanceBands[i].$1,
                Fmt.plural(bands[i], 'day', 'days'),
                color: i == 0 && bands[i] > 0 ? C.green : C.text,
              ),
            const Divider(),
            _stat('Call-ins', '${r.calledIn}'),
            _stat('AWOL', '${r.awol}', color: r.awol > 0 ? C.red : C.text),
            _stat('Days booked off (Vacation or Off)', '${r.bookedOff}'),
            if (r.people.isNotEmpty) ...[
              const SizedBox(height: 8),
              _table(
                const ['Name', 'Booked off', 'Call-ins', 'AWOL'],
                [
                  for (final x in r.people) [x.name, '${x.bookedOff}', '${x.calledIn}', '${x.awol}'],
                ],
              ),
            ],
            if (missed.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'Days missed by weekday',
                style: TextStyle(fontSize: 17, color: C.navy, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              _table(
                ['Name', for (final d in missDays) weekdayShort[d], 'Total'],
                [
                  for (final x in missed) [x.name, for (final d in missDays) '${x.missedByWeekday[d]}', '${x.missed}'],
                  [
                    'Everyone',
                    for (final d in missDays) '${r.missedByWeekday[d]}',
                    '${missed.fold(0, (s, x) => s + x.missed)}',
                  ],
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Missed: No, Called in or AWOL. Vacation and Off are booked off, not missed.',
                style: TextStyle(color: C.grey, fontSize: 14),
              ),
            ],
            const SizedBox(height: 6),
            const Text(
              'Counted as there: Yes, Late, Left early and Step up.',
              style: TextStyle(color: C.grey, fontSize: 14),
            ),
          ],
          include: settings.attendance,
          onInclude: (v) {
            settings.attendance = v;
            store.save();
            setState(() {});
          },
        ),
        _card(
          'Training',
          [
            if (r.trainingPeople.isEmpty)
              Text(
                'No training marked Completed, In progress or Failed in this ${_kind.name}.',
                style: const TextStyle(color: C.grey, fontSize: 14),
              )
            else
              _table(
                ['Name', ...r.trainingCourses],
                [
                  for (final who in r.trainingPeople)
                    [who, for (final c in r.trainingCourses) YearReport.trainingCell(r.training[who]![c])],
                ],
              ),
          ],
          include: settings.training,
          onInclude: (v) {
            settings.training = v;
            store.save();
            setState(() {});
          },
        ),
      ],
    );
  }
}
