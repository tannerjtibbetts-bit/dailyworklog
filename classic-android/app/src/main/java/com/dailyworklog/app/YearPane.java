package com.dailyworklog.app;

import android.app.Activity;
import android.app.DatePickerDialog;
import android.graphics.Typeface;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.Spinner;
import android.widget.TableLayout;
import android.widget.TableRow;
import android.widget.TextView;
import android.widget.Toast;

import androidx.appcompat.app.AlertDialog;

import com.google.android.material.dialog.MaterialAlertDialogBuilder;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.List;

/**
 * The Yearly Report tab: the project's year, month or week at a glance, worked out from the daily logs (see
 * YearReport), with the trends and a breakdown by month, week or day. Fields always show; Overtime, Attendance and
 * Training can each be left out of the report. Overtime days can be added by hand. Export makes a PDF or an Excel file.
 */
final class YearPane {
    private static final int GREEN = 0xFF1DB04B, RED = 0xFFE5484D, AMBER = 0xFFA15C00;

    private final Activity a;
    private final Store store;
    private final Models.Project p;
    /** The year picked (null: the newest year with logs). */
    private Integer year;
    /** Year, Month or Week (YearReport.Period.YEAR, MONTH or WEEK). */
    private int kind = YearReport.Period.YEAR;
    /** The month picked (1 to 12) and the week picked (its Monday; null: the newest week with logs). */
    private int month = LocalDate.now().getMonthValue();
    private LocalDate week;
    /** Whether "Each day" and "Each overtime day" are open. */
    private boolean daysOpen, overtimeOpen;

    YearPane(Activity a, Store store, Models.Project p) {
        this.a = a;
        this.store = store;
        this.p = p;
    }

    /** The year shown: the one picked, or the newest that has logs. */
    int year() {
        List<Integer> years = YearReport.years(p);
        return year != null && years.contains(year) ? year : years.get(0);
    }

    /** The week shown (its Monday): the one picked, or the newest of the year that has logs. */
    private LocalDate week(int y, List<LocalDate> weeks) {
        if (week != null && weeks.contains(week)) return week;
        if (!weeks.isEmpty()) return weeks.get(0);
        LocalDate now = LocalDate.now();
        LocalDate day;
        try {
            day = LocalDate.of(y, now.getMonthValue(), now.getDayOfMonth());
        } catch (java.time.DateTimeException e) {
            day = LocalDate.of(y, now.getMonthValue(), 28);  // Feb 29 in a year without one
        }
        return YearReport.Period.mondayOf(day);
    }

    interface Picked {
        void on(int position);
    }

    /** A dropdown of labels; picking one (not the one shown) calls picked and redraws. */
    private Spinner dropdown(List<String> labels, int selected, LinearLayout box, Picked picked) {
        Spinner pick = new Spinner(a, Spinner.MODE_DROPDOWN);
        ArrayAdapter<String> ad = new ArrayAdapter<String>(a, android.R.layout.simple_spinner_item, labels) {
            @Override
            public View getView(int position, View convertView, ViewGroup parent) {
                TextView t = (TextView) super.getView(position, convertView, parent);
                t.setTextSize(18);
                t.setTypeface(null, Typeface.BOLD);
                t.setTextColor(a.getColor(R.color.deep_blue));
                return t;
            }
        };
        ad.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);
        pick.setAdapter(ad);
        int idx = Math.max(0, selected);
        pick.setSelection(idx, false);
        pick.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
            @Override
            public void onItemSelected(AdapterView<?> parent, View view, int position, long id) {
                if (position == idx) return;  // the initial selection
                picked.on(position);
                render(box);
            }

