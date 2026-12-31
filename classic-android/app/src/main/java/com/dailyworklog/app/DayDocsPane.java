package com.dailyworklog.app;

import android.app.Activity;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.RadioButton;
import android.widget.TextView;
import android.widget.Toast;

import androidx.appcompat.app.AlertDialog;

import com.google.android.material.dialog.MaterialAlertDialogBuilder;

import java.io.File;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;

/**
 * The day's Documents (next to Overtime, Attendance and Training): upload a file or picture, or take a photo,
 * name it, and choose how it goes with this day's report: not at all, its name only, its pages added to the
 * report, or sent as a separate file with the report. Taking and picking files is done by DaySheetActivity.
 */
final class DayDocsPane {
    private DayDocsPane() {}

    /** The report choices, in the order shown: the value, its label and what it does. */
    static final String[][] CHOICES = {
            {Models.DayDoc.NONE, "Not in the report", "Kept here only."},
            {Models.DayDoc.NAME, "Name only", "The report lists its name under Documents."},
            {Models.DayDoc.PAGES, "Pages in the report", "Its pages are added at the end of the PDF and Word report."},
            {Models.DayDoc.FILE, "Separate file", "Sent as its own file with the report, and its name is listed."},
    };

    /** "Name only", "Pages in the report"... for a report choice (Name only if it isn't one). */
    static String choiceLabel(String report) {
        for (String[] c : CHOICES) if (c[0].equals(report)) return c[1];
        return CHOICES[1][1];
    }

