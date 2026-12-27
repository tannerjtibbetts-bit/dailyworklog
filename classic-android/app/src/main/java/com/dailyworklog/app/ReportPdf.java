package com.dailyworklog.app;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.pdf.PdfDocument;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.text.TextUtils;

import java.io.File;
import java.io.IOException;
import java.io.OutputStream;
import java.util.List;
import java.util.Locale;

/**
 * PDF report drawn with Android's built-in PdfDocument (US Letter).
 * Each field's photos sit right under it, three per row, captioned once.
 */
final class ReportPdf {
    private static final int W = 612, H = 792, M = 44;
    private static final float INDENT = 24f;

    private final PdfDocument doc = new PdfDocument();
    private PdfDocument.Page page;
    private Canvas c;
    private float y;
    private int pageNo;
    private final String footerTitle;

    private final TextPaint caps = text(8.5f, 0xFF6B7685, false);
    private final TextPaint title = text(22f, 0xFF14233A, true);
    private final TextPaint meta = text(10f, 0xFF6B7685, false);
    private final TextPaint heading = text(13f, 0xFF14233A, true);
    private final TextPaint body = text(10.5f, 0xFF1B2533, false);
    private final TextPaint small = text(8.5f, 0xFF6B7685, false);
    private final TextPaint smallRed = text(8.5f, 0xFFD93B3F, false);
    private final TextPaint tiny = text(7.5f, 0xFF8A94A1, false);
    private final TextPaint smallGreen = text(8.5f, 0xFF148A3A, true);

    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint green = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint ring = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint tick = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint barTrack = new Paint(Paint.ANTI_ALIAS_FLAG);

    private ReportPdf(String footerTitle) {
        this.footerTitle = footerTitle;
        caps.setLetterSpacing(0.08f);
        line.setColor(0xFFE2E6EB);
        line.setStrokeWidth(0.8f);
        green.setColor(0xFF1DB04B);
        ring.setColor(0xFFA3ACB7);
        ring.setStyle(Paint.Style.STROKE);
        ring.setStrokeWidth(1.4f);
        tick.setColor(0xFFFFFFFF);
        tick.setStyle(Paint.Style.STROKE);
        tick.setStrokeWidth(1.8f);
        tick.setStrokeCap(Paint.Cap.ROUND);
        tick.setStrokeJoin(Paint.Join.ROUND);
        barTrack.setColor(0xFFE4E7EC);
    }

    private static TextPaint text(float size, int color, boolean bold) {
        TextPaint p = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        p.setTextSize(size);
        p.setColor(color);
        p.setTypeface(Typeface.create(Typeface.SANS_SERIF, bold ? Typeface.BOLD : Typeface.NORMAL));
        return p;
    }

    static void write(Models.Project p, Models.DailyLog log, String generatedBy, long generatedAt,
                      File photoDir, OutputStream out) throws IOException {
        ReportPdf r = new ReportPdf(log.displayTitle());
        try {
            r.render(p, log, generatedBy, generatedAt, photoDir);
            r.doc.writeTo(out);
        } finally {
            r.doc.close();
        }
    }

    private void render(Models.Project p, Models.DailyLog log, String by, long at, File photoDir) {
        logIso = log.date;
        newPage();
        float w = W - 2 * M;
        if (!p.name.isEmpty()) text(p.name.toUpperCase(Locale.ROOT), caps, M, w, 4);
        text(log.displayTitle(), title, M, w, 6);
        if (!p.location.isEmpty()) text(p.location, meta, M, w, 2);
        text("Generated " + Fmt.longStamp(at) + " by " + by, meta, M, w, 14);

        int done = log.doneCount(), total = log.tasks.size();
        text(done + "/" + total + " fields completed", heading, M, w, 6);
        RectF bar = new RectF(M, y, M + w, y + 6);
        c.drawRoundRect(bar, 3, 3, barTrack);
        if (total > 0 && done > 0) {
            RectF fill = new RectF(M, y, M + w * done / (float) total, y + 6);
            c.drawRoundRect(fill, 3, 3, green);
        }
        y += 14;
        List<String> people = log.people();
        if (!people.isEmpty()) text("Crew: " + Fmt.join(people), meta, M, w, 4);
        y += 8;
        c.drawLine(M, y, W - M, y, line);
        y += 16;

        for (java.util.Map.Entry<String, List<Models.Task>> g : Models.Task.reportGroups(log.tasks, p.areaNames)) {
            if (!g.getKey().isEmpty()) {
                ensure(70);
                text(g.getKey() + " (" + g.getValue().size() + ")", heading, M, W - 2 * M, 8);
            }
            for (Models.Task t : g.getValue()) drawTask(t, photoDir);
        }
        drawExtras(p, log, photoDir);
        drawOvertime(p, false);
        drawAttendance(p, false);
        drawTraining(p, log.date, false);
        drawSeaCans(p, false);
        drawDocs(log);
        finishPage();
        drawDocPages(log, photoDir);
    }

    /** The day's documents that go with the report: each name, and how it's included. */
    private void drawDocs(Models.DailyLog log) {
        List<Models.DayDoc> list = log.reportDocs();
        if (list.isEmpty()) return;
        float w = W - 2 * M;
        ensure(60);
        y += 6;
        text("Documents", heading, M, w, 8);
        for (Models.DayDoc d : list) {
            ensure(24);
            text(d.title + "  (" + d.reportNote() + ")", body, M + INDENT, w - INDENT, 4);
        }
    }

