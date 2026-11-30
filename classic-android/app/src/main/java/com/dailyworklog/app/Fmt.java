package com.dailyworklog.app;

import java.text.SimpleDateFormat;
import java.util.Calendar;
import java.util.Date;
import java.util.Locale;

/** Date and text formatting. New formatter per call so it's safe on background threads. */
final class Fmt {
    private Fmt() {}

    /** yyyy-MM-dd to dd/MM/yyyy, matching the old app's titles. */
    static String logDate(String iso) {
        try {
            Date d = new SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(iso);
            return new SimpleDateFormat("dd/MM/yyyy", Locale.US).format(d);
        } catch (Exception e) {
            return iso;
        }
    }

    /** "09/25/2026 at 2:03 PM" */
    /** A typed web address made whole: spaces dropped, "https://" added when there's no scheme. */
    static String normalizeUrl(String raw) {
        String u = raw.trim().replace(" ", "");
        if (u.isEmpty()) return u;
        if (!u.contains("://") && !u.matches("(?i)^(mailto|tel):.*")) u = "https://" + u;
        return u;
    }

    /** The normalized web address, or null if it isn't one (no host). */
    static String webLink(String raw) {
        String u = normalizeUrl(raw);
        if (u.isEmpty()) return null;
        try {
            String host = new java.net.URI(u).getHost();
            return host == null || host.isEmpty() ? null : u;
        } catch (java.net.URISyntaxException e) {
            return null;
        }
    }

    /** Looks like an email address: text@text.text with no spaces. */
    static boolean isEmail(String s) {
        return s != null && s.trim().matches("[^\\s@]+@[^\\s@]+\\.[^\\s@]+");
    }

    static String stamp(long t) {
        return new SimpleDateFormat("MM/dd/yyyy 'at' h:mm a", Locale.US).format(new Date(t));
    }

    /** "Sep 25, 2026 at 2:03 PM" */
    static String longStamp(long t) {
        return new SimpleDateFormat("MMM d, yyyy 'at' h:mm a", Locale.US).format(new Date(t));
    }

    /** month is 0-based, as Calendar and DatePicker give it. */
    static String iso(int year, int month, int day) {
        return String.format(Locale.US, "%04d-%02d-%02d", year, month + 1, day);
    }

    /** The Friday of the coming weekend (this weekend if it's already Fri, Sat or Sun). */
    static String upcomingFriday(Calendar now) {
        Calendar c = (Calendar) now.clone();
        int dow = c.get(Calendar.DAY_OF_WEEK);
        int shift = dow == Calendar.SATURDAY ? -1 : dow == Calendar.SUNDAY ? -2 : Calendar.FRIDAY - dow;
        c.add(Calendar.DAY_OF_MONTH, shift);
        return iso(c.get(Calendar.YEAR), c.get(Calendar.MONTH), c.get(Calendar.DAY_OF_MONTH));
    }

    static String upcomingFriday() {
        return upcomingFriday(Calendar.getInstance());
    }

    /** "Fri Oct 2" for the Friday + offset days. */
    static String weekendDay(String fridayIso, int offset) {
        try {
            Date d = new SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(fridayIso);
            Calendar c = Calendar.getInstance();
            c.setTime(d);
            c.add(Calendar.DAY_OF_MONTH, offset);
            return new SimpleDateFormat("EEE MMM d", Locale.US).format(c.getTime());
        } catch (Exception e) {
            return new String[]{"Fri", "Sat", "Sun"}[Math.max(0, Math.min(2, offset))];
        }
    }

    /** "Tue Oct 27, 2026" */
    /** "7:00 AM" */
    static String time(long ms) {
        return new SimpleDateFormat("h:mm a", Locale.US).format(new Date(ms));
    }

    /** "Mon" */
    static String weekday(long ms) {
        return new SimpleDateFormat("EEE", Locale.US).format(new Date(ms));
    }

    /** "Nov 20" */
    static String monthDay(long ms) {
        return new SimpleDateFormat("MMM d", Locale.US).format(new Date(ms));
    }

    /** 1 -> "1st", 22 -> "22nd", 13 -> "13th" */
    static String ordinal(int n) {
        boolean teen = n % 100 >= 11 && n % 100 <= 13;
        int last = n % 10;
        return n + (teen ? "th" : last == 1 ? "st" : last == 2 ? "nd" : last == 3 ? "rd" : "th");
    }

    static String longDay(String iso) {
        try {
            Date d = new SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(iso);
            return new SimpleDateFormat("EEE MMM d, yyyy", Locale.US).format(d);
        } catch (Exception e) {
            return iso;
        }
    }

    /** "2026-11-27" as "Nov 27, 2026"; "" if not a date. */
    static String shortDate(String iso) {
        if (iso == null || !iso.matches("\\d{4}-\\d{2}-\\d{2}")) return "";
        try {
            Date d = new SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(iso);
            return new SimpleDateFormat("MMM d, yyyy", Locale.US).format(d);
        } catch (Exception e) {
            return "";
        }
    }

    static String todayIso() {
        Calendar c = Calendar.getInstance();
        return iso(c.get(Calendar.YEAR), c.get(Calendar.MONTH), c.get(Calendar.DAY_OF_MONTH));
    }

    static String initials(String name) {
        String[] parts = name.trim().split("\\s+");
        if (parts.length == 0 || parts[0].isEmpty()) return "?";
        String a = parts[0].substring(0, 1);
        String b = parts.length > 1 ? parts[parts.length - 1].substring(0, 1) : "";
        return (a + b).toUpperCase(Locale.ROOT);
    }

    static String join(java.util.List<String> names) {
        return String.join(", ", names);
    }

    static String fileSafe(String s) {
        String out = s.replaceAll("[^A-Za-z0-9 _-]", "-").trim();
        return out.isEmpty() ? "report" : out;
    }

    static String capitalize(String s) {
        s = s.trim();
        if (s.isEmpty()) return s;
        return s.substring(0, 1).toUpperCase(Locale.getDefault()) + s.substring(1);
    }

    static String plural(int n, String one, String many) {
        return n + " " + (n == 1 ? one : many);
    }
}
