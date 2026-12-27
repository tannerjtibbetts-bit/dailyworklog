package com.dailyworklog.app;

import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.view.Gravity;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;
import android.widget.Toast;

import androidx.activity.result.ActivityResultLauncher;
import androidx.activity.result.contract.ActivityResultContracts;
import androidx.appcompat.app.AlertDialog;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.content.FileProvider;

import com.google.android.material.dialog.MaterialAlertDialogBuilder;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Generates the PDF/Word report in the background, then offers Share, Open or Save to phone. */
final class ExportHelper {
    static final String PDF = "application/pdf";
    static final String DOCX = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
    static final String XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
    static final String CSV = "text/csv";

    private static final ExecutorService BG = Executors.newSingleThreadExecutor();

    private final AppCompatActivity activity;
    private final ActivityResultLauncher<String> savePdf;
    private final ActivityResultLauncher<String> saveDocx;
    private final ActivityResultLauncher<String> saveXlsx;
    private final ActivityResultLauncher<String> saveCsv;
    private File pending;

    /** Must be created in onCreate (registers the "Save to phone" pickers). */
    ExportHelper(AppCompatActivity a) {
        activity = a;
        savePdf = a.registerForActivityResult(new ActivityResultContracts.CreateDocument(PDF), this::onSaveTo);
        saveDocx = a.registerForActivityResult(new ActivityResultContracts.CreateDocument(DOCX), this::onSaveTo);
        saveXlsx = a.registerForActivityResult(new ActivityResultContracts.CreateDocument(XLSX), this::onSaveTo);
        saveCsv = a.registerForActivityResult(new ActivityResultContracts.CreateDocument(CSV), this::onSaveTo);
    }

    interface Writer {
        void write(OutputStream os) throws Exception;
    }

    /** Just a day's overtime sheet, as a PDF or an Excel sheet, then Share / Open / Save to phone. */
    void exportOvertime(Models.Project project, Models.DailyLog log, boolean excel) {
        Models.Project p = project.forDay(log);  // the day's own sheet
        Store store = Store.get(activity);
        final String by = store.me();
        final long at = System.currentTimeMillis();
        String name = Fmt.fileSafe("Weekend overtime " + Fmt.weekendDay(p.overtime.weekOf, 0)
                + (p.name.isEmpty() ? "" : " " + p.name)) + (excel ? ".xlsx" : ".pdf");
        buildFile(excel ? "Building Excel sheet\u2026" : "Building PDF\u2026", name,
                os -> {
                    if (excel) OvertimeXlsx.write(p, by, at, os);
                    else ReportPdf.writeOvertime(p, by, at, os);
                },
                f -> offer(f, excel ? XLSX : PDF, excel ? saveXlsx : savePdf));
    }

    /** Just a day's attendance sheet, as a PDF or an Excel sheet, then Share / Open / Save to phone. */
    void exportAttendance(Models.Project project, Models.DailyLog log, boolean excel) {
        Models.Project p = project.forDay(log);  // the day's own sheet
        Store store = Store.get(activity);
        final String by = store.me();
        final long at = System.currentTimeMillis();
        String name = Fmt.fileSafe("Attendance " + Fmt.logDate(p.attendance.date)
                + (p.name.isEmpty() ? "" : " " + p.name)) + (excel ? ".xlsx" : ".pdf");
        buildFile(excel ? "Building Excel sheet\u2026" : "Building PDF\u2026", name,
                os -> {
                    if (excel) AttendanceXlsx.write(p, os);
                    else ReportPdf.writeAttendance(p, by, at, os);
                },
                f -> offer(f, excel ? XLSX : PDF, excel ? saveXlsx : savePdf));
    }

    /** Just a day's training sheet, as a PDF or an Excel sheet, then Share / Open / Save to phone. */
    void exportTraining(Models.Project project, Models.DailyLog log, boolean excel) {
        Models.Project p = project.forDay(log);  // the day's own sheet
        Store store = Store.get(activity);
        final String by = store.me();
        final long at = System.currentTimeMillis();
        String name = Fmt.fileSafe("Training " + Fmt.logDate(log.date)
                + (p.name.isEmpty() ? "" : " " + p.name)) + (excel ? ".xlsx" : ".pdf");
        buildFile(excel ? "Building Excel sheet…" : "Building PDF…", name,
                os -> {
                    if (excel) TrainingXlsx.write(p, log.date, by, os);
                    else ReportPdf.writeTraining(p, log.date, by, at, os);
                },
                f -> offer(f, excel ? XLSX : PDF, excel ? saveXlsx : savePdf));
    }

