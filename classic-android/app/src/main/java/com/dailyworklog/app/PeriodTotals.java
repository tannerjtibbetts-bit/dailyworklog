package com.dailyworklog.app;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/** Totals shared by the whole report and each part of the breakdown. */
abstract class PeriodTotals {
    final List<YearReport.Day> days;
    final List<YearReport.Overtime> overtime;
    final List<YearReport.AttendanceDay> attendance;

    PeriodTotals(List<YearReport.Day> days, List<YearReport.Overtime> overtime, List<YearReport.AttendanceDay> attendance) {
        this.days = days;
        this.overtime = overtime;
        this.attendance = attendance;
    }

    List<YearReport.Day> daysWithFields() {
        List<YearReport.Day> out = new ArrayList<>();
        for (YearReport.Day d : days) if (d.total > 0) out.add(d);
        return out;
    }

    /** The average of each day's completion percent (days with fields only), or null with no such days. */
    Integer averageCompletion() {
        List<YearReport.Day> d = daysWithFields();
        if (d.isEmpty()) return null;
        double sum = 0;
        for (YearReport.Day x : d) sum += x.done * 100.0 / x.total;
        return (int) Math.round(sum / d.size());
    }

    int fieldsDone() {
        int n = 0;
        for (YearReport.Day d : days) n += d.done;
        return n;
    }

    int fieldsTotal() {
        int n = 0;
        for (YearReport.Day d : days) n += d.total;
        return n;
    }

    int carried() {
        int n = 0;
        for (YearReport.Day d : days) n += d.carried;
        return n;
    }

    int unfinished() {
        int n = 0;
        for (YearReport.Day d : days) n += d.unfinished;
        return n;
    }

    int delays() {
        int n = 0;
        for (YearReport.Day d : days) n += d.delays;
        return n;
    }

    int overtimeDays() {
        Set<String> dates = new HashSet<>();
        for (YearReport.Overtime o : overtime) dates.add(o.date);
        return dates.size();
    }

    int overtimePeopleDays() {
        int n = 0;
        for (YearReport.Overtime o : overtime) n += o.people;
        return n;
    }

    /** The average of each day's attendance percent, or null when attendance wasn't taken. */
    Integer averageAttendance() {
        if (attendance.isEmpty()) return null;
        double sum = 0;
        for (YearReport.AttendanceDay d : attendance) sum += d.present * 100.0 / d.answered;
        return (int) Math.round(sum / attendance.size());
    }

    int calledIn() {
        int n = 0;
        for (YearReport.AttendanceDay d : attendance) n += d.calledIn;
        return n;
    }

    int awol() {
        int n = 0;
        for (YearReport.AttendanceDay d : attendance) n += d.awol;
        return n;
    }

    int bookedOff() {
        int n = 0;
        for (YearReport.AttendanceDay d : attendance) n += d.bookedOff;
        return n;
    }

    /** Days in each attendance group, in BAND_LABELS order. */
    int[] bandCounts() {
        int[] out = new int[YearReport.BAND_MIN.length];
        for (YearReport.AttendanceDay d : attendance) {
            int p = d.percent();
            for (int i = 0; i < YearReport.BAND_MIN.length; i++) {
                if (p >= YearReport.BAND_MIN[i]) {
                    out[i]++;
                    break;
                }
            }
        }
        return out;
    }

    boolean isEmpty() {
        return days.isEmpty() && overtime.isEmpty() && attendance.isEmpty();
    }
}
