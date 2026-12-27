package com.dailyworklog.app;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;

/**
 * The Yearly Report tab: a project's year (or one month, or one week) worked out from its daily logs. Field completion
 * per day and on average, fields carried over or left unfinished, delays, overtime days (from the weekend sheets plus
 * days added by hand), attendance (days at full, 80%, 70%, 60%, 50% and below, call-ins, AWOL, days booked off per
 * person, missed days by weekday) and each person's training as a grid. A year is broken down by month, a month by
 * week and a week by day, with the trends (best and worst) pointed out. Plain Java, the same rules as the new app's
 * year_report.dart.
 */
final class YearReport extends PeriodTotals {

    /** One daily log's numbers. */
    static final class Day {
        final String date;
        final int done, total, carried, unfinished, delays;

        Day(String date, int done, int total, int carried, int unfinished, int delays) {
            this.date = date;
            this.done = done;
            this.total = total;
            this.carried = carried;
            this.unfinished = unfinished;
            this.delays = delays;
        }

        /** Percent of the day's fields completed (0 to 100), or null when the day has no fields. */
        Integer percent() {
            return total == 0 ? null : (int) Math.round(done * 100.0 / total);
        }
    }

    /** A day of overtime: the date and how many people worked it. byHand when added on the Yearly Report tab. */
    static final class Overtime {
        final String date;
        final int people;
        final boolean byHand;
        final String note;

        Overtime(String date, int people, boolean byHand, String note) {
            this.date = date;
            this.people = people;
            this.byHand = byHand;
            this.note = note;
        }
    }

    /** One day's attendance: how many answered, how many were there, and the call-ins, AWOL and days booked off. */
    static final class AttendanceDay {
        final String date;
        final int answered, present, calledIn, awol, bookedOff;

        AttendanceDay(String date, int answered, int present) {
            this(date, answered, present, 0, 0, 0);
        }

        AttendanceDay(String date, int answered, int present, int calledIn, int awol, int bookedOff) {
            this.date = date;
            this.answered = answered;
            this.present = present;
            this.calledIn = calledIn;
            this.awol = awol;
            this.bookedOff = bookedOff;
        }

        int percent() {
            return answered == 0 ? 0 : (int) Math.round(present * 100.0 / answered);
        }
    }

    /** One person's attendance for the period. */
    static final class Person {
        final String name;
        int bookedOff, calledIn, awol;
        /** Days missed (No, Called in or AWOL) on each weekday, Monday first. */
        final int[] missedByWeekday = new int[7];

        Person(String name) {
            this.name = name;
        }

        int missed() {
            int n = 0;
            for (int x : missedByWeekday) n += x;
            return n;
        }
    }

    /** Weekday names, Monday first. */
    static final String[] WEEKDAY_NAMES = {"Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"};
    static final String[] WEEKDAY_SHORT = {"Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"};
    static final String[] MONTH_NAMES = {"January", "February", "March", "April", "May", "June", "July", "August",
            "September", "October", "November", "December"};
    private static final String[] MONTH_SHORT = {"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"};

    /** What the report covers: a year, a month, or a week (Monday to Sunday). */
    static final class Period {
        static final int YEAR = 0, MONTH = 1, WEEK = 2;
        final int kind;
        final LocalDate from, to;

        private Period(int kind, LocalDate from, LocalDate to) {
            this.kind = kind;
            this.from = from;
            this.to = to;
        }

        static Period year(int year) {
            return new Period(YEAR, LocalDate.of(year, 1, 1), LocalDate.of(year, 12, 31));
        }

        /** month is 1 to 12. */
        static Period month(int year, int month) {
            LocalDate a = LocalDate.of(year, month, 1);
            return new Period(MONTH, a, a.withDayOfMonth(a.lengthOfMonth()));
        }

        /** The week (Monday to Sunday) that day is in. */
        static Period week(LocalDate day) {
            LocalDate monday = mondayOf(day);
            return new Period(WEEK, monday, monday.plusDays(6));
        }