            @Override
            public void onNothingSelected(AdapterView<?> parent) {}
        });
        return pick;
    }

    void render(LinearLayout box) {
        // Redrawing must not jump the screen back to the top.
        View parent = (View) box.getParent();
        final int scrollY = parent.getScrollY();
        box.removeAllViews();
        parent.post(() -> parent.scrollTo(0, scrollY));

        List<Integer> years = YearReport.years(p);
        int y = year();
        List<LocalDate> weeks = YearReport.weeks(p, y);
        LocalDate wk = week(y, weeks);
        YearReport.Period period = kind == YearReport.Period.MONTH ? YearReport.Period.month(y, month)
                : kind == YearReport.Period.WEEK ? YearReport.Period.week(wk) : YearReport.Period.year(y);
        YearReport r = YearReport.forPeriod(p, period);
        Models.YearSettings settings = p.year;

        // Year / Month / Week, then Export
        LinearLayout top = new LinearLayout(a);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.setPadding(0, 0, 0, Ui.dp(a, 6));
        String[] kinds = {"Year", "Month", "Week"};
        for (int k = 0; k < kinds.length; k++) {
            final int kk = k;
            TextView b = text(kinds[k], 15, k == kind ? 0xFFFFFFFF : a.getColor(R.color.text), true);
            b.setGravity(Gravity.CENTER);
            b.setBackgroundResource(k == kind ? R.drawable.bg_pill_on : R.drawable.bg_pill_off);
            b.setPadding(Ui.dp(a, 6), Ui.dp(a, 9), Ui.dp(a, 6), Ui.dp(a, 9));
            b.setOnClickListener(v -> {
                if (kind == kk) return;
                kind = kk;
                render(box);
            });
            LinearLayout.LayoutParams blp = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f);
            if (k > 0) blp.setMarginStart(Ui.dp(a, 4));
            top.addView(b, blp);
        }
        TextView export = text("Export", 15, a.getColor(R.color.deep_blue), true);
        export.setBackgroundResource(R.drawable.bg_chip_sky);
        export.setPadding(Ui.dp(a, 16), Ui.dp(a, 9), Ui.dp(a, 16), Ui.dp(a, 9));
        export.setContentDescription("Export the " + period.reportWord() + " report to PDF or Excel");
        export.setOnClickListener(v -> export(period));
        LinearLayout.LayoutParams xlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        xlp.setMarginStart(Ui.dp(a, 10));
        top.addView(export, xlp);
        box.addView(top);

        // The year, and the month or the week
        LinearLayout picks = new LinearLayout(a);
        picks.setGravity(Gravity.CENTER_VERTICAL);
        picks.setPadding(0, 0, 0, Ui.dp(a, 8));
        List<String> yearLabels = new ArrayList<>();
        for (int x : years) yearLabels.add(String.valueOf(x));
        picks.addView(dropdown(yearLabels, years.indexOf(y), box, i -> year = years.get(i)));
        LinearLayout.LayoutParams slp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        slp.setMarginStart(Ui.dp(a, 16));
        if (kind == YearReport.Period.MONTH) {
            picks.addView(dropdown(java.util.Arrays.asList(YearReport.MONTH_NAMES), month - 1, box, i -> month = i + 1), slp);
        } else if (kind == YearReport.Period.WEEK) {
            List<LocalDate> shown = weeks.isEmpty() ? java.util.Collections.singletonList(wk) : weeks;
            List<String> labels = new ArrayList<>();
            for (LocalDate w : shown) labels.add(YearReport.Period.weekRange(w, w.plusDays(6)));
            picks.addView(dropdown(labels, shown.indexOf(wk), box, i -> week = shown.get(i)), slp);
        }
        box.addView(picks);

        // ----- Trends -----
        List<String> trends = r.trends();
        if (!trends.isEmpty()) {
            LinearLayout tc = card("Trends", null, null);
            box.addView(tc);
            for (String t : trends) {
                LinearLayout line = new LinearLayout(a);
                line.setPadding(0, Ui.dp(a, 3), 0, Ui.dp(a, 3));
                line.addView(text("\u2022  ", 16, a.getColor(R.color.navy), false));
                line.addView(text(t, 16, a.getColor(R.color.text), false), new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
                tc.addView(line);
            }
        }

        // ----- By month / By week / By day -----
        if (!r.isEmpty()) {
            LinearLayout bc = card(period.breakdownTitle(), null, null);
            box.addView(bc);
            List<String> head = new ArrayList<>(java.util.Arrays.asList(period.partWord(), "Days", "Done %", "Carried", "Delays"));
            if (settings.overtime) head.add("OT days");
            if (settings.attendance) head.addAll(java.util.Arrays.asList("Attend. %", "Call-ins", "AWOL"));
            List<String[]> rows = new ArrayList<>();
            for (YearReport.Part x : r.breakdown()) {
                List<String> row = new ArrayList<>();
                row.add(x.label);
                row.add(String.valueOf(x.days.size()));
                row.add(x.averageCompletion() == null ? "\u2013" : x.averageCompletion() + "%");
                row.add(String.valueOf(x.carried()));
                row.add(String.valueOf(x.delays()));
                if (settings.overtime) row.add(String.valueOf(x.overtimeDays()));
                if (settings.attendance) {
                    row.add(x.averageAttendance() == null ? "\u2013" : x.averageAttendance() + "%");
                    row.add(String.valueOf(x.calledIn()));
                    row.add(String.valueOf(x.awol()));
                }
                rows.add(row.toArray(new String[0]));
            }
            bc.addView(table(head.toArray(new String[0]), rows));
        }

        // ----- Fields -----
        Integer avg = r.averageCompletion();
        LinearLayout fields = card("Fields", null, null);
        box.addView(fields);
        fields.addView(stat("Days logged", String.valueOf(r.days.size()), 0));
        fields.addView(stat("Average completion per day", avg == null ? "\u2013" : avg + "%",
                avg == null ? 0 : avg >= 80 ? GREEN : avg >= 50 ? 0 : RED));
        fields.addView(stat("Fields completed", r.fieldsDone() + " of " + r.fieldsTotal(), 0));
        fields.addView(stat("Carried over to the next day", String.valueOf(r.carried()), 0));
        fields.addView(stat("Left unfinished", String.valueOf(r.unfinished()), 0));
        fields.addView(stat("Delays recorded", String.valueOf(r.delays()), 0));
        if (!r.days.isEmpty()) {
            List<String[]> rows = new ArrayList<>();
            for (YearReport.Day d : r.days) {
                Integer pc = d.percent();
                rows.add(new String[]{Fmt.longDay(d.date), d.done + "/" + d.total, pc == null ? "\u2013" : pc + "%",
                        String.valueOf(d.carried), String.valueOf(d.delays)});
            }
            View table = table(new String[]{"Day", "Completed", "%", "Carried over", "Delays"}, rows);
            fields.addView(expander("Each day", daysOpen, open -> daysOpen = open, table));
            fields.addView(table);
        }

        // ----- Overtime -----
        LinearLayout ot = card("Overtime", settings.overtime, on -> {
            settings.overtime = on;
            store.save();
            render(box);
        });
        box.addView(ot);
        if (settings.overtime) {
            ot.addView(stat("Overtime days", String.valueOf(r.overtimeDays()), 0));
            ot.addView(stat("People on overtime (all days added up)", String.valueOf(r.overtimePeopleDays()), 0));
            if (!r.overtime.isEmpty()) {
                LinearLayout list = new LinearLayout(a);
                list.setOrientation(LinearLayout.VERTICAL);
                for (YearReport.Overtime o : r.overtime) {
                    LinearLayout line = new LinearLayout(a);
                    line.setGravity(Gravity.CENTER_VERTICAL);
                    line.setMinimumHeight(Ui.dp(a, 40));
                    TextView t = text(Fmt.longDay(o.date) + " \u00B7 " + Fmt.plural(o.people, "person", "people")
                            + (o.byHand ? " \u00B7 added by hand" : "") + (o.note.isEmpty() ? "" : " \u00B7 " + o.note),
                            14, a.getColor(R.color.text), false);
                    line.addView(t, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
                    if (o.byHand) {
                        TextView x = text("\u2715", 18, a.getColor(R.color.grey), false);
                        x.setGravity(Gravity.CENTER);
                        x.setContentDescription("Remove");
                        x.setBackgroundResource(android.R.drawable.list_selector_background);
                        x.setOnClickListener(v -> removeOvertime(o, box));
                        line.addView(x, new LinearLayout.LayoutParams(Ui.dp(a, 44), Ui.dp(a, 44)));
                    }
                    list.addView(line);
                }
                ot.addView(expander("Each overtime day", overtimeOpen, open -> overtimeOpen = open, list));
                ot.addView(list);
            } else {
                TextView none = text("No overtime yet. Days come from each weekend's Overtime sheet (confirmed people who said Yes).",
                        14, a.getColor(R.color.grey), false);
                none.setPadding(0, Ui.dp(a, 6), 0, 0);
                ot.addView(none);
            }
            TextView add = text("+  Add an overtime day", 16, a.getColor(R.color.blue), false);
            add.setPadding(0, Ui.dp(a, 12), Ui.dp(a, 8), Ui.dp(a, 6));
            add.setBackgroundResource(android.R.drawable.list_selector_background);
            add.setOnClickListener(v -> addOvertime(period, box));
            ot.addView(add);
        }

        // ----- Attendance -----
        LinearLayout att = card("Attendance", settings.attendance, on -> {
            settings.attendance = on;
            store.save();
            render(box);
        });
        box.addView(att);
        if (settings.attendance) {
            int[] bands = r.bandCounts();
            att.addView(stat("Days with attendance taken", String.valueOf(r.attendance.size()), 0));
            for (int i = 0; i < bands.length; i++) {
                att.addView(stat(YearReport.BAND_LABELS[i], Fmt.plural(bands[i], "day", "days"), i == 0 && bands[i] > 0 ? GREEN : 0));
            }
            View div = new View(a);
            div.setBackgroundColor(a.getColor(R.color.divider));
            LinearLayout.LayoutParams dlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, Ui.dp(a, 1));
            dlp.setMargins(0, Ui.dp(a, 6), 0, Ui.dp(a, 6));
            att.addView(div, dlp);
            att.addView(stat("Call-ins", String.valueOf(r.calledIn()), 0));
            att.addView(stat("AWOL", String.valueOf(r.awol()), r.awol() > 0 ? RED : 0));
            att.addView(stat("Days booked off (Vacation or Off)", String.valueOf(r.bookedOff()), 0));
            if (!r.people.isEmpty()) {
                List<String[]> rows = new ArrayList<>();
                for (YearReport.Person x : r.people) {
                    rows.add(new String[]{x.name, String.valueOf(x.bookedOff), String.valueOf(x.calledIn), String.valueOf(x.awol)});
                }
                View table = table(new String[]{"Name", "Booked off", "Call-ins", "AWOL"}, rows);
                LinearLayout.LayoutParams tlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
                tlp.topMargin = Ui.dp(a, 8);
                att.addView(table, tlp);
            }
            List<YearReport.Person> missed = new ArrayList<>();
            for (YearReport.Person x : r.people) if (x.missed() > 0) missed.add(x);
            if (!missed.isEmpty()) {
                TextView mt = text("Days missed by weekday", 17, a.getColor(R.color.navy), true);
                mt.setPadding(0, Ui.dp(a, 14), 0, Ui.dp(a, 6));
                att.addView(mt);
                List<Integer> ds = r.missedWeekdaysShown();
                int[] all = r.missedByWeekday();
                String[] head = new String[ds.size() + 2];
                head[0] = "Name";
                for (int i = 0; i < ds.size(); i++) head[i + 1] = YearReport.WEEKDAY_SHORT[ds.get(i)];
                head[head.length - 1] = "Total";
                List<String[]> rows = new ArrayList<>();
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
                att.addView(table(head, rows));
                TextView mn = text("Missed: No, Called in or AWOL. Vacation and Off are booked off, not missed.", 14, a.getColor(R.color.grey), false);
                mn.setPadding(0, Ui.dp(a, 4), 0, 0);
                att.addView(mn);
            }
            TextView note = text("Counted as there: Yes, Late, Left early and Step up.", 14, a.getColor(R.color.grey), false);
            note.setPadding(0, Ui.dp(a, 6), 0, 0);
            att.addView(note);
        }

        // ----- Training -----
        LinearLayout tr = card("Training", settings.training, on -> {
            settings.training = on;
            store.save();
            render(box);
        });
        box.addView(tr);
        if (settings.training) {
            if (r.trainingPeople.isEmpty()) {
                tr.addView(text("No training marked Completed, In progress or Failed in this " + period.kindName() + ".", 14, a.getColor(R.color.grey), false));
            } else {
                String[] head = new String[1 + r.trainingCourses.size()];
                head[0] = "Name";
                for (int i = 0; i < r.trainingCourses.size(); i++) head[i + 1] = r.trainingCourses.get(i);
                List<String[]> rows = new ArrayList<>();
                for (String who : r.trainingPeople) {
                    String[] row = new String[head.length];
                    row[0] = who;
                    for (int i = 0; i < r.trainingCourses.size(); i++) row[i + 1] = YearReport.trainingCell(r.trainRow(who, r.trainingCourses.get(i)));
                    rows.add(row);
                }
                tr.addView(table(head, rows));
            }
        }
    }

    private void export(YearReport.Period period) {
        List<Ui.SheetItem> items = new ArrayList<>();
        String word = period.reportWord();
        if (a instanceof LogsActivity) {
            LogsActivity la = (LogsActivity) a;
            items.add(new Ui.SheetItem(R.drawable.ic_pdf, "Export " + word + " report to PDF", () -> la.exportYear(period, false)));
            items.add(new Ui.SheetItem(R.drawable.ic_template, "Export " + word + " report to Excel", () -> la.exportYear(period, true)));
        }
        Ui.menu(a, period.title(), items);
    }

    /** "Add an overtime day": the date (in the year, month or week shown), how many people, and a note. */
    private void addOvertime(YearReport.Period period, LinearLayout box) {
        LocalDate today = LocalDate.now();
        LocalDate start = today.isBefore(period.from) ? period.from : today.isAfter(period.to) ? period.to : today;
        // month 0-based, as DatePicker gives it
        final int[] date = {start.getYear(), start.getMonthValue() - 1, start.getDayOfMonth()};

        LinearLayout form = new LinearLayout(a);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setPadding(Ui.dp(a, 22), Ui.dp(a, 8), Ui.dp(a, 22), 0);
        TextView day = text(Fmt.longDay(Fmt.iso(date[0], date[1], date[2])), 16, a.getColor(R.color.deep_blue), true);
        day.setCompoundDrawablesRelativeWithIntrinsicBounds(R.drawable.ic_calendar, 0, 0, 0);
        day.setCompoundDrawablePadding(Ui.dp(a, 10));
        day.setGravity(Gravity.CENTER_VERTICAL);
        day.setBackgroundResource(R.drawable.bg_chip_outline);
        day.setPadding(Ui.dp(a, 14), Ui.dp(a, 10), Ui.dp(a, 14), Ui.dp(a, 10));
        day.setContentDescription("Pick the date");
        day.setOnClickListener(v -> {
            DatePickerDialog d = new DatePickerDialog(a, (view, yy, mm, dd) -> {
                date[0] = yy;
                date[1] = mm;
                date[2] = dd;
                day.setText(Fmt.longDay(Fmt.iso(yy, mm, dd)));
            }, date[0], date[1], date[2]);
            Calendar from = Calendar.getInstance(), to = Calendar.getInstance();
            from.clear();
            from.set(period.from.getYear(), period.from.getMonthValue() - 1, period.from.getDayOfMonth());
            to.clear();
            to.set(period.to.getYear(), period.to.getMonthValue() - 1, period.to.getDayOfMonth(), 23, 59, 59);
            d.getDatePicker().setMinDate(from.getTimeInMillis());
            d.getDatePicker().setMaxDate(to.getTimeInMillis());
            d.show();
        });
        form.addView(day, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        EditText people = new EditText(a);
        people.setHint("How many people");
        people.setInputType(InputType.TYPE_CLASS_NUMBER);
        people.setSingleLine(true);
        LinearLayout.LayoutParams elp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        elp.topMargin = Ui.dp(a, 12);
        form.addView(people, elp);
        EditText note = new EditText(a);
        note.setHint("Note (optional)");
        note.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        note.setSingleLine(true);
        form.addView(note);

        AlertDialog d = new MaterialAlertDialogBuilder(a)
                .setTitle("Add an overtime day")
                .setView(form)
                .setPositiveButton("Add", (x, w) -> {
                    int n;
                    try {
                        n = Integer.parseInt(people.getText().toString().trim());
                    } catch (NumberFormatException e) {
                        n = 0;
                    }
                    if (n <= 0) {
                        Toast.makeText(a, "Type how many people worked that day", Toast.LENGTH_LONG).show();
                        return;
                    }
                    Models.OvertimeDay o = new Models.OvertimeDay();
                    o.date = Fmt.iso(date[0], date[1], date[2]);
                    o.people = n;
                    o.note = note.getText().toString().trim();
                    p.year.extraOvertime.add(o);
                    store.save();
                    render(box);
                })
                .setNegativeButton("Cancel", null)
                .create();
        if (d.getWindow() != null) d.getWindow().setSoftInputMode(android.view.WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE);
        d.show();
        people.requestFocus();
    }

    private void removeOvertime(YearReport.Overtime o, LinearLayout box) {
        Ui.confirm(a, "Remove this overtime day?", Fmt.longDay(o.date) + ": " + Fmt.plural(o.people, "person", "people"), "Remove", () -> {
            p.year.extraOvertime.removeIf(x -> x.date.equals(o.date) && x.people == o.people && x.note.equals(o.note));
            store.save();
            render(box);
        });
    }

    // ----- pieces -----

    interface Toggle {
        void set(boolean on);
    }

    /** A white card with its title and, for parts that can be left out, "Include in the yearly report". */
    private LinearLayout card(String title, Boolean include, Toggle onInclude) {
        LinearLayout card = new LinearLayout(a);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setBackgroundResource(R.drawable.bg_card);
        card.setPadding(Ui.dp(a, 18), Ui.dp(a, 14), Ui.dp(a, 18), Ui.dp(a, 14));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.bottomMargin = Ui.dp(a, 14);
        card.setLayoutParams(lp);
        card.addView(text(title, 20, a.getColor(R.color.navy), true));
        if (include != null) {
            CheckBox cb = new CheckBox(a);
            cb.setText("Include in the yearly report");
            cb.setTextSize(16);
            cb.setChecked(include);
            cb.setOnCheckedChangeListener((b, on) -> onInclude.set(on));
            LinearLayout.LayoutParams clp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            clp.setMargins(-Ui.dp(a, 6), Ui.dp(a, 4), 0, 0);
            card.addView(cb, clp);
        }
        View gap = new View(a);
        card.addView(gap, new LinearLayout.LayoutParams(1, Ui.dp(a, 6)));
        return card;
    }

    /** A label on the left and its number on the right (color 0: the usual text colour). */
    private View stat(String label, String value, int color) {
        LinearLayout row = new LinearLayout(a);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, Ui.dp(a, 4), 0, Ui.dp(a, 4));
        row.addView(text(label, 16, a.getColor(R.color.text), false), new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        TextView v = text(value, 18, color == 0 ? a.getColor(R.color.text) : color, true);
        LinearLayout.LayoutParams vlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        vlp.setMarginStart(Ui.dp(a, 10));
        row.addView(v, vlp);
        return row;
    }

    /** A blue line ("Each day ▾") that opens and closes what's under it. */
    private View expander(String label, boolean open, Toggle remember, View content) {
        TextView t = text("", 16, a.getColor(R.color.blue), false);
        t.setPadding(0, Ui.dp(a, 12), 0, Ui.dp(a, 12));
        t.setBackgroundResource(android.R.drawable.list_selector_background);
        final boolean[] on = {open};
        Runnable show = () -> {
            t.setText(label + (on[0] ? "  \u25B4" : "  \u25BE"));
            content.setVisibility(on[0] ? View.VISIBLE : View.GONE);
        };
        show.run();
        t.setOnClickListener(v -> {
            on[0] = !on[0];
            remember.set(on[0]);
            show.run();
        });
        return t;
    }

    /** A table with a pale blue heading row that slides sideways when it's wider than the screen. */
    private View table(String[] head, List<String[]> rows) {
        TableLayout t = new TableLayout(a);
        TableRow hr = new TableRow(a);
        hr.setBackgroundColor(a.getColor(R.color.sky));
        for (String h : head) hr.addView(cell(h, true));
        t.addView(hr);
        for (String[] row : rows) {
            View div = new View(a);
            div.setBackgroundColor(a.getColor(R.color.divider));
            t.addView(div, new TableLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, Ui.dp(a, 1)));
            TableRow tr = new TableRow(a);
            for (String c : row) tr.addView(cell(c, false));
            t.addView(tr);
        }
        HorizontalScrollView sideways = new HorizontalScrollView(a);
        sideways.addView(t);
        return sideways;
    }

    private TextView cell(String s, boolean heading) {
        int color = heading ? a.getColor(R.color.navy)
                : s.startsWith(Models.Training.COMPLETED) ? GREEN
                : s.startsWith(Models.Training.IN_PROGRESS) ? AMBER
                : s.startsWith(Models.Training.FAILED) ? RED : a.getColor(R.color.text);
        boolean bold = heading || color != a.getColor(R.color.text);
        TextView t = text(s, 14, color, bold);
        t.setPadding(Ui.dp(a, 8), Ui.dp(a, heading ? 8 : 7), Ui.dp(a, 12), Ui.dp(a, heading ? 8 : 7));
        return t;
    }

    private TextView text(String s, int sp, int color, boolean bold) {
        TextView t = new TextView(a);
        t.setText(s);
        t.setTextSize(sp);
        t.setTextColor(color);
        if (bold) t.setTypeface(null, Typeface.BOLD);
        return t;
    }
}
