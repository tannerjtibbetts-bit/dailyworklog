package com.dailyworklog.app;

import java.io.IOException;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

/**
 * The Yearly Report as an Excel (.xlsx) workbook: a Summary sheet, Each day, and (when ticked) Overtime,
 * Attendance and a Training sheet with one row per person and one column per course.
 */
final class YearXlsx {
    private YearXlsx() {}

    /** Cell styles in styles.xml: 0 normal, 1 bold, 2 bold heading row (grey fill), 3 green bold, 4 red bold, 5 amber bold. */
    private static final int NORMAL = 0, BOLD = 1, HEAD = 2, YES = 3, NO = 4, AMBER = 5;

    /** A cell: text (s) or a number (v), with a style. */
    private static final class C {
        final String s;
        final Number v;
        final int style;

        private C(String s, Number v, int style) {
            this.s = s;
            this.v = v;
            this.style = style;
        }

        static C text(String s) {
            return new C(s, null, NORMAL);
        }

        static C text(String s, int style) {
            return new C(s, null, style);
        }

        static C n(Number v) {
            return new C(null, v, NORMAL);
        }
    }

    /** One worksheet: column widths and its rows. */
    private static final class Sheet {
        final double[] widths;
        final StringBuilder rows = new StringBuilder();
        int r;

        Sheet(double... widths) {
            this.widths = widths;
        }

        void skip() {
            r++;
        }

        void row(String[] texts, int style) {
            List<C> cs = new ArrayList<>();
            for (String t : texts) cs.add(C.text(t, style));
            cells(cs);
        }

        void pair(String label, Integer n) {
            List<C> cs = new ArrayList<>();
            cs.add(C.text(label));
            cs.add(n == null ? C.text("-") : C.n(n));
            cells(cs);
        }

        void cells(List<C> cs) {
            r++;
            rows.append("<row r=\"").append(r).append("\">");
            for (int i = 0; i < cs.size(); i++) {
                C c = cs.get(i);
                String ref = col(i) + r;
                String st = c.style == NORMAL ? "" : " s=\"" + c.style + "\"";
                if (c.v != null) {
                    rows.append("<c r=\"").append(ref).append("\"").append(st).append("><v>").append(c.v).append("</v></c>");
                } else if ((c.s != null && !c.s.isEmpty()) || c.style != NORMAL) {
                    rows.append("<c r=\"").append(ref).append("\" t=\"inlineStr\"").append(st)
                            .append("><is><t xml:space=\"preserve\">").append(esc(c.s == null ? "" : c.s)).append("</t></is></c>");
                }
            }
            rows.append("</row>");
        }

        String xml() {
            StringBuilder cols = new StringBuilder();
            for (int i = 0; i < widths.length; i++) {
                cols.append("<col min=\"").append(i + 1).append("\" max=\"").append(i + 1).append("\" width=\"")
                        .append(widths[i]).append("\" customWidth=\"1\"/>");
            }
            return XML_HEAD + "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
                    + (widths.length == 0 ? "" : "<cols>" + cols + "</cols>") + "<sheetData>" + rows + "</sheetData></worksheet>";
        }
    }

    private static final String XML_HEAD = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>";