    /** Pages of documents set to "Pages in the report", one page each at the end, with the name on top. */
    private void drawDocPages(Models.DailyLog log, File photoDir) {
        float w = W - 2 * M;
        for (Models.DayDoc d : log.docs) {
            if (!Models.DayDoc.PAGES.equals(d.report)) continue;
            List<String> pics = d.pagePictures();
            for (int i = 0; i < pics.size(); i++) {
                newPage();
                text(pics.size() > 1 ? d.title + " (page " + (i + 1) + " of " + pics.size() + ")" : d.title, heading, M, w, 8);
                float boxH = H - M - 30 - y;
                Bitmap bm = ImageLoader.decode(new File(photoDir, pics.get(i)), 2400);
                if (bm == null) {
                    text("(Document page missing)", smallRed, M, w, 4);
                } else {
                    float scale = Math.min(w / bm.getWidth(), boxH / bm.getHeight());
                    float dw = bm.getWidth() * scale, dh = bm.getHeight() * scale;
                    // Resized to about 150 dpi for its printed size, then placed with a plain scale (see drawPhoto).
                    int pw = Math.max(1, Math.min(bm.getWidth(), Math.round(dw * DOC_DPI / 72f)));
                    int ph = Math.max(1, Math.min(bm.getHeight(), Math.round(dh * DOC_DPI / 72f)));
                    Bitmap sized = (pw == bm.getWidth() && ph == bm.getHeight()) ? bm : Bitmap.createScaledBitmap(bm, pw, ph, true);
                    c.save();
                    c.translate(M + (w - dw) / 2f, y);
                    c.scale(dw / sized.getWidth(), dh / sized.getHeight());
                    c.drawBitmap(sized, 0, 0, null);
                    c.restore();
                    if (sized != bm) sized.recycle();
                    bm.recycle();
                }
                finishPage();
            }
        }
    }

    /** Resolution of document pages in the PDF report. */
    private static final float DOC_DPI = 150f;

    /** The Yearly Report tab as a PDF (a year, month or week): trends, fields, the breakdown, then overtime, attendance and training when ticked. */
    static void writeYear(Models.Project p, YearReport.Period period, String generatedBy, long generatedAt, OutputStream out) throws IOException {
        YearReport y = YearReport.forPeriod(p, period);
        ReportPdf r = new ReportPdf(period.title() + (p.name.isEmpty() ? "" : " - " + p.name));
        try {
            r.newPage();
            float w = W - 2 * M;
            if (!p.name.isEmpty()) r.text(p.name.toUpperCase(Locale.ROOT), r.caps, M, w, 4);
            r.text(period.title(), r.title, M, w, 6);
            if (!p.location.isEmpty()) r.text(p.location, r.meta, M, w, 2);
            r.text("Generated " + Fmt.longStamp(generatedAt) + " by " + generatedBy, r.meta, M, w, 14);

            List<String> trends = y.trends();
            if (!trends.isEmpty()) {
                r.text("Trends", r.heading, M, w, 8);
                for (String t : trends) {
                    r.ensure(16);
                    r.text("\u2022  " + t, r.body, M, w, 3);
                }
                r.y += 10;
            }

            Integer avg = y.averageCompletion();
            r.text("Fields", r.heading, M, w, 8);
            r.yearStats(new String[][]{
                    {"Days logged", String.valueOf(y.days.size())},
                    {"Average completion per day", avg == null ? "-" : avg + "%"},
                    {"Fields completed", y.fieldsDone() + " of " + y.fieldsTotal()},
                    {"Carried over to the next day", String.valueOf(y.carried())},
                    {"Left unfinished", String.valueOf(y.unfinished())},
                    {"Delays recorded", String.valueOf(y.delays())}});
            if (avg != null) {
                r.c.drawRoundRect(new RectF(M, r.y, M + w, r.y + 6), 3, 3, r.barTrack);
                if (avg > 0) r.c.drawRoundRect(new RectF(M, r.y, M + w * avg / 100f, r.y + 6), 3, 3, r.green);
                r.y += 16;
            }

            if (!y.isEmpty()) {
                r.ensure(90);
                r.text(period.breakdownTitle(), r.heading, M, w, 8);
                boolean ot = p.year.overtime, att = p.year.attendance;
                List<String> head = new java.util.ArrayList<>(java.util.Arrays.asList(period.partWord(), "Days", "Done %", "Carried", "Delays"));
                List<Float> cw = new java.util.ArrayList<>(java.util.Arrays.asList(0f, 0.07f, 0.09f, 0.09f, 0.08f));
                if (ot) {
                    head.add("OT days");
                    cw.add(0.09f);
                }
                if (att) {
                    head.addAll(java.util.Arrays.asList("Attend. %", "Call-ins", "AWOL"));
                    cw.addAll(java.util.Arrays.asList(0.1f, 0.09f, 0.08f));
                }
                float rest = 0;
                for (int i = 1; i < cw.size(); i++) rest += cw.get(i);
                float[] widths = new float[cw.size()];
                widths[0] = 1 - rest;
                for (int i = 1; i < widths.length; i++) widths[i] = cw.get(i);
                List<String[]> rows = new java.util.ArrayList<>();
                for (YearReport.Part x : y.breakdown()) {
                    List<String> row = new java.util.ArrayList<>();
                    row.add(x.label);
                    row.add(String.valueOf(x.days.size()));
                    row.add(x.averageCompletion() == null ? "-" : x.averageCompletion() + "%");
                    row.add(String.valueOf(x.carried()));
                    row.add(String.valueOf(x.delays()));
                    if (ot) row.add(String.valueOf(x.overtimeDays()));
                    if (att) {
                        row.add(x.averageAttendance() == null ? "-" : x.averageAttendance() + "%");
                        row.add(String.valueOf(x.calledIn()));
                        row.add(String.valueOf(x.awol()));
                    }
                    rows.add(row.toArray(new String[0]));
                }
                r.yearTable(head.toArray(new String[0]), rows, widths, false);
            }

            if (p.year.overtime) {
                r.ensure(90);
                r.text("Overtime", r.heading, M, w, 8);
                r.yearStats(new String[][]{
                        {"Overtime days", String.valueOf(y.overtimeDays())},
                        {"People on overtime (all days added up)", String.valueOf(y.overtimePeopleDays())}});
                if (!y.overtime.isEmpty()) {
                    List<String[]> rows = new java.util.ArrayList<>();
                    for (YearReport.Overtime o : y.overtime) {
                        rows.add(new String[]{Fmt.longDay(o.date), String.valueOf(o.people), YearXlsx.overtimeNote(o)});
                    }
                    r.yearTable(new String[]{"Day", "People", "Note"}, rows, new float[]{0.32f, 0.14f, 0.54f}, false);
                }
            }

            if (p.year.attendance) {
                r.ensure(140);
                r.text("Attendance", r.heading, M, w, 8);
                int[] bands = y.bandCounts();
                String[][] stats = new String[1 + bands.length + 3][];
                int k = 0;
                stats[k++] = new String[]{"Days with attendance taken", String.valueOf(y.attendance.size())};
                for (int i = 0; i < bands.length; i++) stats[k++] = new String[]{YearReport.BAND_LABELS[i], Fmt.plural(bands[i], "day", "days")};
                stats[k++] = new String[]{"Call-ins", String.valueOf(y.calledIn())};
                stats[k++] = new String[]{"AWOL", String.valueOf(y.awol())};
                stats[k] = new String[]{"Days booked off (Vacation or Off)", String.valueOf(y.bookedOff())};
                r.yearStats(stats);
                if (!y.people.isEmpty()) {
                    List<String[]> rows = new java.util.ArrayList<>();
                    for (YearReport.Person x : y.people) {
                        rows.add(new String[]{x.name, String.valueOf(x.bookedOff), String.valueOf(x.calledIn), String.valueOf(x.awol)});
                    }
                    r.yearTable(new String[]{"Name", "Days booked off", "Call-ins", "AWOL"}, rows, new float[]{0.43f, 0.21f, 0.18f, 0.18f}, false);
                }
                List<YearReport.Person> missed = new java.util.ArrayList<>();
                for (YearReport.Person x : y.people) if (x.missed() > 0) missed.add(x);
                if (!missed.isEmpty()) {
                    r.ensure(80);
                    r.text("Days missed by weekday", text(9.5f, 0xFF14233A, true), M, w, 6);
                    List<Integer> ds = y.missedWeekdaysShown();
                    int[] all = y.missedByWeekday();
                    float cw = 0.6f / (ds.size() + 1);
                    String[] head = new String[ds.size() + 2];
                    float[] widths = new float[ds.size() + 2];
                    head[0] = "Name";
                    widths[0] = 0.4f;
                    for (int i = 0; i < ds.size(); i++) {
                        head[i + 1] = YearReport.WEEKDAY_SHORT[ds.get(i)];
                        widths[i + 1] = cw;
                    }
                    head[head.length - 1] = "Total";
                    widths[widths.length - 1] = cw;
                    List<String[]> rows = new java.util.ArrayList<>();
                    int total = 0;
                    for (YearReport.Person x : missed) {
                        String[] row = new String[head.length];
                        row[0] = x.name;
                        for (int i = 0; i < ds.size(); i++) row[i + 1] = String.valueOf(x.missedByWeekday[ds.get(i)]);
                        row[row.length - 1] = String.valueOf(x.missed());
                        total += x.missed();
                        rows.add(row);
                    }
                    String[] everyone = new String[head.length];
                    everyone[0] = "Everyone";
                    for (int i = 0; i < ds.size(); i++) everyone[i + 1] = String.valueOf(all[ds.get(i)]);
                    everyone[everyone.length - 1] = String.valueOf(total);
                    rows.add(everyone);
                    r.yearTable(head, rows, widths, false);
                    r.text("Missed: No, Called in or AWOL. Vacation and Off are booked off, not missed.", r.small, M, w, 4);
                }
                r.text("Counted as there: Yes, Late, Left early and Step up.", r.small, M, w, 10);
            }

            if (p.year.training) {
                r.ensure(90);
                r.text("Training", r.heading, M, w, 8);
                if (y.trainingPeople.isEmpty()) {
                    r.text("No training marked Completed, In progress or Failed in this " + period.kindName() + ".", r.body, M, w, 8);
                } else {
                    // Four courses side by side at most; more continue in another table with the names again.
                    for (int c = 0; c < y.trainingCourses.size(); c += 4) {
                        List<String> cs = y.trainingCourses.subList(c, Math.min(c + 4, y.trainingCourses.size()));
                        String[] head = new String[1 + cs.size()];
                        float[] widths = new float[1 + cs.size()];
                        head[0] = "Name";
                        widths[0] = 0.26f;
                        for (int i = 0; i < cs.size(); i++) {
                            head[i + 1] = cs.get(i);
                            widths[i + 1] = 0.74f / cs.size();
                        }
                        List<String[]> rows = new java.util.ArrayList<>();
                        for (String who : y.trainingPeople) {
                            String[] row = new String[1 + cs.size()];
                            row[0] = who;
                            for (int i = 0; i < cs.size(); i++) row[i + 1] = YearReport.trainingCell(y.trainRow(who, cs.get(i)));
                            rows.add(row);
                        }
                        r.yearTable(head, rows, widths, true);
                    }
                }
            }
            r.finishPage();
            r.doc.writeTo(out);
        } finally {
            r.doc.close();
        }
    }

