package com.dailyworklog.app;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Training rows pasted from a spreadsheet (copy the rows in Excel, paste in the app). Understands the
 * training list's own headings (Name, Status, Course ID, Course, Due Date, new status) in any order, or
 * rows in that order without headings. Surnames like "BRENNAN" are matched to the crew.
 */
public final class TrainingImport {
    private TrainingImport() {}

    /** The rows read and the names not matched to anyone on the crew. */
    public static final class Paste {
        public final List<Models.TrainRow> rows;
        public final List<String> unmatched;

        Paste(List<Models.TrainRow> rows, List<String> unmatched) {
            this.rows = rows;
            this.unmatched = unmatched;
        }
    }

    private static List<String> cells(String line) {
        String sep = line.contains("\t") ? "\t" : line.contains("|") ? "\\|" : line.contains(",") ? "," : null;
        List<String> out = new ArrayList<>();
        if (sep == null) {
            out.add(line.trim());
            return out;
        }
        for (String c : line.split(sep, -1)) out.add(c.trim());
        return out;
    }

    private static final Pattern YMD = Pattern.compile("^(\\d{4})[-/.](\\d{1,2})[-/.](\\d{1,2})");
    private static final Pattern MDY = Pattern.compile("^(\\d{1,2})[-/.](\\d{1,2})[-/.](\\d{4})");

    /** "2026-11-27", "2026/11/27", "11/27/2026" (or "27/11/2026" when the first number is over 12) to yyyy-MM-dd. */
    public static String date(String s) {
        String t = s.trim();
        Matcher m = YMD.matcher(t);
        if (m.find()) return iso(Integer.parseInt(m.group(1)), Integer.parseInt(m.group(2)), Integer.parseInt(m.group(3)));
        m = MDY.matcher(t);
        if (m.find()) {
            int mo = Integer.parseInt(m.group(1)), d = Integer.parseInt(m.group(2));
            if (mo > 12) {
                int x = mo;
                mo = d;
                d = x;
            }
            return iso(Integer.parseInt(m.group(3)), mo, d);
        }
        return "";
    }

    private static String iso(int y, int m, int d) {
        if (m < 1 || m > 12 || d < 1 || d > 31) return "";
        return String.format(Locale.US, "%04d-%02d-%02d", y, m, d);
    }

    /** "Completed", "complete", "done" to Completed; "in progress" to In progress; anything else "". */
    public static String status(String s) {
        String t = s.trim().toLowerCase(Locale.ROOT);
        if (t.startsWith("complete") || t.equals("done") || t.equals("passed")) return Models.Training.COMPLETED;
        if (t.contains("progress") || t.equals("started")) return Models.Training.IN_PROGRESS;
        if (t.startsWith("fail")) return Models.Training.FAILED;
        return "";
    }

    /** The crew member with this name: the same full name, or the only one with that surname. Otherwise "". */
    public static String crewName(String name, List<String> crew) {
        String n = name.trim().toLowerCase(Locale.ROOT).replaceAll("\\s+", " ");
        if (n.isEmpty()) return "";
        for (String c : crew) if (c.trim().toLowerCase(Locale.ROOT).equals(n)) return c;
        List<String> bySurname = new ArrayList<>();
        for (String c : crew) {
            String lower = c.trim().toLowerCase(Locale.ROOT);
            String[] words = lower.split(" ", -1);
            if (lower.endsWith(" " + n) || words[words.length - 1].equals(n)) bySurname.add(c);
        }
        return bySurname.size() == 1 ? bySurname.get(0) : "";
    }

    /** "HOEFNAGELS VAN DAMME" to "Hoefnagels Van Damme". */
    public static String titleCase(String s) {
        List<String> out = new ArrayList<>();
        for (String w : s.trim().split("\\s+")) {
            if (w.isEmpty()) continue;
            out.add(w.substring(0, 1).toUpperCase(Locale.ROOT) + w.substring(1).toLowerCase(Locale.ROOT));
        }
        return String.join(" ", out);
    }