    /** The report of p for the period (a year, month or week); by and at go in the heading (and by in the file's hidden tag). */
    static void write(Models.Project p, YearReport.Period period, String by, long at, OutputStream out) throws IOException {
        YearReport y = YearReport.forPeriod(p, period);
        List<String> names = new ArrayList<>();
        List<Sheet> sheets = new ArrayList<>();

        Sheet sum = new Sheet(46, 18);
        sum.row(new String[]{period.title()}, BOLD);
        List<String> place = new ArrayList<>();
        if (!p.name.isEmpty()) place.add(p.name);
        if (!p.location.isEmpty()) place.add(p.location);
        if (!place.isEmpty()) sum.row(new String[]{String.join(" \u00B7 ", place)}, NORMAL);
        sum.row(new String[]{"Generated " + Fmt.longStamp(at) + " by " + by}, NORMAL);
        sum.skip();
        List<String> trends = y.trends();
        if (!trends.isEmpty()) {
            sum.row(new String[]{"Trends"}, HEAD);
            for (String t : trends) sum.row(new String[]{t}, NORMAL);
            sum.skip();
        }
        sum.row(new String[]{"Fields"}, HEAD);
        sum.pair("Days logged", y.days.size());
        sum.pair("Average completion per day (%)", y.averageCompletion());
        sum.pair("Fields completed", y.fieldsDone());
        sum.pair("Fields in all", y.fieldsTotal());
        sum.pair("Carried over to the next day", y.carried());
        sum.pair("Left unfinished", y.unfinished());
        sum.pair("Delays recorded", y.delays());
        if (p.year.overtime) {
            sum.skip();
            sum.row(new String[]{"Overtime"}, HEAD);
            sum.pair("Overtime days", y.overtimeDays());
            sum.pair("People on overtime (all days added up)", y.overtimePeopleDays());
        }
        if (p.year.attendance) {
            sum.skip();
            sum.row(new String[]{"Attendance"}, HEAD);
            sum.pair("Days with attendance taken", y.attendance.size());
            int[] bands = y.bandCounts();
            for (int i = 0; i < YearReport.BAND_LABELS.length; i++) sum.pair("Days at " + YearReport.BAND_LABELS[i], bands[i]);
            sum.pair("Call-ins", y.calledIn());
            sum.pair("AWOL", y.awol());
            sum.pair("Days booked off (Vacation or Off)", y.bookedOff());
        }
        names.add("Summary");
        sheets.add(sum);

        // The breakdown: months of a year, weeks of a month or days of a week.
        boolean ot = p.year.overtime, att = p.year.attendance;
        List<Double> pw = new ArrayList<>(java.util.Arrays.asList(20.0, 8.0, 10.0, 10.0, 9.0));
        List<String> ph = new ArrayList<>(java.util.Arrays.asList(period.partWord(), "Days", "Done %", "Carried", "Delays"));
        if (ot) {
            pw.add(10.0);
            ph.add("OT days");
        }
        if (att) {
            pw.addAll(java.util.Arrays.asList(12.0, 10.0, 8.0));
            ph.addAll(java.util.Arrays.asList("Attend. %", "Call-ins", "AWOL"));
        }
        double[] pws = new double[pw.size()];
        for (int i = 0; i < pws.length; i++) pws[i] = pw.get(i);
        Sheet parts = new Sheet(pws);
        parts.row(ph.toArray(new String[0]), HEAD);
        for (YearReport.Part x : y.breakdown()) {
            List<C> cs = new ArrayList<>();
            cs.add(C.text(x.label));
            cs.add(C.n(x.days.size()));
            cs.add(x.averageCompletion() == null ? C.text("") : C.n(x.averageCompletion()));
            cs.add(C.n(x.carried()));
            cs.add(C.n(x.delays()));
            if (ot) cs.add(C.n(x.overtimeDays()));
            if (att) {
                cs.add(x.averageAttendance() == null ? C.text("") : C.n(x.averageAttendance()));
                cs.add(C.n(x.calledIn()));
                cs.add(C.n(x.awol()));
            }
            parts.cells(cs);
        }
        names.add(period.breakdownTitle());
        sheets.add(parts);

        Sheet days = new Sheet(18, 13, 13, 11, 15, 13, 10);
        days.row(new String[]{"Day", "Completed", "Fields", "%", "Carried over", "Unfinished", "Delays"}, HEAD);
        for (YearReport.Day d : y.days) {
            List<C> cs = new ArrayList<>();
            cs.add(C.text(d.date));
            cs.add(C.n(d.done));
            cs.add(C.n(d.total));
            cs.add(d.percent() == null ? C.text("") : C.n(d.percent()));
            cs.add(C.n(d.carried));
            cs.add(C.n(d.unfinished));
            cs.add(C.n(d.delays));
            days.cells(cs);
        }
        names.add("Each day");
        sheets.add(days);

        if (p.year.overtime) {
            Sheet otSheet = new Sheet(18, 10, 40);
            otSheet.row(new String[]{"Day", "People", "Note"}, HEAD);
            for (YearReport.Overtime o : y.overtime) {
                List<C> cs = new ArrayList<>();
                cs.add(C.text(o.date));
                cs.add(C.n(o.people));
                cs.add(C.text(overtimeNote(o)));
                otSheet.cells(cs);
            }
            names.add("Overtime");
            sheets.add(otSheet);
        }

        if (p.year.attendance) {
            // Days missed (No, Called in, AWOL) on each weekday follow, so trends like Mondays show.
            List<Integer> ds = y.missedWeekdaysShown();
            double[] aw = new double[4 + ds.size() + 1];
            aw[0] = 28;
            aw[1] = 16;
            aw[2] = 11;
            aw[3] = 9;
            for (int i = 0; i < ds.size(); i++) aw[4 + i] = 12;
            aw[aw.length - 1] = 13;
            Sheet attSheet = new Sheet(aw);
            List<String> ah = new ArrayList<>(java.util.Arrays.asList("Name", "Days booked off", "Call-ins", "AWOL"));
            for (int d : ds) ah.add("Missed " + YearReport.WEEKDAY_SHORT[d]);
            ah.add("Missed in all");
            attSheet.row(ah.toArray(new String[0]), HEAD);
            for (YearReport.Person x : y.people) {
                List<C> cs = new ArrayList<>();
                cs.add(C.text(x.name));
                cs.add(C.n(x.bookedOff));
                cs.add(C.n(x.calledIn));
                cs.add(C.n(x.awol));
                for (int d : ds) cs.add(C.n(x.missedByWeekday[d]));
                cs.add(C.n(x.missed()));
                attSheet.cells(cs);
            }
            attSheet.skip();
            attSheet.row(new String[]{"Day", "Answered", "There", "%"}, HEAD);
            for (YearReport.AttendanceDay d : y.attendance) {
                List<C> cs = new ArrayList<>();
                cs.add(C.text(d.date));
                cs.add(C.n(d.answered));
                cs.add(C.n(d.present));
                cs.add(C.n(d.percent()));
                attSheet.cells(cs);
            }
            names.add("Attendance");
            sheets.add(attSheet);
        }

        if (p.year.training) {
            double[] widths = new double[1 + y.trainingCourses.size()];
            widths[0] = 26;
            for (int i = 1; i < widths.length; i++) widths[i] = 24;
            Sheet tr = new Sheet(widths);
            List<String> head = new ArrayList<>();
            head.add("Name");
            head.addAll(y.trainingCourses);
            tr.row(head.toArray(new String[0]), HEAD);
            for (String who : y.trainingPeople) {
                List<C> cs = new ArrayList<>();
                cs.add(C.text(who));
                for (String c : y.trainingCourses) {
                    Models.TrainRow r = y.trainRow(who, c);
                    cs.add(C.text(YearReport.trainingCell(r), status(r)));
                }
                tr.cells(cs);
            }
            names.add("Training");
            sheets.add(tr);
        }

        zip(names, sheets, by, out);
    }

