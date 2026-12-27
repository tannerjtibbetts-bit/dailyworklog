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

  YearSettings get settings => p.year;

  void _export(int year) {
    menu(context, 'Yearly report $year', [
      SheetItem(Icons.picture_as_pdf_outlined, 'Export yearly report to PDF', () => Export.year(context, p, year)),
      SheetItem(Icons.grid_on, 'Export yearly report to Excel', () => Export.year(context, p, year, excel: true)),
    ]);
  }

  Future<void> _addOvertime(int year) async {
    final now = DateTime.now();
    var date = DateTime(year, now.year == year ? now.month : 1, now.year == year ? now.day : 1);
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
                    firstDate: DateTime(year),
                    lastDate: DateTime(year, 12, 31),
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
    final r = YearReport.of(p, year);
    final avg = r.averageCompletion;
    final bands = r.bandCounts;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Row(
          children: [
            const Text('Year', style: TextStyle(fontSize: 18, color: C.text)),
            const SizedBox(width: 12),
            DropdownButton<int>(
              value: year,
              items: [
                for (final y in years)
                  DropdownMenuItem(
                    value: y,
                    child: Text('$y', style: const TextStyle(fontSize: 18)),
                  ),
              ],
              onChanged: (y) => setState(() => _year = y),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => _export(year),
              icon: const Icon(Icons.ios_share),
              label: const Text('Export'),
            ),
          ],
        ),
        const SizedBox(height: 10),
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
              onPressed: () => _addOvertime(year),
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
              const Text(
                'No training marked Completed, In progress or Failed this year.',
                style: TextStyle(color: C.grey, fontSize: 14),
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