    /** Label and number lines for the yearly report. */
    private void yearStats(String[][] lines) {
        float w = W - 2 * M;
        TextPaint bold = text(9.5f, 0xFF14233A, true);
        for (String[] l : lines) {
            ensure(18);
            c.drawText(l[0], M, y + 11, body);
            c.drawText(l[1], M + w - bold.measureText(l[1]), y + 11, bold);
            y += 16;
        }
        y += 6;
    }

    /** A simple table with a grey heading row; widths are parts of the page width. wrapHead: headings take up to 3 lines. */
    private void yearTable(String[] head, List<String[]> rows, float[] widths, boolean wrapHead) {
        float w = W - 2 * M, rowH = 18;
        float[] xs = new float[widths.length + 1];
        xs[0] = M;
        for (int i = 0; i < widths.length; i++) xs[i + 1] = xs[i] + widths[i] * w;
        TextPaint bold = text(9.5f, 0xFF14233A, true);
        TextPaint yes = text(9.5f, 0xFF148A3A, true);
        TextPaint no = text(9.5f, 0xFFC9353A, true);
        TextPaint amber = text(9.5f, 0xFFA15C00, true);
        TextPaint cell = text(9f, 0xFF1B2533, false);
        // The heading can take more lines (long course names).
        StaticLayout[] heads = new StaticLayout[head.length];
        int lines = 1;
        for (int i = 0; i < head.length; i++) {
            float cw = Math.max(1, xs[i + 1] - xs[i] - 8);
            heads[i] = StaticLayout.Builder.obtain(head[i], 0, head[i].length(), bold, (int) cw)
                    .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                    .setIncludePad(false)
                    .setMaxLines(wrapHead ? 3 : 1)
                    .setEllipsize(TextUtils.TruncateAt.END)
                    .setEllipsizedWidth((int) cw)
                    .build();
            lines = Math.max(lines, Math.min(heads[i].getLineCount(), 3));
        }
        float headH = rowH + (lines - 1) * 11f;
        Runnable heading = () -> {
            c.drawRect(M, y, M + w, y + headH, barTrack);
            for (int i = 0; i < head.length; i++) {
                c.save();
                c.translate(xs[i] + 4, y + 12.5f - heads[i].getLineBaseline(0));
                heads[i].draw(c);
                c.restore();
            }
            y += headH;
        };
        ensure(headH + rowH * 2);
        heading.run();
        for (String[] row : rows) {
            if (y + rowH > H - M - 18) {
                finishPage();
                newPage();
                heading.run();
            }
            c.drawLine(M, y, M + w, y, line);
            for (int i = 0; i < row.length && i < head.length; i++) {
                String v = row[i];
                TextPaint st = v.startsWith(Models.Training.COMPLETED) ? yes
                        : v.startsWith(Models.Training.FAILED) ? no
                        : v.startsWith(Models.Training.IN_PROGRESS) ? amber : cell;
                drawLine(v, st, xs[i] + 4, y + 12.5f, xs[i + 1] - xs[i] - 8);
            }
            y += rowH;
        }
        y += 12;
    }

