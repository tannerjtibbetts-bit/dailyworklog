// The day's Documents (next to Overtime, Attendance and Training): upload a file or picture, or take a photo,
// name it, and choose how it goes with this day's report: not at all, its name only, its pages added to the
// report, or sent as a separate file with the report.
import 'package:flutter/material.dart';

import '../data/fmt.dart';
import '../data/forms.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../services/form_files.dart';
import '../services/photos.dart';
import '../ui/common.dart';
import '../ui/theme.dart';
import 'projects_screen.dart' show AddPill;
import 'reports_screen.dart' show openDocument, shareDocument;

/// The report choices, in the order shown.
const dayDocChoices = [
  (DayDoc.none, 'Not in the report', 'Kept here only.'),
  (DayDoc.name, 'Name only', 'The report lists its name under Documents.'),
  (DayDoc.pages, 'Pages in the report', 'Its pages are added at the end of the PDF and Word report.'),
  (DayDoc.file, 'Separate file', 'Sent as its own file with the report, and its name is listed.'),
];

String dayDocChoiceLabel(String report) =>
    dayDocChoices.firstWhere((c) => c.$1 == report, orElse: () => dayDocChoices[1]).$2;

class DayDocsPane extends StatefulWidget {
  final DailyLog log;

  const DayDocsPane({super.key, required this.log});

  @override
  State<DayDocsPane> createState() => _DayDocsPaneState();
}

class _DayDocsPaneState extends State<DayDocsPane> {
  Store get store => Store.instance;
  DailyLog get log => widget.log;

  static Doc _asDoc(DayDoc d) => Doc()
    ..title = d.title
    ..file = d.fileName
    ..kind = d.kind;

  /// + Add a document: a photo, a picture or a file, then its name and report choice.
  Future<void> _add() async {
    var choice = 0;
    await menu(context, null, [
      SheetItem(Icons.photo_camera_outlined, 'Take a photo of a document', () => choice = 1),
      SheetItem(Icons.photo_library_outlined, 'Upload a picture', () => choice = 2),
      SheetItem(Icons.upload_file, 'Upload a file', () => choice = 3),
    ]);
    if (!mounted || choice == 0) return;
    String? file;
    var suggested = '';
    if (choice == 1) {
      file = await Photos.take(context);
    } else if (choice == 2) {
      final names = await Photos.pick(context);
      if (names.length > 1) FormFiles.deleteFiles(names.skip(1));
      file = names.firstOrNull;
    } else {
      final picked = await FormFiles.pickFile(context);
      file = picked?.$1;
      suggested = picked?.$2 ?? '';
    }
    if (file == null || !mounted) return;
    final title = await prompt(context, 'Name this document', 'e.g. Lifting plan', suggested, 'Next');
    if (title == null || !mounted) {
      FormFiles.deleteFiles([file]);
      return;
    }
    final d = DayDoc()
      ..title = title
      ..fileName = file
      ..kind = Doc.kindOf(file)
      ..by = store.me();
    log.docs.add(d);
    store.save();
    await _choose(d);
  }

  /// "In the report:" choice for [d].
  Future<void> _choose(DayDoc d) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('${d.title}: in the report'),
        children: [
          for (final ch in dayDocChoices)
            if (ch.$1 != DayDoc.pages || d.canBePages)
              ListTile(
                leading: Icon(
                  d.report == ch.$1 ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: C.deepBlue,
                ),
                title: Text(ch.$2, style: const TextStyle(fontSize: 17)),
                subtitle: Text(ch.$3),
                onTap: () => Navigator.pop(c, ch.$1),
              ),
          if (!d.canBePages)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: Text('Only photos and PDFs can go in as pages.', style: TextStyle(color: C.grey, fontSize: 14)),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == DayDoc.pages && d.pagePictures.isEmpty) {
      if (d.kind == DayDoc.photo) {
        d.pagePictures = [d.fileName];
      } else {
        final ok = await _makePages(d);
        if (!ok) return;
      }
    }
    d.report = picked;
    store.save();
    if (mounted) setState(() {});
  }

  /// A PDF's pages as pictures, for the report.
  Future<bool> _makePages(DayDoc d) async {
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            SizedBox(width: 36, height: 36, child: CircularProgressIndicator()),
            SizedBox(width: 24),
            Expanded(child: Text('Getting the pages ready…', style: TextStyle(fontSize: 17))),
          ],
        ),
      ),
    );
    List<String> pages;
    try {
      pages = await FormFiles.pdfPages(d.fileName);
    } catch (_) {
      pages = [];
    }
    nav.pop();
    if (pages.isEmpty) {
      if (mounted) toast(context, "Couldn't get the pages of that PDF", long: true);
      return false;
    }
    d.pagePictures = pages;
    return true;
  }

  void _menu(DayDoc d) {
    menu(context, d.title, [
      SheetItem(Icons.open_in_new, 'Open', () => openDocument(context, _asDoc(d))),
      SheetItem(Icons.assignment_outlined, 'In the report…', () => _choose(d)),
      SheetItem(Icons.drive_file_rename_outline, 'Rename', () async {
        final t = await prompt(context, 'Rename document', 'Document name', d.title, 'Save');
        if (t == null) return;
        d.title = t;
        store.save();
        if (mounted) setState(() {});
      }),
      SheetItem(Icons.share_outlined, 'Share', () => shareDocument(context, _asDoc(d))),
      SheetItem(Icons.delete_outline, 'Delete document', () {
        confirm(context, 'Delete this document?', '${d.title} will be removed from this day.', 'Delete', () {
          FormFiles.deleteFiles({d.fileName, ...d.pagePictures});
          log.docs.remove(d);
          store.save();
          if (mounted) setState(() {});
        });
      }, danger: true),
    ]);
  }

  Widget _row(DayDoc d) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: C.cardStroke),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => openDocument(context, _asDoc(d)),
        onLongPress: () => _menu(d),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: C.sky, borderRadius: BorderRadius.circular(14)),
                child: Icon(switch (d.kind) {
                  DayDoc.photo => Icons.image_outlined,
                  DayDoc.pdf => Icons.picture_as_pdf_outlined,
                  DayDoc.docx => Icons.description_outlined,
                  DayDoc.xlsx => Icons.grid_on,
                  _ => Icons.insert_drive_file_outlined,
                }, color: C.deepBlue),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.title,
                      style: const TextStyle(color: C.navy, fontSize: 19, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${Doc.kindLabel(d.kind)} · ${Fmt.time(DateTime.fromMillisecondsSinceEpoch(d.addedAt))}${d.by.isEmpty ? '' : ' · ${d.by}'}',
                      style: const TextStyle(color: C.grey, fontSize: 14),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(100),
                      onTap: () => _choose(d),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: d.inReport ? C.sky : const Color(0xFFF1F3F6),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                'In the report: ${dayDocChoiceLabel(d.report)}',
                                style: TextStyle(
                                  color: d.inReport ? C.deepBlue : C.grey,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Icon(Icons.arrow_drop_down, size: 20, color: d.inReport ? C.deepBlue : C.grey),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'More',
                icon: const Icon(Icons.more_vert, color: C.grey),
                onPressed: () => _menu(d),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
    children: [
      const Text(
        "Documents for this day. Tap \"In the report\" to choose how each one goes with the day's report.",
        style: TextStyle(color: C.grey, fontSize: 15),
      ),
      const SizedBox(height: 14),
      if (log.docs.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text(
            'No documents yet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: C.grey, fontSize: 17),
          ),
        ),
      for (final d in log.docs) _row(d),
      const SizedBox(height: 8),
      Center(child: AddPill('+  Add a document', _add)),
    ],
  );
}
