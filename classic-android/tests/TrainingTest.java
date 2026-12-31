package com.dailyworklog.app;

/** The Training sheet: paste parsing, merge, sort, due dates, each day's copy, saving and the Excel files. */
public class TrainingTest {
  /** Rows as copied from the training list in Excel (tabs between cells). */
  static final String PASTED = "Name\tStatus\tCourse ID\tcoures\tDue Date\tnew status\n"
      + "BRENNAN\tREQUAL PENDING\t68033\tGET ANNUAL REFRESHER - CBT\t2026-11-27\t\n"
      + "BRENNAN\tREQUAL PENDING\t6742\tORANGE BADGE REQUAL/REFRESHER - CBT\t2026-12-18\tCompleted\n"
      + "HAMILTON\tREQUAL PENDING\t65407\tFME WORKER/MONITOR REQUAL - CBT\t2027-02-06\tin progress\n"
      + "HOEFNAGELS VAN DAMME\tREQUAL PENDING\t6742\tORANGE BADGE REQUAL/REFRESHER - CBT\t2026-12-18\t\n";

  static java.util.List<String> list(String... s) { return java.util.Arrays.asList(s); }

  static String names(java.util.List<Models.TrainRow> rows) {
    java.util.List<String> o = new java.util.ArrayList<>();
    for (Models.TrainRow r : rows) o.add(r.name);
    return String.join(",", o);
  }