        static LocalDate mondayOf(LocalDate d) {
            return d.minusDays(d.getDayOfWeek().getValue() - 1);
        }

        int year() {
            return from.getYear();
        }

        String fromIso() {
            return from.toString();
        }

        String toIso() {
            return to.toString();
        }

        boolean contains(String isoDate) {
            return isoDate.compareTo(fromIso()) >= 0 && isoDate.compareTo(toIso()) <= 0;
        }

        /** "Dec 7 \u2013 13, 2026", "Dec 28, 2026 \u2013 Jan 3, 2027". */
        static String weekRange(LocalDate a, LocalDate b) {
            String left = MONTH_SHORT[a.getMonthValue() - 1] + " " + a.getDayOfMonth();
            if (a.getYear() != b.getYear()) {
                return left + ", " + a.getYear() + " \u2013 " + MONTH_SHORT[b.getMonthValue() - 1] + " " + b.getDayOfMonth() + ", " + b.getYear();
            }
            if (a.getMonthValue() != b.getMonthValue()) {
                return left + " \u2013 " + MONTH_SHORT[b.getMonthValue() - 1] + " " + b.getDayOfMonth() + ", " + b.getYear();
            }
            return left + " \u2013 " + b.getDayOfMonth() + ", " + b.getYear();
        }

        /** "2026", "December 2026", "Dec 7 \u2013 13, 2026". */
        String name() {
            return kind == YEAR ? String.valueOf(year()) : kind == MONTH ? MONTH_NAMES[from.getMonthValue() - 1] + " " + year() : weekRange(from, to);
        }

        /** "Yearly report 2026", "Monthly report December 2026", "Weekly report Dec 7 \u2013 13, 2026". */
        String title() {
            return (kind == YEAR ? "Yearly report " : kind == MONTH ? "Monthly report " : "Weekly report ") + name();
        }

        /** "yearly", "monthly" or "weekly" (for "Export yearly report to PDF"). */
        String reportWord() {
            return kind == YEAR ? "yearly" : kind == MONTH ? "monthly" : "weekly";
        }

        /** "year", "month" or "week". */
        String kindName() {
            return kind == YEAR ? "year" : kind == MONTH ? "month" : "week";
        }

        /** What the breakdown is called and what one part of it is. */
        String breakdownTitle() {
            return kind == YEAR ? "By month" : kind == MONTH ? "By week" : "By day";
        }

        String partWord() {
            return kind == YEAR ? "Month" : kind == MONTH ? "Week" : "Day";
        }

        /** One part of the period: its label and first and last day. */
        static final class Span {
            final String label;
            final LocalDate from, to;

            Span(String label, LocalDate from, LocalDate to) {
                this.label = label;
                this.from = from;
                this.to = to;
            }
        }

        /** The parts, in order: months of the year, weeks (Monday start) touching the month, days of the week. */
        List<Span> parts() {
            List<Span> out = new ArrayList<>();
            if (kind == YEAR) {
                for (int m = 1; m <= 12; m++) {
                    LocalDate a = LocalDate.of(year(), m, 1);
                    out.add(new Span(MONTH_NAMES[m - 1], a, a.withDayOfMonth(a.lengthOfMonth())));
                }
            } else if (kind == MONTH) {
                for (LocalDate d = mondayOf(from); !d.isAfter(to); d = d.plusDays(7)) {
                    LocalDate a = d.isBefore(from) ? from : d;
                    LocalDate e = d.plusDays(6);
                    LocalDate b = e.isAfter(to) ? to : e;
                    // A week cut by the month starts on the 1st.
                    out.add(new Span("Week of " + MONTH_SHORT[a.getMonthValue() - 1] + " " + a.getDayOfMonth(), a, b));
                }
            } else {
                for (int i = 0; i < 7; i++) {
                    LocalDate d = from.plusDays(i);
                    out.add(new Span(WEEKDAY_SHORT[i] + " " + MONTH_SHORT[d.getMonthValue() - 1] + " " + d.getDayOfMonth(), d, d));
                }
            }
            return out;
        }
    }

