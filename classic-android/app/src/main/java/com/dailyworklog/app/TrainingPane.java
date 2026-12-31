package com.dailyworklog.app;

import android.app.Activity;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.text.Editable;
import android.text.InputType;
import android.text.TextUtils;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import com.google.android.material.dialog.MaterialAlertDialogBuilder;

import java.util.ArrayList;
import java.util.List;

/**
 * Training sheet (in each daily log): who has done which course, Completed / In progress / not yet. Works like
 * Overtime and Attendance: Name and Course drop-downs, export, include in the day's report. Each person's entry
 * has two lines: Name, Due date, Status on top; Course # and Course underneath.
 */
final class TrainingPane {
    private TrainingPane() {}

    /** The empty choice in each box shows the box's own name in grey ("Name", "Course", "Status"). */
    private static final String NAME = "Name", BLANK = "–", NEW_COURSE = "+ New course…", REMOVE_COURSE = "− Remove a course…";
    private static final float NAME_W = 25f, DUE_W = 13f, STATUS_W = 20f, WHEN_W = 18f, ID_W = 14f, COURSE_W = 32f;
    private static final int AMBER = 0xFFA15C00, AMBER_BG = 0xFFFFF1D6, RED = 0xFFC9353A, RED_BG = 0xFFFDECEC;

    /** Names offered in the Name drop-down: crew, plus any name already on a row. */
    static List<String> names(Models.Project p, Models.Training t) {
        List<String> names = new ArrayList<>();
        names.add(NAME);
        names.addAll(p.crew);
        for (Models.TrainRow r : t.rows) if (!r.name.isEmpty() && !names.contains(r.name)) names.add(r.name);
        return names;
    }