    /** Just the Sea Can Movements tab as its own PDF. */
    static void writeSeaCans(Models.Project p, String generatedBy, long generatedAt, OutputStream out) throws IOException {
        ReportPdf r = new ReportPdf("Sea can movements" + (p.name.isEmpty() ? "" : " - " + p.name));
        try {
            r.newPage();
            float w = W - 2 * M;
            if (!p.name.isEmpty()) r.text(p.name.toUpperCase(Locale.ROOT), r.caps, M, w, 4);
            r.text("Sea can movements", r.title, M, w, 6);
            if (!p.location.isEmpty()) r.text(p.location, r.meta, M, w, 2);
            r.text("Generated " + Fmt.longStamp(generatedAt) + " by " + generatedBy, r.meta, M, w, 10);
            if (p.filledSeaCans().isEmpty()) r.text("No sea cans entered yet.", r.body, M, w, 4);
            else r.drawSeaCans(p, true);
            r.finishPage();
            r.doc.writeTo(out);
        } finally {
            r.doc.close();
        }
    }

    /** Sea can table. In the daily report only when ticked; force draws it regardless. */
    private void drawSeaCans(Models.Project p, boolean force) {
        List<Models.SeaCanMove> rows = p.filledSeaCans();
        if ((!force && !p.seaCanInclude) || rows.isEmpty()) return;
        float w = W - 2 * M, rowH = 20;
        float[] x = seaCanColumns(w);
        ensure(70 + rowH * 2);
        y += 6;
        if (!force) text("Sea can movements", heading, M, w, 8);
        text(Fmt.plural(rows.size(), "sea can", "sea cans"), meta, M, w, 6);
        seaCanHeader(w, rowH, x);
        for (int i = 0; i < rows.size(); i++) {
            Models.SeaCanMove m = rows.get(i);
            if (y + rowH > H - M - 18) {
                // Carry on over the page with the column headings again.
                finishPage();
                newPage();
                seaCanHeader(w, rowH, x);
            }
            c.drawLine(M, y, M + w, y, line);
            String[] v = {String.valueOf(i + 1), m.can, m.fromLocation(), m.toLocation(), m.weight.trim()};
            for (int d = 0; d < 5; d++) {
                String s = v[d].isEmpty() ? "-" : v[d];
                TextPaint tp = v[d].isEmpty() || d == 0 ? small : body;
                float cw = x[d + 1] - x[d];
                c.drawText(s, d == 1 ? x[d] + 6 : x[d] + (cw - tp.measureText(s)) / 2f, y + 13.5f, tp);
            }
            y += rowH;
        }
        c.drawLine(M, y, M + w, y, line);
        y += 14;
    }

    /** Column edges: Moves, Can #, From location, Current location, Weight. */
    private static float[] seaCanColumns(float w) {
        return new float[]{M, M + w * 0.11f, M + w * 0.40f, M + w * 0.63f, M + w * 0.86f, M + w};
    }

    /** The heading row. */
    private void seaCanHeader(float w, float rowH, float[] x) {
        TextPaint bold = text(9.5f, 0xFF14233A, true);
        c.drawRect(M, y, M + w, y + rowH, barTrack);
        String[] h = {"Moves", "Can #", "From location", "Current location", "Weight"};
        for (int d = 0; d < 5; d++) {
            float cw = x[d + 1] - x[d];
            c.drawText(h[d], d == 1 ? x[d] + 6 : x[d] + (cw - bold.measureText(h[d])) / 2f, y + 13.5f, bold);
        }
        y += rowH;
    }

    /** Just the Attendance tab as its own PDF, to send on its own. */
    static void writeAttendance(Models.Project p, String generatedBy, long generatedAt, OutputStream out) throws IOException {
        ReportPdf r = new ReportPdf("Attendance" + (p.name.isEmpty() ? "" : " - " + p.name));
        try {
            Models.Attendance at = p.attendance;
            r.newPage();
            float w = W - 2 * M;
            r.text("Attendance", r.title, M, w, 6);
            r.text((p.name.isEmpty() ? "" : p.name + " \u00B7 ") + Fmt.longDay(at.date), r.meta, M, w, 2);
            r.text("Generated " + Fmt.longStamp(generatedAt) + " by " + generatedBy, r.meta, M, w, 10);
            if (at.filled().isEmpty() && at.notes.trim().isEmpty()) r.text("Nobody marked yet.", r.body, M, w, 4);
            else r.drawAttendance(p, true);
            r.finishPage();
            r.doc.writeTo(out);
        } finally {
            r.doc.close();
        }
    }