    /** One part of the breakdown: a month of the year, a week of the month or a day of the week. */
    static final class Part extends PeriodTotals {
        final String label;

        Part(String label, List<Day> days, List<Overtime> overtime, List<AttendanceDay> attendance) {
            super(days, overtime, attendance);
            this.label = label;
        }
    }

    /** The attendance groups, in order: label and the lowest percent in it. */
    static final String[] BAND_LABELS = {"Full attendance (100%)", "80% to 99%", "70% to 79%", "60% to 69%", "50% to 59%", "Under 50%"};
    static final int[] BAND_MIN = {100, 80, 70, 60, 50, 0};

    /** Answers that count as being there. */
    static final Set<String> PRESENT = new HashSet<>(Arrays.asList("Yes", "Late", "Left early", "Step up"));
    /** Answers that count as a day booked off. */
    static final Set<String> BOOKED_OFF = new HashSet<>(Arrays.asList("Vacation", "Off"));
    /** Answers that count as a missed day (booked off doesn't). */
    static final Set<String> MISSED = new HashSet<>(Arrays.asList("No", "Called in", "AWOL"));

    final Models.Project project;
    final Period period;
    final int year;
    final List<Person> people;
    /** Training grid: people (rows), courses (columns, "68033 GET ANNUAL REFRESHER"), and each cell's row. */
    final List<String> trainingPeople;
    final List<String> trainingCourses;
    final Map<String, Map<String, Models.TrainRow>> training;

    private YearReport(Models.Project project, Period period, List<Day> days, List<Overtime> overtime,
                       List<AttendanceDay> attendance, List<Person> people, List<String> trainingPeople,
                       List<String> trainingCourses, Map<String, Map<String, Models.TrainRow>> training) {
        super(days, overtime, attendance);
        this.project = project;
        this.period = period;
        this.year = period.year();
        this.people = people;
        this.trainingPeople = trainingPeople;
        this.trainingCourses = trainingCourses;
        this.training = training;
    }

    /** The years that have daily logs, newest first (this year when there are none). */
    static List<Integer> years(Models.Project p) {
        return years(p, LocalDate.now().getYear());
    }

    static List<Integer> years(Models.Project p, int thisYear) {
        TreeSet<Integer> ys = new TreeSet<>(java.util.Collections.reverseOrder());
        for (Models.DailyLog l : p.logs) {
            if (l.date.length() < 4) continue;
            try {
                ys.add(Integer.parseInt(l.date.substring(0, 4)));
            } catch (NumberFormatException ignored) {
                // not a date
            }
        }
        if (ys.isEmpty()) ys.add(thisYear);
        return new ArrayList<>(ys);
    }

    /** The weeks (their Mondays) of year that have daily logs, newest first. */
    static List<LocalDate> weeks(Models.Project p, int year) {
        TreeSet<LocalDate> out = new TreeSet<>(java.util.Collections.reverseOrder());
        for (Models.DailyLog l : p.logs) {
            LocalDate d = parseDate(l.date);
            if (d == null) continue;
            LocalDate m = Period.mondayOf(d);
            if (m.getYear() == year || m.plusDays(6).getYear() == year) out.add(m);
        }
        return new ArrayList<>(out);
    }

    static YearReport of(Models.Project p, int year) {
        return forPeriod(p, Period.year(year));
    }

