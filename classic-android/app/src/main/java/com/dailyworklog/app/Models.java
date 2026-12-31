package com.dailyworklog.app;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

/** Plain data classes. Everything is saved as one JSON file by {@link Store}. */
public final class Models {
    private Models() {}

    static String newId() {
        return UUID.randomUUID().toString();
    }

    static JSONArray toArray(List<String> list) {
        JSONArray a = new JSONArray();
        for (String s : list) a.put(s);
        return a;
    }

    static JSONObject mapJson(Map<String, String> m) throws JSONException {
        JSONObject o = new JSONObject();
        for (Map.Entry<String, String> e : m.entrySet()) o.put(e.getKey(), e.getValue());
        return o;
    }

    /** Non-blank string values from a JSON object into the map. */
    static void readMap(JSONObject o, Map<String, String> into) {
        if (o == null) return;
        Iterator<String> keys = o.keys();
        while (keys.hasNext()) {
            String k = keys.next();
            String v = o.optString(k, "").trim();
            if (!v.isEmpty()) into.put(k, v);
        }
    }

    static List<String> fromArray(JSONArray a) {
        List<String> out = new ArrayList<>();
        if (a == null) return out;
        for (int i = 0; i < a.length(); i++) {
            String s = a.optString(i, "");
            if (!s.isEmpty()) out.add(s);
        }
        return out;
    }

    public static class Photo {
        public String file = "";
        public String addedBy = "";
        public long addedAt;

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("file", file);
            o.put("addedBy", addedBy);
            o.put("addedAt", addedAt);
            return o;
        }