    /** Draws a day's own training sheet (log.training, which must be set) into box. */
    static void render(Activity a, Store store, Models.Project p, Models.DailyLog log, LinearLayout box) {
        // Redrawing must not jump the screen back to the top.
        View parent = (View) box.getParent();
        final int scrollY = parent.getScrollY();
        View focused = box.findFocus();
        if (focused != null) parent.requestFocus();
        box.removeAllViews();
        parent.post(() -> parent.scrollTo(0, scrollY));
        Models.Training tr = log.training;
        // Rows (with crew names) are only made when there are none, so a removed row stays gone.
        tr.prepare(p.crew);
        Runnable redraw = () -> render(a, store, p, log, box);

        LinearLayout card = OvertimePane.card(a);
        box.addView(card);

        // Title, with an Export button for sending just this sheet as PDF or Excel
        LinearLayout titleRow = new LinearLayout(a);
        titleRow.setGravity(Gravity.CENTER_VERTICAL);
        titleRow.addView(OvertimePane.text(a, "Training", 22, R.color.navy, true),
                new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        TextView export = OvertimePane.text(a, "Export", 15, R.color.deep_blue, true);
        export.setBackgroundResource(R.drawable.bg_chip_sky);
        export.setPadding(Ui.dp(a, 16), Ui.dp(a, 9), Ui.dp(a, 16), Ui.dp(a, 9));
        export.setContentDescription("Export training to PDF or Excel");
        export.setOnClickListener(v -> {
            if (a instanceof DaySheetActivity) ((DaySheetActivity) a).export();
        });
        titleRow.addView(export);
        card.addView(titleRow);

        CheckBox include = new CheckBox(a);
        include.setText("Include in this day’s report (PDF, Word and email)");
        include.setTextSize(16);
        include.setChecked(tr.include);
        include.setOnCheckedChangeListener((b, on) -> {
            tr.include = on;
            store.save();
        });
        LinearLayout.LayoutParams ilp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        ilp.setMargins(-Ui.dp(a, 6), Ui.dp(a, 8), 0, Ui.dp(a, 2));
        card.addView(include, ilp);
        TextView only = OvertimePane.text(a, "Courses with no status aren\u2019t included in reports.", 14, R.color.grey, false);
        only.setPadding(0, 0, 0, Ui.dp(a, 4));
        card.addView(only);

        // Sort and paste
        LinearLayout tools = new LinearLayout(a);
        tools.setOrientation(LinearLayout.VERTICAL);
        TextView sort = OvertimePane.action(a, "Sort by name (A to Z)", R.color.blue);
        sort.setTextSize(16);
        sort.setPadding(Ui.dp(a, 4), Ui.dp(a, 8), Ui.dp(a, 4), Ui.dp(a, 8));
        sort.setOnClickListener(v -> {
            tr.sortByName();
            store.save();
            redraw.run();
            Toast.makeText(a, "Sorted A to Z by name", Toast.LENGTH_SHORT).show();
        });
        tools.addView(sort);
        TextView byStatus = OvertimePane.action(a, "Sort by status", R.color.blue);
        byStatus.setTextSize(16);
        byStatus.setPadding(Ui.dp(a, 4), Ui.dp(a, 8), Ui.dp(a, 4), Ui.dp(a, 8));
        byStatus.setCompoundDrawablesRelativeWithIntrinsicBounds(R.drawable.ic_reorder, 0, 0, 0);
        byStatus.setCompoundDrawablePadding(Ui.dp(a, 8));
        byStatus.setCompoundDrawableTintList(android.content.res.ColorStateList.valueOf(a.getColor(R.color.blue)));
        byStatus.setOnClickListener(v -> {
            tr.sortByStatus();
            store.save();
            redraw.run();
            Toast.makeText(a, "Sorted by status: Completed, Failed, In progress, not started", Toast.LENGTH_SHORT).show();
        });
        tools.addView(byStatus);
        TextView paste = OvertimePane.action(a, "Paste from Excel", R.color.blue);
        paste.setTextSize(16);
        paste.setPadding(Ui.dp(a, 4), Ui.dp(a, 8), Ui.dp(a, 4), Ui.dp(a, 8));
        paste.setOnClickListener(v -> pasteDialog(a, store, p, tr, redraw));
        tools.addView(paste);
        TextView photo = OvertimePane.action(a, "Read a photo of the list", R.color.blue);
        photo.setTextSize(16);
        photo.setPadding(Ui.dp(a, 4), Ui.dp(a, 8), Ui.dp(a, 4), Ui.dp(a, 8));
        photo.setCompoundDrawablesRelativeWithIntrinsicBounds(R.drawable.ic_camera, 0, 0, 0);
        photo.setCompoundDrawablePadding(Ui.dp(a, 8));
        photo.setCompoundDrawableTintList(android.content.res.ColorStateList.valueOf(a.getColor(R.color.blue)));
        photo.setOnClickListener(v -> {
            if (a instanceof DaySheetActivity) ((DaySheetActivity) a).trainingPhoto();
        });
        tools.addView(photo);
        card.addView(tools);

        LinearLayout grid = new LinearLayout(a);
        grid.setOrientation(LinearLayout.VERTICAL);
        // The table fits the screen's width (no sliding sideways): a long course name wraps in its own box
        // instead of pushing the Status column off the edge.
        card.addView(grid, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        // No headings: each empty box shows its own name.

        List<String> names = names(p, tr);
        List<Models.TrainCourse> courses = p.allCourses();

        // Summary under the table, updated as answers change.
        TextView summary = OvertimePane.text(a, "", 16, R.color.navy, true);
        summary.setPadding(0, Ui.dp(a, 8), 0, 0);
        Runnable refresh = () -> {
            String s = tr.summary();
            summary.setText(s.isEmpty() ? "Nobody on the sheet yet" : s);
            summary.setTextColor(a.getColor(s.isEmpty() ? R.color.grey : R.color.navy));
            summary.setTypeface(null, s.isEmpty() ? Typeface.NORMAL : Typeface.BOLD);
        };

        LinearLayout table = new LinearLayout(a);
        table.setOrientation(LinearLayout.VERTICAL);
        grid.addView(table);
        for (Models.TrainRow r : tr.rows) table.addView(line(a, store, p, tr, table, r, names, courses, refresh, redraw));
        card.addView(summary);
        refresh.run();

        if (p.crew.isEmpty()) {
            TextView hint = OvertimePane.text(a, "Add your crew first: tap ⋯ at the top, then Manage crew.", 15, R.color.grey, false);
            hint.setPadding(0, Ui.dp(a, 10), 0, 0);
            card.addView(hint);
        }

        // Row actions
        TextView addRow = OvertimePane.action(a, "+  Add a row", R.color.blue);
        addRow.setOnClickListener(v -> addRows(a, store, p, tr, table, names, courses, refresh, redraw, 1));
        box.addView(addRow);
        TextView addFive = OvertimePane.action(a, "+  Add 5 rows", R.color.blue);
        addFive.setOnClickListener(v -> addRows(a, store, p, tr, table, names, courses, refresh, redraw, 5));
        box.addView(addFive);
        TextView trim = OvertimePane.action(a, "Remove empty rows", R.color.deep_blue);
        trim.setOnClickListener(v -> {
            int before = tr.rows.size();
            tr.removeEmptyRows();
            if (tr.rows.size() == before) {
                Toast.makeText(a, "No empty rows to remove", Toast.LENGTH_SHORT).show();
                return;
            }
            store.save();
            redraw.run();
        });
        box.addView(trim);

        // Notes, printed under the table in reports
        LinearLayout notesCard = OvertimePane.card(a);
        LinearLayout.LayoutParams nlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        nlp.topMargin = Ui.dp(a, 18);
        box.addView(notesCard, nlp);
        notesCard.addView(OvertimePane.text(a, "Notes", 20, R.color.navy, true));
        EditText notes = new EditText(a);
        notes.setHint("Add notes about training…");
        notes.setHintTextColor(a.getColor(R.color.grey_light));
        notes.setTextColor(a.getColor(R.color.text));
        notes.setTextSize(17);
        notes.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES | InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        notes.setSingleLine(false);
        notes.setMinLines(4);
        notes.setGravity(Gravity.TOP | Gravity.START);
        notes.setBackgroundResource(R.drawable.bg_input);
        int np = Ui.dp(a, 12);
        notes.setPadding(np, np, np, np);
        notes.setText(tr.notes);
        notes.addTextChangedListener(watcher(s -> {
            tr.notes = s;
            store.save();
        }));
        LinearLayout.LayoutParams elp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        elp.topMargin = Ui.dp(a, 10);
        notesCard.addView(notes, elp);
    }

    /** Adds rows to the end of the table without redrawing it, then scrolls to the last one. */
    private static void addRows(Activity a, Store store, Models.Project p, Models.Training tr, LinearLayout table,
                                List<String> names, List<Models.TrainCourse> courses, Runnable refresh, Runnable redraw, int count) {
        View last = null;
        for (int i = 0; i < count; i++) {
            Models.TrainRow r = new Models.TrainRow();
            tr.rows.add(r);
            last = line(a, store, p, tr, table, r, names, courses, refresh, redraw);
            table.addView(last);
        }
        store.save();
        final View target = last;
        target.post(() -> target.requestRectangleOnScreen(
                new android.graphics.Rect(0, 0, 1, target.getHeight()), false));
    }

    /** One person's entry: Name, Due date, Status (and the ×) on top; Course # and Course underneath. */
    private static LinearLayout line(Activity a, Store store, Models.Project p, Models.Training tr, LinearLayout table,
                                     Models.TrainRow r, List<String> names, List<Models.TrainCourse> courses,
                                     Runnable refresh, Runnable redraw) {
        LinearLayout block = new LinearLayout(a);
        block.setOrientation(LinearLayout.VERTICAL);
        block.setPadding(Ui.dp(a, 6), Ui.dp(a, 4), Ui.dp(a, 6), Ui.dp(a, 6));
        block.setBackground(entryBox(a, r.status));
        LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        blp.bottomMargin = Ui.dp(a, 8);
        block.setLayoutParams(blp);

        LinearLayout top = OvertimePane.row(a);
        block.addView(top);
        top.addView(OvertimePane.dropdown(a, names, r.name.isEmpty() ? NAME : r.name, (sp, v) -> {
            r.name = NAME.equals(v) ? "" : v;
            store.save();
            refresh.run();
        }, false, true, NAME), OvertimePane.weight(a, NAME_W));
        top.addView(dueBox(a, store, r), OvertimePane.weight(a, DUE_W));
        top.addView(OvertimePane.removeButton(a, () -> r.name, r::isEmpty, () -> {
            tr.rows.remove(r);
            table.removeView(block);
            store.save();
            refresh.run();
        }), OvertimePane.removeSize(a));

        LinearLayout second = OvertimePane.row(a);
        block.addView(second);
        EditText id = idBox(a, store, p, r);
        second.addView(id, OvertimePane.weight(a, ID_W));
        second.addView(courseBox(a, store, p, r, courses, id, redraw), OvertimePane.weight(a, COURSE_W));

        // Third line: the status, and when it was set (date, then time under it).
        LinearLayout third = OvertimePane.row(a);
        block.addView(third);
        TextView when = OvertimePane.text(a, "", 13, R.color.grey, false);
        when.setPadding(Ui.dp(a, 4), 0, 0, 0);
        Runnable showWhen = () -> {
            String[] w = r.statusWhen();
            when.setText(w == null ? "" : w[0] + "\n" + w[1]);
        };
        showWhen.run();
        third.addView(statusBox(a, store, r, () -> {
            block.setBackground(entryBox(a, r.status));
            showWhen.run();
            refresh.run();
        }), OvertimePane.weight(a, STATUS_W));
        third.addView(when, OvertimePane.weight(a, WHEN_W));
        return block;
    }

    /**
     * The box around a person's whole entry: Completed lights it up green, Failed (needs resetting) red. Otherwise
     * a clear border of the same width, so the columns stay lined up.
     */
    static GradientDrawable entryBox(Activity a, String status) {
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(Ui.dp(a, 14));
        int stroke = Ui.dp(a, 2.5f);
        Integer shade = Models.Training.shade(status);
        if (shade == null) {
            g.setColor(0x00000000);
            g.setStroke(stroke, 0x00000000);
        } else {
            g.setColor(shade);
            g.setStroke(stroke, Models.Training.COMPLETED.equals(status) ? 0xFF1DB04B : 0xFFE5484D);
        }
        return g;
    }

    /** The course number (filled in from the course, can be typed). */
    private static EditText idBox(Activity a, Store store, Models.Project p, Models.TrainRow r) {
        EditText e = new EditText(a);
        e.setInputType(InputType.TYPE_CLASS_NUMBER);
        e.setSingleLine(true);
        e.setGravity(Gravity.CENTER);
        e.setTextSize(14);  // so "Course #" fits
        e.setTextColor(a.getColor(R.color.text));
        e.setHint("Course #");
        e.setHintTextColor(a.getColor(R.color.grey_light));
        e.setBackgroundResource(R.drawable.bg_cell);
        e.setMinHeight(Ui.dp(a, 44));
        e.setPadding(Ui.dp(a, 4), Ui.dp(a, 8), Ui.dp(a, 4), Ui.dp(a, 8));
        e.setText(r.courseId);
        e.addTextChangedListener(watcher(s -> {
            r.courseId = s.trim();
            rememberNumber(p, r);
            store.save();
        }));
        return e;
    }

    /** A course with no number yet gets the row's number, so picking the course later fills it in. */
    static void rememberNumber(Models.Project p, Models.TrainRow r) {
        String course = r.course.trim();
        if (course.isEmpty() || r.courseId.isEmpty()) return;
        for (Models.TrainCourse c : p.allCourses()) {
            if (c.name.equalsIgnoreCase(course)) {
                if (c.id.isEmpty()) p.rememberCourse(new Models.TrainCourse(r.courseId, course));
                return;
            }
        }
        p.rememberCourse(new Models.TrainCourse(r.courseId, course));
    }

    /**
     * The Course drop-down: "–" (shown as "Course" when closed), the project's courses A to Z, "+ New course…" and
     * "− Remove a course…". Picking one fills its number.
     */
    private static Spinner courseBox(Activity a, Store store, Models.Project p, Models.TrainRow r,
                                     List<Models.TrainCourse> courses, EditText id, Runnable redraw) {
        List<String> items = new ArrayList<>();
        items.add(BLANK);
        boolean listed = false;
        for (Models.TrainCourse c : courses) {
            items.add(c.name);
            if (c.name.equals(r.course)) listed = true;
        }
        if (!r.course.isEmpty() && !listed) items.add(r.course);
        items.add(NEW_COURSE);
        items.add(REMOVE_COURSE);
        String current = r.course.isEmpty() ? BLANK : r.course;
        Spinner sp = new Spinner(a, Spinner.MODE_DROPDOWN);
        ArrayAdapter<String> ad = new ArrayAdapter<String>(a, android.R.layout.simple_spinner_item, items) {
            @Override
            public View getView(int position, View convertView, ViewGroup parent) {
                TextView t = (TextView) super.getView(position, convertView, parent);
                String v = getItem(position);
                if (BLANK.equals(v)) t.setText("Course");
                t.setTextSize(15);
                t.setSingleLine(false);
                t.setMaxLines(2);
                t.setEllipsize(TextUtils.TruncateAt.END);
                t.setGravity(Gravity.CENTER_VERTICAL);
                t.setPadding(Ui.dp(a, 10), Ui.dp(a, 8), Ui.dp(a, 4), Ui.dp(a, 8));
                t.setCompoundDrawablesRelativeWithIntrinsicBounds(0, 0, R.drawable.ic_drop, 0);
                t.setTextColor(BLANK.equals(v) ? a.getColor(R.color.grey_light) : a.getColor(R.color.text));
                return t;
            }

            @Override
            public View getDropDownView(int position, View convertView, ViewGroup parent) {
                TextView t = (TextView) super.getDropDownView(position, convertView, parent);
                String v = getItem(position);
                t.setSingleLine(false);
                t.setTextColor(NEW_COURSE.equals(v) ? a.getColor(R.color.blue) : REMOVE_COURSE.equals(v) ? a.getColor(R.color.red)
                        : BLANK.equals(v) ? a.getColor(R.color.grey_light) : a.getColor(R.color.text));
                return t;
            }
        };
        ad.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);
        sp.setAdapter(ad);
        sp.setBackgroundResource(R.drawable.bg_cell);
        sp.setMinimumHeight(Ui.dp(a, 44));
        int idx = Math.max(0, items.indexOf(current));
        sp.setSelection(idx, false);
        sp.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
            int last = idx;

            @Override
            public void onItemSelected(AdapterView<?> parent, View view, int position, long rowId) {
                if (position == last) return;  // ignore the initial selection
                String v = items.get(position);
                if (NEW_COURSE.equals(v)) {
                    sp.setSelection(last, false);  // stays as it was until a course is added
                    newCourse(a, store, p, r, redraw);
                    return;
                }
                if (REMOVE_COURSE.equals(v)) {
                    sp.setSelection(last, false);
                    removeCourses(a, store, p, redraw);
                    return;
                }
                last = position;
                r.course = BLANK.equals(v) ? "" : v;
                // Its number comes with it.
                for (Models.TrainCourse c : courses) {
                    if (c.name.equals(r.course) && !c.id.isEmpty()) {
                        r.courseId = c.id;
                        id.setText(c.id);
                    }
                }
                store.save();
            }

            @Override
            public void onNothingSelected(AdapterView<?> parent) {}
        });
        return sp;
    }

    /** Takes courses, or just their numbers, out of the Course drop-down. Days that already have them keep them. */
    private static void removeCourses(Activity a, Store store, Models.Project p, Runnable redraw) {
        LinearLayout list = new LinearLayout(a);
        list.setOrientation(LinearLayout.VERTICAL);
        list.setPadding(Ui.dp(a, 22), Ui.dp(a, 8), Ui.dp(a, 12), 0);
        android.widget.ScrollView scroll = new android.widget.ScrollView(a);
        scroll.addView(list, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        Runnable[] fill = new Runnable[1];
        fill[0] = () -> {
            list.removeAllViews();
            List<Models.TrainCourse> all = p.allCourses();
            if (all.isEmpty()) {
                list.addView(OvertimePane.text(a, "No courses in the list.", 15, R.color.text, false));
                return;
            }
            TextView help = OvertimePane.text(a, "Tap \u201CRemove #\u201D to take off just the number, or the bin to take the "
                    + "course out of the list. Days that already have it keep it.", 14, R.color.grey, false);
            help.setPadding(0, 0, 0, Ui.dp(a, 8));
            list.addView(help);
            for (Models.TrainCourse k : all) {
                LinearLayout row = new LinearLayout(a);
                row.setGravity(Gravity.CENTER_VERTICAL);
                TextView name = new TextView(a);
                android.text.SpannableStringBuilder sb = new android.text.SpannableStringBuilder();
                if (!k.id.isEmpty()) {
                    sb.append(k.id).append("  ");
                    sb.setSpan(new android.text.style.StyleSpan(Typeface.BOLD), 0, k.id.length(), android.text.Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
                }
                sb.append(k.name);
                name.setText(sb);
                name.setTextSize(15);
                name.setTextColor(a.getColor(R.color.text));
                row.addView(name, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
                if (!k.id.isEmpty()) {
                    TextView num = OvertimePane.text(a, "Remove #", 15, R.color.blue, true);
                    num.setPadding(Ui.dp(a, 8), Ui.dp(a, 10), Ui.dp(a, 8), Ui.dp(a, 10));
                    num.setBackgroundResource(android.R.drawable.list_selector_background);
                    num.setOnClickListener(v -> {
                        p.removeCourseId(k.name);
                        store.save();
                        fill[0].run();
                    });
                    row.addView(num);
                }
                android.widget.ImageView bin = new android.widget.ImageView(a);
                bin.setImageResource(R.drawable.ic_delete);
                bin.setColorFilter(a.getColor(R.color.red));
                bin.setPadding(Ui.dp(a, 8), Ui.dp(a, 8), Ui.dp(a, 8), Ui.dp(a, 8));
                bin.setBackgroundResource(android.R.drawable.list_selector_background);
                bin.setContentDescription("Remove the course");
                bin.setOnClickListener(v -> Ui.confirm(a, "Remove this course?", "\u201C" + k.name + "\u201D comes out of the Course "
                        + "list. Days that already have it keep it. You can add it again with \u201C+ New course\u2026\u201D.", "Remove", () -> {
                    p.removeCourse(k.name);
                    store.save();
                    fill[0].run();
                }));
                row.addView(bin, new LinearLayout.LayoutParams(Ui.dp(a, 40), Ui.dp(a, 40)));
                LinearLayout.LayoutParams rlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
                rlp.bottomMargin = Ui.dp(a, 6);
                list.addView(row, rlp);
            }
        };
        fill[0].run();
        new MaterialAlertDialogBuilder(a)
                .setTitle("Remove a course")
                .setView(scroll)
                .setPositiveButton("Done", null)
                .setOnDismissListener(d -> redraw.run())
                .show();
    }

    /** Types a new course (name and number); it's added to the project's list and put on r. */
    private static void newCourse(Activity a, Store store, Models.Project p, Models.TrainRow r, Runnable redraw) {
        LinearLayout form = new LinearLayout(a);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setPadding(Ui.dp(a, 22), Ui.dp(a, 8), Ui.dp(a, 22), 0);
        EditText name = new EditText(a);
        name.setHint("Course");
        name.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS);
        name.setSingleLine(true);
        form.addView(name);
        EditText id = new EditText(a);
        id.setHint("Course # (optional)");
        id.setInputType(InputType.TYPE_CLASS_NUMBER);
        id.setSingleLine(true);
        form.addView(id);
        new MaterialAlertDialogBuilder(a)
                .setTitle("New course")
                .setView(form)
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Add", (d, w) -> {
                    String n = name.getText().toString().trim();
                    if (n.isEmpty()) return;
                    p.rememberCourse(new Models.TrainCourse(id.getText().toString().trim(), n));
                    for (Models.TrainCourse c : p.allCourses()) {
                        if (c.name.equalsIgnoreCase(n)) {
                            r.course = c.name;
                            r.courseId = c.id;
                        }
                    }
                    store.save();
                    redraw.run();
                })
                .show();
        name.requestFocus();
    }

    /** The due date: tap for a calendar, long press clears. Red when overdue, amber when due within two weeks. */
    private static TextView dueBox(Activity a, Store store, Models.TrainRow r) {
        TextView t = new TextView(a);
        t.setGravity(Gravity.CENTER);
        t.setTextSize(15);
        t.setSingleLine(true);
        t.setMinHeight(Ui.dp(a, 44));
        t.setPadding(Ui.dp(a, 4), Ui.dp(a, 8), Ui.dp(a, 4), Ui.dp(a, 8));
        t.setContentDescription("Due date");
        showDue(a, t, r);
        t.setOnClickListener(v -> {
            if (!(a instanceof androidx.fragment.app.FragmentActivity)) return;
            DatePick.pick((androidx.fragment.app.FragmentActivity) a, "Due date", Fmt.shortDate(r.due), picked -> {
                java.util.Calendar c = ReportFill.parseDate(picked);
                if (c == null) return;
                r.due = Fmt.iso(c.get(java.util.Calendar.YEAR), c.get(java.util.Calendar.MONTH), c.get(java.util.Calendar.DAY_OF_MONTH));
                store.save();
                showDue(a, t, r);
            });
        });
        t.setOnLongClickListener(v -> {
            if (r.due.isEmpty()) return false;
            r.due = "";
            store.save();
            showDue(a, t, r);
            return true;
        });
        return t;
    }

    private static void showDue(Activity a, TextView t, Models.TrainRow r) {
        String today = Fmt.todayIso();
        boolean over = r.overdue(today), soon = r.dueSoon(today);
        String d = Fmt.shortDate(r.due);
        t.setText(d.isEmpty() ? "Due date" : d);
        t.setTextColor(d.isEmpty() ? a.getColor(R.color.grey_light) : over ? RED : soon ? AMBER : a.getColor(R.color.text));
        t.setTypeface(null, over || soon ? Typeface.BOLD : Typeface.NORMAL);
        t.setBackground(box(a, over ? RED_BG : soon ? AMBER_BG : 0xFFF2F7FD, over ? a.getColor(R.color.red) : a.getColor(R.color.card_stroke)));
        OvertimePane.fitWidth(t, 15f, 9f);
    }

    /** Completed / In progress / Failed / blank (not completed), coloured. */
    private static Spinner statusBox(Activity a, Store store, Models.TrainRow r, Runnable refresh) {
        List<String> items = new ArrayList<>();
        items.add(BLANK);
        java.util.Collections.addAll(items, Models.Training.STATUSES);
        Spinner sp = new Spinner(a, Spinner.MODE_DROPDOWN);
        ArrayAdapter<String> ad = new ArrayAdapter<String>(a, android.R.layout.simple_spinner_item, items) {
            @Override
            public View getView(int position, View convertView, ViewGroup parent) {
                TextView t = (TextView) super.getView(position, convertView, parent);
                style(a, t, getItem(position));
                if (BLANK.equals(getItem(position))) t.setText("Status");  // closed and empty: the box's own name
                t.setGravity(Gravity.CENTER);
                t.setSingleLine(true);
                t.setPadding(Ui.dp(a, 2), Ui.dp(a, 10), Ui.dp(a, 2), Ui.dp(a, 10));
                OvertimePane.fitWidth(t, 15f, 8f);
                return t;
            }

            @Override
            public View getDropDownView(int position, View convertView, ViewGroup parent) {
                TextView t = (TextView) super.getDropDownView(position, convertView, parent);
                style(a, t, getItem(position));
                return t;
            }
        };
        ad.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);
        sp.setAdapter(ad);
        sp.setBackground(statusBg(a, r.status));
        sp.setMinimumHeight(Ui.dp(a, 44));
        int idx = Math.max(0, items.indexOf(r.status.isEmpty() ? BLANK : r.status));
        sp.setSelection(idx, false);
        sp.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
            int last = idx;

            @Override
            public void onItemSelected(AdapterView<?> parent, View view, int position, long rowId) {
                if (position == last) return;  // ignore the initial selection
                last = position;
                String v = items.get(position);
                r.setStatus(BLANK.equals(v) ? "" : v);
                store.save();
                sp.setBackground(statusBg(a, r.status));
                refresh.run();
            }

            @Override
            public void onNothingSelected(AdapterView<?> parent) {}
        });
        return sp;
    }

    /** Completed green, In progress amber, Failed red (bold); anything else plain. */
    private static void style(Activity a, TextView t, String v) {
        boolean done = Models.Training.COMPLETED.equals(v), going = Models.Training.IN_PROGRESS.equals(v);
        boolean failed = Models.Training.FAILED.equals(v);
        t.setTextSize(15);
        t.setTextColor(done ? 0xFF148A3A : going ? AMBER : failed ? RED
                : BLANK.equals(v) ? a.getColor(R.color.grey_light) : a.getColor(R.color.text));
        t.setTypeface(null, done || going || failed ? Typeface.BOLD : Typeface.NORMAL);
    }

    private static GradientDrawable statusBg(Activity a, String status) {
        return Models.Training.COMPLETED.equals(status) ? box(a, 0xFFE3F6EA, 0xFFB5E3C5)
                : Models.Training.IN_PROGRESS.equals(status) ? box(a, AMBER_BG, 0xFFF0D9A8)
                : Models.Training.FAILED.equals(status) ? box(a, RED_BG, 0xFFF4C4C5)
                : box(a, 0xFFF2F7FD, a.getColor(R.color.card_stroke));
    }

    /** A rounded cell like bg_cell, in the given colours. */
    private static GradientDrawable box(Activity a, int fill, int stroke) {
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(Ui.dp(a, 10));
        g.setColor(fill);
        g.setStroke(Math.max(1, Ui.dp(a, 1)), stroke);
        return g;
    }

    /** Paste rows copied from the training spreadsheet. */
    private static void pasteDialog(Activity a, Store store, Models.Project p, Models.Training tr, Runnable redraw) {
        LinearLayout form = new LinearLayout(a);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setPadding(Ui.dp(a, 22), Ui.dp(a, 8), Ui.dp(a, 22), 0);
        TextView help = OvertimePane.text(a, "In your training list, select the rows with the headings (Name, Course, Due Date…) "
                + "and copy them. Paste them here.", 15, R.color.grey, false);
        form.addView(help);
        EditText box = new EditText(a);
        box.setHint("Paste here");
        box.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE);
        box.setSingleLine(false);
        box.setMinLines(4);
        box.setMaxLines(10);
        box.setGravity(Gravity.TOP | Gravity.START);
        box.setHorizontallyScrolling(false);
        LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        blp.topMargin = Ui.dp(a, 8);
        form.addView(box, blp);
        android.widget.ScrollView scroll = new android.widget.ScrollView(a);
        scroll.addView(form, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        new MaterialAlertDialogBuilder(a)
                .setTitle("Paste from Excel")
                .setView(scroll)
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Add rows", (d, w) -> {
                    String message = addRead(p, tr, TrainingImport.parse(box.getText().toString(), p.crew),
                            "No rows found. Copy the rows with their headings and try again.");
                    store.save();
                    redraw.run();
                    Toast.makeText(a, message, Toast.LENGTH_LONG).show();
                })
                .show();
    }

    /**
     * Puts rows read from a paste or a photo on the sheet (remembering their courses, then A to Z) and says what
     * happened; nothing is the message when no rows were read.
     */
    static String addRead(Models.Project p, Models.Training tr, TrainingImport.Paste read, String nothing) {
        if (read.rows.isEmpty()) return nothing;
        for (Models.TrainRow r : read.rows) p.rememberCourse(new Models.TrainCourse(r.courseId, r.course));
        int[] n = TrainingImport.merge(tr, read.rows);
        tr.sortByName();
        List<String> parts = new ArrayList<>();
        if (n[0] > 0) parts.add(Fmt.plural(n[0], "row added", "rows added"));
        if (n[1] > 0) parts.add(Fmt.plural(n[1], "row updated", "rows updated"));
        String more = read.unmatched.isEmpty() ? "" : "\nNot on your crew: " + String.join(", ", read.unmatched) + ".";
        return String.join(", ", parts) + ". Check them over." + more;
    }

    private static TextWatcher watcher(java.util.function.Consumer<String> set) {
        return new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int st, int c, int af) {}
            @Override public void onTextChanged(CharSequence s, int st, int b, int c) {}
            @Override public void afterTextChanged(Editable s) {
                set.accept(s.toString());
            }
        };
    }
}
