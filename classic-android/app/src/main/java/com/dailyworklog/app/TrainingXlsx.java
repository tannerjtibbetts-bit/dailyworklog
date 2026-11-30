package com.dailyworklog.app;

import java.io.IOException;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

/**
 * A day's Training sheet as a small Excel (.xlsx) file: Name / Course # / Course / Due date / Status / Updated, the counts
 * and notes. Overdue due dates (not completed) are red.
 */
final class TrainingXlsx {
    private TrainingXlsx() {}

    /** Cell styles in styles.xml: 0 normal, 1 bold, 2 bold heading row (grey fill), 3 green bold, 4 red bold, 5 bold 14 title, 6 amber bold. */
    private static final int NORMAL = 0, BOLD = 1, HEAD = 2, YES = 3, NO = 4, TITLE = 5, AMBER = 6;

    /** The training sheet of p (p.forDay(log)) for the day (yyyy-MM-dd); by goes in the file's hidden tag. */
    static void write(Models.Project p, String day, String by, OutputStream out) throws IOException {
        Models.Training t = p.training;
        StringBuilder rows = new StringBuilder();
        int[] r = {0};
        row(rows, r, new String[]{"Training"}, TITLE);
        row(rows, r, new String[]{"Date: " + Fmt.longDay(day)}, NORMAL);
        if (!p.name.isEmpty()) row(rows, r, new String[]{p.name}, NORMAL);
        r[0]++;
        row(rows, r, new String[]{"Name", "Course #", "Course", "Due date", "Status", "Updated"}, HEAD);
        // Courses with no status aren't included in reports.
        for (Models.TrainRow o : t.reported()) {
            r[0]++;
            rows.append("<row r=\"").append(r[0]).append("\">");
            cell(rows, "A", r[0], o.name, NORMAL);
            if (!o.courseId.isEmpty()) cell(rows, "B", r[0], o.courseId, NORMAL);
            if (!o.course.isEmpty()) cell(rows, "C", r[0], o.course, NORMAL);
            if (!o.due.isEmpty()) cell(rows, "D", r[0], o.due, o.overdue(day) ? NO : NORMAL);
            cell(rows, "E", r[0], o.status.isEmpty() ? Models.Training.NOT_COMPLETED : o.status, style(o.status));
            if (!o.statusWhenText().isEmpty()) cell(rows, "F", r[0], o.statusWhenText(), NORMAL);
            rows.append("</row>");
        }
        r[0]++;
        // How many of each.
        for (String s : Models.Training.STATUSES) {
            int n = t.count(s);
            if (n == 0) continue;
            r[0]++;
            rows.append("<row r=\"").append(r[0]).append("\">");
            cell(rows, "A", r[0], s, BOLD);
            rows.append("<c r=\"B").append(r[0]).append("\"><v>").append(n).append("</v></c>");
            rows.append("</row>");
        }
        if (!t.notes.trim().isEmpty()) {
            r[0]++;
            row(rows, r, new String[]{"Notes"}, BOLD);
            for (String line : t.notes.trim().split("\n")) row(rows, r, new String[]{line}, NORMAL);
        }

        String sheet = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
                + "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
                + "<cols><col min=\"1\" max=\"1\" width=\"26\" customWidth=\"1\"/>"
                + "<col min=\"2\" max=\"2\" width=\"11\" customWidth=\"1\"/>"
                + "<col min=\"3\" max=\"3\" width=\"56\" customWidth=\"1\"/>"
                + "<col min=\"4\" max=\"4\" width=\"13\" customWidth=\"1\"/>"
                + "<col min=\"5\" max=\"5\" width=\"15\" customWidth=\"1\"/>"
                + "<col min=\"6\" max=\"6\" width=\"20\" customWidth=\"1\"/></cols>"
                + "<sheetData>" + rows + "</sheetData></worksheet>";

        try (ZipOutputStream zip = new ZipOutputStream(out)) {
            put(zip, "[Content_Types].xml", "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
                    + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
                    + "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
                    + "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
                    + "<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>"
                    + "<Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
                    + "<Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>"
                    + Ownership.CONTENT_TYPES + "</Types>");
            put(zip, "_rels/.rels", "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
                    + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
                    + "<Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/>"
                    + Ownership.RELS + "</Relationships>");
            Ownership.putParts(zip, "Training", by);
            put(zip, "xl/workbook.xml", "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
                    + "<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" "
                    + "xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">"
                    + "<sheets><sheet name=\"Training\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>");
            put(zip, "xl/_rels/workbook.xml.rels", "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
                    + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
                    + "<Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet1.xml\"/>"
                    + "<Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
                    + "</Relationships>");
            put(zip, "xl/styles.xml", "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
                    + "<styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
                    + "<fonts count=\"6\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font>"
                    + "<font><b/><sz val=\"11\"/><name val=\"Calibri\"/></font>"
                    + "<font><b/><sz val=\"11\"/><color rgb=\"FF148A3A\"/><name val=\"Calibri\"/></font>"
                    + "<font><b/><sz val=\"11\"/><color rgb=\"FFC9353A\"/><name val=\"Calibri\"/></font>"
                    + "<font><b/><sz val=\"14\"/><name val=\"Calibri\"/></font>"
                    + "<font><b/><sz val=\"11\"/><color rgb=\"FFA15C00\"/><name val=\"Calibri\"/></font></fonts>"
                    + "<fills count=\"3\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill>"
                    + "<fill><patternFill patternType=\"solid\"><fgColor rgb=\"FFE4E7EC\"/><bgColor indexed=\"64\"/></patternFill></fill></fills>"
                    + "<borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders>"
                    + "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
                    + "<cellXfs count=\"7\">"
                    + "<xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"1\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"1\" fillId=\"2\" borderId=\"0\" xfId=\"0\" applyFont=\"1\" applyFill=\"1\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"2\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"3\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"4\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>"
                    + "<xf numFmtId=\"0\" fontId=\"5\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>"
                    + "</cellXfs><cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles>"
                    + "</styleSheet>");
            put(zip, "xl/worksheets/sheet1.xml", sheet);
        }
    }

    private static int style(String v) {
        return Models.Training.COMPLETED.equals(v) ? YES : Models.Training.IN_PROGRESS.equals(v) ? AMBER
                : Models.Training.FAILED.equals(v) ? NO : NORMAL;
    }

    /** A row of text cells starting at column A. */
    private static void row(StringBuilder sb, int[] r, String[] cells, int style) {
        r[0]++;
        sb.append("<row r=\"").append(r[0]).append("\">");
        for (int i = 0; i < cells.length; i++) cell(sb, String.valueOf((char) ('A' + i)), r[0], cells[i], style);
        sb.append("</row>");
    }

    private static void cell(StringBuilder sb, String col, int row, String text, int style) {
        sb.append("<c r=\"").append(col).append(row).append("\" t=\"inlineStr\"");
        if (style != NORMAL) sb.append(" s=\"").append(style).append("\"");
        sb.append("><is><t xml:space=\"preserve\">").append(esc(text == null ? "" : text)).append("</t></is></c>");
    }

    private static String esc(String s) {
        return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;");
    }

    private static void put(ZipOutputStream zip, String name, String content) throws IOException {
        zip.putNextEntry(new ZipEntry(name));
        zip.write(content.getBytes(StandardCharsets.UTF_8));
        zip.closeEntry();
    }
}