    private static final Pattern ENDS_I = Pattern.compile("\\bi$");

    public static Paste parse(String text, List<String> crew) {
        List<String> lines = new ArrayList<>();
        for (String l : text.split("\\r?\\n")) if (!l.trim().isEmpty()) lines.add(l);
        // Column positions: name, courseId, course, due, status ("new status"). Defaults: the list's own order.
        Map<String, Integer> col = new HashMap<>();
        col.put("name", 0);
        col.put("courseId", 2);
        col.put("course", 3);
        col.put("due", 4);
        col.put("status", 5);
        int start = 0;
        if (!lines.isEmpty()) {
            List<String> head = new ArrayList<>();
            for (String c : cells(lines.get(0))) head.add(c.toLowerCase(Locale.ROOT));
            boolean hasName = false, hasCourse = false;
            for (String h : head) {
                if (h.contains("name")) hasName = true;
                if (h.contains("cour")) hasCourse = true;
            }
            if (hasName && hasCourse) {
                Map<String, Integer> found = new HashMap<>();
                for (int i = 0; i < head.size(); i++) {
                    String h = head.get(i);
                    if (h.contains("new status") || h.equals("done") || h.contains("my status")) {
                        found.put("status", i);
                    } else if (h.contains("name")) {
                        found.putIfAbsent("name", i);
                    } else if (h.contains("due")) {
                        found.put("due", i);
                    } else if (h.contains("cour") && (h.contains("id") || h.contains("#") || h.contains("no")
                            || h.contains("num") || ENDS_I.matcher(h).find())) {
                        found.put("courseId", i);
                    } else if (h.contains("cour")) {
                        found.putIfAbsent("course", i);
                    }
                }
                col.clear();
                for (String k : Arrays.asList("name", "courseId", "course", "due", "status")) col.put(k, -1);
                col.putAll(found);
                start = 1;
            }
        }

        List<Models.TrainRow> rows = new ArrayList<>();
        List<String> unmatched = new ArrayList<>();
        for (String line : lines.subList(start, lines.size())) {
            List<String> c = cells(line);
            String raw = at(c, col, "name");
            String course = at(c, col, "course");
            if (raw.isEmpty() && course.isEmpty()) continue;
            String name = crewName(raw, crew);
            if (name.isEmpty() && !raw.isEmpty()) {
                name = titleCase(raw);
                if (!unmatched.contains(name)) unmatched.add(name);
            }
            Models.TrainRow r = new Models.TrainRow();
            r.name = name;
            r.courseId = at(c, col, "courseId");
            r.course = course;
            r.due = date(at(c, col, "due"));
            r.status = status(at(c, col, "status"));
            rows.add(r);
        }
        return new Paste(rows, unmatched);
    }

    private static String at(List<String> cells, Map<String, Integer> col, String k) {
        Integer i = col.get(k);
        return i != null && i >= 0 && i < cells.size() ? cells.get(i) : "";
    }

    /**
     * Puts pasted rows on the sheet: a row for the same person and course is updated (number, due date, and the
     * status if one was given), others are added. Returns {added, updated}.
     */
    public static int[] merge(Models.Training sheet, List<Models.TrainRow> pasted) {
        int added = 0, updated = 0;
        for (Models.TrainRow r : pasted) {
            Models.TrainRow same = null;
            for (Models.TrainRow x : sheet.rows) {
                if (x.name.equalsIgnoreCase(r.name) && x.course.trim().equalsIgnoreCase(r.course.trim())) {
                    same = x;
                    break;
                }
            }
            if (same != null && !r.name.isEmpty()) {
                if (!r.courseId.isEmpty()) same.courseId = r.courseId;
                if (!r.due.isEmpty()) same.due = r.due;
                if (!r.status.isEmpty()) same.setStatus(r.status);
                updated++;
            } else {
                // A status that came with the list counts as set now.
                if (!r.status.isEmpty() && r.statusAt.isEmpty()) {
                    String st = r.status;
                    r.status = "";
                    r.setStatus(st);
                }
                sheet.rows.add(r);
                added++;
            }
        }
        // Rows with no course (the blank ones the sheet started with) go, so the pasted list isn't mixed with them.
        if (added > 0) {
            sheet.rows.removeIf(x -> x.course.trim().isEmpty() && x.courseId.trim().isEmpty() && x.due.isEmpty() && x.status.isEmpty());
        }
        return new int[]{added, updated};
    }

