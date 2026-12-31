package com.dailyworklog.app;

/** The Yearly Report tab: the same cases and numbers as the new app's test/year_report_test.dart. */
public class YearReportTest {
  static Models.DailyLog day(String date, int done, int open, int carried) {
    Models.DailyLog l = new Models.DailyLog(); l.date = date;
    for (int i = 0; i < done; i++) { Models.Task t = new Models.Task(); t.title = "Done " + i; t.done = true; l.tasks.add(t); }
    for (int i = 0; i < open; i++) { Models.Task t = new Models.Task(); t.title = "Open " + i; t.nextShift = i < carried; l.tasks.add(t); }
    return l;
  }

  static Models.DailyLog day(String date) { return day(date, 0, 0, 0); }

  static Models.Task delayed(String title, long at) {
    Models.Task t = new Models.Task(); t.title = title; t.delayed = true; t.delayedAt = at; return t;
  }

  static Models.Attendance att(String... nameStatus) {
    Models.Attendance a = new Models.Attendance();
    for (int i = 0; i < nameStatus.length; i += 2) {
      Models.Attendance.AttRow r = new Models.Attendance.AttRow(); r.name = nameStatus[i]; r.status = nameStatus[i + 1]; a.rows.add(r);
    }
    return a;
  }

  static Models.Overtime.OtRow ot(String name, String fri, String sat, String sun, String confirmed) {
    Models.Overtime.OtRow r = new Models.Overtime.OtRow(); r.name = name; r.fri = fri; r.sat = sat; r.sun = sun; r.confirmed = confirmed; return r;
  }

  static Models.TrainRow row(String name, String id, String course, String status, String at) {
    Models.TrainRow r = new Models.TrainRow(); r.name = name; r.courseId = id; r.course = course; r.status = status; r.statusAt = at; return r;
  }

  static Models.OvertimeDay extra(String date, int people, String note) {
    Models.OvertimeDay d = new Models.OvertimeDay(); d.date = date; d.people = people; d.note = note; return d;
  }

  static String join(java.util.List<?> l) {
    java.util.List<String> o = new java.util.ArrayList<>();
    for (Object x : l) o.add(String.valueOf(x));
    return String.join(",", o);
  }