    /** The Yearly Report tab for a period (a year, month or week), as a PDF or an Excel workbook, then Share / Open / Save to phone. */
    void exportYear(Models.Project p, YearReport.Period period, boolean excel) {
        Store store = Store.get(activity);
        final String by = store.me();
        final long at = System.currentTimeMillis();
        String name = Fmt.fileSafe(period.title() + (p.name.isEmpty() ? "" : " " + p.name)) + (excel ? ".xlsx" : ".pdf");
        buildFile(excel ? "Building Excel sheet\u2026" : "Building PDF\u2026", name,
                os -> {
                    if (excel) YearXlsx.write(p, period, by, at, os);
                    else ReportPdf.writeYear(p, period, by, at, os);
                },
                f -> offer(f, excel ? XLSX : PDF, excel ? saveXlsx : savePdf));
    }

    /** Just the Sea Can Movements tab: format is "pdf", "xlsx", "csv" or "docx". */
    void exportSeaCans(Models.Project p, String format) {
        Store store = Store.get(activity);
        final String by = store.me();
        final long at = System.currentTimeMillis();
        String name = Fmt.fileSafe("Sea can movements" + (p.name.isEmpty() ? "" : " " + p.name) + " "
                + Fmt.logDate(Fmt.todayIso()).replace('/', '-')) + "." + format;
        String message = "xlsx".equals(format) ? "Building Excel sheet\u2026" : "csv".equals(format) ? "Building CSV\u2026"
                : "docx".equals(format) ? "Building Word document\u2026" : "Building PDF\u2026";
        buildFile(message, name,
                os -> {
                    switch (format) {
                        case "xlsx": SeaCanExport.writeXlsx(p, by, at, os); break;
                        case "csv": SeaCanExport.writeCsv(p, os); break;
                        case "docx": ReportDocx.writeSeaCans(p, by, at, os); break;
                        default: ReportPdf.writeSeaCans(p, by, at, os);
                    }
                },
                f -> {
                    switch (format) {
                        case "xlsx": offer(f, XLSX, saveXlsx); break;
                        case "csv": offer(f, CSV, saveCsv); break;
                        case "docx": offer(f, DOCX, saveDocx); break;
                        default: offer(f, PDF, savePdf);
                    }
                });
    }

    private void buildFile(String message, String fileName, Writer writer, Built done) {
        AlertDialog progress = progressDialog(message);
        progress.show();
        BG.execute(() -> {
            File out = null;
            try {
                File dir = new File(activity.getCacheDir(), "exports");
                //noinspection ResultOfMethodCallIgnored
                dir.mkdirs();
                File f = new File(dir, fileName);
                try (OutputStream os = new FileOutputStream(f)) {
                    writer.write(os);
                }
                out = f;
            } catch (Exception e) {
                out = null;
            }
            final File result = out;
            activity.runOnUiThread(() -> {
                if (activity.isFinishing() || activity.isDestroyed()) return;
                progress.dismiss();
                if (result == null) {
                    Toast.makeText(activity, "Couldn't build the file. Please try again.", Toast.LENGTH_LONG).show();
                    return;
                }
                done.onBuilt(result);
            });
        });
    }

    /** Any PDF (e.g. a filled-in report form), then Share / Open / Save to phone. */
    void exportPdf(String message, String fileName, Writer writer) {
        buildFile(message, fileName, writer, f -> offer(f, PDF, savePdf));
    }

    private void offer(File f, String mime, ActivityResultLauncher<String> saver) {
        offer(f, mime, saver, null);
    }

    /** Like offer; for a day's report (log set), Share or email sends its "Separate file" documents too. */
    private void offer(File f, String mime, ActivityResultLauncher<String> saver, Models.DailyLog log) {
        List<Ui.SheetItem> items = new ArrayList<>();
        items.add(new Ui.SheetItem(R.drawable.ic_share, "Share or email", () -> share(f, mime, log)));
        items.add(new Ui.SheetItem(R.drawable.ic_open, "Open", () -> open(f, mime)));
        items.add(new Ui.SheetItem(R.drawable.ic_download, "Save to phone", () -> {
            pending = f;
            saver.launch(f.getName());
        }));
        Ui.menu(activity, f.getName() + " is ready", items);
    }