    static YearReport forPeriod(Models.Project p, Period period) {
        List<Models.DailyLog> sorted = new ArrayList<>(p.logs);
        sorted.sort((a, b) -> a.date.compareTo(b.date));
        List<Models.DailyLog> logs = new ArrayList<>();
        for (Models.DailyLog l : sorted) if (period.contains(l.date)) logs.add(l);

        // ----- fields -----
        Set<String> seenDelays = new HashSet<>();
        List<Day> days = new ArrayList<>();
        for (Models.DailyLog l : logs) {
            int delays = 0, carried = 0, unfinished = 0;
            for (Models.Task t : l.tasks) {
                if (t.nextShift) carried++;
                if (!t.done) unfinished++;
                if (!t.delayed) continue;
                // A delay carried into the next days keeps when it was marked: count it once.
                String key = t.delayedAt > 0 ? t.title.trim().toLowerCase(Locale.ROOT) + "@" + t.delayedAt : l.id + "/" + t.id;
                if (seenDelays.add(key)) delays++;
            }
            days.add(new Day(l.date, l.doneCount(), l.tasks.size(), carried, unfinished, delays));
        }

        // ----- overtime: each weekend's last sheet, the days confirmed people said Yes to -----
        // The sheet is filled in on weekdays before the weekend, so look at every log, not only those in the period.
        Map<String, Models.Overtime> weekends = new LinkedHashMap<>();
        for (Models.DailyLog l : sorted) {
            Models.Overtime ot = l.overtime;
            if (ot != null && !ot.weekOf.isEmpty()) weekends.put(ot.weekOf, ot);
        }
        List<Overtime> overtime = new ArrayList<>();
        for (Map.Entry<String, Models.Overtime> e : weekends.entrySet()) {
            LocalDate friday = parseDate(e.getKey());
            if (friday == null) continue;
            for (int d = 0; d < 3; d++) {
                String day = friday.plusDays(d).toString();
                if (!period.contains(day)) continue;
                int n = 0;
                for (Models.Overtime.OtRow r : e.getValue().filled()) {
                    String v = d == 0 ? r.fri : d == 1 ? r.sat : r.sun;
                    if (Models.Overtime.YES.equals(r.confirmed) && Models.Overtime.YES.equals(v)) n++;
                }
                if (n > 0) overtime.add(new Overtime(day, n, false, ""));
            }
        }
        for (Models.OvertimeDay x : p.year.extraOvertime) {
            if (period.contains(x.date)) overtime.add(new Overtime(x.date, x.people, true, x.note));
        }
        overtime.sort((a, b) -> a.date.compareTo(b.date));

        // ----- attendance -----
        List<AttendanceDay> attendance = new ArrayList<>();
        Map<String, Person> people = new LinkedHashMap<>();
        for (Models.DailyLog l : logs) {
            Models.Attendance a = l.attendance;
            if (a == null) continue;
            List<Models.Attendance.AttRow> answered = new ArrayList<>();
            for (Models.Attendance.AttRow r : a.filled()) if (!r.status.isEmpty()) answered.add(r);
            if (answered.isEmpty()) continue;
            int present = 0, calledIn = 0, awol = 0, bookedOff = 0;
            for (Models.Attendance.AttRow r : answered) {
                String s = Models.Attendance.renamed(r.status);
                if (PRESENT.contains(s)) present++;
                if ("Called in".equals(s)) calledIn++;
                if ("AWOL".equals(s)) awol++;
                if (BOOKED_OFF.contains(s)) bookedOff++;
            }
            attendance.add(new AttendanceDay(l.date, answered.size(), present, calledIn, awol, bookedOff));
            LocalDate date = parseDate(l.date);
            int weekday = date == null ? 0 : date.getDayOfWeek().getValue() - 1;
            for (Models.Attendance.AttRow r : answered) {
                String s = Models.Attendance.renamed(r.status);
                Person who = people.get(r.name);
                if (who == null) people.put(r.name, who = new Person(r.name));
                if (BOOKED_OFF.contains(s)) who.bookedOff++;
                if ("Called in".equals(s)) who.calledIn++;
                if ("AWOL".equals(s)) who.awol++;
                if (MISSED.contains(s)) who.missedByWeekday[weekday]++;
            }
        }
        List<Person> peopleList = new ArrayList<>(people.values());
        peopleList.sort((a, b) -> a.name.toLowerCase(Locale.ROOT).compareTo(b.name.toLowerCase(Locale.ROOT)));

        // ----- training: each person's latest status for each course in the period -----
        // A status keeps the date it was set, and later days' sheets carry it, so go by that date.
        Map<String, Map<String, Models.TrainRow>> grid = new LinkedHashMap<>();
        Set<String> courses = new LinkedHashSet<>();
        for (Models.DailyLog l : sorted) {
            Models.Training tr = l.training;
            if (tr == null) continue;
            for (Models.TrainRow r : tr.rows) {
                if (r.name.trim().isEmpty() || r.status.isEmpty()) continue;
                if (r.course.trim().isEmpty() && r.courseId.trim().isEmpty()) continue;
                String setOn = r.statusAt.length() >= 10 ? r.statusAt.substring(0, 10) : l.date;
                if (!period.contains(setOn)) continue;
                String course = courseLabel(r);
                courses.add(course);
                Map<String, Models.TrainRow> row = grid.get(r.name.trim());
                if (row == null) grid.put(r.name.trim(), row = new LinkedHashMap<>());
                Models.TrainRow had = row.get(course);
                if (had == null || r.statusAt.compareTo(had.statusAt) >= 0) row.put(course, r);
            }
        }
        List<String> trainingPeople = new ArrayList<>(grid.keySet());
        trainingPeople.sort((a, b) -> a.toLowerCase(Locale.ROOT).compareTo(b.toLowerCase(Locale.ROOT)));
        List<String> trainingCourses = new ArrayList<>(courses);
        trainingCourses.sort((a, b) -> a.toLowerCase(Locale.ROOT).compareTo(b.toLowerCase(Locale.ROOT)));

        return new YearReport(p, period, days, overtime, attendance, peopleList, trainingPeople, trainingCourses, grid);
    }

