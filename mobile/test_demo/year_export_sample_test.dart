// Writes a sample yearly report (PDF and Excel) to test_demo/shots/ to look at. Not part of the normal tests.
import 'dart:io';

import 'package:dailyworklog/data/year_report.dart';
import 'package:dailyworklog/export/report_pdf.dart';
import 'package:dailyworklog/export/year_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

import 'manual_year_shots_test.dart' show yearProject;

void main() {
  test('sample yearly export', () async {
    final p = yearProject();
    File('test_demo/shots/Yearly report 2026.pdf').writeAsBytesSync(await ReportPdf.writeYear(p, ReportPeriod.year(2026), 'Tanner', DateTime(2026, 12, 27, 9).millisecondsSinceEpoch));
    File('test_demo/shots/Yearly report 2026.xlsx').writeAsBytesSync(YearXlsx.write(p, ReportPeriod.year(2026), 'Tanner', DateTime(2026, 12, 27, 9).millisecondsSinceEpoch));
  });
}