        static Photo fromJson(JSONObject o) {
            Photo p = new Photo();
            p.file = o.optString("file", "");
            p.addedBy = o.optString("addedBy", "");
            p.addedAt = o.optLong("addedAt", 0L);
            return p;
        }
    }

    public static class Task {
        public String id = newId();
        public String title = "";
        public String notes = "";
        /** Bold / underline / colour on words of the notes (see Rich). */
        public List<Rich.Run> notesStyle = new ArrayList<>();
        public boolean done;
        public String completedBy = "";
        public long completedAt;
        public String createdBy = "";
        public long createdAt = System.currentTimeMillis();
        public boolean photosRequired;
        /** Load securement confirmed. Only printed on reports when true. */
        public boolean loadSecured;
        public String securedBy = "";
        public long securedAt;
        /** Marked to carry over to the next shift's checklist; shown on the report. */
        public boolean nextShift;
        /** "Task is delayed" ticked, with the reason given and who ticked it when. */
        public boolean delayed;
        public String delayReason = "", delayedBy = "";
        public long delayedAt;
        /** "Delay is cleared" ticked: who, when, and who gave the go-ahead (optional). The delay stays set as history. */
        public boolean delayCleared;
        public String delayClearedBy = "", delayGoAhead = "";
        public long delayClearedAt;

        /** "Delayed: reason" for the card, reports and search. */
        public String delayLine() {
            return "Delayed: " + delayReason;
        }

        /** " (who, go-ahead from X, delayed 2 h)" after "Delay cleared: …" in reports; "" when there's nothing to say. */
        public String clearedDetails() {
            List<String> parts = new ArrayList<>();
            if (!delayClearedBy.isEmpty()) parts.add(delayClearedBy);
            if (!delayGoAhead.isEmpty()) parts.add("go-ahead from " + delayGoAhead);
            String len = delayLength(this);
            if (!len.isEmpty()) parts.add("delayed " + len);
            return parts.isEmpty() ? "" : " (" + String.join(", ", parts) + ")";
        }

        /** Delayed and not cleared yet. */
        public boolean delayOpen() {
            return delayed && !delayCleared;
        }

        /** Untick "Task is delayed": the delay and its clearing both go. */
        public void clearDelay() {
            delayed = false;
            delayReason = "";
            delayedBy = "";
            delayedAt = 0;
            clearDelayCleared();
        }

        /** Untick "Delay is cleared". */
        public void clearDelayCleared() {
            delayCleared = false;
            delayClearedBy = "";
            delayClearedAt = 0;
            delayGoAhead = "";
        }

        /**
         * How long the delay lasted: "45 min", "2 h", "2 h 15 min", "1 day 3 h", "under a minute".
         * Empty when a time is missing or the clearing is before the delay.
         */
        public static String delayLength(Task t) {
            if (t.delayedAt <= 0 || t.delayClearedAt <= 0 || t.delayClearedAt < t.delayedAt) return "";
            long mins = (t.delayClearedAt - t.delayedAt) / 60000L;
            if (mins < 1) return "under a minute";
            long days = mins / 1440, hours = (mins % 1440) / 60, m = mins % 60;
            if (days > 0) return days + (days == 1 ? " day" : " days") + (hours > 0 ? " " + hours + " h" : "");
            if (hours > 0) return hours + " h" + (m > 0 ? " " + m + " min" : "");
            return m + " min";
        }
        /** Who gets a text when this field is completed (blank: nobody). */
        public String doneTextName = "", doneTextPhone = "";
        /** SOUTH, NORTH, UNZONED or "" (not set). Reports list South, then North, then Unzoned. */
        public String side = "";

        public static final String SOUTH = "south", NORTH = "north", UNZONED = "unzoned";

        /** The three areas in checklist order. */
        public static final List<String> AREAS = java.util.Collections.unmodifiableList(
                java.util.Arrays.asList(SOUTH, NORTH, UNZONED));

        public static String sideLabel(String side) {
            return SOUTH.equals(side) ? "South" : NORTH.equals(side) ? "North" : UNZONED.equals(side) ? "Unzoned" : "";
        }

        /** The area's name: the project's own name for it (see Project.areaNames), else South, North or Unzoned. */
        public static String sideLabel(String side, Map<String, String> names) {
            String own = names == null ? null : names.get(side);
            if (own != null && !own.trim().isEmpty()) return own.trim();
            return sideLabel(side);
        }

        /** South first, then North, then Unzoned, then fields with no area (checklist and report order). */
        public static int areaRank(String side) {
            return SOUTH.equals(side) ? 0 : NORTH.equals(side) ? 1 : UNZONED.equals(side) ? 2 : 3;
        }

        /**
         * Fields grouped for the report: South, North, Unzoned, then any without an area.
         * Order within each group is kept. Returns one group with no heading if no areas are set.
         */
        public static List<Map.Entry<String, List<Task>>> reportGroups(List<Task> tasks) {
            return reportGroups(tasks, null);
        }

        /** As above, with the project's own area names as headings. */
        public static List<Map.Entry<String, List<Task>>> reportGroups(List<Task> tasks, Map<String, String> names) {
            List<Task> south = new ArrayList<>(), north = new ArrayList<>(), unzoned = new ArrayList<>(), other = new ArrayList<>();
            for (Task t : tasks) {
                (SOUTH.equals(t.side) ? south : NORTH.equals(t.side) ? north : UNZONED.equals(t.side) ? unzoned : other).add(t);
            }
            List<Map.Entry<String, List<Task>>> out = new ArrayList<>();
            if (south.isEmpty() && north.isEmpty() && unzoned.isEmpty()) {
                out.add(new java.util.AbstractMap.SimpleEntry<>("", other));
                return out;
            }
            if (!south.isEmpty()) out.add(new java.util.AbstractMap.SimpleEntry<>(sideLabel(SOUTH, names), south));
            if (!north.isEmpty()) out.add(new java.util.AbstractMap.SimpleEntry<>(sideLabel(NORTH, names), north));
            if (!unzoned.isEmpty()) out.add(new java.util.AbstractMap.SimpleEntry<>(sideLabel(UNZONED, names), unzoned));
            if (!other.isEmpty()) out.add(new java.util.AbstractMap.SimpleEntry<>("Other", other));
            return out;
        }
        public List<String> assignees = new ArrayList<>();
        public List<Photo> photos = new ArrayList<>();
        /** Load securement photos (emailed from the Load securement pop-up). */
        public List<Photo> securedPhotos = new ArrayList<>();
        public boolean securedPhotosInReport = true;

        /** Same field with a clean slate: for templates, copies and duplicates. */
        Task freshCopy() {
            Task t = new Task();
            t.title = title;
            t.photosRequired = photosRequired;
            t.assignees = new ArrayList<>(assignees);
            t.side = side;
            t.doneTextName = doneTextName;
            t.doneTextPhone = doneTextPhone;
            return t;
        }

        /** Unfinished field rolled into the next day: keeps the notes too. */
        Task carryCopy() {
            Task t = freshCopy();
            t.notes = notes;
            t.notesStyle = new ArrayList<>(notesStyle);
            // An open delay carries over to the next shift; a cleared one doesn't.
            if (delayOpen()) {
                t.delayed = true;
                t.delayReason = delayReason;
                t.delayedBy = delayedBy;
                t.delayedAt = delayedAt;
            }
            return t;
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("title", title);
            o.put("notes", notes);
            o.put("notesStyle", Rich.toJson(notesStyle));
            o.put("done", done);
            o.put("completedBy", completedBy);
            o.put("completedAt", completedAt);
            o.put("createdBy", createdBy);
            o.put("createdAt", createdAt);
            o.put("photosRequired", photosRequired);
            o.put("loadSecured", loadSecured);
            o.put("securedBy", securedBy);
            o.put("securedAt", securedAt);
            o.put("nextShift", nextShift);
            o.put("delayed", delayed);
            o.put("delayReason", delayReason);
            o.put("delayedBy", delayedBy);
            o.put("delayedAt", delayedAt);
            o.put("delayCleared", delayCleared);
            o.put("delayClearedBy", delayClearedBy);
            o.put("delayClearedAt", delayClearedAt);
            o.put("delayGoAhead", delayGoAhead);
            o.put("side", side);
            o.put("doneTextName", doneTextName);
            o.put("doneTextPhone", doneTextPhone);
            o.put("assignees", toArray(assignees));
            JSONArray ph = new JSONArray();
            for (Photo p : photos) ph.put(p.toJson());
            o.put("photos", ph);
            JSONArray sp = new JSONArray();
            for (Photo p : securedPhotos) sp.put(p.toJson());
            o.put("securedPhotos", sp);
            o.put("securedPhotosInReport", securedPhotosInReport);
            return o;
        }

        static Task fromJson(JSONObject o) {
            Task t = new Task();
            t.id = o.optString("id", newId());
            t.title = o.optString("title", "");
            t.notes = o.optString("notes", "");
            t.notesStyle = Rich.fromJson(o.optJSONArray("notesStyle"), t.notes.length());
            t.done = o.optBoolean("done", false);
            t.completedBy = o.optString("completedBy", "");
            t.completedAt = o.optLong("completedAt", 0L);
            t.createdBy = o.optString("createdBy", "");
            t.createdAt = o.optLong("createdAt", 0L);
            t.photosRequired = o.optBoolean("photosRequired", false);
            t.loadSecured = o.optBoolean("loadSecured", false);
            t.securedBy = o.optString("securedBy", "");
            t.securedAt = o.optLong("securedAt", 0L);
            t.nextShift = o.optBoolean("nextShift", false);
            t.delayed = o.optBoolean("delayed", false);
            t.delayReason = o.optString("delayReason", "");
            t.delayedBy = o.optString("delayedBy", "");
            t.delayedAt = o.optLong("delayedAt", 0L);
            t.delayCleared = o.optBoolean("delayCleared", false);
            t.delayClearedBy = o.optString("delayClearedBy", "");
            t.delayClearedAt = o.optLong("delayClearedAt", 0L);
            t.delayGoAhead = o.optString("delayGoAhead", "");
            t.side = o.optString("side", "");
            t.doneTextName = o.optString("doneTextName", "");
            t.doneTextPhone = o.optString("doneTextPhone", "");
            t.assignees = fromArray(o.optJSONArray("assignees"));
            JSONArray ph = o.optJSONArray("photos");
            if (ph != null) {
                for (int i = 0; i < ph.length(); i++) {
                    JSONObject p = ph.optJSONObject(i);
                    if (p != null) t.photos.add(Photo.fromJson(p));
                }
            }
            JSONArray sp = o.optJSONArray("securedPhotos");
            if (sp != null) {
                for (int i = 0; i < sp.length(); i++) {
                    JSONObject p = sp.optJSONObject(i);
                    if (p != null) t.securedPhotos.add(Photo.fromJson(p));
                }
            }
            t.securedPhotosInReport = o.optBoolean("securedPhotosInReport", true);
            return t;
        }
    }

    /** A link used, note sent or template used, that can be included in the day's report. */
    public static class Extra {
        public static final String LINK = "link", NOTIFY = "notify", TEMPLATE = "template", NOTE = "note";
        public String id = newId();
        public String type = LINK;
        /** id of the link, sent note or template it came from */
        public String refId = "";
        public String title = "";
        public String detail = "";
        public String by = "";
        public long at;
        public boolean include;
        public List<Photo> photos = new ArrayList<>();

        public String label() {
            switch (type) {
                case NOTIFY: return "Note sent to " + title;
                case TEMPLATE: return "Template used: " + title;
                case NOTE: return title.isEmpty() || "Me".equals(title) ? "Note" : "Note by " + title;
                default: return "Link used: " + title;
            }
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("type", type);
            o.put("refId", refId);
            o.put("title", title);
            o.put("detail", detail);
            o.put("by", by);
            o.put("at", at);
            o.put("include", include);
            JSONArray ph = new JSONArray();
            for (Photo p : photos) ph.put(p.toJson());
            o.put("photos", ph);
            return o;
        }

        static Extra fromJson(JSONObject o) {
            Extra e = new Extra();
            e.id = o.optString("id", newId());
            e.type = o.optString("type", LINK);
            e.refId = o.optString("refId", "");
            e.title = o.optString("title", "");
            e.detail = o.optString("detail", "");
            e.by = o.optString("by", "");
            e.at = o.optLong("at", 0L);
            e.include = o.optBoolean("include", false);
            JSONArray ph = o.optJSONArray("photos");
            if (ph != null) {
                for (int i = 0; i < ph.length(); i++) {
                    JSONObject p = ph.optJSONObject(i);
                    if (p != null) e.photos.add(Photo.fromJson(p));
                }
            }
            return e;
        }
    }

    public static class DailyLog {
        public String id = newId();
        /** ISO date, yyyy-MM-dd. */
        public String date = "";
        /** Custom name; empty means "Daily work log dd/MM/yyyy". */
        public String name = "";
        public long createdAt = System.currentTimeMillis();
        public List<String> crew = new ArrayList<>();
        public List<Task> tasks = new ArrayList<>();
        public List<Extra> extras = new ArrayList<>();
        /**
         * This day's own overtime and attendance sheets, so an old day's report shows what was entered that
         * day. Made when the day is (copied from the day before, see Project.startSheets); null on days from
         * before sheets moved into the day.
         */
        public Overtime overtime;
        public Attendance attendance;
        /** This day's training sheet (who has done which course), copied from the day before. */
        public Training training;
        /** Documents added to this day (the day's Documents button), each with how it goes in the report. */
        public List<DayDoc> docs = new ArrayList<>();

        public Extra findExtra(String refId) {
            for (Extra e : extras) if (e.refId.equals(refId)) return e;
            return null;
        }

        public List<Extra> includedExtras() {
            List<Extra> out = new ArrayList<>();
            for (Extra e : extras) if (e.include) out.add(e);
            out.sort((a, b) -> Long.compare(a.at, b.at));
            return out;
        }

        public String displayTitle() {
            return name.isEmpty() ? "Daily work log " + Fmt.logDate(date) : name;
        }

        public int doneCount() {
            int n = 0;
            for (Task t : tasks) if (t.done) n++;
            return n;
        }

        public Task findTask(String id) {
            if (id == null) return null;
            for (Task t : tasks) if (t.id.equals(id)) return t;
            return null;
        }

        /** Crew on the checklist, or everyone assigned to a field if no crew is set. */
        public List<String> people() {
            if (!crew.isEmpty()) return crew;
            Set<String> s = new LinkedHashSet<>();
            for (Task t : tasks) s.addAll(t.assignees);
            return new ArrayList<>(s);
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("date", date);
            o.put("name", name);
            o.put("createdAt", createdAt);
            o.put("crew", toArray(crew));
            JSONArray a = new JSONArray();
            for (Task t : tasks) a.put(t.toJson());
            o.put("tasks", a);
            JSONArray x = new JSONArray();
            for (Extra e : extras) x.put(e.toJson());
            o.put("extras", x);
            if (overtime != null) o.put("overtime", overtime.toJson());
            if (attendance != null) o.put("attendance", attendance.toJson());
            if (training != null) o.put("training", training.toJson());
            if (!docs.isEmpty()) {
                JSONArray d = new JSONArray();
                for (DayDoc doc : docs) d.put(doc.toJson());
                o.put("docs", d);
            }
            return o;
        }

        static DailyLog fromJson(JSONObject o) {
            DailyLog l = new DailyLog();
            l.id = o.optString("id", newId());
            l.date = o.optString("date", "");
            l.name = o.optString("name", "");
            l.createdAt = o.optLong("createdAt", 0L);
            l.crew = fromArray(o.optJSONArray("crew"));
            JSONArray a = o.optJSONArray("tasks");
            if (a != null) {
                for (int i = 0; i < a.length(); i++) {
                    JSONObject t = a.optJSONObject(i);
                    if (t != null) l.tasks.add(Task.fromJson(t));
                }
            }
            JSONArray x = o.optJSONArray("extras");
            if (x != null) {
                for (int i = 0; i < x.length(); i++) {
                    JSONObject e = x.optJSONObject(i);
                    if (e != null) l.extras.add(Extra.fromJson(e));
                }
            }
            JSONObject ot = o.optJSONObject("overtime");
            if (ot != null) l.overtime = Overtime.fromJson(ot);
            JSONObject at = o.optJSONObject("attendance");
            if (at != null) l.attendance = Attendance.fromJson(at);
            JSONObject tr = o.optJSONObject("training");
            if (tr != null) l.training = Training.fromJson(tr);
            JSONArray d = o.optJSONArray("docs");
            if (d != null) {
                for (int i = 0; i < d.length(); i++) {
                    JSONObject doc = d.optJSONObject(i);
                    if (doc != null) l.docs.add(DayDoc.fromJson(doc));
                }
            }
            return l;
        }

        /** The documents that go with the report (every one not set to "Not in the report"). */
        public List<DayDoc> reportDocs() {
            List<DayDoc> out = new ArrayList<>();
            for (DayDoc d : docs) if (d.inReport()) out.add(d);
            return out;
        }
    }

    /**
     * A document added to one day (a photo, PDF, Word, Excel or other file), named as you like, and how it goes
     * with that day's report: NONE, NAME (just listed), PAGES (its pages added to the end of the PDF and Word
     * report; photos and PDFs only) or FILE (sent as its own file with the report, and listed).
     */
    public static class DayDoc {
        public static final String NONE = "none", NAME = "name", PAGES = "pages", FILE = "file";
        public String id = newId();
        public String title = "";
        /** The file, in the photos folder. */
        public String file = "";
        public String kind = Document.OTHER;
        public long addedAt = System.currentTimeMillis();
        public String by = "";
        public String report = NAME;
        /** The page pictures put in the report: the photo itself, or a PDF's pages (made when PAGES is picked). */
        public List<String> pages = new ArrayList<>();

        /** Photos and PDFs can go in as pages; other files can't be drawn. */
        public boolean canBePages() {
            return Document.PHOTO.equals(kind) || Document.PDF.equals(kind);
        }

        public boolean inReport() {
            return !NONE.equals(report);
        }

        /** What the report says about it, after the name. */
        public String reportNote() {
            switch (report) {
                case PAGES: return "pages added at the end of this report";
                case FILE: return "sent as a separate file with this report";
                default: return "listed only";
            }
        }

        /** The pictures drawn as its pages: its page pictures, or a photo itself. */
        public List<String> pagePictures() {
            if (pages.isEmpty() && Document.PHOTO.equals(kind)) return java.util.Collections.singletonList(file);
            return pages;
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("title", title);
            o.put("file", file);
            o.put("kind", kind);
            o.put("addedAt", addedAt);
            o.put("by", by);
            o.put("report", report);
            o.put("pages", toArray(pages));
            return o;
        }

        static DayDoc fromJson(JSONObject o) {
            DayDoc d = new DayDoc();
            d.id = o.optString("id", newId());
            d.title = o.optString("title", "");
            d.file = o.optString("file", "");
            d.kind = o.optString("kind", Document.OTHER);
            d.addedAt = o.optLong("addedAt", 0L);
            d.by = o.optString("by", "");
            d.report = o.optString("report", NAME);
            d.pages = fromArray(o.optJSONArray("pages"));
            return d;
        }
    }

    public static class Template {
        public String id = newId();
        public String name = "";
        public List<Task> tasks = new ArrayList<>();

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("name", name);
            JSONArray a = new JSONArray();
            for (Task t : tasks) a.put(t.toJson());
            o.put("tasks", a);
            return o;
        }

        static Template fromJson(JSONObject o) {
            Template t = new Template();
            t.id = o.optString("id", newId());
            t.name = o.optString("name", "");
            JSONArray a = o.optJSONArray("tasks");
            if (a != null) {
                for (int i = 0; i < a.length(); i++) {
                    JSONObject x = a.optJSONObject(i);
                    if (x != null) t.tasks.add(Task.fromJson(x));
                }
            }
            return t;
        }
    }

    /** A saved web link (tool portals, procedures, etc.). Shared across all projects. */
    public static class Link {
        public String id = newId();
        public String title = "";
        public String url = "";
        /** A reminder for this link in the phone's calendar, or null. */
        public LinkReminder reminder;

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("title", title);
            o.put("url", url);
            if (reminder != null) o.put("reminder", reminder.toJson());
            return o;
        }

        static Link fromJson(JSONObject o) {
            Link l = new Link();
            l.id = o.optString("id", newId());
            l.title = o.optString("title", "");
            l.url = o.optString("url", "");
            JSONObject r = o.optJSONObject("reminder");
            if (r != null) l.reminder = LinkReminder.fromJson(r);
            return l;
        }
    }

    /** A link's reminder in the phone's calendar: when, how often, and how long before it alerts. */
    public static class LinkReminder {
        public static final String ONCE = "", DAILY = "daily", WEEKLY = "weekly", MONTHLY = "monthly", YEARLY = "yearly";
        public static final String[] REPEATS = {ONCE, DAILY, WEEKLY, MONTHLY, YEARLY};
        public static final String[] REPEAT_LABELS = {"One time only", "Every day", "Every week", "Every month", "Every year"};
        /** Minutes before the time that the phone alerts. */
        public static final int[] ALERTS = {0, 5, 15, 30, 60, 120, 1440, 2880, 10080};
        /** No second alert. */
        public static final int NONE = -1;

        public static String alertLabel(int m) {
            if (m == 0) return "At the time";
            if (m == 10080) return "1 week before";
            if (m % 1440 == 0) return m == 1440 ? "1 day before" : (m / 1440) + " days before";
            if (m % 60 == 0) return m == 60 ? "1 hour before" : (m / 60) + " hours before";
            return m + " minutes before";
        }

        /** When it (first) happens, in milliseconds. */
        public long start;
        public String repeat = ONCE;
        public int alert;
        /** A second alert (minutes before), or NONE. */
        public int alert2 = NONE;

        /** The alerts to set in the calendar, in minutes before. */
        public java.util.List<Integer> alertList() {
            java.util.List<Integer> out = new java.util.ArrayList<>();
            out.add(alert);
            if (alert2 >= 0 && alert2 != alert) out.add(alert2);
            return out;
        }
        /** The calendar event on this phone ("" if not saved there yet, e.g. after restoring on a new phone). */
        public String eventId = "";

        /** "Every week, Mon at 7:00 AM", "One time, Nov 20, 2026 at 7:00 AM". */
        public String describe() {
            String time = Fmt.time(start);
            java.util.Calendar c = java.util.Calendar.getInstance();
            c.setTimeInMillis(start);
            switch (repeat) {
                case DAILY: return "Every day at " + time;
                case WEEKLY: return "Every week, " + Fmt.weekday(start) + " at " + time;
                case MONTHLY: return "Every month on the " + Fmt.ordinal(c.get(java.util.Calendar.DAY_OF_MONTH)) + " at " + time;
                case YEARLY: return "Every year, " + Fmt.monthDay(start) + " at " + time;
                default: return "One time, " + Fmt.monthDay(start) + ", " + c.get(java.util.Calendar.YEAR) + " at " + time;
            }
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("start", start);
            o.put("repeat", repeat);
            o.put("alert", alert);
            o.put("alert2", alert2);
            o.put("eventId", eventId);
            return o;
        }

        static LinkReminder fromJson(JSONObject o) {
            LinkReminder r = new LinkReminder();
            r.start = o.optLong("start", 0L);
            String rep = o.optString("repeat", "");
            r.repeat = java.util.Arrays.asList(REPEATS).contains(rep) ? rep : ONCE;
            r.alert = o.optInt("alert", 0);
            r.alert2 = o.optInt("alert2", NONE);
            r.eventId = o.optString("eventId", "");
            return r;
        }
    }

    /** A document saved on the Links tab: a photo, PDF, Word or Excel file in the photos folder. App-wide. */
    public static class Document {
        public static final String PHOTO = "photo", PDF = "pdf", DOCX = "docx", XLSX = "xlsx", OTHER = "other";
        public String id = newId();
        public String title = "", file = "", kind = OTHER;
        public long addedAt = System.currentTimeMillis();

        /** The kind from a file name's extension. */
        public static String kindOf(String fileName) {
            String n = fileName == null ? "" : fileName.toLowerCase(java.util.Locale.ROOT);
            int dot = n.lastIndexOf('.');
            String ext = dot < 0 ? "" : n.substring(dot + 1);
            switch (ext) {
                case "jpg": case "jpeg": case "png": case "heic": return PHOTO;
                case "pdf": return PDF;
                case "docx": return DOCX;
                case "xlsx": return XLSX;
                default: return OTHER;
            }
        }

        /** "Photo", "PDF", "Word", "Excel" or "File". */
        public static String kindLabel(String kind) {
            return PHOTO.equals(kind) ? "Photo" : PDF.equals(kind) ? "PDF" : DOCX.equals(kind) ? "Word"
                    : XLSX.equals(kind) ? "Excel" : "File";
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("title", title);
            o.put("file", file);
            o.put("kind", kind);
            o.put("addedAt", addedAt);
            return o;
        }

        static Document fromJson(JSONObject o) {
            Document d = new Document();
            d.id = o.optString("id", newId());
            d.title = o.optString("title", "");
            d.file = o.optString("file", "");
            d.kind = o.optString("kind", OTHER);
            d.addedAt = o.optLong("addedAt", 0L);
            return d;
        }
    }

    /** One choice on a rating scale, e.g. "Excellent" worth "4.0" (value "" when the scale had no numbers). */
    public static class Choice {
        public String label = "", value = "";

        public Choice() {}

        public Choice(String label, String value) {
            this.label = label;
            this.value = value;
        }

        /** "Excellent (4.0)", or just the label. */
        public String display() {
            return value.isEmpty() ? label : label + " (" + value + ")";
        }

        @Override
        public boolean equals(Object o) {
            return o instanceof Choice && ((Choice) o).label.equals(label) && ((Choice) o).value.equals(value);
        }

        @Override
        public int hashCode() {
            return label.hashCode() * 31 + value.hashCode();
        }

        @Override
        public String toString() {
            return display();
        }
    }

    /** Where an answer is written on a form's page picture: page index, x, and y of the text's baseline (fractions). */
    public static class Place {
        public int page;
        public double x, y;
        /** Width available (the fill-in line's length), or 0 when no line was found (then up to the page edge). */
        public double w;
        /** For long answers: where the following lines go (y of each next ruled line). */
        public List<Double> rows = new ArrayList<>();

        public Place(int page, double x, double y) {
            this.page = page;
            this.x = x;
            this.y = y;
        }

        public Place(int page, double x, double y, double w, List<Double> rows) {
            this(page, x, y);
            this.w = w;
            if (rows != null) this.rows = new ArrayList<>(rows);
        }

        /** The width to fit in: the line's length, else to the page's right edge. */
        public double width() {
            return w > 0 ? w : Math.max(0.04, Math.min(1.0, 0.96 - x));
        }

        /** With following lines: the tallest text that fits between them (fraction of the page height); else -1. */
        public double rowFit() {
            if (rows.isEmpty()) return -1;
            // The average gap between the lines.
            return (rows.get(rows.size() - 1) - y) / rows.size() * 0.66;
        }

        /** Moved by (dx, dy); following lines move with it. */
        public Place moved(double dx, double dy) {
            List<Double> r = new ArrayList<>();
            for (double v : rows) r.add(Math.max(0.01, Math.min(1.0, v + dy)));
            return new Place(page, Math.max(0, Math.min(0.98, x + dx)), Math.max(0.01, Math.min(1.0, y + dy)), w, r);
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject().put("page", page).put("x", x).put("y", y);
            if (w > 0) o.put("w", w);
            if (!rows.isEmpty()) {
                JSONArray a = new JSONArray();
                for (double v : rows) a.put(v);
                o.put("rows", a);
            }
            return o;
        }

        static Place fromJson(JSONObject o) {
            if (o == null) return null;
            Place p = new Place(Math.max(0, o.optInt("page", 0)), clamp01(o.optDouble("x", 0)), clamp01(o.optDouble("y", 0)));
            if (o.has("w")) p.w = clamp01(o.optDouble("w", 0));
            JSONArray a = o.optJSONArray("rows");
            for (int i = 0; a != null && i < a.length(); i++) {
                double v = a.optDouble(i, Double.NaN);
                if (!Double.isNaN(v)) p.rows.add(clamp01(v));
            }
            return p;
        }

        static double clamp01(double v) {
            return Double.isNaN(v) ? 0 : Math.max(0, Math.min(1, v));
        }
    }

    /** A question on a report form. */
    public static class FormQuestion {
        public static final String TEXT = "text", LONG = "long", RATING = "rating", AVERAGE = "average", DATE = "date";
        public String id = "", label = "", kind = TEXT;
        public List<Choice> choices = new ArrayList<>();
        /** Where its answer goes on the form's pictures (null: not placed). */
        public Place place;

        public FormQuestion() {}

        public FormQuestion(String id, String label, String kind) {
            this.id = id;
            this.label = label;
            this.kind = kind;
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("label", label);
            o.put("kind", kind);
            JSONArray c = new JSONArray();
            for (Choice x : choices) c.put(new JSONObject().put("label", x.label).put("value", x.value));
            o.put("choices", c);
            if (place != null) o.put("place", place.toJson());
            return o;
        }

        static FormQuestion fromJson(JSONObject o) {
            FormQuestion q = new FormQuestion(o.optString("id", ""), o.optString("label", ""), o.optString("kind", TEXT));
            JSONArray c = o.optJSONArray("choices");
            for (int i = 0; c != null && i < c.length(); i++) {
                JSONObject x = c.optJSONObject(i);
                if (x != null) q.choices.add(new Choice(x.optString("label", ""), x.optString("value", "")));
            }
            q.place = Place.fromJson(o.optJSONObject("place"));
            // Forms read before dates had a calendar: a date question gets one now.
            if (TEXT.equals(q.kind) && FormReader.isDateLabel(q.label)) q.kind = DATE;
            return q;
        }
    }

    /** A blank form read into questions: an apprentice review or a disciplinary form. App-wide. */
    public static class ReportForm {
        /**
         * A lone "To" (the end of a period printed apart from its "... from", e.g. in another column) is joined to
         * that "... from": renamed "(period) to", made a date, and moved right after it (one pick for the period).
         */
        static List<FormQuestion> pairPeriods(List<FormQuestion> qs) {
            for (FormQuestion to : new ArrayList<>(qs)) {
                if (!to.label.trim().equalsIgnoreCase("to")) continue;
                int i = qs.indexOf(to);
                FormQuestion from = null;
                for (int k = i - 1; k >= 0 && from == null; k--) if (openFrom(qs, qs.get(k))) from = qs.get(k);
                for (int k = i + 1; k < qs.size() && from == null; k++) if (openFrom(qs, qs.get(k))) from = qs.get(k);
                if (from == null) continue;
                String f = from.label.trim();
                to.label = f.substring(0, f.length() - 5) + " to";
                to.kind = FormQuestion.DATE;
                if (!FormQuestion.AVERAGE.equals(from.kind) && !FormQuestion.RATING.equals(from.kind)) from.kind = FormQuestion.DATE;
                qs.remove(to);
                qs.add(qs.indexOf(from) + 1, to);
            }
            return qs;
        }

        /** A "... from" that has no "... to" yet. */
        private static boolean openFrom(List<FormQuestion> qs, FormQuestion q) {
            String l = q.label.trim().toLowerCase(java.util.Locale.ROOT);
            if (!l.endsWith(" from")) return false;
            String end = l.substring(0, l.length() - 5) + " to";
            for (FormQuestion x : qs) if (x.label.trim().toLowerCase(java.util.Locale.ROOT).equals(end)) return false;
            return true;
        }

        public static final String APPRENTICE = "apprentice", DISCIPLINE = "discipline";
        public String id = newId();
        public String group = APPRENTICE, name = "", kind = Document.PHOTO;
        /** Its source file and page images, in the photos folder, in page order. */
        public List<String> files = new ArrayList<>();
        public List<FormQuestion> questions = new ArrayList<>();
        public List<String> signatures = new ArrayList<>();
        public long createdAt = System.currentTimeMillis();
        /** Size of the answers written on the pictures: textSize is a fraction of the page height, times fontScale (0.6..2.0). */
        public double fontScale = 1.0, textSize = 0.014;

        /** The page pictures (photos, or a PDF's pages), in order. */
        public List<String> pictures() {
            List<String> out = new ArrayList<>();
            for (String f : files) if (Document.PHOTO.equals(Document.kindOf(f))) out.add(f);
            return out;
        }

        /** A copy (for a filled report to keep). */
        public ReportForm copy() {
            try {
                return fromJson(new JSONObject(toJson().toString()));
            } catch (JSONException e) {
                return this;
            }
        }

        public FormQuestion question(String id) {
            for (FormQuestion q : questions) if (q.id.equals(id)) return q;
            return null;
        }

        /** A question id not used yet ("q1", "q2", ...). */
        public String newQuestionId() {
            int n = questions.size() + 1;
            while (question("q" + n) != null) n++;
            return "q" + n;
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("group", group);
            o.put("name", name);
            o.put("files", toArray(files));
            o.put("kind", kind);
            JSONArray qs = new JSONArray();
            for (FormQuestion q : questions) qs.put(q.toJson());
            o.put("questions", qs);
            o.put("signatures", toArray(signatures));
            o.put("createdAt", createdAt);
            o.put("fontScale", fontScale);
            o.put("textSize", textSize);
            return o;
        }

        static ReportForm fromJson(JSONObject o) {
            ReportForm f = new ReportForm();
            f.id = o.optString("id", newId());
            f.group = o.optString("group", APPRENTICE);
            f.name = o.optString("name", "");
            f.files = fromArray(o.optJSONArray("files"));
            f.kind = o.optString("kind", Document.PHOTO);
            JSONArray qs = o.optJSONArray("questions");
            for (int i = 0; qs != null && i < qs.length(); i++) {
                JSONObject q = qs.optJSONObject(i);
                if (q != null) f.questions.add(FormQuestion.fromJson(q));
            }
            pairPeriods(f.questions);
            f.signatures = fromArray(o.optJSONArray("signatures"));
            f.createdAt = o.optLong("createdAt", 0L);
            double fs = o.optDouble("fontScale", 1.0);
            f.fontScale = Double.isNaN(fs) ? 1.0 : Math.max(0.6, Math.min(2.0, fs));
            double ts = o.optDouble("textSize", 0.014);
            f.textSize = Double.isNaN(ts) || ts <= 0 ? 0.014 : Math.max(0.008, Math.min(0.03, ts));
            return f;
        }
    }

    /** A form filled in for one person. */
    public static class FilledReport {
        public String id = newId();
        public String formId = "", formName = "", group = ReportForm.APPRENTICE, person = "", project = "";
        /** Answers by question id. A rating's answer is the label of the choice picked. */
        public Map<String, String> answers = new LinkedHashMap<>();
        public long createdAt = System.currentTimeMillis(), updatedAt = createdAt;
        /** A copy of the form taken when the report was started (used if the form is deleted or replaced). */
        public ReportForm form;

        public String answer(String questionId) {
            String v = answers.get(questionId);
            return v == null ? "" : v;
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("formId", formId);
            o.put("formName", formName);
            o.put("group", group);
            o.put("person", person);
            o.put("project", project);
            o.put("answers", mapJson(answers));
            o.put("createdAt", createdAt);
            o.put("updatedAt", updatedAt);
            if (form != null) o.put("form", form.toJson());
            return o;
        }

        static FilledReport fromJson(JSONObject o) {
            FilledReport r = new FilledReport();
            r.id = o.optString("id", newId());
            r.formId = o.optString("formId", "");
            r.formName = o.optString("formName", "");
            r.group = o.optString("group", ReportForm.APPRENTICE);
            r.person = o.optString("person", "");
            r.project = o.optString("project", "");
            readMap(o.optJSONObject("answers"), r.answers);
            r.createdAt = o.optLong("createdAt", 0L);
            r.updatedAt = o.optLong("updatedAt", r.createdAt);
            JSONObject f = o.optJSONObject("form");
            if (f != null) r.form = ReportForm.fromJson(f);
            return r;
        }
    }

    /** Contacts tab: someone at the company who isn't on the crew. App-wide, like links. */
    public static class Contact {
        public String id = newId();
        public String name = "", company = "", title = "", phone = "", email = "", link = "", notes = "";

        /** "title · company", whichever are set. */
        public String role() {
            if (title.isEmpty() || company.isEmpty()) return title + company;
            return title + " \u00B7 " + company;
        }

        /** True if the (lower-case) query is in the name, company, job title, phone, email or notes. */
        public boolean matches(String q) {
            if (q == null || q.isEmpty()) return true;
            for (String s : new String[]{name, company, title, phone, email, notes}) {
                if (s.toLowerCase(java.util.Locale.ROOT).contains(q)) return true;
            }
            return false;
        }

        /** The contacts matching the query, sorted by name (A-Z, any case). */
        public static List<Contact> list(List<Contact> all, String query) {
            String q = query == null ? "" : query.trim().toLowerCase(java.util.Locale.ROOT);
            List<Contact> out = new ArrayList<>();
            for (Contact c : all) if (c.matches(q)) out.add(c);
            out.sort((a, b) -> a.name.compareToIgnoreCase(b.name));
            return out;
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("name", name);
            o.put("company", company);
            o.put("title", title);
            o.put("phone", phone);
            o.put("email", email);
            o.put("link", link);
            o.put("notes", notes);
            return o;
        }

        static Contact fromJson(JSONObject o) {
            Contact c = new Contact();
            c.id = o.optString("id", newId());
            c.name = o.optString("name", "");
            c.company = o.optString("company", "");
            c.title = o.optString("title", "");
            c.phone = o.optString("phone", "");
            c.email = o.optString("email", "");
            c.link = o.optString("link", "");
            c.notes = o.optString("notes", "");
            return c;
        }
    }

    /** A note (and photos) sent to crew from the Notify tab. */
    public static class Notice {
        public String id = newId();
        public List<String> to = new ArrayList<>();
        public String note = "";
        public long sentAt;
        public List<Photo> photos = new ArrayList<>();

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("to", toArray(to));
            o.put("note", note);
            o.put("sentAt", sentAt);
            JSONArray ph = new JSONArray();
            for (Photo p : photos) ph.put(p.toJson());
            o.put("photos", ph);
            return o;
        }

        static Notice fromJson(JSONObject o) {
            Notice n = new Notice();
            n.id = o.optString("id", newId());
            n.to = fromArray(o.optJSONArray("to"));
            n.note = o.optString("note", "");
            n.sentAt = o.optLong("sentAt", 0L);
            JSONArray ph = o.optJSONArray("photos");
            if (ph != null) {
                for (int i = 0; i < ph.length(); i++) {
                    JSONObject p = ph.optJSONObject(i);
                    if (p != null) n.photos.add(Photo.fromJson(p));
                }
            }
            return n;
        }
    }

    /** A note with optional photos from the Notes tab. Can be ticked into a day's report. */
    public static class Note {
        public String id = newId();
        public String text = "";
        /** Bold / underline / colour on words of the text (see Rich). */
        public List<Rich.Run> textStyle = new ArrayList<>();
        /** Ticked tags, only from TAGS and always in that order. */
        public List<String> tags = new ArrayList<>();

        public static final List<String> TAGS = java.util.Collections.unmodifiableList(
                java.util.Arrays.asList("Safety concern", "Training", "Crew concern"));

        /** Known tags only, once each, in the fixed order. */
        public static List<String> cleanTags(java.util.Collection<String> in) {
            List<String> out = new ArrayList<>();
            for (String t : TAGS) if (in.contains(t)) out.add(t);
            return out;
        }
        public String by = "";
        public long createdAt = System.currentTimeMillis();
        public long updatedAt = createdAt;
        public List<Photo> photos = new ArrayList<>();

        public boolean isEmpty() {
            return text.trim().isEmpty() && photos.isEmpty();
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("text", text);
            o.put("textStyle", Rich.toJson(textStyle));
            o.put("tags", toArray(tags));
            o.put("by", by);
            o.put("createdAt", createdAt);
            o.put("updatedAt", updatedAt);
            JSONArray ph = new JSONArray();
            for (Photo p : photos) ph.put(p.toJson());
            o.put("photos", ph);
            return o;
        }

        static Note fromJson(JSONObject o) {
            Note n = new Note();
            n.id = o.optString("id", newId());
            n.text = o.optString("text", "");
            n.textStyle = Rich.fromJson(o.optJSONArray("textStyle"), n.text.length());
            n.tags = cleanTags(fromArray(o.optJSONArray("tags")));
            n.by = o.optString("by", "");
            n.createdAt = o.optLong("createdAt", 0L);
            n.updatedAt = o.optLong("updatedAt", n.createdAt);
            JSONArray ph = o.optJSONArray("photos");
            if (ph != null) {
                for (int i = 0; i < ph.length(); i++) {
                    JSONObject p = ph.optJSONObject(i);
                    if (p != null) n.photos.add(Photo.fromJson(p));
                }
            }
            return n;
        }
    }

    /** Weekend overtime sign-up sheet: one row per crew member, Yes/No for Fri, Sat, Sun. */
    public static class Overtime {
        public static final String YES = "Yes", NO = "No", TRAINING = "Training";

        /** Pale shading for a person's row on reports (ARGB): green when confirmed Yes, red when No, else null. */
        public static Integer shade(String confirmed) {
            return YES.equals(confirmed) ? Integer.valueOf(0xFFE3F6EA) : NO.equals(confirmed) ? Integer.valueOf(0xFFFDECEC) : null;
        }
        /** ISO date of the Friday this sheet covers. */
        public String weekOf = "";
        public boolean include;
        public List<OtRow> rows = new ArrayList<>();
        /** Free-text notes shown under the table and printed with it. */
        public String notes = "";

        public static class OtRow {
            public String name = "", fri = "", sat = "", sun = "";
            /** Hours willing to work, 1 to 10 (blank if not given). */
            public String hours = "";
            /** Overtime confirmed: "", "Yes", "No" or "Training". */
            public String confirmed = "";
            /** A comment about this person's weekend. */
            public String comment = "";

            JSONObject toJson() throws JSONException {
                JSONObject o = new JSONObject();
                o.put("name", name);
                o.put("fri", fri);
                o.put("sat", sat);
                o.put("sun", sun);
                o.put("hours", hours);
                o.put("confirmed", confirmed);
                o.put("comment", comment);
                return o;
            }

            static OtRow fromJson(JSONObject o) {
                OtRow r = new OtRow();
                r.name = o.optString("name", "");
                r.fri = o.optString("fri", "");
                r.sat = o.optString("sat", "");
                r.sun = o.optString("sun", "");
                r.hours = o.optString("hours", "");
                r.confirmed = o.optString("confirmed", "");
                r.comment = o.optString("comment", "");
                return r;
            }
        }

        /** Rows that have someone picked, in order. */
        public List<OtRow> filled() {
            List<OtRow> out = new ArrayList<>();
            for (OtRow r : rows) if (!r.name.isEmpty()) out.add(r);
            return out;
        }

        public int yesCount(int day) {
            int n = 0;
            for (OtRow r : filled()) {
                String v = day == 0 ? r.fri : day == 1 ? r.sat : r.sun;
                if (YES.equals(v)) n++;
            }
            return n;
        }

        /** Filled rows with Confirmed "Yes". */
        public int confirmedCount() {
            int n = 0;
            for (OtRow r : filled()) if (YES.equals(r.confirmed)) n++;
            return n;
        }

        /** Drops rows with no name and no answers. */
        public void removeEmptyRows() {
            rows.removeIf(Overtime::isBlank);
        }

        /** Before showing the tab: set the weekend and, only when there are no rows, one per crew member. */
        public void prepare(int crewSize, String friday) {
            if (weekOf.isEmpty()) weekOf = friday;
            if (rows.isEmpty()) for (int i = 0; i < Math.max(1, crewSize); i++) rows.add(new OtRow());
        }

        /** True when the row has no name, answers or hours. */
        public static boolean isBlank(OtRow r) {
            return r.name.isEmpty() && r.fri.isEmpty() && r.sat.isEmpty() && r.sun.isEmpty() && r.hours.isEmpty()
                    && r.confirmed.isEmpty() && r.comment.isEmpty();
        }

        /** Fresh weekend: keep the names, clear the Yes/No answers and hours. */
        public void startWeekend(String friday) {
            weekOf = friday;
            for (OtRow r : rows) {
                r.fri = "";
                r.sat = "";
                r.sun = "";
                r.hours = "";
                r.confirmed = "";
                r.comment = "";
            }
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("weekOf", weekOf);
            o.put("include", include);
            o.put("notes", notes);
            JSONArray a = new JSONArray();
            for (OtRow r : rows) a.put(r.toJson());
            o.put("rows", a);
            return o;
        }

        /** A deep copy. */
        public Overtime copy() {
            try {
                return fromJson(toJson());
            } catch (JSONException e) {
                throw new IllegalStateException(e);
            }
        }

        static Overtime fromJson(JSONObject o) {
            Overtime t = new Overtime();
            if (o == null) return t;
            t.weekOf = o.optString("weekOf", "");
            t.include = o.optBoolean("include", false);
            t.notes = o.optString("notes", "");
            JSONArray a = o.optJSONArray("rows");
            if (a != null) {
                for (int i = 0; i < a.length(); i++) {
                    JSONObject r = a.optJSONObject(i);
                    if (r != null) t.rows.add(OtRow.fromJson(r));
                }
            }
            return t;
        }
    }

    /** Attendance sheet: who is here today (Yes, No, AWOL, Vacation and so on). */
    public static class Attendance {
        public static final String YES = "Yes", NO = "No", AWOL = "AWOL";
        public static final String[] STATUSES = {"Yes", "No", "Called in", "AWOL", "Vacation", "Off", "Training", "B72", "Step up", "Late", "Left early"};

        /** Answers that were renamed: D72 is now B72. */
        static String renamed(String status) {
            return "D72".equals(status) ? "B72" : status;
        }
        /** ISO date this sheet is for ("" until first shown). */
        public String date = "";
        public boolean include;
        public String notes = "";
        public List<AttRow> rows = new ArrayList<>();

        public static class AttRow {
            public String name = "";
            /** One of STATUSES, or "" when not answered. */
            public String status = "";
            /** Short free-text note for this person today. */
            public String comment = "";

            JSONObject toJson() throws JSONException {
                JSONObject o = new JSONObject();
                o.put("name", name);
                o.put("status", status);
                o.put("comment", comment);
                return o;
            }

            static AttRow fromJson(JSONObject o) {
                AttRow r = new AttRow();
                r.name = o.optString("name", "");
                r.status = renamed(o.optString("status", ""));
                r.comment = o.optString("comment", "");
                return r;
            }

            public boolean isBlank() {
                return name.isEmpty() && status.isEmpty() && comment.isEmpty();
            }
        }

        /** Rows that have someone picked, in order. */
        public List<AttRow> filled() {
            List<AttRow> out = new ArrayList<>();
            for (AttRow r : rows) if (!r.name.isEmpty()) out.add(r);
            return out;
        }

        public int count(String status) {
            int n = 0;
            for (AttRow r : filled()) if (r.status.equals(status)) n++;
            return n;
        }

        /** e.g. "Yes 5 · Vacation 1 · AWOL 1" in STATUSES order; "" when nothing answered. */
        public String summary() {
            List<String> parts = new ArrayList<>();
            for (String s : STATUSES) {
                int n = count(s);
                if (n > 0) parts.add(s + " " + n);
            }
            return String.join(" \u00B7 ", parts);
        }

        /** Drops rows with no name, status or comment. */
        public void removeEmptyRows() {
            rows.removeIf(AttRow::isBlank);
        }

        /** New day: keep the names and notes, clear every status and comment. */
        public void startDay(String iso) {
            date = iso;
            for (AttRow r : rows) {
                r.status = "";
                r.comment = "";
            }
        }

        /** Before showing the tab: set the date and, only when there are no rows, one per crew member with names. */
        public void prepare(List<String> crew, String today) {
            if (date.isEmpty()) date = today;
            if (!rows.isEmpty()) return;
            for (String name : crew) {
                AttRow r = new AttRow();
                r.name = name;
                rows.add(r);
            }
            if (rows.isEmpty()) rows.add(new AttRow());
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("date", date);
            o.put("include", include);
            o.put("notes", notes);
            JSONArray a = new JSONArray();
            for (AttRow r : rows) a.put(r.toJson());
            o.put("rows", a);
            return o;
        }

        /** A deep copy. */
        public Attendance copy() {
            try {
                return fromJson(toJson());
            } catch (JSONException e) {
                throw new IllegalStateException(e);
            }
        }

        static Attendance fromJson(JSONObject o) {
            Attendance t = new Attendance();
            if (o == null) return t;
            t.date = o.optString("date", "");
            t.include = o.optBoolean("include", false);
            t.notes = o.optString("notes", "");
            JSONArray a = o.optJSONArray("rows");
            if (a != null) {
                for (int i = 0; i < a.length(); i++) {
                    JSONObject r = a.optJSONObject(i);
                    if (r != null) t.rows.add(AttRow.fromJson(r));
                }
            }
            return t;
        }
    }

    /** One line of the Training sheet: a person, a course, when it's due and how far they are. */
    public static class TrainRow {
        public String name = "";
        /** The course number, e.g. "68033", and its name, e.g. "GET ANNUAL REFRESHER - CBT". */
        public String courseId = "", course = "";
        /** When it's due, yyyy-MM-dd ("" if not set). */
        public String due = "";
        /** Training.COMPLETED, Training.IN_PROGRESS, Training.FAILED, or "" (not completed). */
        public String status = "";
        /** When the status was last set, yyyy-MM-ddTHH:mm local time ("" if never, or before this was kept). */
        public String statusAt = "";

        /** Sets the status and stamps when (clearing the status clears the stamp). Same status: nothing changes. */
        public void setStatus(String s) {
            setStatus(s, java.time.LocalDateTime.now());
        }

        void setStatus(String s, java.time.LocalDateTime now) {
            if (s.equals(status)) return;
            status = s;
            statusAt = s.isEmpty() ? "" : String.format(java.util.Locale.US, "%04d-%02d-%02dT%02d:%02d",
                    now.getYear(), now.getMonthValue(), now.getDayOfMonth(), now.getHour(), now.getMinute());
        }

        /** When the status was set, as a date and a time, e.g. {"Nov 30, 2026", "7:12 PM"}; null if not known. */
        public String[] statusWhen() {
            if (status.isEmpty() || statusAt.isEmpty()) return null;
            try {
                java.time.LocalDateTime t = java.time.LocalDateTime.parse(statusAt);
                return new String[]{
                        java.time.format.DateTimeFormatter.ofPattern("MMM d, yyyy", java.util.Locale.US).format(t),
                        java.time.format.DateTimeFormatter.ofPattern("h:mm a", java.util.Locale.US).format(t)};
            } catch (RuntimeException e) {
                return null;
            }
        }

        /** statusWhen on one line, or "". */
        public String statusWhenText() {
            String[] w = statusWhen();
            return w == null ? "" : w[0] + " " + w[1];
        }

        public boolean isEmpty() {
            return name.isEmpty() && course.trim().isEmpty() && courseId.trim().isEmpty() && due.isEmpty() && status.isEmpty();
        }

        /** Not completed and the due date has passed (today is yyyy-MM-dd). */
        public boolean overdue(String today) {
            return !Training.COMPLETED.equals(status) && !due.isEmpty() && due.compareTo(today) < 0;
        }

        /** Not completed and due within two weeks of today (not overdue yet). */
        public boolean dueSoon(String today) {
            if (Training.COMPLETED.equals(status) || due.isEmpty() || overdue(today)) return false;
            try {
                long days = java.time.temporal.ChronoUnit.DAYS.between(
                        java.time.LocalDate.parse(today), java.time.LocalDate.parse(due));
                return days <= 14;
            } catch (RuntimeException e) {
                return false;
            }
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("name", name);
            o.put("courseId", courseId);
            o.put("course", course);
            o.put("due", due);
            o.put("status", status);
            o.put("statusAt", statusAt);
            return o;
        }

        static TrainRow fromJson(JSONObject o) {
            TrainRow r = new TrainRow();
            r.name = o.optString("name", "");
            r.courseId = o.optString("courseId", "");
            r.course = o.optString("course", "");
            r.due = o.optString("due", "");
            String st = o.optString("status", "");
            r.status = java.util.Arrays.asList(Training.STATUSES).contains(st) ? st : "";
            r.statusAt = o.optString("statusAt", "");
            return r;
        }
    }

    /** A course offered in the Course drop-down: its number and name. */
    public static class TrainCourse {
        public String id, name;

        public TrainCourse(String id, String name) {
            this.id = id;
            this.name = name;
        }

        JSONObject toJson() throws JSONException {
            return new JSONObject().put("id", id).put("name", name);
        }

        static TrainCourse fromJson(JSONObject o) {
            return new TrainCourse(o.optString("id", ""), o.optString("name", ""));
        }
    }

    /** Training sheet: who has done which course, and whether it's completed or in progress. */
    public static class Training {
        public static final String COMPLETED = "Completed", IN_PROGRESS = "In progress", FAILED = "Failed";
        public static final String[] STATUSES = {COMPLETED, IN_PROGRESS, FAILED};

        /** Pale shading for a person's whole entry (ARGB): green when completed, red when failed (needs resetting). */
        public static Integer shade(String status) {
            return COMPLETED.equals(status) ? Integer.valueOf(0xFFE3F6EA) : FAILED.equals(status) ? Integer.valueOf(0xFFFDECEC) : null;
        }
        /** What a blank status means, as printed on reports. */
        public static final String NOT_COMPLETED = "Not completed";

        public boolean include;
        public String notes = "";
        public List<TrainRow> rows = new ArrayList<>();

        /** Rows that have someone picked, in order. */
        public List<TrainRow> filled() {
            List<TrainRow> out = new ArrayList<>();
            for (TrainRow r : rows) if (!r.name.isEmpty()) out.add(r);
            return out;
        }

        public int count(String status) {
            int n = 0;
            for (TrainRow r : filled()) if (r.status.equals(status)) n++;
            return n;
        }

        /** "Completed 3 · In progress 2 · Failed 1 · Not completed 1". Empty if nobody is on the sheet. */
        public String summary() {
            List<String> parts = new ArrayList<>();
            for (String s : STATUSES) {
                int n = count(s);
                if (n > 0) parts.add(s + " " + n);
            }
            int blank = count("");
            if (blank > 0) parts.add(NOT_COMPLETED + " " + blank);
            return String.join(" · ", parts);
        }

        /** What reports and exports list: courses with a status (Completed, In progress or Failed); no status is left out. */
        public List<TrainRow> reported() {
            List<TrainRow> out = new ArrayList<>();
            for (TrainRow r : filled()) if (!r.status.isEmpty()) out.add(r);
            return out;
        }

        /** "Completed 3 · In progress 2 · Failed 1" for the reported rows. Empty if none. */
        public String reportSummary() {
            List<String> parts = new ArrayList<>();
            for (String s : STATUSES) {
                int n = count(s);
                if (n > 0) parts.add(s + " " + n);
            }
            return String.join(" \u00B7 ", parts);
        }

        /** Drops rows with no name, course or status. */
        public void removeEmptyRows() {
            rows.removeIf(TrainRow::isEmpty);
        }

        private static int byName(TrainRow a, TrainRow b) {
            if (a.name.isEmpty() != b.name.isEmpty()) return a.name.isEmpty() ? 1 : -1;
            int n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
            return n != 0 ? n : a.course.toLowerCase().compareTo(b.course.toLowerCase());
        }

        /** A to Z by name, so one person's courses sit together (then by course). Rows with no name go last. */
        public void sortByName() {
            rows.sort(Training::byName);  // List.sort is stable: rows that tie keep their order
        }

        /** The order for sortByStatus: Completed, Failed, In progress, then not started. */
        public static int statusRank(String status) {
            return COMPLETED.equals(status) ? 0 : FAILED.equals(status) ? 1 : IN_PROGRESS.equals(status) ? 2 : 3;
        }

        /** By status (Completed, Failed, In progress, not started), then A to Z by name within each. */
        public void sortByStatus() {
            rows.sort((a, b) -> {
                int s = Integer.compare(statusRank(a.status), statusRank(b.status));
                return s != 0 ? s : byName(a, b);
            });
        }

        /** Before showing the sheet: only when there are no rows, one per crew member with names. */
        public void prepare(List<String> crew) {
            if (!rows.isEmpty()) return;
            for (String name : crew) {
                TrainRow r = new TrainRow();
                r.name = name;
                rows.add(r);
            }
            if (rows.isEmpty()) rows.add(new TrainRow());
        }

        /** Courses on this sheet (number and name). */
        public List<TrainCourse> courses() {
            List<TrainCourse> out = new ArrayList<>();
            for (TrainRow r : rows) if (!r.course.trim().isEmpty()) out.add(new TrainCourse(r.courseId.trim(), r.course.trim()));
            return out;
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("include", include);
            o.put("notes", notes);
            JSONArray a = new JSONArray();
            for (TrainRow r : rows) a.put(r.toJson());
            o.put("rows", a);
            return o;
        }

        /** A deep copy. */
        public Training copy() {
            try {
                return fromJson(toJson());
            } catch (JSONException e) {
                throw new IllegalStateException(e);
            }
        }

        static Training fromJson(JSONObject o) {
            Training t = new Training();
            if (o == null) return t;
            t.include = o.optBoolean("include", false);
            t.notes = o.optString("notes", "");
            JSONArray a = o.optJSONArray("rows");
            if (a != null) {
                for (int i = 0; i < a.length(); i++) {
                    JSONObject r = a.optJSONObject(i);
                    if (r != null) t.rows.add(TrainRow.fromJson(r));
                }
            }
            return t;
        }
    }

    /** One sea can on the Sea Can Movements tab: where it was (letter, row, level) and where it is now. */
    public static class SeaCanMove {
        public String can = "", fromLetter = "", fromRow = "", fromLevel = "", toLetter = "", toRow = "", toLevel = "";
        /** As typed (e.g. "14" or "4.5"). */
        public String weight = "";

        public boolean isEmpty() {
            return can.trim().isEmpty() && fromLetter.isEmpty() && fromRow.isEmpty() && fromLevel.isEmpty()
                    && toLetter.isEmpty() && toRow.isEmpty() && toLevel.isEmpty() && weight.trim().isEmpty();
        }

        /** "D33 L3": letter and row, then the level. */
        public static String location(String letter, String row, String level) {
            String place = letter + row;
            if (level.isEmpty()) return place;
            return place.isEmpty() ? "L" + level : place + " L" + level;
        }

        public String fromLocation() {
            return location(fromLetter, fromRow, fromLevel);
        }

        public String toLocation() {
            return location(toLetter, toRow, toLevel);
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("can", can);
            o.put("fromLetter", fromLetter);
            o.put("fromRow", fromRow);
            o.put("fromLevel", fromLevel);
            o.put("toLetter", toLetter);
            o.put("toRow", toRow);
            o.put("toLevel", toLevel);
            o.put("weight", weight);
            return o;
        }

        static SeaCanMove fromJson(JSONObject o) {
            SeaCanMove m = new SeaCanMove();
            m.can = o.optString("can", "");
            m.fromLetter = o.optString("fromLetter", "");
            m.fromRow = o.optString("fromRow", "");
            m.fromLevel = o.optString("fromLevel", "");
            m.toLetter = o.optString("toLetter", "");
            m.toRow = o.optString("toRow", "");
            m.toLevel = o.optString("toLevel", "");
            m.weight = o.optString("weight", "");
            return m;
        }
    }

    /** An overtime day added by hand on the Yearly Report tab: the date and how many people worked. */
    public static class OvertimeDay {
        public String date = "";
        public int people;
        public String note = "";

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("date", date);
            o.put("people", people);
            if (!note.isEmpty()) o.put("note", note);
            return o;
        }

        static OvertimeDay fromJson(JSONObject o) {
            OvertimeDay d = new OvertimeDay();
            d.date = o.optString("date", "");
            d.people = o.optInt("people", 0);
            d.note = o.optString("note", "");
            return d;
        }
    }

    /** The Yearly Report tab: which sections go in, and overtime days added by hand. */
    public static class YearSettings {
        public boolean overtime = true, attendance = true, training = true;
        public List<OvertimeDay> extraOvertime = new ArrayList<>();

        /** All ticked and nothing added: not written to the file. */
        public boolean isDefault() {
            return overtime && attendance && training && extraOvertime.isEmpty();
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("overtime", overtime);
            o.put("attendance", attendance);
            o.put("training", training);
            JSONArray a = new JSONArray();
            for (OvertimeDay d : extraOvertime) a.put(d.toJson());
            o.put("extraOvertime", a);
            return o;
        }

        /** Missing or unknown values are the defaults (all ticked, no days added). */
        static YearSettings fromJson(JSONObject o) {
            YearSettings y = new YearSettings();
            if (o == null) return y;
            y.overtime = bool(o.opt("overtime"));
            y.attendance = bool(o.opt("attendance"));
            y.training = bool(o.opt("training"));
            JSONArray a = o.optJSONArray("extraOvertime");
            if (a != null) {
                for (int i = 0; i < a.length(); i++) {
                    JSONObject d = a.optJSONObject(i);
                    if (d != null) y.extraOvertime.add(OvertimeDay.fromJson(d));
                }
            }
            return y;
        }

        private static boolean bool(Object v) {
            return v instanceof Boolean ? (Boolean) v : true;
        }
    }

    public static class Project {
        public String id = newId();
        public String name = "";
        public String location = "";
        public long createdAt = System.currentTimeMillis();
        public List<String> crew = new ArrayList<>();
        /** Crew phone numbers by name, used for texting. */
        public Map<String, String> phones = new LinkedHashMap<>();
        public List<DailyLog> logs = new ArrayList<>();
        public List<Template> templates = new ArrayList<>();
        public List<Notice> notices = new ArrayList<>();
        /** Notes tab, newest first. */
        public List<Note> notes = new ArrayList<>();
        /** Who gets the emailed report. */
        public List<String> emails = new ArrayList<>();
        public Overtime overtime = new Overtime();
        public Attendance attendance = new Attendance();
        /** The training sheet a report prints (set by forDay; each day keeps its own, so it isn't saved here). */
        public Training training = new Training();
        /** Courses typed or pasted on any training sheet in this project, offered in the Course drop-down. */
        public List<TrainCourse> courses = new ArrayList<>();

        /** The training courses built into the app (assets/courses.txt), offered in every project. Set at start-up. */
        public static List<TrainCourse> builtInCourses = new ArrayList<>();
        /** Courses taken out of the Course drop-down (names, lower case), and courses whose number was taken out. */
        public List<String> removedCourses = new ArrayList<>(), removedCourseIds = new ArrayList<>();

        /** Every course known in this project, A to Z by name (one per name; the number kept with it). */
        public List<TrainCourse> allCourses() {
            Map<String, TrainCourse> byName = new LinkedHashMap<>();
            List<TrainCourse> all = new ArrayList<>(builtInCourses);
            all.addAll(courses);
            for (DailyLog l : logs) if (l.training != null) all.addAll(l.training.courses());
            for (TrainCourse c : all) {
                String k = c.name.trim().toLowerCase();
                if (k.isEmpty()) continue;
                TrainCourse had = byName.get(k);
                if (had == null) byName.put(k, new TrainCourse(c.id.trim(), c.name.trim()));
                else if (had.id.isEmpty() && !c.id.trim().isEmpty()) had.id = c.id.trim();
            }
            for (String k : removedCourses) byName.remove(k);
            for (String k : removedCourseIds) {
                TrainCourse c = byName.get(k);
                if (c != null) c.id = "";
            }
            List<TrainCourse> out = new ArrayList<>(byName.values());
            out.sort((a, b) -> a.name.toLowerCase().compareTo(b.name.toLowerCase()));
            return out;
        }

        /** Takes a course out of the Course drop-down (sheets that already have it keep it). */
        public void removeCourse(String name) {
            String k = name.trim().toLowerCase();
            if (k.isEmpty()) return;
            courses.removeIf(c -> c.name.trim().toLowerCase().equals(k));
            removedCourseIds.remove(k);
            if (!removedCourses.contains(k)) removedCourses.add(k);
        }

        /** Takes the number off a course in the drop-down (the course stays). */
        public void removeCourseId(String name) {
            String k = name.trim().toLowerCase();
            if (k.isEmpty()) return;
            for (TrainCourse c : courses) if (c.name.trim().toLowerCase().equals(k)) c.id = "";
            if (!removedCourseIds.contains(k)) removedCourseIds.add(k);
        }

        /** Adds c to the saved course list unless a course with that name is there (then fills in its number). */
        public void rememberCourse(TrainCourse c) {
            String name = c.name.trim();
            if (name.isEmpty()) return;
            // Added again: back in the drop-down (and with its number, if one was given).
            removedCourses.remove(name.toLowerCase());
            if (!c.id.trim().isEmpty()) removedCourseIds.remove(name.toLowerCase());
            for (TrainCourse x : courses) {
                if (x.name.equalsIgnoreCase(name)) {
                    if (x.id.isEmpty()) x.id = c.id.trim();
                    return;
                }
            }
            courses.add(new TrainCourse(c.id.trim(), name));
        }
        /** Group id by name. Anyone not listed, or in a group that's gone, is in the first group. */
        public Map<String, String> roles = new LinkedHashMap<>();
        /** Crew groups in display order (renamed, added, deleted and reordered by people in Manage Crew). */
        public List<Group> groups = defaultGroups();
        /** Apprentice or Journeyman, by name. */
        public Map<String, String> levels = new LinkedHashMap<>();
        /** Trade and union local by name (free text, picked from the app-wide lists). */
        public Map<String, String> trades = new LinkedHashMap<>();
        public Map<String, String> unionLocals = new LinkedHashMap<>();
        /** Employee number by name ("Employee #" in the person box). */
        public Map<String, String> employeeNumbers = new LinkedHashMap<>();
        /** BP # and DISN # by name. */
        public Map<String, String> bpNumbers = new LinkedHashMap<>(), disnNumbers = new LinkedHashMap<>();
        /**
         * This project's own names for the areas (keys south, north, unzoned), e.g. {"south": "Garage 1"}.
         * Missing or empty: South, North, Unzoned. The colours stay the same.
         */
        public Map<String, String> areaNames = new LinkedHashMap<>();

        /** The name of an area in this project. */
        public String areaName(String side) {
            return Task.sideLabel(side, areaNames);
        }

        /** An apprentice's term ("1st term" to "4th term"), by name. */
        public Map<String, String> terms = new LinkedHashMap<>();
        public static final List<String> TERMS = java.util.Collections.unmodifiableList(
                java.util.Arrays.asList("1st term", "2nd term", "3rd term", "4th term"));

        public String termOf(String name) {
            String v = terms.get(name);
            return v == null ? "" : v;
        }
        /** People who get a text when assigned to a field. Nobody does unless ticked. */
        public Set<String> assignTexts = new LinkedHashSet<>();
        /** Sea Can Movements tab, one line per sea can. */
        public List<SeaCanMove> seaCans = new ArrayList<>();
        /** Print the sea can list on the daily report. */
        public boolean seaCanInclude;
        /** Yearly Report tab settings (saved as "yearReport", only when changed from the defaults). */
        public YearSettings year = new YearSettings();

        /** Sea cans that have a number, in order (what exports and reports show). */
        public List<SeaCanMove> filledSeaCans() {
            List<SeaCanMove> out = new ArrayList<>();
            for (SeaCanMove m : seaCans) if (!m.can.trim().isEmpty()) out.add(m);
            return out;
        }

        public static final String CREW = "crew", TECH = "tech", MGMT = "mgmt";
        public static final String[] ROLES = {CREW, TECH, MGMT};

        public static String roleLabel(String role) {
            return TECH.equals(role) ? "Techs" : MGMT.equals(role) ? "Supervision" : "Crew";
        }

        public static final String APPRENTICE = "Apprentice", JOURNEYMAN = "Journeyman";
        public static final List<String> LEVELS = java.util.Collections.unmodifiableList(java.util.Arrays.asList(APPRENTICE, JOURNEYMAN));

        /** A crew group: a fixed id (what roles point at) and a name people can change. */
        public static class Group {
            public String id, name;

            public Group(String id, String name) {
                this.id = id;
                this.name = name;
            }
        }

        /** Crew, Techs, Supervision. */
        public static List<Group> defaultGroups() {
            List<Group> g = new ArrayList<>();
            for (String r : ROLES) g.add(new Group(r, roleLabel(r)));
            return g;
        }

        public Group group(String id) {
            for (Group g : groups) if (g.id.equals(id)) return g;
            return null;
        }

        /** Name of the group someone's in. */
        public String groupName(String id) {
            Group g = group(id);
            return g == null ? groups.get(0).name : g.name;
        }

        /** True if another group (not exceptId) already has this name, any case. */
        public boolean groupNameTaken(String name, String exceptId) {
            for (Group g : groups) if (!g.id.equals(exceptId) && g.name.equalsIgnoreCase(name.trim())) return true;
            return false;
        }

        public Group addGroup(String name) {
            Group g = new Group(newId(), name.trim());
            groups.add(g);
            return g;
        }

        /** Deletes a group (never the last one); its people move to the first group left. */
        public void deleteGroup(String id) {
            Group g = group(id);
            if (g == null || groups.size() <= 1) return;
            List<String> members = new ArrayList<>();
            for (String name : crew) if (roleOf(name).equals(id)) members.add(name);
            groups.remove(g);
            String to = groups.get(0).id;
            for (String name : members) roles.put(name, to);
            roles.values().removeIf(id::equals);
        }

        public String levelOf(String name) {
            String v = levels.get(name);
            return v == null ? "" : v;
        }

        public String tradeOf(String name) {
            String v = trades.get(name);
            return v == null ? "" : v;
        }

        public String bpOf(String name) {
            String v = bpNumbers.get(name);
            return v == null ? "" : v;
        }

        public String disnOf(String name) {
            String v = disnNumbers.get(name);
            return v == null ? "" : v;
        }

        /** "Employee # 30016159 · BP # 509056 · DISN # 410727" (the numbers that are set). */
        public String numbersLine(String name) {
            List<String> parts = new ArrayList<>();
            if (!employeeNumberOf(name).isEmpty()) parts.add("Employee # " + employeeNumberOf(name));
            if (!bpOf(name).isEmpty()) parts.add("BP # " + bpOf(name));
            if (!disnOf(name).isEmpty()) parts.add("DISN # " + disnOf(name));
            return String.join(" \u00B7 ", parts);
        }

        public String employeeNumberOf(String name) {
            String v = employeeNumbers.get(name);
            return v == null ? "" : v;
        }

        public String localOf(String name) {
            String v = unionLocals.get(name);
            return v == null ? "" : v;
        }

        /** Stores a value, or removes the entry when it's blank. */
        public static void putOrRemove(Map<String, String> m, String name, String value) {
            if (value == null || value.trim().isEmpty()) m.remove(name);
            else m.put(name, value.trim());
        }

        /** "Millwright · Journeyman · Local 1687" (what's set of trade, level, union local). */
        public String personLine(String name) {
            List<String> parts = new ArrayList<>();
            for (String v : new String[]{tradeOf(name), levelOf(name), termOf(name), localOf(name)}) if (!v.isEmpty()) parts.add(v);
            return String.join(" \u00B7 ", parts);
        }

        /** Renames someone everywhere they appear: crew, checklists, fields, notes sent, overtime, attendance, training. */
        public void renamePerson(String from, String to) {
            if (from.equals(to)) return;
            replaceIn(crew, from, to);
            String ph = phones.remove(from);
            if (ph != null) phones.put(to, ph);
            String r = roles.remove(from);
            if (r != null) roles.put(to, r);
            for (Map<String, String> m : java.util.Arrays.asList(levels, trades, unionLocals, employeeNumbers, bpNumbers, disnNumbers, terms)) {
                String v = m.remove(from);
                if (v != null) m.put(to, v);
            }
            if (assignTexts.remove(from)) assignTexts.add(to);
            for (DailyLog l : logs) {
                replaceIn(l.crew, from, to);
                for (Task t : l.tasks) replaceIn(t.assignees, from, to);
            }
            for (Template x : templates) for (Task t : x.tasks) replaceIn(t.assignees, from, to);
            for (Notice n : notices) replaceIn(n.to, from, to);
            for (Overtime.OtRow row : overtime.rows) if (row.name.equals(from)) row.name = to;
            for (Attendance.AttRow row : attendance.rows) if (row.name.equals(from)) row.name = to;
            for (DailyLog l : logs) {
                if (l.overtime != null) for (Overtime.OtRow row : l.overtime.rows) if (row.name.equals(from)) row.name = to;
                if (l.attendance != null) for (Attendance.AttRow row : l.attendance.rows) if (row.name.equals(from)) row.name = to;
                if (l.training != null) for (TrainRow row : l.training.rows) if (row.name.equals(from)) row.name = to;
            }
        }

        private static void replaceIn(List<String> list, String from, String to) {
            int i = list.indexOf(from);
            if (i < 0) return;
            if (list.contains(to)) list.remove(i);
            else list.set(i, to);
        }

        /** The id of someone's group: the first group if they have none or theirs is gone. */
        public String roleOf(String name) {
            String r = roles.get(name);
            return r != null && group(r) != null ? r : groups.get(0).id;
        }

        public String phoneOf(String name) {
            String p = phones.get(name);
            return p == null ? "" : p;
        }

        public Note findNote(String id) {
            if (id == null) return null;
            for (Note n : notes) if (n.id.equals(id)) return n;
            return null;
        }

        /** Keeps report entries for this note in step with its latest text and photos. */
        public void syncNote(Note n) {
            for (DailyLog l : logs) {
                Extra e = l.findExtra(n.id);
                if (e == null) continue;
                e.title = n.by;
                e.detail = n.text;
                e.photos = new ArrayList<>(n.photos);
            }
        }

        /** Takes a deleted item off every checklist's report list. */
        public void forgetExtras(String refId) {
            for (DailyLog l : logs) l.extras.removeIf(e -> e.refId.equals(refId));
        }

        public DailyLog findLog(String id) {
            if (id == null) return null;
            for (DailyLog l : logs) if (l.id.equals(id)) return l;
            return null;
        }

        /** The checklist for today's date (newest if there are several), else the most recent one. */
        public DailyLog todayLog(String todayIso) {
            DailyLog best = null;
            for (DailyLog l : logs) {
                if (!l.date.equals(todayIso)) continue;
                if (best == null || l.createdAt > best.createdAt) best = l;
            }
            return best != null ? best : latestLog();
        }

        /**
         * Notes that something was used, on the given log (or today's).
         * Keeps one entry per item per checklist; using it again updates the time.
         */
        public Extra record(DailyLog target, String todayIso, String type, String refId, String title,
                            String detail, List<Photo> photos, String by, long at) {
            DailyLog l = target != null ? target : todayLog(todayIso);
            if (l == null) return null;
            Extra e = l.findExtra(refId);
            if (e == null) {
                e = new Extra();
                e.refId = refId;
                l.extras.add(e);
            }
            e.type = type;
            e.title = title;
            e.detail = detail;
            e.by = by;
            e.at = at;
            e.photos = photos == null ? new ArrayList<>() : new ArrayList<>(photos);
            return e;
        }

        /** Most recent log by date (ties broken by creation time). */
        public DailyLog latestLog() {
            DailyLog best = null;
            for (DailyLog l : logs) {
                if (best == null) { best = l; continue; }
                int c = l.date.compareTo(best.date);
                if (c > 0 || (c == 0 && l.createdAt > best.createdAt)) best = l;
            }
            return best;
        }

        /** Copy a checklist's fields (not its progress or photos) into a new log. */
        public DailyLog duplicate(DailyLog src, String isoDate, String me) {
            DailyLog l = new DailyLog();
            l.date = isoDate;
            l.crew = new ArrayList<>(src.crew);
            for (Task t : src.tasks) {
                Task c = t.freshCopy();
                c.createdBy = me;
                l.tasks.add(c);
            }
            logs.add(l);
            startSheets(l);
            return l;
        }

        // ----- each day's overtime, attendance and training -----

        private static boolean later(DailyLog a, DailyLog b) {
            return b == null || a.date.compareTo(b.date) > 0 || (a.date.equals(b.date) && a.createdAt > b.createdAt);
        }

        /** The latest other day (on or before l's date if there is one) that has the sheet (overtime or attendance). */
        private DailyLog sheetDay(DailyLog l, boolean overtimeSheet) {
            return sheetDay(l, overtimeSheet ? "overtime" : "attendance");
        }

        /** The same for the sheet named "overtime", "attendance" or "training". */
        private DailyLog sheetDay(DailyLog l, String sheet) {
            DailyLog before = null, any = null;
            for (DailyLog x : logs) {
                Object has = sheet.equals("overtime") ? x.overtime : sheet.equals("attendance") ? x.attendance : x.training;
                if (x == l || has == null) continue;
                if (later(x, any)) any = x;
                if (x.date.compareTo(l.date) <= 0 && later(x, before)) before = x;
            }
            return before != null ? before : any;
        }

        /**
         * Gives a new day its own overtime and attendance, copied from the day before (or the older
         * project-wide sheets): overtime as it was (sign-ups build up over the week), attendance with the
         * names, notes and "include" kept but the answers and comments cleared for the new date.
         */
        public void startSheets(DailyLog l) {
            DailyLog o = sheetDay(l, true), a = sheetDay(l, false);
            l.overtime = (o != null ? o.overtime : overtime).copy();
            l.attendance = (a != null ? a.attendance : attendance).copy();
            l.attendance.startDay(l.date);
            // Training carries on as it was: courses take more than a day.
            DailyLog t = sheetDay(l, "training");
            l.training = t != null ? t.training.copy() : new Training();
        }

        /** Makes sure l has its sheets (a day from before sheets moved into the day gets a fresh copy). */
        public void ensureSheets(DailyLog l) {
            if (l.overtime != null && l.attendance != null && l.training != null) return;
            Overtime ot = l.overtime;
            Attendance att = l.attendance;
            Training tr = l.training;
            startSheets(l);
            if (ot != null) l.overtime = ot;
            if (att != null) l.attendance = att;
            if (tr != null) l.training = tr;
        }

        /**
         * What a day's report prints: this project with the day's own overtime and attendance (none for a
         * day that never had them, so an old day never shows today's sheets). Shares everything else.
         */
        public Project forDay(DailyLog l) {
            Project p = new Project();
            p.id = id;
            p.name = name;
            p.location = location;
            p.createdAt = createdAt;
            p.crew = crew;
            p.phones = phones;
            p.logs = logs;
            p.templates = templates;
            p.notices = notices;
            p.notes = notes;
            p.emails = emails;
            p.roles = roles;
            p.groups = groups;
            p.levels = levels;
            p.trades = trades;
            p.unionLocals = unionLocals;
            p.employeeNumbers = employeeNumbers;
            p.bpNumbers = bpNumbers;
            p.disnNumbers = disnNumbers;
            p.areaNames = areaNames;
            p.terms = terms;
            p.assignTexts = assignTexts;
            p.seaCans = seaCans;
            p.seaCanInclude = seaCanInclude;
            p.overtime = l.overtime != null ? l.overtime : new Overtime();
            p.attendance = l.attendance != null ? l.attendance : new Attendance();
            p.training = l.training != null ? l.training : new Training();
            p.courses = courses;
            p.removedCourses = removedCourses;
            p.removedCourseIds = removedCourseIds;
            return p;
        }

        /**
         * Before sheets moved into the day, they were one per project: give them to the day they belong to
         * (attendance: the day of its date, else the latest day; overtime: the latest day). Only once.
         */
        void moveSheetsToDays() {
            if (logs.isEmpty()) return;
            for (DailyLog l : logs) if (l.overtime != null || l.attendance != null) return;
            DailyLog latest = latestLog();
            if (!overtime.rows.isEmpty() || !overtime.notes.trim().isEmpty()) latest.overtime = overtime.copy();
            if (!attendance.rows.isEmpty() || !attendance.notes.trim().isEmpty()) {
                DailyLog day = null;
                for (DailyLog l : logs) if (l.date.equals(attendance.date) && (day == null || l.createdAt > day.createdAt)) day = l;
                (day != null ? day : latest).attendance = attendance.copy();
            }
        }

        JSONObject toJson() throws JSONException {
            JSONObject o = new JSONObject();
            o.put("id", id);
            o.put("name", name);
            o.put("location", location);
            o.put("createdAt", createdAt);
            o.put("crew", toArray(crew));
            JSONArray a = new JSONArray();
            for (DailyLog l : logs) a.put(l.toJson());
            o.put("logs", a);
            JSONArray t = new JSONArray();
            for (Template x : templates) t.put(x.toJson());
            o.put("templates", t);
            JSONObject ph = new JSONObject();
            for (Map.Entry<String, String> e : phones.entrySet()) ph.put(e.getKey(), e.getValue());
            o.put("phones", ph);
            JSONArray n = new JSONArray();
            for (Notice x : notices) n.put(x.toJson());
            o.put("notices", n);
            o.put("emails", toArray(emails));
            o.put("overtime", overtime.toJson());
            o.put("attendance", attendance.toJson());
            JSONObject ro = new JSONObject();
            for (Map.Entry<String, String> e : roles.entrySet()) ro.put(e.getKey(), e.getValue());
            o.put("roles", ro);
            JSONArray gr = new JSONArray();
            for (Group g : groups) gr.put(new JSONObject().put("id", g.id).put("name", g.name));
            o.put("groups", gr);
            o.put("levels", mapJson(levels));
            o.put("trades", mapJson(trades));
            o.put("unionLocals", mapJson(unionLocals));
            o.put("employeeNumbers", mapJson(employeeNumbers));
            o.put("bpNumbers", mapJson(bpNumbers));
            o.put("disnNumbers", mapJson(disnNumbers));
            o.put("areaNames", mapJson(areaNames));
            JSONArray cs = new JSONArray();
            for (TrainCourse c : courses) cs.put(c.toJson());
            o.put("courses", cs);
            o.put("removedCourses", toArray(removedCourses));
            o.put("removedCourseIds", toArray(removedCourseIds));
            o.put("terms", mapJson(terms));
            o.put("assignTexts", toArray(new ArrayList<>(assignTexts)));
            JSONArray nt = new JSONArray();
            for (Note x : notes) nt.put(x.toJson());
            o.put("notes", nt);
            JSONArray sc = new JSONArray();
            for (SeaCanMove m : seaCans) sc.put(m.toJson());
            o.put("seaCans", sc);
            o.put("seaCanInclude", seaCanInclude);
            if (!year.isDefault()) o.put("yearReport", year.toJson());
            return o;
        }

        static Project fromJson(JSONObject o) {
            Project p = new Project();
            p.id = o.optString("id", newId());
            p.name = o.optString("name", "");
            p.location = o.optString("location", "");
            p.createdAt = o.optLong("createdAt", 0L);
            p.crew = fromArray(o.optJSONArray("crew"));
            JSONArray a = o.optJSONArray("logs");
            if (a != null) {
                for (int i = 0; i < a.length(); i++) {
                    JSONObject l = a.optJSONObject(i);
                    if (l != null) p.logs.add(DailyLog.fromJson(l));
                }
            }
            JSONArray t = o.optJSONArray("templates");
            if (t != null) {
                for (int i = 0; i < t.length(); i++) {
                    JSONObject x = t.optJSONObject(i);
                    if (x != null) p.templates.add(Template.fromJson(x));
                }
            }
            JSONObject ph = o.optJSONObject("phones");
            if (ph != null) {
                Iterator<String> keys = ph.keys();
                while (keys.hasNext()) {
                    String k = keys.next();
                    String v = ph.optString(k, "");
                    if (!v.isEmpty()) p.phones.put(k, v);
                }
            }
            p.emails = fromArray(o.optJSONArray("emails"));
            p.overtime = Overtime.fromJson(o.optJSONObject("overtime"));
            p.attendance = Attendance.fromJson(o.optJSONObject("attendance"));
            JSONObject ro = o.optJSONObject("roles");
            if (ro != null) {
                Iterator<String> rk = ro.keys();
                while (rk.hasNext()) {
                    String k = rk.next();
                    p.roles.put(k, ro.optString(k, CREW));
                }
            }
            JSONArray gr = o.optJSONArray("groups");
            if (gr != null) {
                List<Group> gs = new ArrayList<>();
                Set<String> ids = new LinkedHashSet<>();
                for (int i = 0; i < gr.length(); i++) {
                    JSONObject g = gr.optJSONObject(i);
                    if (g == null) continue;
                    String gid = g.optString("id", "");
                    if (gid.isEmpty() || !ids.add(gid)) continue;
                    gs.add(new Group(gid, g.optString("name", "")));
                }
                if (!gs.isEmpty()) p.groups = gs;
            }
            readMap(o.optJSONObject("levels"), p.levels);
            p.levels.values().removeIf(v -> !LEVELS.contains(v));
            readMap(o.optJSONObject("trades"), p.trades);
            readMap(o.optJSONObject("unionLocals"), p.unionLocals);
            readMap(o.optJSONObject("employeeNumbers"), p.employeeNumbers);
            readMap(o.optJSONObject("bpNumbers"), p.bpNumbers);
            readMap(o.optJSONObject("disnNumbers"), p.disnNumbers);
            readMap(o.optJSONObject("areaNames"), p.areaNames);
            p.areaNames.keySet().retainAll(Task.AREAS);
            JSONArray cs = o.optJSONArray("courses");
            if (cs != null) {
                for (int i = 0; i < cs.length(); i++) {
                    JSONObject x = cs.optJSONObject(i);
                    if (x == null) continue;
                    TrainCourse c = TrainCourse.fromJson(x);
                    if (!c.name.trim().isEmpty()) p.courses.add(c);
                }
            }
            p.removedCourses = fromArray(o.optJSONArray("removedCourses"));
            p.removedCourseIds = fromArray(o.optJSONArray("removedCourseIds"));
            readMap(o.optJSONObject("terms"), p.terms);
            p.terms.values().removeIf(v -> !TERMS.contains(v));
            p.assignTexts.addAll(fromArray(o.optJSONArray("assignTexts")));
            JSONArray nt = o.optJSONArray("notes");
            if (nt != null) {
                for (int i = 0; i < nt.length(); i++) {
                    JSONObject x = nt.optJSONObject(i);
                    if (x != null) p.notes.add(Note.fromJson(x));
                }
            }
            p.seaCanInclude = o.optBoolean("seaCanInclude", false);
            p.year = YearSettings.fromJson(o.optJSONObject("yearReport"));
            JSONArray sc = o.optJSONArray("seaCans");
            if (sc != null) {
                for (int i = 0; i < sc.length(); i++) {
                    JSONObject x = sc.optJSONObject(i);
                    if (x != null) p.seaCans.add(SeaCanMove.fromJson(x));
                }
            }
            JSONArray n = o.optJSONArray("notices");
            if (n != null) {
                for (int i = 0; i < n.length(); i++) {
                    JSONObject x = n.optJSONObject(i);
                    if (x != null) p.notices.add(Notice.fromJson(x));
                }
            }
            p.moveSheetsToDays();
            return p;
        }
    }
}