    /** Attendance table. In the daily report only when ticked and someone is on it; force draws it regardless. */
    private void drawAttendance(Models.Project p, boolean force) {
        Models.Attendance at = p.attendance;
        List<Models.Attendance.AttRow> rows = at.filled();
        String notes = at.notes.trim();
        if (!force && (!at.include || rows.isEmpty())) return;
        float w = W - 2 * M, rowH = 20, nameW = w * 0.40f, statusW = w * 0.22f, commentW = w - nameW - statusW;
        ensure(70 + rowH * 2);
        if (!force) {
            y += 6;
            text("Attendance " + Fmt.longDay(at.date), heading, M, w, 8);
        }
        if (!rows.isEmpty()) {
            TextPaint bold = text(9.5f, 0xFF14233A, true);
            TextPaint yes = text(9.5f, 0xFF148A3A, true);
            TextPaint no = text(9.5f, 0xFFC9353A, true);
            c.drawRect(M, y, M + w, y + rowH, barTrack);
            c.drawText("Name", M + 6, y + 13.5f, bold);
            c.drawText("Here?", M + nameW + (statusW - bold.measureText("Here?")) / 2f, y + 13.5f, bold);
            c.drawText("Comment", M + nameW + statusW + 6, y + 13.5f, bold);
            y += rowH;
            for (Models.Attendance.AttRow r : rows) {
                ensure(rowH);
                c.drawLine(M, y, M + w, y, line);
                c.drawText(r.name, M + 6, y + 13.5f, body);
                String s = r.status.isEmpty() ? "-" : r.status;
                TextPaint tp = Models.Attendance.YES.equals(r.status) ? yes
                        : Models.Attendance.NO.equals(r.status) || Models.Attendance.AWOL.equals(r.status) ? no
                        : r.status.isEmpty() ? small : body;
                c.drawText(s, M + nameW + (statusW - tp.measureText(s)) / 2f, y + 13.5f, tp);
                drawLine(RichEdit.spanned(r.comment.trim().replace('\n', ' ')), body, M + nameW + statusW + 6, y + 13.5f, commentW - 12);
                y += rowH;
            }
            c.drawLine(M, y, M + w, y, line);
            y += 6;
            String sum = at.summary();
            text(sum.isEmpty() ? "Nobody marked yet" : sum, bold, M, w, 10);
        }
        drawOvertimeNotes(notes, w);
    }

    /** Just the day's Training sheet as its own PDF, to send on its own. */
    static void writeTraining(Models.Project p, String day, String generatedBy, long generatedAt, OutputStream out) throws IOException {
        ReportPdf r = new ReportPdf("Training" + (p.name.isEmpty() ? "" : " - " + p.name));
        try {
            Models.Training t = p.training;
            r.newPage();
            float w = W - 2 * M;
            r.text("Training", r.title, M, w, 6);
            r.text((p.name.isEmpty() ? "" : p.name + " \u00B7 ") + Fmt.longDay(day), r.meta, M, w, 2);
            r.text("Generated " + Fmt.longStamp(generatedAt) + " by " + generatedBy, r.meta, M, w, 10);
            if (t.reported().isEmpty() && t.notes.trim().isEmpty()) r.text("No courses marked Completed, In progress or Failed yet.", r.body, M, w, 4);
            else r.drawTraining(p, day, true);
            r.finishPage();
            r.doc.writeTo(out);
        } finally {
            r.doc.close();
        }
    }

    /**
     * Training table: Name, Course #, Course, Due date, Status. In the daily report only when ticked; force draws
     * it regardless. Long course names wrap; overdue dates (not completed) are red.
     */
    private void drawTraining(Models.Project p, String day, boolean force) {
        Models.Training t = p.training;
        // Courses with no status aren't included in reports (the day's or the sheet on its own).
        List<Models.TrainRow> rows = t.reported();
        String notes = t.notes.trim();
        if (force ? rows.isEmpty() && notes.isEmpty() : !t.include || rows.isEmpty()) return;
        float w = W - 2 * M, rowH = 20;
        float[] cols = {w * 0.18f, w * 0.09f, w * 0.33f, w * 0.13f, w * 0.13f, w * 0.14f};
        float[] x = new float[6];
        x[0] = M;
        for (int i = 1; i < 6; i++) x[i] = x[i - 1] + cols[i - 1];
        String[] heads = {"Name", "Course #", "Course", "Due date", "Status", "Updated"};
        ensure(70 + rowH * 2);
        y += 6;
        if (!force) text("Training", heading, M, w, 8);
        if (!rows.isEmpty()) {
            TextPaint bold = text(9.5f, 0xFF14233A, true);
            TextPaint yes = text(9.5f, 0xFF148A3A, true);
            TextPaint no = text(9.5f, 0xFFC9353A, true);
            TextPaint amber = text(9.5f, 0xFFA15C00, true);
            TextPaint cell = text(9f, 0xFF1B2533, false);
            c.drawRect(M, y, M + w, y + rowH, barTrack);
            for (int i = 0; i < 6; i++) c.drawText(heads[i], x[i] + 6, y + 13.5f, bold);
            y += rowH;
            for (Models.TrainRow r : rows) {
                // Long course names wrap onto more lines; the row grows to fit.
                String course = r.course.trim();
                StaticLayout cl = course.isEmpty() ? null : layout(course, cell, cols[2] - 10);
                float h = Math.max(rowH, cl == null ? 0 : cl.getHeight() + 8);
                // When the status was set: the date, with the time under it.
                String[] when = r.statusWhen();
                if (when != null) h = Math.max(h, 30);
                ensure(h);
                // Completed: the row shaded pale green; failed: pale red.
                Integer shade = Models.Training.shade(r.status);
                if (shade != null) {
                    Paint sp = new Paint();
                    sp.setStyle(Paint.Style.FILL);
                    sp.setColor(shade);
                    c.drawRect(M, y, M + w, y + h, sp);
                }
                c.drawLine(M, y, M + w, y, line);
                drawLine(r.name, cell, x[0] + 6, y + 13.5f, cols[0] - 10);
                drawLine(r.courseId, cell, x[1] + 6, y + 13.5f, cols[1] - 10);
                if (cl != null) {
                    c.save();
                    c.translate(x[2] + 6, y + 13.5f - cl.getLineBaseline(0));
                    cl.draw(c);
                    c.restore();
                }
                String due = Fmt.shortDate(r.due);
                if (!due.isEmpty()) c.drawText(due, x[3] + 6, y + 13.5f, r.overdue(day) ? no : cell);
                String st = r.status.isEmpty() ? Models.Training.NOT_COMPLETED : r.status;
                TextPaint sp = Models.Training.COMPLETED.equals(r.status) ? yes
                        : Models.Training.IN_PROGRESS.equals(r.status) ? amber
                        : Models.Training.FAILED.equals(r.status) ? no : small;
                c.drawText(st, x[4] + 6, y + 13.5f, sp);
                if (when != null) {
                    c.drawText(when[0], x[5] + 6, y + 13.5f, small);
                    c.drawText(when[1], x[5] + 6, y + 24.5f, small);
                }
                y += h;
            }
            c.drawLine(M, y, M + w, y, line);
            String sum = t.reportSummary();
            if (!sum.isEmpty()) {
                y += 6;
                text(sum, bold, M, w, 4);
            }
            y += 10;
        }
        drawOvertimeNotes(notes, w);
    }