    /** The training course list built into the app (assets/courses.txt): one "number | course" per line. */
    public static List<Models.TrainCourse> courseList(String text) {
        List<Models.TrainCourse> out = new ArrayList<>();
        for (String line : text.split("\\r?\\n")) {
            String t = line.trim();
            if (t.isEmpty() || t.startsWith("#")) continue;
            int bar = line.indexOf('|');
            if (bar >= 0) out.add(new Models.TrainCourse(line.substring(0, bar).trim(), line.substring(bar + 1).trim()));
            else out.add(new Models.TrainCourse("", t));
        }
        return out;
    }

    /** Reads assets/courses.txt into Project.builtInCourses (left as it is if it can't be read). */
    static void loadBuiltIn(android.content.Context c) {
        try (java.io.InputStream in = c.getAssets().open("courses.txt")) {
            java.io.ByteArrayOutputStream bytes = new java.io.ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            for (int n; (n = in.read(buf)) > 0; ) bytes.write(buf, 0, n);
            Models.Project.builtInCourses = courseList(bytes.toString("UTF-8"));
        } catch (Exception ignored) {
            // no list: only the project's own courses are offered
        }
    }

    private static final Pattern DATE_IN = Pattern.compile("(\\d{4})\\s*[-/.]\\s*(\\d{1,2})\\s*[-/.]\\s*(\\d{1,2})");
    private static final Pattern NUMBER = Pattern.compile("^\\d{3,7}$");
    private static final Pattern PIECE = Pattern.compile(
            "(\\d{4}\\s*[-/.]\\s*\\d{1,2}\\s*[-/.]\\s*\\d{1,2})|(?<![\\d-])\\b\\d{3,7}\\b(?![-/.]\\d)");
    private static final Pattern THEIR_STATUS = Pattern.compile("^(RE-?QUAL\\s+)?(PENDING|EXPIRED|OVERDUE|CURRENT|DUE)$");
    private static final Pattern REQUAL_PENDING = Pattern.compile("\\s*RE-?QUAL\\s+PENDING.*$", Pattern.CASE_INSENSITIVE);

    /** The list's own status column ("REQUAL PENDING" and the like): not ours, so left out. */
    private static boolean theirStatus(String cell) {
        String t = cell.trim().toUpperCase(Locale.ROOT);
        return THEIR_STATUS.matcher(t).matches() || t.equals("REQUAL PENDING");
    }

    private static double mid(FormReader.Line l) {
        return (l.top + l.bottom) / 2;
    }