  public static void main(String[] a) throws Exception {
    // Paste from the training list: columns by heading, surnames matched to the crew.
    TrainingImport.Paste read = TrainingImport.parse(PASTED, list("Dan Brennan", "Sam Hamilton", "Joe Hamilton-Smith"));
    RichTest.eq(read.rows.size(), 4, "4 rows read");
    Models.TrainRow r = read.rows.get(0);
    RichTest.eq(r.name, "Dan Brennan", "surname matched");
    RichTest.eq(r.courseId, "68033", "Course ID column");
    RichTest.eq(r.course, "GET ANNUAL REFRESHER - CBT", "coures column");
    RichTest.eq(r.due, "2026-11-27", "due date");
    RichTest.eq(r.status, "", "their status is not ours");
    RichTest.eq(read.rows.get(1).status, Models.Training.COMPLETED, "new status Completed");
    RichTest.eq(read.rows.get(2).name, "Sam Hamilton", "only one Hamilton");
    RichTest.eq(read.rows.get(2).status, Models.Training.IN_PROGRESS, "in progress");
    RichTest.eq(read.rows.get(3).name, "Hoefnagels Van Damme", "title case when not on the crew");
    RichTest.eq(String.join(",", read.unmatched), "Hoefnagels Van Damme", "not on the crew");
    // No headings: the list's own column order.
    TrainingImport.Paste bare = TrainingImport.parse("LUKON\tREQUAL PENDING\t69654\tWORKING AT HEIGHTS - REQUALIFICATION\t2026-12-18", list());
    RichTest.eq(bare.rows.get(0).courseId, "69654", "no headings: number");
    RichTest.eq(bare.rows.get(0).due, "2026-12-18", "no headings: due");
    RichTest.eq(TrainingImport.date("12/18/2026"), "2026-12-18", "m/d/yyyy");
    RichTest.eq(TrainingImport.date("18/12/2026"), "2026-12-18", "d/m/yyyy");
    RichTest.eq(TrainingImport.date("2026/1/5"), "2026-01-05", "yyyy/m/d");
    RichTest.eq(TrainingImport.date("soon"), "", "not a date");
    RichTest.eq(TrainingImport.parse("Name | Course # | Course\nDan Brennan | 1 | X", list("Dan Brennan")).rows.get(0).courseId, "1", "| and Course #");
    RichTest.eq(TrainingImport.crewName("smith", list("Al Smith", "Bo Smith")), "", "two with that surname");
    RichTest.eq(TrainingImport.crewName("al  SMITH", list("Al Smith", "Bo Smith")), "Al Smith", "full name");
    RichTest.eq(TrainingImport.parse("", list()).rows.size(), 0, "nothing pasted");

    // Merge: same person and course is updated, new ones added; sort keeps a person together.
    Models.Training t = new Models.Training();
    Models.TrainRow s1 = new Models.TrainRow(); s1.name = "Dan Brennan"; t.rows.add(s1);
    Models.TrainRow s2 = new Models.TrainRow(); s2.name = "Zed Young"; t.rows.add(s2);
    int[] n = TrainingImport.merge(t, TrainingImport.parse(PASTED, list("Dan Brennan", "Sam Hamilton")).rows);
    RichTest.eq(n[0] + "/" + n[1], "4/0", "4 added");
    for (Models.TrainRow x : t.rows) NoteTest.check(!x.course.isEmpty(), "blank starter rows went");
    n = TrainingImport.merge(t, TrainingImport.parse(PASTED, list("Dan Brennan", "Sam Hamilton")).rows);
    RichTest.eq(n[0] + "/" + n[1], "0/4", "pasted again: 4 updated");
    Models.TrainRow first = new Models.TrainRow(); first.name = "Dan Brennan"; first.course = "A FIRST COURSE"; t.rows.add(first);
    t.sortByName();
    RichTest.eq(names(t.rows.subList(0, 3)), "Dan Brennan,Dan Brennan,Dan Brennan", "one person together");
    RichTest.eq(t.rows.get(0).course, "A FIRST COURSE", "then by course");
    RichTest.eq(t.summary(), "Completed 1 · In progress 1 · Not completed 3", "summary");
    // Empty names go last, ties keep their order.
    Models.Training u = new Models.Training();
    for (String nm : new String[]{"", "bo", "Al", ""}) { Models.TrainRow x = new Models.TrainRow(); x.name = nm; x.courseId = nm + u.rows.size(); u.rows.add(x); }
    u.sortByName();
    RichTest.eq(names(u.rows), "Al,bo,,", "A to Z, case-insensitive, empty last");
    RichTest.eq(u.rows.get(2).courseId + u.rows.get(3).courseId, "03", "stable");
    RichTest.eq(new Models.Training().summary(), "", "empty summary");

    // The paste toast.
    Models.Project pp = new Models.Project(); pp.crew = new java.util.ArrayList<>(list("Dan Brennan", "Sam Hamilton"));
    Models.Training pt = new Models.Training(); pt.prepare(pp.crew);
    RichTest.eq(TrainingPane.addRead(pp, pt, TrainingImport.parse(PASTED, pp.crew), "none"),
        "4 rows added. Check them over.\nNot on your crew: Hoefnagels Van Damme.", "paste message");
    RichTest.eq(pt.rows.size(), 4, "pasted onto the sheet");
    RichTest.eq(pp.courses.size(), 3, "courses remembered");
    RichTest.eq(TrainingPane.addRead(pp, pt, TrainingImport.parse("  \n ", pp.crew), "none"), "none", "nothing read");

    // Due dates: overdue and due soon, not when completed.
    Models.TrainRow d = new Models.TrainRow(); d.due = "2026-11-27";
    NoteTest.check(d.overdue("2026-11-30"), "overdue");
    NoteTest.check(d.dueSoon("2026-11-20"), "due soon");
    NoteTest.check(!d.dueSoon("2026-10-01"), "not soon yet");
    NoteTest.check(!d.dueSoon("2026-11-30"), "overdue is not due soon");
    d.status = Models.Training.COMPLETED;
    NoteTest.check(!d.overdue("2026-11-30"), "completed is never overdue");
    // Failed needs resetting: still overdue, shaded red; completed green.
    d.status = Models.Training.FAILED;
    NoteTest.check(d.overdue("2026-11-30"), "failed is still overdue");
    RichTest.eq(Models.Training.shade(Models.Training.FAILED), 0xFFFDECEC, "failed shade");
    RichTest.eq(Models.Training.shade(Models.Training.COMPLETED), 0xFFE3F6EA, "completed shade");
    NoteTest.check(Models.Training.shade(Models.Training.IN_PROGRESS) == null && Models.Training.shade("") == null, "no shade");
    RichTest.eq(ReportDocx.trainShade(Models.Training.FAILED), "FDECEC", "word shade");
    RichTest.eq(TrainingImport.status("FAILED"), Models.Training.FAILED, "FAILED pasted");
    RichTest.eq(TrainingImport.status("fail"), Models.Training.FAILED, "fail pasted");
    RichTest.eq(Models.TrainRow.fromJson(new org.json.JSONObject().put("status", "Failed")).status, Models.Training.FAILED, "Failed read");
    Models.Training ft = new Models.Training();
    for (String st : new String[]{"Completed", "In progress", "Failed", "", ""}) { Models.TrainRow x = new Models.TrainRow(); x.name = "A"; x.status = st; ft.rows.add(x); }
    RichTest.eq(ft.summary(), "Completed 1 \u00B7 In progress 1 \u00B7 Failed 1 \u00B7 Not completed 2", "summary with Failed");

    // Each day keeps its own training, copied from the day before; saved, renamed and exported.
    Models.Project p = new Models.Project(); p.name = "B44"; p.crew = new java.util.ArrayList<>(list("Dan Brennan"));
    Models.DailyLog mon = new Models.DailyLog(); mon.date = "2026-11-30"; p.logs.add(mon);
    p.startSheets(mon);
    NoteTest.check(mon.training != null && mon.training.rows.isEmpty(), "first day: an empty sheet");
    mon.training.include = true;
    Models.TrainRow m = new Models.TrainRow(); m.name = "Dan Brennan"; m.courseId = "68033"; m.course = "GET ANNUAL REFRESHER - CBT"; m.due = "2026-11-27";
    mon.training.rows.add(m);
    Models.DailyLog tue = new Models.DailyLog(); tue.date = "2026-12-01"; p.logs.add(tue);
    p.startSheets(tue);
    RichTest.eq(tue.training.rows.get(0).courseId, "68033", "copied to the next day");
    tue.training.rows.get(0).status = Models.Training.COMPLETED;
    RichTest.eq(mon.training.rows.get(0).status, "", "each day its own copy");
    p.rememberCourse(new Models.TrainCourse("69654", "WORKING AT HEIGHTS - REQUALIFICATION"));
    p.rememberCourse(new Models.TrainCourse("1", "working at heights - requalification"));
    RichTest.eq(p.courses.size(), 1, "one per name");
    java.util.List<String> ids = new java.util.ArrayList<>();
    for (Models.TrainCourse c : p.allCourses()) ids.add(c.id);
    RichTest.eq(String.join(",", ids), "68033,69654", "all courses A to Z");
    Models.Project back = Models.Project.fromJson(new org.json.JSONObject(p.toJson().toString()));
    RichTest.eq(back.logs.get(1).training.rows.get(0).status, Models.Training.COMPLETED, "saved");
    RichTest.eq(back.logs.get(0).training.rows.get(0).due, "2026-11-27", "due saved");
    NoteTest.check(back.logs.get(0).training.include, "include saved");
    RichTest.eq(back.courses.get(0).name, "WORKING AT HEIGHTS - REQUALIFICATION", "courses saved");
    NoteTest.check(new org.json.JSONObject(p.toJson().toString()).getJSONArray("logs").getJSONObject(0).has("training"), "worklog.json key");
    org.json.JSONObject badStatus = m.toJson(); badStatus.put("status", "Maybe");
    RichTest.eq(Models.TrainRow.fromJson(badStatus).status, "", "unknown status read as blank");
    Models.DailyLog old = new Models.DailyLog(); old.date = "2026-12-02"; p.logs.add(old);
    p.ensureSheets(old);
    RichTest.eq(old.training.rows.size(), 1, "an old day gets the latest sheet");
    p.renamePerson("Dan Brennan", "Daniel Brennan");
    RichTest.eq(mon.training.rows.get(0).name, "Daniel Brennan", "rename on every day");
    RichTest.eq(LogActivity.trainingLine(mon, "2026-11-30"), "1 course · 1 overdue · in report", "button line");
    RichTest.eq(LogActivity.trainingLine(new Models.DailyLog(), "2026-11-30"), "Tap to open", "no sheet yet");
    Models.DailyLog empty = new Models.DailyLog(); empty.training = new Models.Training();
    RichTest.eq(LogActivity.trainingLine(empty, "2026-11-30"), "No courses yet", "no courses");

    // Typing a number on a row whose course has none remembers it.
    Models.TrainRow typed = new Models.TrainRow(); typed.name = "Daniel Brennan"; typed.course = "NEW ONE"; typed.courseId = "555";
    TrainingPane.rememberNumber(p, typed);
    for (Models.TrainCourse c : p.allCourses()) if (c.name.equals("NEW ONE")) RichTest.eq(c.id, "555", "number sticks to the course");

    // The day's Training as Excel, and in the day's report (only courses with a status).
    Models.TrainRow nostatus = new Models.TrainRow(); nostatus.name = "Daniel Brennan"; nostatus.course = "NOT STARTED COURSE";
    mon.training.rows.add(nostatus);
    mon.training.rows.get(0).status = Models.Training.IN_PROGRESS;
    Models.Project day = p.forDay(mon);
    java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
    TrainingXlsx.write(day, mon.date, "Tanner", bo);
    java.util.Map<String, String> zip = OwnershipTest.zip(bo.toByteArray());
    String sheet = zip.get("xl/worksheets/sheet1.xml");
    NoteTest.check(sheet.contains("GET ANNUAL REFRESHER - CBT") && sheet.contains("Daniel Brennan") && sheet.contains("68033"), "training xlsx rows");
    NoteTest.check(sheet.contains("In progress") && sheet.contains("Course #"), "training xlsx status and headings");
    NoteTest.check(!sheet.contains("NOT STARTED COURSE") && !sheet.contains("Not completed"), "training xlsx: no status left out");
    NoteTest.check(zip.get("xl/workbook.xml").contains("name=\"Training\""), "sheet named Training");
    java.util.Map<String, String> report = ReportXlsxTest.parts(day, mon);
    String all = String.join("", report.values());
    NoteTest.check(all.contains("GET ANNUAL REFRESHER - CBT") && all.contains("In progress 1") && !all.contains("NOT STARTED COURSE"), "daily report has training");
    mon.training.include = false;
    NoteTest.check(!String.join("", ReportXlsxTest.parts(p.forDay(mon), mon).values()).contains("GET ANNUAL"), "not ticked: left out");
    // Sort by status, and reports list only courses with a status.
    Models.Training st = new Models.Training(); st.include = true;
    String[][] spec = {{"Zed", "A", ""}, {"Bo", "B", "In progress"}, {"Cy", "C", "Failed"}, {"Al", "D", "Completed"}, {"Al", "E", ""}, {"Ann", "F", "Completed"}};
    for (String[] x : spec) { Models.TrainRow y = new Models.TrainRow(); y.name = x[0]; y.course = x[1]; y.status = x[2]; st.rows.add(y); }
    st.sortByStatus();
    RichTest.eq(names(st.rows), "Al,Ann,Cy,Bo,Al,Zed", "sort by status");
    java.util.List<String> rc = new java.util.ArrayList<>();
    for (Models.TrainRow y : st.reported()) rc.add(y.course);
    RichTest.eq(String.join(",", rc), "D,F,C,B", "reported rows");
    RichTest.eq(st.reportSummary(), "Completed 2 \u00B7 In progress 1 \u00B7 Failed 1", "report summary");
    RichTest.eq(Models.Training.statusRank(""), 3, "not started last");
    Models.Project sp = new Models.Project();
    Models.DailyLog sl = new Models.DailyLog(); sl.date = "2026-11-30"; sp.logs.add(sl); sl.training = st;
    String daily = ReportXlsxTest.parts(sp.forDay(sl), sl).get("xl/worksheets/sheet1.xml");
    NoteTest.check(daily.contains("Completed 2 \u00B7 In progress 1 \u00B7 Failed 1"), "daily excel: report summary");
    NoteTest.check(!daily.contains("Not completed") && !daily.contains(">A<") && !daily.contains(">E<"), "daily excel: no status left out");
    java.io.ByteArrayOutputStream ob = new java.io.ByteArrayOutputStream();
    TrainingXlsx.write(sp.forDay(sl), sl.date, "Tanner", ob);
    String own = OwnershipTest.zip(ob.toByteArray()).get("xl/worksheets/sheet1.xml");
    NoteTest.check(own.contains(">B<") && !own.contains("Not completed") && !own.contains(">Zed<"), "training export: no status left out");
    Models.Training none = new Models.Training(); none.include = true;
    Models.TrainRow ip = new Models.TrainRow(); ip.name = "Bo"; ip.course = "ZZTOP"; none.rows.add(ip);
    sl.training = none;
    NoteTest.check(!String.join("", ReportXlsxTest.parts(sp.forDay(sl), sl).values()).contains("ZZTOP"), "nothing reported: section left out");
    System.out.println("TRAINING PASS");
  }
}