    /** Draws the day's documents into box. */
    static void render(Activity a, Store store, Models.DailyLog log, LinearLayout box) {
        box.removeAllViews();
        Runnable redraw = () -> render(a, store, log, box);
        TextView intro = OvertimePane.text(a,
                "Documents for this day. Tap \u201CIn the report\u201D to choose how each one goes with the day\u2019s report.",
                15, R.color.grey, false);
        intro.setPadding(Ui.dp(a, 4), Ui.dp(a, 4), Ui.dp(a, 4), Ui.dp(a, 14));
        box.addView(intro);
        if (log.docs.isEmpty()) {
            TextView none = OvertimePane.text(a, "No documents yet.", 17, R.color.grey, false);
            none.setGravity(Gravity.CENTER);
            none.setPadding(0, Ui.dp(a, 24), 0, Ui.dp(a, 24));
            box.addView(none, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        }
        for (Models.DayDoc d : log.docs) box.addView(row(a, store, log, d, redraw));

        // "+  Add a document", like the pill under the other lists.
        TextView add = OvertimePane.text(a, "+  Add a document", 18, R.color.deep_blue, true);
        add.setGravity(Gravity.CENTER);
        add.setBackgroundResource(R.drawable.bg_pill_off);
        add.setForeground(a.getDrawable(android.R.drawable.list_selector_background));
        add.setPadding(Ui.dp(a, 28), Ui.dp(a, 14), Ui.dp(a, 28), Ui.dp(a, 14));
        add.setOnClickListener(v -> {
            if (a instanceof DaySheetActivity) ((DaySheetActivity) a).addDocument();
        });
        LinearLayout.LayoutParams alp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        alp.gravity = Gravity.CENTER_HORIZONTAL;
        alp.topMargin = Ui.dp(a, 8);
        box.addView(add, alp);
    }

    /** One document: icon, name, "PDF · 7:32 AM · Tanner", and its "In the report:" chip. */
    private static View row(Activity a, Store store, Models.DailyLog log, Models.DayDoc d, Runnable redraw) {
        LinearLayout card = new LinearLayout(a);
        card.setGravity(Gravity.CENTER_VERTICAL);
        card.setBackgroundResource(R.drawable.bg_card);
        card.setForeground(a.getDrawable(android.R.drawable.list_selector_background));
        card.setPadding(Ui.dp(a, 16), Ui.dp(a, 12), Ui.dp(a, 4), Ui.dp(a, 12));
        ImageView iv = new ImageView(a);
        iv.setImageResource(Docs.icon(d.kind));
        iv.setColorFilter(a.getColor(R.color.deep_blue));
        iv.setBackgroundResource(R.drawable.bg_icon_soft);
        iv.setPadding(Ui.dp(a, 12), Ui.dp(a, 12), Ui.dp(a, 12), Ui.dp(a, 12));
        card.addView(iv, new LinearLayout.LayoutParams(Ui.dp(a, 48), Ui.dp(a, 48)));

        LinearLayout texts = new LinearLayout(a);
        texts.setOrientation(LinearLayout.VERTICAL);
        texts.addView(OvertimePane.text(a, d.title, 19, R.color.navy, true));
        TextView sub = OvertimePane.text(a, subLine(d), 14, R.color.grey, false);
        sub.setPadding(0, Ui.dp(a, 2), 0, Ui.dp(a, 6));
        texts.addView(sub);
        TextView chip = OvertimePane.text(a, "In the report: " + choiceLabel(d.report) + "  \u25BE", 14,
                d.inReport() ? R.color.deep_blue : R.color.grey, true);
        GradientDrawable bg = new GradientDrawable();
        bg.setCornerRadius(Ui.dp(a, 100));
        bg.setColor(d.inReport() ? a.getColor(R.color.sky) : 0xFFF1F3F6);
        chip.setBackground(bg);
        chip.setPadding(Ui.dp(a, 12), Ui.dp(a, 5), Ui.dp(a, 12), Ui.dp(a, 5));
        chip.setOnClickListener(v -> choose(a, store, d, redraw));
        texts.addView(chip, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        LinearLayout.LayoutParams tlp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f);
        tlp.setMarginStart(Ui.dp(a, 14));
        card.addView(texts, tlp);

        ImageView more = new ImageView(a);
        more.setImageResource(R.drawable.ic_more);
        more.setColorFilter(a.getColor(R.color.grey));
        more.setPadding(Ui.dp(a, 10), Ui.dp(a, 10), Ui.dp(a, 10), Ui.dp(a, 10));
        more.setBackgroundResource(android.R.drawable.list_selector_background);
        more.setContentDescription("More");
        more.setTooltipText("More");
        more.setOnClickListener(v -> menu(a, store, log, d, redraw));
        card.addView(more, new LinearLayout.LayoutParams(Ui.dp(a, 44), Ui.dp(a, 44)));

        card.setOnClickListener(v -> open(a, store, d));
        card.setOnLongClickListener(v -> {
            menu(a, store, log, d, redraw);
            return true;
        });
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.bottomMargin = Ui.dp(a, 12);
        card.setLayoutParams(lp);
        return card;
    }

    /** "PDF · 7:32 AM · Tanner". */
    static String subLine(Models.DayDoc d) {
        String time = new java.text.SimpleDateFormat("h:mm a", java.util.Locale.US).format(new java.util.Date(d.addedAt));
        return Models.Document.kindLabel(d.kind) + " \u00B7 " + time + (d.by.isEmpty() ? "" : " \u00B7 " + d.by);
    }

    private static void open(Activity a, Store store, Models.DayDoc d) {
        Docs.open(a, store.photoFile(d.file), d.kind, d.title);
    }

    private static void menu(Activity a, Store store, Models.DailyLog log, Models.DayDoc d, Runnable redraw) {
        List<Ui.SheetItem> items = new ArrayList<>();
        items.add(new Ui.SheetItem(R.drawable.ic_open, "Open", () -> open(a, store, d)));
        items.add(new Ui.SheetItem(R.drawable.ic_description, "In the report\u2026", () -> choose(a, store, d, redraw)));
        items.add(new Ui.SheetItem(R.drawable.ic_edit, "Rename", () -> Ui.prompt(a, "Rename document", "Document name", d.title, "Save", n -> {
            d.title = n;
            store.save();
            redraw.run();
        })));
        items.add(new Ui.SheetItem(R.drawable.ic_share, "Share", () -> {
            File f = store.photoFile(d.file);
            if (f.exists()) Docs.share(a, f, d.title);
            else Toast.makeText(a, "That file is missing", Toast.LENGTH_LONG).show();
        }));
        items.add(new Ui.SheetItem(R.drawable.ic_delete, "Delete document", () -> Ui.confirm(a, "Delete this document?",
                d.title + " will be removed from this day.", "Delete", () -> {
                    Set<String> files = new LinkedHashSet<>();
                    files.add(d.file);
                    files.addAll(d.pages);
                    Docs.deleteFiles(store, new ArrayList<>(files));
                    log.docs.remove(d);
                    store.save();
                    redraw.run();
                }), true));
        Ui.menu(a, d.title, items);
    }

    /** A new document's file is in the photos folder: name it, add it to the day, then choose how it goes in the report. */
    static void nameNew(Activity a, Store store, Models.DailyLog log, String file, String suggested, Runnable redraw) {
        // Cancelling deletes the copied file.
        Ui.prompt(a, "Name this document", "e.g. Lifting plan", suggested, "Next", s -> !s.isEmpty(), "Required", n -> {
            Models.DayDoc d = new Models.DayDoc();
            d.title = n;
            d.file = file;
            d.kind = Models.Document.kindOf(file);
            d.by = store.me();
            log.docs.add(d);
            store.save();
            redraw.run();
            choose(a, store, d, redraw);
        }, () -> Docs.deleteFiles(store, java.util.Collections.singletonList(file)));
    }

    /** "<name>: in the report": Not in the report, Name only, Pages in the report (photos and PDFs) or Separate file. */
    static void choose(Activity a, Store store, Models.DayDoc d, Runnable redraw) {
        LinearLayout list = new LinearLayout(a);
        list.setOrientation(LinearLayout.VERTICAL);
        list.setPadding(Ui.dp(a, 8), Ui.dp(a, 8), Ui.dp(a, 8), Ui.dp(a, 4));
        AlertDialog[] dialog = new AlertDialog[1];
        for (String[] c : CHOICES) {
            if (Models.DayDoc.PAGES.equals(c[0]) && !d.canBePages()) continue;
            LinearLayout row = new LinearLayout(a);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setBackgroundResource(android.R.drawable.list_selector_background);
            row.setPadding(Ui.dp(a, 8), Ui.dp(a, 10), Ui.dp(a, 8), Ui.dp(a, 10));
            RadioButton rb = new RadioButton(a);
            rb.setChecked(c[0].equals(d.report));
            rb.setClickable(false);
            rb.setFocusable(false);
            rb.setButtonTintList(android.content.res.ColorStateList.valueOf(a.getColor(R.color.deep_blue)));
            row.addView(rb);
            LinearLayout texts = new LinearLayout(a);
            texts.setOrientation(LinearLayout.VERTICAL);
            texts.addView(OvertimePane.text(a, c[1], 17, R.color.navy, false));
            texts.addView(OvertimePane.text(a, c[2], 14, R.color.grey, false));
            LinearLayout.LayoutParams tlp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f);
            tlp.setMarginStart(Ui.dp(a, 8));
            row.addView(texts, tlp);
            String value = c[0];
            row.setOnClickListener(v -> {
                if (dialog[0] != null) dialog[0].dismiss();
                picked(a, store, d, value, redraw);
            });
            list.addView(row);
        }
        if (!d.canBePages()) {
            TextView note = OvertimePane.text(a, "Only photos and PDFs can go in as pages.", 14, R.color.grey, false);
            note.setPadding(Ui.dp(a, 16), Ui.dp(a, 4), Ui.dp(a, 16), Ui.dp(a, 8));
            list.addView(note);
        }
        android.widget.ScrollView scroll = new android.widget.ScrollView(a);
        scroll.addView(list);
        dialog[0] = new MaterialAlertDialogBuilder(a)
                .setTitle(d.title + ": in the report")
                .setView(scroll)
                .show();
    }