  public static void main(String[] args) throws Exception {
    // Field completion, carry over, unfinished and delays
    {
      Models.Project p = new Models.Project();
      Models.DailyLog a = day("2026-03-02", 3, 1, 1);  // 75%
      Models.DailyLog b = day("2026-03-03", 1, 1, 0);  // 50%
      Models.DailyLog c = day("2026-03-04");  // no fields: left out of the average
      Models.DailyLog old = day("2025-12-30", 1, 0, 0);
      // The same delay on two days (carried over) counts once; a new delay counts again.
      a.tasks.add(delayed("Crane lift", 1000));
      b.tasks.add(delayed("Crane lift", 1000));
      b.tasks.add(delayed("Scaffold", 2000));
      p.logs.add(b); p.logs.add(a); p.logs.add(c); p.logs.add(old);
      YearReport r = YearReport.of(p, 2026);
      java.util.List<String> dates = new java.util.ArrayList<>(), pcs = new java.util.ArrayList<>();
      for (YearReport.Day d : r.days) { dates.add(d.date); pcs.add(String.valueOf(d.percent())); }
      RichTest.eq(join(dates), "2026-03-02,2026-03-03,2026-03-04", "days in date order, this year only");
      RichTest.eq(join(pcs), "60,25,null", "percent per day (delayed fields are open fields too)");
      RichTest.eq(r.averageCompletion(), 43, "average completion");
      RichTest.eq(r.carried(), 1, "carried over");
      RichTest.eq(r.delays(), 2, "a carried delay counts once");
      RichTest.eq(r.unfinished(), 2 + 3, "left unfinished");
      RichTest.eq(join(YearReport.years(p)), "2026,2025", "years newest first");
      RichTest.eq(join(YearReport.years(new Models.Project(), 2027)), "2027", "no logs: this year");
    }

    // Overtime from the weekend sheets plus days added by hand
    {
      Models.Project p = new Models.Project();
      Models.DailyLog l1 = day("2026-01-07"), l2 = day("2026-01-08");
      // Friday Jan 9: the last sheet of the weekend counts.
      l1.overtime = new Models.Overtime(); l1.overtime.weekOf = "2026-01-09";
      l1.overtime.rows.add(ot("Al", "Yes", "", "", "Yes"));
      l2.overtime = new Models.Overtime(); l2.overtime.weekOf = "2026-01-09";
      l2.overtime.rows.add(ot("Al", "Yes", "Yes", "", "Yes"));
      l2.overtime.rows.add(ot("Bo", "Yes", "", "", "Yes"));
      l2.overtime.rows.add(ot("Cy", "Yes", "", "Yes", "No"));
      p.logs.add(l1); p.logs.add(l2);
      p.year.extraOvertime.add(extra("2026-02-14", 6, "Shutdown"));
      p.year.extraOvertime.add(extra("2025-02-14", 2, ""));
      YearReport r = YearReport.of(p, 2026);
      java.util.List<String> got = new java.util.ArrayList<>();
      for (YearReport.Overtime o : r.overtime) got.add(o.date + " " + o.people + (o.byHand ? " by hand" : ""));
      RichTest.eq(join(got), "2026-01-09 2,2026-01-10 1,2026-02-14 6 by hand", "overtime days");
      RichTest.eq(r.overtimeDays(), 3, "overtime day count");
      RichTest.eq(r.overtimePeopleDays(), 9, "people on overtime, all days added up");
      // A weekend that starts in December of the year before: only its January days count.
      Models.Project q = new Models.Project();
      Models.DailyLog dec = day("2026-12-30");
      dec.overtime = new Models.Overtime(); dec.overtime.weekOf = "2027-01-01";
      dec.overtime.rows.add(ot("Al", "Yes", "Yes", "Yes", "Yes"));
      q.logs.add(dec);
      RichTest.eq(YearReport.of(q, 2027).overtime.size(), 3, "December's sheet counts in the new year");
      RichTest.eq(YearReport.of(q, 2026).overtime.size(), 0, "but not in its own year");
    }

    // Attendance groups, call-ins, AWOL and days booked off per person
    {
      Models.Project p = new Models.Project();
      Models.Attendance[] days = {
          att("Al", "Yes", "Bo", "Late", "Cy", "Step up", "Di", "Left early", "Ed", ""),  // 100%
          att("Al", "Yes", "Bo", "Yes", "Cy", "Yes", "Di", "Yes", "Ed", "Vacation"),  // 80%
          att("Al", "Yes", "Bo", "Yes", "Cy", "Called in", "Di", "Yes", "Ed", "Yes", "Fi", "Yes",
              "Gu", "Off", "Hu", "Yes", "Io", "Yes", "Jo", "AWOL"),  // 70%
          att("Al", "AWOL", "Bo", "Off"),  // 0%
          att("Al", ""),  // nobody answered: not counted
      };
      for (int i = 0; i < days.length; i++) {
        Models.DailyLog l = day("2026-04-0" + (i + 1));
        l.attendance = days[i];
        p.logs.add(l);
      }
      YearReport r = YearReport.of(p, 2026);
      RichTest.eq(r.attendance.size(), 4, "days with attendance taken");
      RichTest.eq(java.util.Arrays.toString(r.bandCounts()), "[1, 1, 1, 0, 0, 1]", "attendance groups");
      RichTest.eq(r.calledIn(), 1, "call-ins");
      RichTest.eq(r.awol(), 2, "AWOL");
      java.util.Map<String, YearReport.Person> byName = new java.util.HashMap<>();
      for (YearReport.Person x : r.people) byName.put(x.name, x);
      RichTest.eq(byName.get("Ed").bookedOff, 1, "Ed booked off once");
      RichTest.eq(byName.get("Bo").bookedOff, 1, "Bo booked off once");
      RichTest.eq(byName.get("Al").awol, 1, "Al AWOL once");
      RichTest.eq(r.bookedOff(), 3, "days booked off");
    }

    // Training grid: each person, each course, the latest status this year
    {
      Models.Project p = new Models.Project();
      Models.DailyLog a = day("2026-05-01");
      a.training = new Models.Training();
      a.training.rows.add(row("Sam", "68033", "GET REFRESHER", "In progress", "2026-05-01T08:00"));
      a.training.rows.add(row("Ann", "", "Fall arrest", "Completed", "2026-04-20T09:00"));
      a.training.rows.add(row("Joe", "6742", "Orange badge", "", ""));
      a.training.rows.add(row("Old", "1", "Last year", "Completed", "2025-11-01T09:00"));
      Models.DailyLog b = day("2026-05-02");
      b.training = new Models.Training();
      b.training.rows.add(row("Sam", "68033", "GET REFRESHER", "Completed", "2026-05-02T10:30"));
      p.logs.add(a); p.logs.add(b);
      YearReport r = YearReport.of(p, 2026);
      RichTest.eq(join(r.trainingPeople), "Ann,Sam", "people with training this year");
      RichTest.eq(join(r.trainingCourses), "68033 GET REFRESHER,Fall arrest", "courses");
      RichTest.eq(YearReport.trainingCell(r.trainRow("Sam", "68033 GET REFRESHER")), "Completed May 2, 2026", "latest status and its date");
      NoteTest.check(r.trainRow("Ann", "68033 GET REFRESHER") == null, "empty cell");
      RichTest.eq(YearReport.trainingCell(null), "", "empty cell text");
    }

    // The tab settings are saved with the project, and nothing is written when unchanged
    {
      Models.Project p = new Models.Project(); p.name = "B44";
      NoteTest.check(!p.toJson().has("yearReport"), "nothing written when unchanged");
      p.year.attendance = false;
      p.year.extraOvertime.add(extra("2026-02-14", 6, ""));
      org.json.JSONObject saved = new org.json.JSONObject(p.toJson().toString());
      NoteTest.check(!saved.getJSONObject("yearReport").getJSONArray("extraOvertime").getJSONObject(0).has("note"), "a blank note isn't written");
      Models.Project back = Models.Project.fromJson(saved);
      NoteTest.check(!back.year.attendance, "attendance untick kept");
      NoteTest.check(back.year.overtime, "overtime still ticked");
      RichTest.eq(back.year.extraOvertime.size(), 1, "one day added");
      RichTest.eq(back.year.extraOvertime.get(0).people, 6, "its people");
      // Unknown values fall back to the defaults, as in the new app.
      org.json.JSONObject odd = new org.json.JSONObject(p.toJson().toString());
      odd.put("yearReport", new org.json.JSONObject("{\"overtime\":\"no\",\"training\":false,\"extraOvertime\":[{\"date\":\"2026-03-01\",\"people\":\"4\"},7]}"));
      Models.Project o = Models.Project.fromJson(odd);
      NoteTest.check(o.year.overtime && o.year.attendance && !o.year.training, "not a true/false: ticked");
      RichTest.eq(o.year.extraOvertime.size(), 1, "only real days read");
      RichTest.eq(o.year.extraOvertime.get(0).people, 4, "people as text");
      odd.put("yearReport", "nonsense");
      NoteTest.check(Models.Project.fromJson(odd).year.isDefault(), "not an object: defaults");
    }

    // Yearly Excel: sections follow the ticks
    {
      Models.Project p = new Models.Project(); p.name = "B44";
      Models.DailyLog l = day("2026-06-01", 2, 2, 1);
      l.attendance = att("Al", "Yes", "Bo", "Called in");
      l.training = new Models.Training();
      l.training.rows.add(row("Al", "68033", "GET", "Completed", "2026-06-01T08:00"));
      p.logs.add(l);
      p.year.extraOvertime.add(extra("2026-06-06", 4, ""));
      p.year.attendance = false;
      java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
      YearXlsx.write(p, YearReport.Period.year(2026), "Tester", 0, bo);
      java.util.Map<String, byte[]> files = DayDocsTest.unzip(bo.toByteArray());
      String wb = new String(files.get("xl/workbook.xml"), "UTF-8");
      java.util.List<String> sheets = new java.util.ArrayList<>();
      java.util.regex.Matcher m = java.util.regex.Pattern.compile("sheet name=\"([^\"]+)\"").matcher(wb);
      while (m.find()) sheets.add(m.group(1));
      RichTest.eq(join(sheets), "Summary,By month,Each day,Overtime,Training", "sheets follow the ticks");
      for (String n : files.keySet()) if (n.endsWith(".xml") || n.endsWith(".rels")) DayDocsTest.xml(new String(files.get(n), "UTF-8"));
      String training = new String(files.get("xl/worksheets/sheet5.xml"), "UTF-8");
      NoteTest.check(training.contains("68033 GET") && training.contains("Completed Jun 1, 2026"), "training grid in the Training sheet");
      String summary = new String(files.get("xl/worksheets/sheet1.xml"), "UTF-8");
      NoteTest.check(summary.contains("Yearly report 2026") && summary.contains("Overtime days") && !summary.contains("Call-ins"), "summary leaves out unticked parts");
      NoteTest.check(summary.contains("<v>50</v>"), "average completion 50%");
      NoteTest.check(new String(files.get("xl/worksheets/sheet4.xml"), "UTF-8").contains("Added by hand"), "overtime day added by hand");
      NoteTest.check(files.containsKey("docProps/core.xml"), "hidden tag");
    }
    // A month or a week: the period, its breakdown and the trends
    {
      Models.Project p = new Models.Project();
      // Mon Mar 2 2026 ... Mon Mar 9, Mon Mar 30 (the week runs into April), and a February day.
      Models.DailyLog[] logs = {
          day("2026-02-16", 1, 1, 0), day("2026-03-02", 4, 0, 0), day("2026-03-05", 2, 2, 0),
          day("2026-03-09", 1, 3, 0), day("2026-03-30", 3, 1, 0), day("2026-04-01", 1, 0, 0)};
      logs[0].attendance = att("Al", "Yes", "Bo", "Yes");
      logs[1].attendance = att("Al", "Called in", "Bo", "Yes");
      logs[2].attendance = att("Al", "Yes", "Bo", "AWOL");
      logs[3].attendance = att("Al", "No", "Bo", "Vacation");
      logs[4].attendance = att("Al", "Called in", "Bo", "Yes");
      p.logs.addAll(java.util.Arrays.asList(logs));

      YearReport m = YearReport.forPeriod(p, YearReport.Period.month(2026, 3));
      RichTest.eq(m.period.title(), "Monthly report March 2026", "month title");
      java.util.List<String> dates = new java.util.ArrayList<>();
      for (YearReport.Day d : m.days) dates.add(d.date);
      RichTest.eq(join(dates), "2026-03-02,2026-03-05,2026-03-09,2026-03-30", "the month's days");
      java.util.List<YearReport.Part> weeks = m.breakdown();
      java.util.List<String> labels = new java.util.ArrayList<>(), done = new java.util.ArrayList<>(), here = new java.util.ArrayList<>();
      for (YearReport.Part w : weeks) { labels.add(w.label); done.add(String.valueOf(w.averageCompletion())); here.add(String.valueOf(w.averageAttendance())); }
      // March 1 is a Sunday: the first week is that one day.
      RichTest.eq(join(labels), "Week of Mar 1,Week of Mar 2,Week of Mar 9,Week of Mar 16,Week of Mar 23,Week of Mar 30", "weeks of the month");
      RichTest.eq(join(done), "null,75,25,null,null,75", "done % per week");
      RichTest.eq(join(here), "null,50,0,null,null,50", "attendance % per week");
      // Al missed two Mondays (Called in, No) and another Monday on Mar 30; Bo was AWOL on a Thursday.
      java.util.Map<String, YearReport.Person> byName = new java.util.HashMap<>();
      for (YearReport.Person x : m.people) byName.put(x.name, x);
      RichTest.eq(java.util.Arrays.toString(byName.get("Al").missedByWeekday), "[3, 0, 0, 0, 0, 0, 0]", "Al's missed Mondays");
      RichTest.eq(java.util.Arrays.toString(byName.get("Bo").missedByWeekday), "[0, 0, 0, 1, 0, 0, 0]", "Bo's missed Thursday");
      RichTest.eq(java.util.Arrays.toString(m.missedByWeekday()), "[3, 0, 0, 1, 0, 0, 0]", "everyone's missed days");
      RichTest.eq(join(m.missedWeekdaysShown()), "0,1,2,3,4", "weekdays shown");
      RichTest.eq(String.join("\n", m.trends()), String.join("\n",
          "Best week for field completion: Week of Mar 2 (75%)",
          "Lowest week for field completion: Week of Mar 9 (25%)",
          "Best week for attendance: Week of Mar 2 (50%)",
          "Lowest week for attendance: Week of Mar 9 (0%)",
          "Most call-ins and AWOL: Week of Mar 2 (2)",
          "Most missed day of the week: Monday (3 of 4 missed days)",
          "Al missed 3 Mondays"), "month trends");

      // The week of Mon Mar 30 runs into April.
      YearReport w = YearReport.forPeriod(p, YearReport.Period.week(java.time.LocalDate.of(2026, 4, 1)));
      RichTest.eq(w.period.title(), "Weekly report Mar 30 \u2013 Apr 5, 2026", "week title");
      dates.clear();
      for (YearReport.Day d : w.days) dates.add(d.date);
      RichTest.eq(join(dates), "2026-03-30,2026-04-01", "the week's days");
      RichTest.eq(w.breakdown().get(0).label, "Mon Mar 30", "first day of the week");
      RichTest.eq(w.breakdown().size(), 7, "seven days");
      RichTest.eq(join(YearReport.weeks(p, 2026)), "2026-03-30,2026-03-09,2026-03-02,2026-02-16", "weeks with logs, newest first");

      // The year by month: months still to come are left out.
      YearReport y = YearReport.forPeriod(p, YearReport.Period.year(2026));
      java.time.LocalDate apr10 = java.time.LocalDate.of(2026, 4, 10);
      labels.clear();
      java.util.List<String> counts = new java.util.ArrayList<>();
      for (YearReport.Part x : y.breakdown(apr10)) { labels.add(x.label); counts.add(String.valueOf(x.days.size())); }
      RichTest.eq(join(labels), "January,February,March,April", "months so far");
      RichTest.eq(join(counts), "0,1,4,1", "days per month");
      RichTest.eq(y.trends(apr10).get(0), "Best month for field completion: April (100%)", "year trend");
      RichTest.eq(YearReport.Period.weekRange(java.time.LocalDate.of(2026, 12, 28), java.time.LocalDate.of(2027, 1, 3)),
          "Dec 28, 2026 \u2013 Jan 3, 2027", "a week across the new year");
      RichTest.eq(YearReport.Period.week(java.time.LocalDate.of(2026, 12, 9)).name(), "Dec 7 \u2013 13, 2026", "a week in one month");

      // The month's Excel: the "By week" sheet after Summary, and missed days on the Attendance sheet.
      java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
      YearXlsx.write(p, m.period, "Tester", 0, bo);
      java.util.Map<String, byte[]> files = DayDocsTest.unzip(bo.toByteArray());
      String wb = new String(files.get("xl/workbook.xml"), "UTF-8");
      NoteTest.check(wb.indexOf("\"Summary\"") < wb.indexOf("\"By week\"") && wb.indexOf("\"By week\"") < wb.indexOf("\"Each day\""), "By week after Summary");
      for (String n : files.keySet()) if (n.endsWith(".xml") || n.endsWith(".rels")) DayDocsTest.xml(new String(files.get(n), "UTF-8"));
      String sum = new String(files.get("xl/worksheets/sheet1.xml"), "UTF-8");
      NoteTest.check(sum.contains("Monthly report March 2026") && sum.contains("Trends") && sum.contains("Al missed 3 Mondays"), "summary with the trends");
      String attSheet = new String(files.get("xl/worksheets/sheet5.xml"), "UTF-8");
      NoteTest.check(attSheet.contains("Missed Mon") && attSheet.contains("Missed in all"), "missed days on the Attendance sheet");
    }
    System.out.println("YEAR REPORT PASS");
  }
}