/** Built-in course list and reading a photo of the training list. */
class TrainingPhotoTest {
  static FormReader.Line cell(String t, double left, double top) {
    return new FormReader.Line(t, 0, left, top, left + 0.1, top + 0.02);
  }

  public static void main(String[] a) throws Exception {
    java.util.List<FormReader.Line> lines = java.util.Arrays.asList(
        cell("Name", 0.05, 0.05), cell("Status", 0.2, 0.05), cell("Course I", 0.3, 0.05), cell("coures", 0.5, 0.05),
        cell("Due Date", 0.75, 0.05), cell("new status", 0.88, 0.05),
        // Cells read separately.
        cell("BRENNAN", 0.05, 0.10), cell("REQUAL PENDING", 0.2, 0.101), cell("68033", 0.3, 0.10),
        cell("GET ANNUAL REFRESHER - CBT", 0.5, 0.102), cell("2026-11-27", 0.75, 0.10),
        // Joined by the reader, with a misread course name.
        cell("HAMILTON REQUAL PENDING 6742", 0.05, 0.15), cell("ORANGE BADGE REQUAI/REFRESHER - CBT", 0.5, 0.151),
        cell("2026-12-18", 0.75, 0.15), cell("Completed", 0.88, 0.15),
        cell("HOEFNAGELS VAN DAMME", 0.05, 0.20), cell("REQUAL PENDING", 0.2, 0.2), cell("72332", 0.3, 0.2),
        cell("RESPIRATOR - GENTEX PUREFLO EMS+ PAPR - PROOF OF PRACTICE-CBT", 0.5, 0.2), cell("2027-02-06", 0.75, 0.2));
    java.util.List<Models.TrainCourse> known = java.util.Arrays.asList(new Models.TrainCourse("6742", "ORANGE BADGE REQUAL/REFRESHER - CBT"));
    TrainingImport.Paste read = TrainingImport.fromLines(lines, java.util.Arrays.asList("Dan Brennan", "Sam Hamilton"), known);
    RichTest.eq(read.rows.size(), 3, "3 rows from the photo");
    RichTest.eq(read.rows.get(0).name, "Dan Brennan", "photo: name");
    RichTest.eq(read.rows.get(0).courseId, "68033", "photo: number");
    RichTest.eq(read.rows.get(0).course, "GET ANNUAL REFRESHER - CBT", "photo: course");
    RichTest.eq(read.rows.get(0).due, "2026-11-27", "photo: due");
    RichTest.eq(read.rows.get(1).name, "Sam Hamilton", "photo: joined cells split");
    RichTest.eq(read.rows.get(1).courseId, "6742", "photo: number from joined cell");
    RichTest.eq(read.rows.get(1).course, "ORANGE BADGE REQUAL/REFRESHER - CBT", "photo: fixed from the known list");
    RichTest.eq(read.rows.get(1).status, Models.Training.COMPLETED, "photo: status");
    RichTest.eq(read.rows.get(2).name, "Hoefnagels Van Damme", "photo: not on crew");
    RichTest.eq(read.rows.get(2).courseId, "72332", "photo: number");
    RichTest.eq(String.join(",", read.unmatched), "Hoefnagels Van Damme", "photo: unmatched");
    RichTest.eq(TrainingImport.fromLines(java.util.Arrays.asList(new FormReader.Line("no box")), java.util.Arrays.asList(), known).rows.size(), 0, "no boxes");

    // The built-in course list.
    java.util.List<Models.TrainCourse> builtIn = TrainingImport.courseList("# number | course\n68033 | GET ANNUAL REFRESHER - CBT\nWORKING AT HEIGHTS\n");
    java.util.List<String> got = new java.util.ArrayList<>();
    for (Models.TrainCourse c : builtIn) got.add(c.id + "/" + c.name);
    RichTest.eq(String.join(",", got), "68033/GET ANNUAL REFRESHER - CBT,/WORKING AT HEIGHTS", "course list");
    Models.Project.builtInCourses = builtIn;
    Models.Project p = new Models.Project();
    p.courses.add(new Models.TrainCourse("", "GET ANNUAL REFRESHER - CBT"));
    p.courses.add(new Models.TrainCourse("1", "ZED"));
    got.clear();
    for (Models.TrainCourse c : p.allCourses()) got.add(c.id + "/" + c.name);
    RichTest.eq(String.join(",", got), "68033/GET ANNUAL REFRESHER - CBT,/WORKING AT HEIGHTS,1/ZED", "built-in courses first");
    Models.Project.builtInCourses = new java.util.ArrayList<>();
    // The app's own list reads.
    java.io.File f = new java.io.File(TrainingPhotoTest.class.getResource("/").toURI());
    String text = null;
    for (java.io.File dir = f; dir != null && text == null; dir = dir.getParentFile()) {
      java.io.File c = new java.io.File(dir, "dwl/DailyWorkLog/app/src/main/assets/courses.txt");
      if (c.exists()) text = new String(java.nio.file.Files.readAllBytes(c.toPath()), "UTF-8");
    }
    if (text != null) {
      java.util.List<Models.TrainCourse> app = TrainingImport.courseList(text);
      NoteTest.check(!app.isEmpty() && app.get(0).id.equals("68033"), "assets/courses.txt reads");
      for (Models.TrainCourse c : app) NoteTest.check(!c.name.isEmpty() && !c.name.startsWith("#"), "course " + c.name);
    }
    System.out.println("TRAINING PHOTO PASS");
  }
}