    /** Just the Overtime tab as its own PDF, to send on its own. */
    static void writeOvertime(Models.Project p, String generatedBy, long generatedAt, OutputStream out) throws IOException {
        ReportPdf r = new ReportPdf("Weekend overtime" + (p.name.isEmpty() ? "" : " - " + p.name));
        try {
            Models.Overtime ot = p.overtime;
            r.newPage();
            float w = W - 2 * M;
            if (!p.name.isEmpty()) r.text(p.name.toUpperCase(Locale.ROOT), r.caps, M, w, 4);
            r.text("Weekend overtime", r.title, M, w, 6);
            r.text("Weekend of " + Fmt.weekendDay(ot.weekOf, 0) + " to " + Fmt.weekendDay(ot.weekOf, 2), r.meta, M, w, 2);
            if (!p.location.isEmpty()) r.text(p.location, r.meta, M, w, 2);
            r.text("Generated " + Fmt.longStamp(generatedAt) + " by " + generatedBy, r.meta, M, w, 10);
            if (ot.filled().isEmpty() && ot.notes.trim().isEmpty()) r.text("No one has signed up yet.", r.body, M, w, 4);
            else r.drawOvertime(p, true);
            r.finishPage();
            r.doc.writeTo(out);
        } finally {
            r.doc.close();
        }
    }

    /** Weekend overtime table. In the daily report only when ticked; force draws it regardless. */
    private void drawOvertime(Models.Project p, boolean force) {
        Models.Overtime ot = p.overtime;
        List<Models.Overtime.OtRow> rows = ot.filled();
        String notes = ot.notes.trim();
        if ((!force && !ot.include) || (rows.isEmpty() && notes.isEmpty())) return;
        float w = W - 2 * M, rowH = 20, nameW = w * 0.40f, dayW = (w - nameW) / 5f;
        ensure(70 + rowH * 2);
        y += 6;
        text("Weekend overtime", heading, M, w, 8);
        if (rows.isEmpty()) {
            drawOvertimeNotes(notes, w);
            return;
        }
        TextPaint bold = text(9.5f, 0xFF14233A, true);
        TextPaint yes = text(9.5f, 0xFF148A3A, true);
        TextPaint no = text(9.5f, 0xFFC9353A, true);
        // header
        c.drawRect(M, y, M + w, y + rowH, barTrack);
        c.drawText("Name", M + 6, y + 13.5f, bold);
        for (int d = 0; d < 5; d++) {
            String h = new String[]{"Fri", "Sat", "Sun", "Hours", "Confirmed"}[d];
            c.drawText(h, M + nameW + d * dayW + (dayW - bold.measureText(h)) / 2f, y + 13.5f, bold);
        }
        y += rowH;
        for (Models.Overtime.OtRow r : rows) {
            String comment = r.comment.trim().replace('\n', ' ');
            StaticLayout cl = comment.isEmpty() ? null : layout("Comment: " + comment, small, w - 12);
            float commentH = cl == null ? 0 : cl.getHeight() + 4;
            // Keep the person and their comment together, so the shading covers both.
            ensure(Math.min(rowH + commentH, H - 2 * M - 40));
            // Confirmed Yes: pale green behind the person's row and comment; No: pale red.
            Integer shade = Models.Overtime.shade(r.confirmed);
            if (shade != null) {
                Paint sp = new Paint();
                sp.setStyle(Paint.Style.FILL);
                sp.setColor(shade);
                c.drawRect(M, y, M + w, y + rowH + commentH, sp);
            }
            c.drawLine(M, y, M + w, y, line);
            c.drawText(r.name, M + 6, y + 13.5f, body);
            String[] v = {r.fri, r.sat, r.sun, r.hours, r.confirmed};
            for (int d = 0; d < 5; d++) {
                String s = v[d].isEmpty() ? "-" : v[d];
                TextPaint tp = Models.Overtime.YES.equals(v[d]) ? yes : Models.Overtime.NO.equals(v[d]) ? no : small;
                c.drawText(s, M + nameW + d * dayW + (dayW - tp.measureText(s)) / 2f, y + 13.5f, tp);
            }
            y += rowH;
            if (cl != null) {  // under the row, from the name column
                ensure(Math.min(cl.getHeight(), H - 2 * M - 40));
                draw(cl, M + 6);
                y += 4;
            }
        }
        c.drawLine(M, y, M + w, y, line);
        String tot = "Yes total";
        c.drawText(tot, M + 6, y + 13.5f, bold);
        for (int d = 0; d < 3; d++) {
            String s = String.valueOf(ot.yesCount(d));
            c.drawText(s, M + nameW + d * dayW + (dayW - yes.measureText(s)) / 2f, y + 13.5f, yes);
        }
        String conf = String.valueOf(ot.confirmedCount());
        c.drawText(conf, M + nameW + 4 * dayW + (dayW - yes.measureText(conf)) / 2f, y + 13.5f, yes);
        y += rowH + 10;
        drawOvertimeNotes(notes, w);
    }