    private static void picked(Activity a, Store store, Models.DayDoc d, String report, Runnable redraw) {
        if (Models.DayDoc.PAGES.equals(report) && d.pages.isEmpty()) {
            if (Models.Document.PHOTO.equals(d.kind)) {
                d.pages.add(d.file);
            } else {
                makePages(a, store, d, () -> {
                    d.report = report;
                    store.save();
                    redraw.run();
                });
                return;
            }
        }
        d.report = report;
        store.save();
        redraw.run();
    }

    /** A PDF's pages as pictures, for the report (kept in d.pages). Calls done only if it worked. */
    private static void makePages(Activity a, Store store, Models.DayDoc d, Runnable done) {
        LinearLayout row = new LinearLayout(a);
        row.setGravity(Gravity.CENTER_VERTICAL);
        int pad = Ui.dp(a, 24);
        row.setPadding(pad, pad, pad, pad);
        row.addView(new android.widget.ProgressBar(a));
        TextView t = new TextView(a);
        t.setText("Getting the pages ready\u2026");
        t.setTextSize(17);
        t.setTypeface(Typeface.DEFAULT);
        t.setPadding(pad, 0, 0, 0);
        row.addView(t);
        AlertDialog busy = new MaterialAlertDialogBuilder(a).setView(row).setCancelable(false).create();
        busy.show();
        File pdf = store.photoFile(d.file);
        PhotoUtil.BG.execute(() -> {
            List<String> pages;
            try {
                pages = Docs.renderPdfPages(store, pdf);
            } catch (Exception | OutOfMemoryError e) {
                pages = new ArrayList<>();
            }
            final List<String> made = pages;
            a.runOnUiThread(() -> {
                busy.dismiss();
                if (a.isFinishing()) return;
                if (made.isEmpty()) {
                    Toast.makeText(a, "Couldn't get the pages of that PDF", Toast.LENGTH_LONG).show();
                    return;
                }
                d.pages = new ArrayList<>(made);
                done.run();
            });
        });
    }
}