/** The status remembers when it was set (and shows it in the reports); courses can be taken out of the list. */
class TrainingStampTest {
  static String list(java.util.List<Models.TrainCourse> cs) {
    java.util.List<String> o = new java.util.ArrayList<>();
    for (Models.TrainCourse c : cs) o.add(c.id + " " + c.name);
    return String.join(",", o);
  }

  public static void main(String[] a) throws Exception {
    Models.TrainRow r = new Models.TrainRow(); r.course = "FIRST AID";
    r.setStatus(Models.Training.COMPLETED, java.time.LocalDateTime.of(2026, 11, 30, 19, 12));
    RichTest.eq(r.statusAt, "2026-11-30T19:12", "stamped");
    RichTest.eq(r.statusWhenText(), "Nov 30, 2026 7:12 PM", "when text");
    RichTest.eq(r.statusWhen()[1], "7:12 PM", "time apart");
    r.setStatus(Models.Training.COMPLETED, java.time.LocalDateTime.of(2026, 12, 1, 8, 0));
    RichTest.eq(r.statusAt, "2026-11-30T19:12", "same status: unchanged");
    RichTest.eq(Models.TrainRow.fromJson(r.toJson()).statusAt, "2026-11-30T19:12", "saved");
    r.setStatus("");
    RichTest.eq(r.statusAt, "", "cleared with the status");
    RichTest.eq(r.statusWhenText(), "", "no when");
    r.setStatus(Models.Training.FAILED);
    NoteTest.check(r.statusAt.matches("\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}"), "stamped now");
    Models.TrainRow old = Models.TrainRow.fromJson(new org.json.JSONObject().put("status", "Completed"));
    RichTest.eq(old.statusWhenText(), "", "older data: no stamp");

    // Merge: updated rows and added rows with a status get stamped; same status keeps its stamp.
    Models.Training t = new Models.Training();
    Models.TrainRow had = new Models.TrainRow(); had.name = "Dan Brennan"; had.course = "GET ANNUAL REFRESHER - CBT";
    had.setStatus(Models.Training.IN_PROGRESS, java.time.LocalDateTime.of(2026, 1, 1, 9, 0)); t.rows.add(had);
    TrainingImport.merge(t, TrainingImport.parse(TrainingTest.PASTED, java.util.Arrays.asList("Dan Brennan")).rows);
    NoteTest.check(had.status.equals(Models.Training.IN_PROGRESS) && had.statusAt.equals("2026-01-01T09:00"), "no status pasted: kept with its stamp");
    for (Models.TrainRow x : t.rows) {
      if (!x.status.isEmpty()) NoteTest.check(!x.statusAt.isEmpty(), "stamped on paste: " + x.course);
    }

    // Removing courses from the list (and just their numbers); adding again brings them back.
    Models.Project p = new Models.Project();
    p.courses.add(new Models.TrainCourse("123", "FIRST AID"));
    p.courses.add(new Models.TrainCourse("456", "CPR"));
    p.removeCourseId("FIRST AID");
    RichTest.eq(list(p.allCourses()), "456 CPR, FIRST AID", "number removed");
    p.removeCourse("CPR");
    RichTest.eq(list(p.allCourses()), " FIRST AID", "course removed");
    Models.DailyLog l = new Models.DailyLog(); l.date = "2026-11-30"; p.logs.add(l);
    l.training = new Models.Training();
    Models.TrainRow onDay = new Models.TrainRow(); onDay.name = "Al"; onDay.course = "CPR"; onDay.courseId = "456"; l.training.rows.add(onDay);
    RichTest.eq(list(p.allCourses()), " FIRST AID", "a day that has it doesn't bring it back");
    RichTest.eq(l.training.rows.get(0).course, "CPR", "the day keeps it");
    Models.Project back = Models.Project.fromJson(new org.json.JSONObject(p.toJson().toString()));
    RichTest.eq(list(back.allCourses()), " FIRST AID", "removed lists saved");
    NoteTest.check(p.toJson().has("removedCourses") && p.toJson().has("removedCourseIds"), "worklog.json keys");
    back.rememberCourse(new Models.TrainCourse("456", "CPR"));
    RichTest.eq(list(back.allCourses()), "456 CPR, FIRST AID", "added again");
    back.rememberCourse(new Models.TrainCourse("", "first aid"));
    RichTest.eq(list(back.allCourses()), "456 CPR, FIRST AID", "added without a number: number stays off");

    // The reports show when: Excel "Updated" column.
    Models.Project rp = new Models.Project();
    Models.DailyLog day = new Models.DailyLog(); day.date = "2026-11-30"; rp.logs.add(day);
    day.training = new Models.Training(); day.training.include = true;
    Models.TrainRow done = new Models.TrainRow(); done.name = "Al"; done.course = "CPR";
    done.setStatus(Models.Training.COMPLETED, java.time.LocalDateTime.of(2026, 11, 30, 19, 12)); day.training.rows.add(done);
    String daily = ReportXlsxTest.parts(rp.forDay(day), day).get("xl/worksheets/sheet1.xml");
    NoteTest.check(daily.contains("Updated") && daily.contains("Nov 30, 2026 7:12 PM"), "daily excel: Updated");
    java.io.ByteArrayOutputStream bo = new java.io.ByteArrayOutputStream();
    TrainingXlsx.write(rp.forDay(day), day.date, "Tanner", bo);
    String own = OwnershipTest.zip(bo.toByteArray()).get("xl/worksheets/sheet1.xml");
    NoteTest.check(own.matches("(?s).*<c r=\"F\\d+\".*") && own.contains("Nov 30, 2026 7:12 PM") && own.contains("Updated"), "training excel: column F");
    System.out.println("TRAINING STAMP PASS");
  }
}