    /** "Added by hand - Shutdown": how an overtime day came to be, and its note. */
    static String overtimeNote(YearReport.Overtime o) {
        List<String> parts = new ArrayList<>();
        if (o.byHand) parts.add("Added by hand");
        if (!o.note.isEmpty()) parts.add(o.note);
        return String.join(" - ", parts);
    }

    private static int status(Models.TrainRow r) {
        String s = r == null ? "" : r.status;
        return Models.Training.COMPLETED.equals(s) ? YES : Models.Training.IN_PROGRESS.equals(s) ? AMBER
                : Models.Training.FAILED.equals(s) ? NO : NORMAL;
    }

    private static String esc(String s) {
        return s.replaceAll("[\\x00-\\x08\\x0B\\x0C\\x0E-\\x1F]", "")
                .replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;");
    }

    /** Column letters: 0 is A, 25 is Z, 26 is AA. */
    static String col(int i) {
        int n = i + 1;
        StringBuilder s = new StringBuilder();
        while (n > 0) {
            int m = (n - 1) % 26;
            s.insert(0, (char) ('A' + m));
            n = (n - 1) / 26;
        }
        return s.toString();
    }

    private static void zip(List<String> names, List<Sheet> sheets, String by, OutputStream out) throws IOException {
        StringBuilder types = new StringBuilder(), rels = new StringBuilder(), list = new StringBuilder();
        for (int i = 0; i < sheets.size(); i++) {
            int n = i + 1;
            types.append("<Override PartName=\"/xl/worksheets/sheet").append(n).append(".xml\" ")
                    .append("ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>");
            rels.append("<Relationship Id=\"rId").append(n).append("\" ")
                    .append("Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet")
                    .append(n).append(".xml\"/>");
            list.append("<sheet name=\"").append(esc(names.get(i))).append("\" sheetId=\"").append(n).append("\" r:id=\"rId").append(n).append("\"/>");
        }
        try (ZipOutputStream zip = new ZipOutputStream(out)) {
            put(zip, "[Content_Types].xml", XML_HEAD
                    + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
                    + "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
                    + "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
                    + "<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>"
                    + types
                    + "<Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>"
                    + Ownership.CONTENT_TYPES + "</Types>");
            put(zip, "_rels/.rels", XML_HEAD
                    + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
                    + "<Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/>"
                    + Ownership.RELS + "</Relationships>");
            Ownership.putParts(zip, "Yearly report", by);
            put(zip, "xl/workbook.xml", XML_HEAD
                    + "<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" "
                    + "xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets>" + list + "</sheets></workbook>");
            put(zip, "xl/_rels/workbook.xml.rels", XML_HEAD
                    + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" + rels
                    + "<Relationship Id=\"rId" + (sheets.size() + 1) + "\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
                    + "</Relationships>");
            put(zip, "xl/styles.xml", XML_HEAD
                    + "<styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
                    + "<fonts count=\"5\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font>"
                    + "<font><b/><sz val=\"11\"/><name val=\"Calibri\"/></font>"
                    + "<font><b/><sz val=\"11\"/><color rgb=\"FF148A3A\"/><name val=\"Calibri\"/></font>"
                    + "<font><b/><sz val=\"11\"/><color rgb=\"FFC9353A\"/><name val=\"Calibri\"/></font>"
                    + "<font><b/><sz val=\"11\"/><color rgb=\"FFA15C00\"/><name val=\"Calibri\"/></font></fonts>"
                    + "<fills count=\"3\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill>"
                    + "<fill><patternFill patternType=\"solid\"><fgColor rgb=\"FFE4E7EC\"/><bgColor indexed=\"64\"/></patternFill></fill></fills>"
                    + "<borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders>"
                    + "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
                    + "<cellXfs count=\"6\">"
                    + "<xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"1\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"1\" fillId=\"2\" borderId=\"0\" xfId=\"0\" applyFont=\"1\" applyFill=\"1\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"2\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"3\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"4\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>"
                    + "</cellXfs><cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles>"
                    + "</styleSheet>");
            for (int i = 0; i < sheets.size(); i++) put(zip, "xl/worksheets/sheet" + (i + 1) + ".xml", sheets.get(i).xml());
        }
    }

    private static void put(ZipOutputStream zip, String name, String content) throws IOException {
        zip.putNextEntry(new ZipEntry(name));
        zip.write(content.getBytes(StandardCharsets.UTF_8));
        zip.closeEntry();
    }
}