    private void drawOvertimeNotes(String notes, float w) {
        if (notes.isEmpty()) return;
        text("Notes", text(9.5f, 0xFF14233A, true), M, w, 3);
        for (String para : notes.split("\n")) text(para.isEmpty() ? " " : RichEdit.spanned(para), body, M, w, 2);
        y += 8;
    }

    /** Links used, notes sent and templates used that were ticked for the report. */
    private void drawExtras(Models.Project p, Models.DailyLog log, File photoDir) {
        List<Models.Extra> list = log.includedExtras();
        if (list.isEmpty()) return;
        float w = W - 2 * M;
        ensure(60);
        text("Also today", heading, M, w, 8);
        for (Models.Extra e : list) {
            float x = M + INDENT, iw = W - M - x;
            String time = new java.text.SimpleDateFormat("h:mm a", Locale.US).format(new java.util.Date(e.at));
            ensure(30);
            text(time + "   " + e.label(), body, x, iw, 2);
            if (Models.Extra.LINK.equals(e.type) && !e.detail.isEmpty()) text(e.detail, small, x, iw, 2);
            Rich.Tagged d = ReportXlsx.detail(p, e);
            if ((Models.Extra.NOTIFY.equals(e.type) || Models.Extra.NOTE.equals(e.type)) && !d.text.isEmpty()) {
                // A note from the Notes tab keeps its formatting, with its tags in front.
                text(RichEdit.spanned(d.text, d.runs, true), small, x, iw, 2);
            }
            if (!e.photos.isEmpty()) {
                y += 6;
                drawPhotoGrid(e.photos, photoDir, x, iw);
            }
            y += 8;
        }
    }

    private void drawTask(Models.Task t, File photoDir) {
        float x = M + INDENT;
        float w = W - M - x;
        StaticLayout head = layout(RichEdit.spanned(t.title.isEmpty() ? "(Untitled field)" : t.title), heading, w);
        // Keep the title with its details and, when it has photos, the first row of them.
        float keep = head.getHeight() + 40;
        if (!t.photos.isEmpty()) {
            List<List<PhotoLayout.Cell>> rows = photoRows(t.photos, photoDir, w);
            keep += 30 + PhotoLayout.height(rows.get(0)) + CAPTION_H;
        }
        ensure(Math.min(keep, H - 2 * M - 40));

        float cy = y + head.getLineBaseline(0) - heading.getTextSize() * 0.35f;
        float cx = M + 8;
        if (t.done) {
            c.drawCircle(cx, cy, 7.5f, green);
            Path p = new Path();
            p.moveTo(cx - 3.4f, cy + 0.2f);
            p.lineTo(cx - 0.9f, cy + 2.7f);
            p.lineTo(cx + 3.6f, cy - 2.4f);
            c.drawPath(p, tick);
        } else {
            c.drawCircle(cx, cy, 6.8f, ring);
        }
        draw(head, x);
        y += 3;

        if (t.done) text("Completed by " + t.completedBy + ", " + Fmt.stamp(t.completedAt), small, x, w, 2);
        else text("Not completed", smallRed, x, w, 2);
        if (t.delayed) text(delayLine(t), small, x, w, 2);
        if (t.delayed && t.delayCleared) text(clearedLine(t), small, x, w, 2);
        if (t.loadSecured) {
            String who = t.securedBy.isEmpty() ? "" : " by " + t.securedBy + ", " + Fmt.stamp(t.securedAt);
            text("\u2713 Load securement completed" + who, smallGreen, x, w, 2);
        }
        if (t.nextShift) text("Carries over to next shift", text(8.5f, 0xFF174A8B, true), x, w, 2);
        if (!t.assignees.isEmpty()) text("Assigned: " + Fmt.join(t.assignees), small, x, w, 2);
        if (!t.notes.trim().isEmpty()) {
            y += 4;
            text(RichEdit.notes(t), body, x, w, 2);
        }
        if (t.photosRequired && t.photos.isEmpty()) text("Photos required: none attached", smallRed, x, w, 2);

        if (!t.photos.isEmpty()) {
            y += 6;
            drawPhotoGrid(t.photos, photoDir, x, w);
        }
        if (t.securedPhotosInReport && !t.securedPhotos.isEmpty()) {
            y += 4;
            ensure(30 + PHOTO_H + CAPTION_H);
            text("Load securement photos", small, x, w, 2);
            y += 4;
            drawPhotoGrid(t.securedPhotos, photoDir, x, w);
        }
        y += 10;
        ensure(12);
        c.drawLine(M, y, W - M, y, line);
        y += 16;
    }

    /** Photos sit side by side at this height (about 1.1 inches) and wrap to a new row. */
    private static final float PHOTO_H = PhotoLayout.REPORT_H, PHOTO_GAP = 8f, CAPTION_H = 12f;
    /** Print sharpness for report photos: 220 dpi is crisp on paper and screen, and keeps files emailable. */
    private static final float PHOTO_DPI = 220f;
    /** The log's date, so photo captions only show a date when it's a different day. */
    private String logIso = "";

    private List<List<PhotoLayout.Cell>> photoRows(List<Models.Photo> photos, File photoDir, float width) {
        List<float[]> sizes = new java.util.ArrayList<>();
        for (Models.Photo p : photos) sizes.add(photoSize(new File(photoDir, p.file)));
        return PhotoLayout.rows(sizes, width, PHOTO_H, PHOTO_GAP, 90f, PhotoLayout.REPORT_SLOT);
    }

    /** Draws photos in rows that are only as tall as they need to be. */
    private void drawPhotoGrid(List<Models.Photo> photos, File photoDir, float x, float width) {
        for (List<PhotoLayout.Cell> row : photoRows(photos, photoDir, width)) {
            float rowH = PhotoLayout.height(row);
            ensure(rowH + CAPTION_H);
            for (PhotoLayout.Cell cell : row) {
                Models.Photo p = photos.get(cell.index);
                drawPhoto(p, new File(photoDir, p.file), x + cell.x, cell.w, cell.h);
            }
            y += rowH + CAPTION_H + 4;
        }
    }