    /** "68033 GET ANNUAL REFRESHER - CBT", or whichever of the two is filled in. */
    static String courseLabel(Models.TrainRow r) {
        String id = r.courseId.trim(), name = r.course.trim();
        return id.isEmpty() ? name : name.isEmpty() ? id : id + " " + name;
    }

    static LocalDate parseDate(String s) {
        if (s == null || !s.matches("\\d{4}-\\d{2}-\\d{2}.*")) return null;
        try {
            return LocalDate.parse(s.substring(0, 10));
        } catch (RuntimeException e) {
            return null;
        }
    }

    // ----- breakdown and trends -----

    List<Part> breakdown() {
        return breakdown(LocalDate.now());
    }

    /** The period split up: months of a year, weeks of a month, days of a week. Months still to come are left out. */
    List<Part> breakdown(LocalDate now) {
        String today = now.toString();
        List<Part> out = new ArrayList<>();
        for (Period.Span s : period.parts()) {
            String a = s.from.toString(), b = s.to.toString();
            if (period.kind == Period.YEAR && a.compareTo(today) > 0) continue;
            List<Day> ds = new ArrayList<>();
            for (Day d : days) if (d.date.compareTo(a) >= 0 && d.date.compareTo(b) <= 0) ds.add(d);
            List<Overtime> os = new ArrayList<>();
            for (Overtime o : overtime) if (o.date.compareTo(a) >= 0 && o.date.compareTo(b) <= 0) os.add(o);
            List<AttendanceDay> as = new ArrayList<>();
            for (AttendanceDay d : attendance) if (d.date.compareTo(a) >= 0 && d.date.compareTo(b) <= 0) as.add(d);
            out.add(new Part(s.label, ds, os, as));
        }
        return out;
    }

    /** Missed days (No, Called in, AWOL) on each weekday for everyone, Monday first. */
    int[] missedByWeekday() {
        int[] out = new int[7];
        for (Person p : people) for (int i = 0; i < 7; i++) out[i] += p.missedByWeekday[i];
        return out;
    }

