// Training sheet (in each daily log): who has done which course, Completed / In progress / not yet.
// Works like Overtime and Attendance: Name and Course drop-downs, export, include in the day's report.
import 'package:flutter/material.dart';

import '../data/fmt.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../data/training_import.dart';
import '../services/form_files.dart';
import '../services/photos.dart';
import '../ui/common.dart';
import '../ui/theme.dart';
import 'overtime_pane.dart' show confirmRemoveRow, removeRowButton, sheetDropdown;

// Empty boxes show their own name in grey ("Name", "Course", "Status") until something is picked.
const _name = 'Name', _pick = 'Course', _blank = 'Status', _clear = '–', _newCourse = '+ New course…',
    _removeCourse = '− Remove a course…';

/// For an empty sheet, one row per crew member with their name (at least one row).
void prepareTraining(Project p, Training t) {
  if (t.rows.isNotEmpty) return;
  for (final n in p.crew) {
    t.rows.add(TrainRow()..name = n);
  }
  if (t.rows.isEmpty) t.rows.add(TrainRow());
}

/// Names offered in the Name drop-down: crew, plus any name already on a row.
List<String> trainingNames(Project p, Training t) {
  final names = <String>[_name, ...p.crew];
  for (final r in t.rows) {
    if (r.name.isNotEmpty && !names.contains(r.name)) names.add(r.name);
  }
  return names;
}

/// Status box colours: Completed green, In progress amber, blank plain.
const _statusBg = {
  Training.completed: Color(0xFFE3F6EA),
  Training.inProgress: Color(0xFFFFF1D6),
  Training.failed: Color(0xFFFDECEC),
};
const _statusFg = {
  Training.completed: Color(0xFF148A3A),
  Training.inProgress: Color(0xFFA15C00),
  Training.failed: Color(0xFFC9353A),
};

class TrainingPane extends StatefulWidget {
  final Project project;

  /// The day's own sheet (each daily log has one).
  final Training sheet;

  /// The Export button: just this sheet, as PDF or Excel.
  final VoidCallback onExport;

  const TrainingPane({super.key, required this.project, required this.sheet, required this.onExport});

  @override
  State<TrainingPane> createState() => _TrainingPaneState();
}

class _TrainingPaneState extends State<TrainingPane> {
  late final TextEditingController _notes = TextEditingController(text: widget.sheet.notes);
  final _lastRow = GlobalKey();