    interface Built {
        void onBuilt(File f);
    }

    void export(Models.Project p, Models.DailyLog log, boolean word) {
        build(p, log, word, f -> choose(f, word, p, log));
    }

    /** The daily report as an Excel sheet, then Share / Open / Save to phone. */
    void exportExcel(Models.Project p, Models.DailyLog log) {
        Store store = Store.get(activity);
        final String by = store.me();
        final long at = System.currentTimeMillis();
        buildFile("Building Excel sheet\u2026", Fmt.fileSafe(log.displayTitle()) + ".xlsx",
                os -> ReportXlsx.write(p.forDay(log), log, by, at, os),  // the day's own overtime and attendance
                f -> offer(f, XLSX, saveXlsx, log));
    }

    /** Builds the PDF, then opens your email app addressed to the project's report list. */
    void email(Models.Project p, Models.DailyLog log) {
        if (p.emails.isEmpty()) {
            editEmailList(activity, p, () -> {
                if (!p.emails.isEmpty()) email(p, log);
            });
            return;
        }
        build(p, log, false, f -> sendEmail(f, p, log));
    }

    static void editEmailList(Context c, Models.Project p, Runnable after) {
        Ui.prompt(c, "Report email list", "Emails, separated by commas", Fmt.join(p.emails), "Save", text -> {
            List<String> list = new ArrayList<>();
            for (String e : text.split("[\\s,;]+")) {
                String t = e.trim();
                if (t.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$") && !list.contains(t)) list.add(t);
            }
            p.emails = list;
            Store.get(c).save();
            Toast.makeText(c, list.isEmpty() ? "No valid email addresses found"
                    : "Saved " + Fmt.plural(list.size(), "address", "addresses"), Toast.LENGTH_SHORT).show();
            if (after != null) after.run();
        });
    }

    /** Opens your email app with the report, and the day's "Separate file" documents attached too. */
    private void sendEmail(File f, Models.Project p, Models.DailyLog log) {
        withSeparateFiles(log, extra -> sendEmail(f, p, log, extra));
    }

    private void sendEmail(File f, Models.Project p, Models.DailyLog log, List<File> extra) {
        List<Uri> uris = uris(f, extra);
        String subject = log.displayTitle() + (p.name.isEmpty() ? "" : " - " + p.name);
        String body = subject + ": " + log.doneCount() + "/" + log.tasks.size() + " fields completed.\n"
                + "Report attached.\n\n" + Store.get(activity).me();
        Intent i = new Intent(uris.size() > 1 ? Intent.ACTION_SEND_MULTIPLE : Intent.ACTION_SEND);
        i.setType(uris.size() > 1 ? "*/*" : PDF);
        i.putExtra(Intent.EXTRA_EMAIL, p.emails.toArray(new String[0]));
        i.putExtra(Intent.EXTRA_SUBJECT, subject);
        i.putExtra(Intent.EXTRA_TEXT, body);
        putStreams(i, uris);
        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        // Only offer email apps (Gmail, Outlook, Samsung Email...), not every sharing app.
        i.setSelector(new Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")));
        try {
            activity.startActivity(Intent.createChooser(i, "Email report"));
        } catch (ActivityNotFoundException e) {
            Toast.makeText(activity, "No email app found. Try Share instead.", Toast.LENGTH_LONG).show();
            share(f, PDF, extra);
        }
    }

    private void build(Models.Project p, Models.DailyLog log, boolean word, Built done) {
        Store store = Store.get(activity);
        AlertDialog progress = progressDialog(word ? "Building Word report\u2026" : "Building PDF report\u2026");
        progress.show();
        final String by = store.me();
        final long at = System.currentTimeMillis();
        final File photoDir = store.photoDir();
        // The day's own overtime and attendance, not whatever the sheets say today.
        final Models.Project day = p.forDay(log);
        BG.execute(() -> {
            File out = null;
            try {
                File dir = new File(activity.getCacheDir(), "exports");
                //noinspection ResultOfMethodCallIgnored
                dir.mkdirs();
                File f = new File(dir, Fmt.fileSafe(log.displayTitle()) + (word ? ".docx" : ".pdf"));
                try (OutputStream os = new FileOutputStream(f)) {
                    if (word) {
                        ReportDocx.write(day, log, by, at, photoDir, new ReportDocx.ImageEncoder() {
                            @Override
                            public ReportDocx.Encoded encode(File file) {
                                return PhotoUtil.encode(file, 1100);
                            }

                            @Override
                            public ReportDocx.Encoded encodePage(File file) {
                                return PhotoUtil.encode(file, 1600);  // a whole page: sharp enough to read
                            }
                        }, os);
                    } else {
                        ReportPdf.write(day, log, by, at, photoDir, os);
                    }
                }
                out = f;
            } catch (Exception e) {
                out = null;
            }
            final File result = out;
            activity.runOnUiThread(() -> {
                if (activity.isFinishing() || activity.isDestroyed()) return;
                progress.dismiss();
                if (result == null) {
                    Toast.makeText(activity, "Couldn't build the report. Please try again.", Toast.LENGTH_LONG).show();
                    return;
                }
                done.onBuilt(result);
            });
        });
    }

    private AlertDialog progressDialog(String message) {
        LinearLayout row = new LinearLayout(activity);
        row.setGravity(Gravity.CENTER_VERTICAL);
        int pad = Ui.dp(activity, 24);
        row.setPadding(pad, pad, pad, pad);
        ProgressBar bar = new ProgressBar(activity);
        TextView t = new TextView(activity);
        t.setText(message);
        t.setTextSize(17);
        t.setPadding(pad, 0, 0, 0);
        row.addView(bar);
        row.addView(t);
        return new MaterialAlertDialogBuilder(activity).setView(row).setCancelable(false).create();
    }

    private void choose(File f, boolean word, Models.Project p, Models.DailyLog log) {
        String mime = word ? DOCX : PDF;
        List<Ui.SheetItem> items = new ArrayList<>();
        if (!word) {
            items.add(new Ui.SheetItem(R.drawable.ic_send, p.emails.isEmpty() ? "Email to report list (set up)"
                    : "Email to report list (" + p.emails.size() + ")", () -> {
                if (p.emails.isEmpty()) editEmailList(activity, p, () -> { if (!p.emails.isEmpty()) sendEmail(f, p, log); });
                else sendEmail(f, p, log);
            }));
        }
        items.add(new Ui.SheetItem(R.drawable.ic_share, "Share or email", () -> share(f, mime, log)));
        items.add(new Ui.SheetItem(R.drawable.ic_open, "Open", () -> open(f, mime)));
        items.add(new Ui.SheetItem(R.drawable.ic_download, "Save to phone", () -> {
            pending = f;
            (word ? saveDocx : savePdf).launch(f.getName());
        }));
        Ui.menu(activity, f.getName() + " is ready", items);
    }

    private Uri uri(File f) {
        return FileProvider.getUriForFile(activity, activity.getPackageName() + ".files", f);
    }

    /** Shares the file; for a day's report (log set), its "Separate file" documents go along too. */
    private void share(File f, String mime, Models.DailyLog log) {
        withSeparateFiles(log, extra -> share(f, mime, extra));
    }

    private void share(File f, String mime, List<File> extra) {
        List<Uri> uris = uris(f, extra);
        Intent i = new Intent(uris.size() > 1 ? Intent.ACTION_SEND_MULTIPLE : Intent.ACTION_SEND);
        i.setType(uris.size() > 1 ? "*/*" : mime);
        i.putExtra(Intent.EXTRA_SUBJECT, f.getName().replaceFirst("\\.[a-z]+$", ""));
        putStreams(i, uris);
        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        activity.startActivity(Intent.createChooser(i, "Send report"));
    }

    private List<Uri> uris(File f, List<File> extra) {
        List<Uri> out = new ArrayList<>();
        out.add(uri(f));
        for (File e : extra) out.add(uri(e));
        return out;
    }

    /** One file as EXTRA_STREAM, or several as a list; the clip data lets the receiving app read them all. */
    private static void putStreams(Intent i, List<Uri> uris) {
        if (uris.size() == 1) i.putExtra(Intent.EXTRA_STREAM, uris.get(0));
        else i.putParcelableArrayListExtra(Intent.EXTRA_STREAM, new ArrayList<>(uris));
        ClipData clip = ClipData.newRawUri("", uris.get(0));
        for (int k = 1; k < uris.size(); k++) clip.addItem(new ClipData.Item(uris.get(k)));
        i.setClipData(clip);
    }

    interface Files {
        void onFiles(List<File> files);
    }

    /**
     * The day's documents set to "Separate file", copied (in the background) under their document names so the
     * email shows "Lifting plan.pdf" (the saved files have made-up names). None for a null log.
     */
    private void withSeparateFiles(Models.DailyLog log, Files done) {
        List<Models.DayDoc> docs = new ArrayList<>();
        if (log != null) for (Models.DayDoc d : log.docs) if (Models.DayDoc.FILE.equals(d.report)) docs.add(d);
        if (docs.isEmpty()) {
            done.onFiles(new ArrayList<>());
            return;
        }
        Store store = Store.get(activity);
        File dir = new File(activity.getCacheDir(), "exports/docs");
        BG.execute(() -> {
            File[] old = dir.listFiles();
            if (old != null) for (File o : old) {
                //noinspection ResultOfMethodCallIgnored
                o.delete();
            }
            //noinspection ResultOfMethodCallIgnored
            dir.mkdirs();
            List<File> out = new ArrayList<>();
            java.util.Set<String> used = new java.util.HashSet<>();
            for (Models.DayDoc d : docs) {
                File src = store.photoFile(d.file);
                if (!src.exists()) continue;
                File dest = new File(dir, uniqueName(docFileName(d), used));
                try (InputStream in = new FileInputStream(src); OutputStream os = new FileOutputStream(dest)) {
                    Backup.copy(in, os);
                    out.add(dest);
                } catch (Exception e) {
                    out.add(src);  // its own name, but still sent
                }
            }
            activity.runOnUiThread(() -> {
                if (!activity.isFinishing() && !activity.isDestroyed()) done.onFiles(out);
            });
        });
    }

    /** "Lifting plan.pdf": the document's name with its file's ending (not doubled). */
    static String docFileName(Models.DayDoc d) {
        int dot = d.file.lastIndexOf('.');
        String ext = dot < 0 ? "" : d.file.substring(dot);
        String title = d.title.trim().isEmpty() ? "Document" : d.title.trim();
        if (!ext.isEmpty() && title.toLowerCase(java.util.Locale.ROOT).endsWith(ext.toLowerCase(java.util.Locale.ROOT))) {
            title = title.substring(0, title.length() - ext.length());
        }
        return Fmt.fileSafe(title) + ext;
    }

    /** name, or "name (2).ext", "name (3).ext"... when two documents have the same name. */
    static String uniqueName(String name, java.util.Set<String> used) {
        int dot = name.lastIndexOf('.');
        String base = dot < 0 ? name : name.substring(0, dot), ext = dot < 0 ? "" : name.substring(dot);
        String out = name;
        for (int n = 2; !used.add(out.toLowerCase(java.util.Locale.ROOT)); n++) out = base + " (" + n + ")" + ext;
        return out;
    }

    private void open(File f, String mime) {
        Intent i = new Intent(Intent.ACTION_VIEW);
        i.setDataAndType(uri(f), mime);
        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        try {
            activity.startActivity(i);
        } catch (ActivityNotFoundException e) {
            Toast.makeText(activity, "No app on this phone can open that file. Try Share instead.", Toast.LENGTH_LONG).show();
        }
    }

    private void onSaveTo(Uri target) {
        File src = pending;
        pending = null;
        if (target == null || src == null) return;
        BG.execute(() -> {
            boolean ok = true;
            try (InputStream in = new FileInputStream(src);
                 OutputStream out = activity.getContentResolver().openOutputStream(target)) {
                if (out == null) throw new java.io.IOException("No output");
                byte[] buf = new byte[16384];
                int n;
                while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
            } catch (Exception e) {
                ok = false;
            }
            final boolean saved = ok;
            activity.runOnUiThread(() -> Toast.makeText(activity,
                    saved ? "Saved" : "Couldn't save the file", Toast.LENGTH_SHORT).show());
        });
    }
}