    /** The weekdays to show in the missed-days table: Monday to Friday, and Saturday or Sunday if anyone missed one. */
    List<Integer> missedWeekdaysShown() {
        int[] m = missedByWeekday();
        List<Integer> out = new ArrayList<>(Arrays.asList(0, 1, 2, 3, 4));
        if (m[5] > 0) out.add(5);
        if (m[6] > 0) out.add(6);
        return out;
    }

    List<String> trends() {
        return trends(LocalDate.now());
    }

    private interface Pct {
        Integer of(Part x);
    }

    /** The best and worst parts and the most-missed weekday, in plain words. */
    List<String> trends(LocalDate now) {
        List<Part> parts = breakdown(now);
        String word = period.partWord().toLowerCase(Locale.ROOT);
        List<String> out = new ArrayList<>();
        bestWorst(out, parts, word, "field completion", Part::averageCompletion);
        bestWorst(out, parts, word, "attendance", Part::averageAttendance);
        List<Part> absent = new ArrayList<>();
        for (Part x : parts) if (x.calledIn() + x.awol() > 0) absent.add(x);
        absent.sort((a, b) -> Integer.compare(b.calledIn() + b.awol(), a.calledIn() + a.awol()));
        if (!absent.isEmpty() && parts.size() > 1) {
            Part x = absent.get(0);
            out.add("Most call-ins and AWOL: " + x.label + " (" + (x.calledIn() + x.awol()) + ")");
        }
        List<Part> delayed = new ArrayList<>();
        for (Part x : parts) if (x.delays() > 0) delayed.add(x);
        delayed.sort((a, b) -> Integer.compare(b.delays(), a.delays()));
        if (!delayed.isEmpty() && parts.size() > 1) {
            out.add("Most delays: " + delayed.get(0).label + " (" + delayed.get(0).delays() + ")");
        }
        int[] miss = missedByWeekday();
        int total = 0;
        for (int n : miss) total += n;
        if (total > 0 && period.kind != Period.WEEK) {
            int top = 0;
            for (int i = 1; i < 7; i++) if (miss[i] > miss[top]) top = i;
            out.add("Most missed day of the week: " + WEEKDAY_NAMES[top] + " (" + miss[top] + " of " + total + " missed days)");
            Person who = null;
            int whoDay = 0;
            for (Person p : people) {
                for (int i = 0; i < 7; i++) {
                    if (who == null || p.missedByWeekday[i] > who.missedByWeekday[whoDay]) {
                        who = p;
                        whoDay = i;
                    }
                }
            }
            if (who != null && who.missedByWeekday[whoDay] >= 2) {
                out.add(who.name + " missed " + who.missedByWeekday[whoDay] + " " + WEEKDAY_NAMES[whoDay] + "s");
            }
        }
        return out;
    }

    private static void bestWorst(List<String> out, List<Part> parts, String word, String what, Pct f) {
        List<Part> have = new ArrayList<>();
        for (Part x : parts) if (f.of(x) != null) have.add(x);
        if (have.size() < 2) return;
        have.sort((a, b) -> Integer.compare(f.of(b), f.of(a)));
        Part best = have.get(0), worst = have.get(have.size() - 1);
        if (f.of(best).equals(f.of(worst))) return;
        out.add("Best " + word + " for " + what + ": " + best.label + " (" + f.of(best) + "%)");
        out.add("Lowest " + word + " for " + what + ": " + worst.label + " (" + f.of(worst) + "%)");
    }

    /** The training cell of a person and a course (null when none). */
    Models.TrainRow trainRow(String who, String course) {
        Map<String, Models.TrainRow> row = training.get(who);
        return row == null ? null : row.get(course);
    }

    /** What a training cell says: "Completed Mar 4, 2026" (or just the status when there's no date). */
    static String trainingCell(Models.TrainRow r) {
        if (r == null) return "";
        String[] w = r.statusWhen();
        String date = w != null ? w[0] : r.status.isEmpty() || r.statusAt.length() < 10 ? "" : Fmt.shortDate(r.statusAt.substring(0, 10));
        return date.isEmpty() ? r.status : r.status + " " + date;
    }
}