  Store get store => Store.instance;
  Training get tr => widget.sheet;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _addRows(int count) {
    for (var i = 0; i < count; i++) {
      tr.rows.add(TrainRow());
    }
    store.save();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _lastRow.currentContext;
      if (c != null && c.mounted) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 250));
    });
  }

  /// Types a new course (name and number); it's added to the project's list and put on [r].
  Future<void> _newCourseFor(TrainRow r) async {
    final name = TextEditingController(), id = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('New course'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: name,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Course', hintText: 'e.g. WORKING AT HEIGHTS - REQUALIFICATION'),
          ),
          TextField(
            controller: id,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Course # (optional)', hintText: 'e.g. 69654'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
        ],
      ),
    );
    final n = name.text.trim();
    if (ok != true || n.isEmpty) return;
    final p = widget.project;
    p.rememberCourse(TrainCourse(id.text.trim(), n));
    final c = p.allCourses().firstWhere((x) => x.name.toLowerCase() == n.toLowerCase());
    r.course = c.name;
    r.courseId = c.id;
    store.save();
  }

  /// Takes courses (or just their numbers) out of the Course drop-down. Sheets that have them keep them.
  Future<void> _removeCourses() async {
    final p = widget.project;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final all = p.allCourses();
          return AlertDialog(
            title: const Text('Remove a course'),
            contentPadding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            content: SizedBox(
              width: double.maxFinite,
              child: all.isEmpty
                  ? const Text('No courses in the list.')
                  : ListView(shrinkWrap: true, children: [
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8, right: 8),
                        child: Text('Tap "Remove #" to take off just the number, or the bin to take the course out of '
                            'the list. Days that already have it keep it.',
                            style: TextStyle(fontSize: 14, color: C.grey)),
                      ),
                      for (final k in all)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(children: [
                            Expanded(
                              child: Text.rich(TextSpan(children: [
                                if (k.id.isNotEmpty)
                                  TextSpan(text: '${k.id}  ', style: const TextStyle(fontWeight: FontWeight.bold)),
                                TextSpan(text: k.name),
                              ]), style: const TextStyle(fontSize: 15)),
                            ),
                            if (k.id.isNotEmpty)
                              TextButton(
                                onPressed: () {
                                  p.removeCourseId(k.name);
                                  store.save();
                                  set(() {});
                                },
                                child: const Text('Remove #'),
                              ),
                            IconButton(
                              tooltip: 'Remove the course',
                              icon: const Icon(Icons.delete_outline, color: C.red),
                              onPressed: () async {
                                final yes = await showDialog<bool>(
                                  context: c,
                                  builder: (d) => AlertDialog(
                                    title: const Text('Remove this course?'),
                                    content: Text('"${k.name}" comes out of the Course list. Days that already have it '
                                        'keep it. You can add it again with "+ New course…".'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                                      TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
                                    ],
                                  ),
                                );
                                if (yes != true) return;
                                p.removeCourse(k.name);
                                store.save();
                                set(() {});
                              },
                            ),
                          ]),
                        ),
                    ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Done'))],
          );
        },
      ),
    );
    if (mounted) setState(() {});
  }

  /// Picks the due date on a calendar.
  Future<void> _pickDue(TrainRow r) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(r.due) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
      helpText: 'Due date',
    );
    if (d == null) return;
    r.due = Fmt.isoOf(d);
    store.save();
  }

  /// Reads a photo (or screenshot) of the training list and puts its rows on the sheet.
  Future<void> _photo() async {
    final names = await Photos.choose(context);
    if (names.isEmpty || !mounted) return;
    final p = widget.project;
    // "Reading the photo…" while the phone reads it.
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 20),
          Expanded(child: Text('Reading the photo…', style: TextStyle(fontSize: 17))),
        ]),
      ),
    );
    TrainingPaste read;
    try {
      read = TrainingImport.fromLines(await FormFiles.readPictures(names), p.crew, p.allCourses());
    } catch (_) {
      read = const TrainingPaste([], []);
    } finally {
      // The photo was only for reading: it isn't kept in the app.
      FormFiles.deleteFiles(names);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    _addRead(read, 'No rows found in the photo. Hold the phone straight over the list, close up, in good light.');
  }

  /// Puts rows read from a paste or a photo on the sheet, and says what happened.
  void _addRead(TrainingPaste read, String nothing) {
    final p = widget.project;
    if (read.rows.isEmpty) {
      toast(context, nothing, long: true);
      return;
    }
    for (final r in read.rows) {
      p.rememberCourse(TrainCourse(r.courseId, r.course));
    }
    final (added, updated) = TrainingImport.merge(tr, read.rows);
    tr.sortByName();
    store.save();
    final parts = [
      if (added > 0) Fmt.plural(added, 'row added', 'rows added'),
      if (updated > 0) Fmt.plural(updated, 'row updated', 'rows updated'),
    ];
    final more = read.unmatched.isEmpty ? '' : '\nNot on your crew: ${read.unmatched.join(', ')}.';
    toast(context, '${parts.join(', ')}. Check them over.$more', long: true);
  }

  /// Paste rows copied from the training spreadsheet.
  Future<void> _paste() async {
    final box = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Paste from Excel'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'In your training list, select the rows with the headings (Name, Course, Due Date…) and copy them. '
              'Paste them here.',
              style: TextStyle(color: C.grey, fontSize: 15),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: box,
              minLines: 4,
              maxLines: 10,
              decoration: const InputDecoration(hintText: 'Paste here', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add rows')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final p = widget.project;
    _addRead(TrainingImport.parse(box.text, p.crew), 'No rows found. Copy the rows with their headings and try again.');
  }

  /// The table is at least this wide; on a narrow phone it slides sideways.
  static const _tableMinWidth = 300.0;

  /// Top line of a person's entry: Name, Due date, Status (and the ×).
  /// First line: Name (with room for the full name) and Due date (and the ×).
  Widget _row(Widget name, Widget due, {Widget? end}) => Row(children: [
        Expanded(flex: 25, child: Padding(padding: const EdgeInsets.only(right: 4), child: name)),
        Expanded(flex: 13, child: Padding(padding: const EdgeInsets.only(right: 4), child: due)),
        end ?? const SizedBox(width: 32),
      ]);

  /// Second line: Course # and the course name (long names wrap).
  Widget _row2(Widget id, Widget course) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 14, child: Padding(padding: const EdgeInsets.only(right: 4), child: id)),
          Expanded(flex: 32, child: course),
        ]),
      );

  /// The Course drop-down: the chosen course on up to two lines.
  Widget _courseBox(TrainRow r, List<TrainCourse> courses) {
    final items = [
      _pick,
      for (final c in courses) c.name,
      if (r.course.isNotEmpty && !courses.any((c) => c.name == r.course)) r.course,
      _newCourse,
      _removeCourse,
    ];
    final current = r.course.isEmpty ? _pick : r.course;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F7FD),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: C.cardStroke),
      ),
      padding: const EdgeInsets.only(left: 10, right: 2),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: current,
          isExpanded: true,
          itemHeight: null,
          icon: const Icon(Icons.arrow_drop_down, color: C.grey),
          items: [
            for (final v in items)
              DropdownMenuItem(
                value: v,
                child: Text(v == _pick ? _clear : v,
                    style: TextStyle(
                        fontSize: 15,
                        color: v == _newCourse
                            ? C.blue
                            : v == _removeCourse
                            ? C.red
                            : v == _pick
                            ? C.greyLight
                            : C.text)),
              ),
          ],
          selectedItemBuilder: (_) => [
            for (final v in items)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(v,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          color: v == _pick ? C.greyLight : C.text,
                          fontWeight: v == _pick ? FontWeight.normal : null)),
                ),
              ),
          ],
          onChanged: (v) {
            if (v == null || v == current) return;
            if (v == _newCourse) {
              _newCourseFor(r);
              return;
            }
            if (v == _removeCourse) {
              _removeCourses();
              return;
            }
            r.course = v == _pick ? '' : v;
            // Its number comes with it.
            final c = courses.where((x) => x.name == r.course).firstOrNull;
            if (c != null && c.id.isNotEmpty) r.courseId = c.id;
            store.save();
          },
        ),
      ),
    );
  }

  /// The course number (filled in from the course, can be typed).
  Widget _idBox(TrainRow r) => _TextCell(
        key: ValueKey(('id', r)),
        initial: r.courseId,
        hint: 'Course #',
        number: true,
        onChanged: (v) {
          r.courseId = v.trim();
          // A course with no number yet gets this one, so picking the course later fills it in.
          if (r.course.trim().isNotEmpty && r.courseId.isNotEmpty) {
            final known = widget.project.allCourses().where((c) => c.name.toLowerCase() == r.course.trim().toLowerCase());
            if (known.isEmpty || known.first.id.isEmpty) widget.project.rememberCourse(TrainCourse(r.courseId, r.course));
          }
          store.save();
        },
      );

  /// The due date: tap for a calendar. Red when overdue, amber when due within two weeks.
  Widget _dueBox(TrainRow r) {
    final today = Fmt.todayIso();
    final over = r.overdue(today), soon = r.dueSoon(today);
    final d = DateTime.tryParse(r.due);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _pickDue(r),
      onLongPress: r.due.isEmpty
          ? null
          : () {
              r.due = '';
              store.save();
            },
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: over ? const Color(0xFFFDECEC) : soon ? const Color(0xFFFFF1D6) : const Color(0xFFF2F7FD),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: over ? C.red : C.cardStroke),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              d == null ? 'Due date' : Fmt.shortDate(d),
              style: TextStyle(
                fontSize: 15,
                color: d == null ? C.greyLight : over ? C.red : soon ? const Color(0xFFA15C00) : C.text,
                fontWeight: over || soon ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Completed / In progress / blank (not completed), coloured.
  Widget _statusBox(TrainRow r) {
    const items = [_blank, ...Training.statuses];
    final current = r.status.isEmpty ? _blank : r.status;
    // In the list, the empty choice is "–"; in the box, an empty status shows "Status" in grey.
    Widget text(String v, {bool menu = false}) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(v == _blank && menu ? _clear : v,
              style: TextStyle(
                fontSize: 15,
                color: _statusFg[v] ?? (v == _blank ? C.greyLight : C.text),
                fontWeight: _statusFg.containsKey(v) ? FontWeight.bold : FontWeight.normal,
              )),
        );
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        color: _statusBg[r.status] ?? const Color(0xFFF2F7FD),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: C.cardStroke),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: current,
          isExpanded: true,
          isDense: true,
          iconSize: 0,
          icon: const SizedBox.shrink(),
          items: [for (final v in items) DropdownMenuItem(value: v, child: text(v, menu: true))],
          selectedItemBuilder: (_) => [
            for (final v in items)
              Container(alignment: Alignment.center, padding: const EdgeInsets.symmetric(vertical: 10), child: text(v)),
          ],
          onChanged: (v) {
            if (v == null) return;
            r.setStatus(v == _blank ? '' : v);
            store.save();
          },
        ),
      ),
    );
  }

  /// One person's entry: Name and Due date on top; Course # and Course underneath; then the Status.
  Widget _line(TrainRow r, List<String> names, List<TrainCourse> courses) => KeyedSubtree(
        key: ObjectKey(r),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
          // Completed: the whole entry lights up green. Failed (needs resetting): red. Otherwise plain.
          decoration: switch (r.status) {
            Training.completed => BoxDecoration(
              color: const Color(0xFFE3F6EA),
              border: Border.all(color: C.green, width: 2.5),
              borderRadius: BorderRadius.circular(14),
            ),
            Training.failed => BoxDecoration(
              color: const Color(0xFFFDECEC),
              border: Border.all(color: C.red, width: 2.5),
              borderRadius: BorderRadius.circular(14),
            ),
            _ => BoxDecoration(
              border: Border.all(color: Colors.transparent, width: 2.5),
              borderRadius: BorderRadius.circular(14),
            ),
          },
          child: Column(children: [
            _row(
              sheetDropdown(names, r.name.isEmpty ? _name : r.name, (v) {
                r.name = v == _name ? '' : v;
                store.save();
              }, yesNo: false, hint: _name),
              _dueBox(r),
              end: removeRowButton(() {
                confirmRemoveRow(context, r.name, r.isEmpty, () {
                  tr.rows.remove(r);
                  store.save();
                });
              }),
            ),
            _row2(_idBox(r), _courseBox(r, courses)),
            // Third line: the status, and when it was set.
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Expanded(flex: 20, child: _statusBox(r)),
                const SizedBox(width: 8),
                Expanded(
                  flex: 18,
                  child: Text(
                    r.statusWhen() == null ? '' : '${r.statusWhen()!.$1}\n${r.statusWhen()!.$2}',
                    style: const TextStyle(fontSize: 13, color: C.grey),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      );

  Widget _action(String s, Color color, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
          child: Text(s, style: TextStyle(fontSize: 18, color: color)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    prepareTraining(p, tr);
    final names = trainingNames(p, tr);
    final courses = p.allCourses();
    final summary = tr.summary();
    final card = BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: C.cardStroke));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 120),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          decoration: card,
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Expanded(
                child: Text('Training', style: TextStyle(fontSize: 22, color: C.navy, fontWeight: FontWeight.bold)),
              ),
              Semantics(
                label: 'Export training to PDF or Excel',
                button: true,
                child: Material(
                  color: C.sky,
                  borderRadius: BorderRadius.circular(100),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(100),
                    onTap: widget.onExport,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      child: Text('Export',
                          style: TextStyle(fontSize: 15, color: C.deepBlue, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ),
            ]),
            InkWell(
              onTap: () {
                tr.include = !tr.include;
                store.save();
              },
              child: Row(children: [
                Checkbox(
                  value: tr.include,
                  onChanged: (v) {
                    tr.include = v ?? false;
                    store.save();
                  },
                ),
                const Expanded(
                  child: Text("Include in this day's report (PDF, Word and email)", style: TextStyle(fontSize: 16)),
                ),
              ]),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 48, bottom: 4),
              child: Text("Courses with no status aren't included in reports.",
                  style: TextStyle(fontSize: 14, color: C.grey)),
            ),
            Wrap(spacing: 4, children: [
              TextButton.icon(
                onPressed: () {
                  tr.sortByName();
                  store.save();
                  toast(context, 'Sorted A to Z by name');
                },
                icon: const Icon(Icons.sort_by_alpha, size: 20),
                label: const Text('Sort by name (A to Z)', style: TextStyle(fontSize: 16)),
              ),
              TextButton.icon(
                onPressed: () {
                  tr.sortByStatus();
                  store.save();
                  toast(context, 'Sorted by status: Completed, Failed, In progress, not started');
                },
                icon: const Icon(Icons.checklist, size: 20),
                label: const Text('Sort by status', style: TextStyle(fontSize: 16)),
              ),
              TextButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste, size: 20),
                label: const Text('Paste from Excel', style: TextStyle(fontSize: 16)),
              ),
              TextButton.icon(
                onPressed: _photo,
                icon: const Icon(Icons.photo_camera_outlined, size: 20),
                label: const Text('Read a photo of the list', style: TextStyle(fontSize: 16)),
              ),
            ]),
            // Name, Course and Status on one line; slides sideways if the phone is narrow.
            LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: box.maxWidth < _tableMinWidth ? _tableMinWidth : box.maxWidth,
                  child: Column(children: [
                    for (final r in tr.rows) _line(r, names, courses),
                  ]),
                ),
              ),
            ),
            KeyedSubtree(
              key: _lastRow,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  summary.isEmpty ? 'Nobody on the sheet yet' : summary,
                  style: TextStyle(
                    fontSize: 16,
                    color: summary.isEmpty ? C.grey : C.navy,
                    fontWeight: summary.isEmpty ? FontWeight.normal : FontWeight.bold,
                  ),
                ),
              ),
            ),
            if (p.crew.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Add your crew first: tap ⋯ at the top, then Manage crew.',
                    style: TextStyle(fontSize: 15, color: C.grey)),
              ),
          ]),
        ),
        Align(alignment: Alignment.centerLeft, child: _action('+  Add a row', C.blue, () => _addRows(1))),
        Align(alignment: Alignment.centerLeft, child: _action('+  Add 5 rows', C.blue, () => _addRows(5))),
        Align(
          alignment: Alignment.centerLeft,
          child: _action('Remove empty rows', C.deepBlue, () {
            final before = tr.rows.length;
            tr.removeEmptyRows();
            if (tr.rows.length == before) {
              toast(context, 'No empty rows to remove');
              return;
            }
            store.save();
          }),
        ),
        Container(
          margin: const EdgeInsets.only(top: 18),
          decoration: card,
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Notes', style: TextStyle(fontSize: 20, color: C.navy, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(
              controller: _notes,
              minLines: 4,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 17, color: C.text),
              decoration: InputDecoration(
                hintText: 'Add notes about training…',
                hintStyle: const TextStyle(color: C.greyLight),
                contentPadding: const EdgeInsets.all(12),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.cardStroke)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.blue)),
              ),
              onChanged: (s) {
                tr.notes = s;
                store.save();
              },
            ),
          ]),
        ),
      ]),
    );
  }
}

/// A small text box in the table that keeps its own controller.
class _TextCell extends StatefulWidget {
  final String initial, hint;
  final bool number;
  final ValueChanged<String> onChanged;

  const _TextCell({super.key, required this.initial, required this.hint, this.number = false, required this.onChanged});

  @override
  State<_TextCell> createState() => _TextCellState();
}

class _TextCellState extends State<_TextCell> {
  late final TextEditingController _c = TextEditingController(text: widget.initial);

  @override
  void didUpdateWidget(_TextCell old) {
    super.didUpdateWidget(old);
    // Filled in from elsewhere (picking a course): show it.
    if (widget.initial != _c.text && widget.initial != old.initial) _c.text = widget.initial;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        keyboardType: widget.number ? TextInputType.number : TextInputType.text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 15, color: C.text),
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: const TextStyle(color: C.greyLight, fontSize: 14),
          isDense: true,
          filled: true,
          fillColor: const Color(0xFFF2F7FD),
          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.cardStroke)),
          focusedBorder:
              OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.blue)),
        ),
        onChanged: widget.onChanged,
      );
}