    /** Width and height of a saved photo without loading it, or null if it's missing. */
    private static float[] photoSize(File f) {
        android.graphics.BitmapFactory.Options o = new android.graphics.BitmapFactory.Options();
        o.inJustDecodeBounds = true;
        android.graphics.BitmapFactory.decodeFile(f.getAbsolutePath(), o);
        if (o.outWidth <= 0 || o.outHeight <= 0) return null;
        return new float[]{o.outWidth, o.outHeight};
    }

    private void drawPhoto(Models.Photo p, File f, float left, float dw, float dh) {
        Bitmap bm = ImageLoader.decode(f, 1600);
        if (bm == null) {
            c.drawText("(Photo missing)", left, y + 12, smallRed);
            return;
        }
        // Resize the photo ourselves to PHOTO_DPI for its printed size, then place it with a plain
        // scale and no paint. Drawing a big bitmap into a rectangle with a smoothing paint made the
        // PDF store a copy at only 72 dpi (about one pixel per point), which is why photos looked soft.
        int pw = Math.max(1, Math.min(bm.getWidth(), Math.round(dw * PHOTO_DPI / 72f)));
        int ph = Math.max(1, Math.min(bm.getHeight(), Math.round(dh * PHOTO_DPI / 72f)));
        Bitmap sized = (pw == bm.getWidth() && ph == bm.getHeight()) ? bm : Bitmap.createScaledBitmap(bm, pw, ph, true);
        c.save();
        c.translate(left, y);
        c.scale(dw / sized.getWidth(), dh / sized.getHeight());
        c.drawBitmap(sized, 0, 0, null);
        c.restore();
        if (sized != bm) sized.recycle();
        bm.recycle();
        String cap = PhotoLayout.caption(p, logIso);
        float room = Math.max(dw, PhotoLayout.REPORT_SLOT) + PHOTO_GAP - 2;
        c.drawText(TextUtils.ellipsize(cap, tiny, room, TextUtils.TruncateAt.END).toString(), left, y + dh + 9, tiny);
    }

    /** "Delayed: reason" in red bold, then " (who, when)" in the normal grey. */
    private static CharSequence delayLine(Models.Task t) {
        android.text.SpannableStringBuilder b = new android.text.SpannableStringBuilder(t.delayLine());
        int f = android.text.Spanned.SPAN_EXCLUSIVE_EXCLUSIVE;
        b.setSpan(new android.text.style.StyleSpan(Typeface.BOLD), 0, b.length(), f);
        b.setSpan(new android.text.style.ForegroundColorSpan(0xFFD93B3F), 0, b.length(), f);
        if (!t.delayedBy.isEmpty()) b.append(" (").append(t.delayedBy).append(", ").append(Fmt.stamp(t.delayedAt)).append(")");
        return b;
    }

    /** "Delay cleared: when" in green bold, then " (who, go-ahead from X, delayed 2 h)" in the normal grey. */
    private static CharSequence clearedLine(Models.Task t) {
        android.text.SpannableStringBuilder b = new android.text.SpannableStringBuilder("Delay cleared: " + Fmt.stamp(t.delayClearedAt));
        int f = android.text.Spanned.SPAN_EXCLUSIVE_EXCLUSIVE;
        b.setSpan(new android.text.style.StyleSpan(Typeface.BOLD), 0, b.length(), f);
        b.setSpan(new android.text.style.ForegroundColorSpan(0xFF148A3A), 0, b.length(), f);
        b.append(t.clearedDetails());
        return b;
    }

    // ----- layout helpers -----

    private static StaticLayout layout(CharSequence s, TextPaint p, float width) {
        return StaticLayout.Builder.obtain(s, 0, s.length(), p, Math.max(1, (int) width))
                .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                .setLineSpacing(0f, 1.12f)
                .setIncludePad(false)
                .build();
    }

    private void text(CharSequence s, TextPaint p, float x, float width, float after) {
        StaticLayout l = layout(s, p, width);
        ensure(Math.min(l.getHeight(), H - 2 * M - 40));
        draw(l, x);
        y += after;
    }

    /** One line of (formatted) text with its baseline at baseline, cut short with an ellipsis to fit width. */
    private void drawLine(CharSequence s, TextPaint p, float x, float baseline, float width) {
        if (s.length() == 0) return;
        StaticLayout l = StaticLayout.Builder.obtain(s, 0, s.length(), p, Math.max(1, (int) width))
                .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                .setIncludePad(false)
                .setMaxLines(1)
                .setEllipsize(TextUtils.TruncateAt.END)
                .setEllipsizedWidth(Math.max(1, (int) width))
                .build();
        c.save();
        c.translate(x, baseline - l.getLineBaseline(0));
        l.draw(c);
        c.restore();
    }

    private void draw(StaticLayout l, float x) {
        c.save();
        c.translate(x, y);
        l.draw(c);
        c.restore();
        y += l.getHeight();
    }

    private void ensure(float height) {
        if (y + height > H - M - 18) {
            finishPage();
            newPage();
        }
    }

    private void newPage() {
        pageNo++;
        page = doc.startPage(new PdfDocument.PageInfo.Builder(W, H, pageNo).create());
        c = page.getCanvas();
        y = M;
    }

    private void finishPage() {
        if (page == null) return;
        float fy = H - 24;
        c.drawText(footerTitle, M, fy, tiny);
        String n = "Page " + pageNo;
        c.drawText(n, W - M - tiny.measureText(n), fy, tiny);
        drawTag(c, M, H);
        doc.finishPage(page);
        page = null;
    }

    /**
     * The app's hidden tag (made with Daily Work Log, whose it is, and the app's mark): tiny white text
     * in the bottom margin, so it's in the file but not seen. Android's PdfDocument can't set the file's
     * properties, so this is how a PDF carries it.
     */
    static void drawTag(android.graphics.Canvas c, float x, float pageH) {
        TextPaint p = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        p.setColor(0xFFFFFFFF);
        p.setTextSize(3f);
        c.drawText(Ownership.TAG, x, pageH - 6, p);
    }
}