    /**
     * Rows read from a photo of the training list. lines are the text pieces read from the photo, with where they
     * are; pieces at the same height make a row, read left to right. A course number that's already known puts in
     * that course's exact name (fixing any misread words).
     */
    public static Paste fromLines(List<FormReader.Line> lines, List<String> crew, List<Models.TrainCourse> known) {
        List<FormReader.Line> boxed = new ArrayList<>();
        for (FormReader.Line l : lines) if (l.hasBox && l.text != null && !l.text.trim().isEmpty()) boxed.add(l);
        boxed.sort((x, y) -> Double.compare(x.top + x.bottom, y.top + y.bottom));
        if (boxed.isEmpty()) return new Paste(new ArrayList<>(), new ArrayList<>());
        List<Double> heights = new ArrayList<>();
        for (FormReader.Line l : boxed) heights.add(l.bottom - l.top);
        java.util.Collections.sort(heights);
        double h = heights.get(heights.size() / 2);
        // Group into rows: pieces whose middles are within about half a line of each other.
        List<List<FormReader.Line>> rows = new ArrayList<>();
        for (FormReader.Line l : boxed) {
            List<FormReader.Line> row = rows.isEmpty() ? null : rows.get(rows.size() - 1);
            if (row != null) {
                double sum = 0;
                for (FormReader.Line x : row) sum += mid(x);
                if (Math.abs(mid(l) - sum / row.size()) < h * 0.6) {
                    row.add(l);
                    continue;
                }
            }
            List<FormReader.Line> fresh = new ArrayList<>();
            fresh.add(l);
            rows.add(fresh);
        }
        Map<String, Models.TrainCourse> byId = new HashMap<>();
        for (Models.TrainCourse c : known) if (!c.id.isEmpty()) byId.put(c.id, c);
        List<Models.TrainRow> out = new ArrayList<>();
        List<String> unmatched = new ArrayList<>();
        for (List<FormReader.Line> row : rows) {
            row.sort((x, y) -> Double.compare(x.left, y.left));
            // The reader sometimes joins cells ("BRENNAN REQUAL PENDING 68033"): split around course numbers and dates.
            List<String> cells = new ArrayList<>();
            for (FormReader.Line l : row) {
                String t = l.text.trim();
                while (!t.isEmpty()) {
                    Matcher m = PIECE.matcher(t);
                    if (!m.find()) {
                        cells.add(t);
                        break;
                    }
                    String before = t.substring(0, m.start()).trim();
                    if (!before.isEmpty()) cells.add(before);
                    cells.add(m.group());
                    t = t.substring(m.end()).trim();
                }
            }
            String lower = String.join(" ", cells).toLowerCase(Locale.ROOT);
            if (lower.contains("name") && (lower.contains("due") || lower.contains("status"))) continue;  // the headings
            String name = "", id = "", due = "", status = "";
            List<String> course = new ArrayList<>();
            for (String c : cells) {
                Matcher d = DATE_IN.matcher(c);
                boolean dated = d.find();
                if (dated && due.isEmpty()) {
                    due = date(d.group(1) + "-" + d.group(2) + "-" + d.group(3));
                    String rest = (c.substring(0, d.start()) + c.substring(d.end())).trim();
                    if (rest.isEmpty()) continue;
                }
                if (NUMBER.matcher(c).matches() && id.isEmpty()) {
                    id = c;
                    continue;
                }
                if (theirStatus(c)) continue;
                String ours = status(c);
                if (!ours.isEmpty() && c.split(" ", -1).length <= 2) {
                    status = ours;
                    continue;
                }
                if (dated) continue;
                // Before the course number: the name (and anything stuck to their status). After it: the course.
                if (id.isEmpty() && course.isEmpty()) {
                    String n = REQUAL_PENDING.matcher(c).replaceAll("").trim();
                    if (!n.isEmpty()) name = name.isEmpty() ? n : name + " " + n;
                } else {
                    course.add(c);
                }
            }
            if (name.isEmpty() && id.isEmpty() && course.isEmpty()) continue;
            String c = String.join(" ", course).trim();
            Models.TrainCourse k = byId.get(id);
            if (k != null) c = k.name;
            String who = crewName(name, crew);
            if (who.isEmpty() && !name.isEmpty()) {
                who = titleCase(name);
                if (!unmatched.contains(who)) unmatched.add(who);
            }
            Models.TrainRow r = new Models.TrainRow();
            r.name = who;
            r.courseId = id;
            r.course = c;
            r.due = due;
            r.status = status;
            out.add(r);
        }
        return new Paste(out, unmatched);
    }
}
