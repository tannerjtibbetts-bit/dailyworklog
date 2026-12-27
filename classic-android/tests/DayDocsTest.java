package com.dailyworklog.app;

/** The day's Documents: saving, the report choices, the button line, the file names sent, and the Word and Excel reports. */
public class DayDocsTest {
  static Models.DayDoc doc(String title, String file, String kind, String report) {
    Models.DayDoc d = new Models.DayDoc(); d.title = title; d.file = file; d.kind = kind; d.report = report; d.by = "Tanner"; d.addedAt = 1000L;
    return d;
  }

  static java.util.Map<String, byte[]> unzip(byte[] bytes) throws Exception {
    java.util.Map<String, byte[]> m = new java.util.HashMap<>();
    try (java.util.zip.ZipInputStream z = new java.util.zip.ZipInputStream(new java.io.ByteArrayInputStream(bytes))) {
      for (java.util.zip.ZipEntry e; (e = z.getNextEntry()) != null; ) m.put(e.getName(), z.readAllBytes());
    }
    return m;
  }

  static void xml(String s) throws Exception {
    javax.xml.parsers.DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(new java.io.ByteArrayInputStream(s.getBytes("UTF-8")));
  }

  public static void main(String[] a) throws Exception {
    Models.Project p = new Models.Project(); p.name = "B44";
    Models.DailyLog log = new Models.DailyLog(); log.date = "2026-12-27"; p.logs.add(log);
    Models.Task t = new Models.Task(); t.title = "Torque checks"; log.tasks.add(t);
    Models.DayDoc plan = doc("Lifting plan", "doc-1.jpg", Models.Document.PHOTO, Models.DayDoc.PAGES);
    Models.DayDoc permit = doc("Permit", "doc-2.pdf", Models.Document.PDF, Models.DayDoc.FILE);
    Models.DayDoc cert = doc("Crane cert", "doc-3.docx", Models.Document.DOCX, Models.DayDoc.NAME);
    Models.DayDoc notes = doc("Private notes", "doc-4.xlsx", Models.Document.XLSX, Models.DayDoc.NONE);
    Models.DayDoc drawing = doc("Drawing & <rev 2>", "doc-5.pdf", Models.Document.PDF, Models.DayDoc.PAGES);
    drawing.pages.add("doc-5a.png"); drawing.pages.add("doc-5b.png");
    log.docs.add(plan); log.docs.add(permit); log.docs.add(cert); log.docs.add(notes); log.docs.add(drawing);

    // Saved with the log, in the same JSON as the new app.
    org.json.JSONObject o = log.toJson();
    org.json.JSONObject first = o.getJSONArray("docs").getJSONObject(0);
    RichTest.eq(first.getString("title") + "|" + first.getString("file") + "|" + first.getString("kind") + "|" + first.getString("report")
        + "|" + first.getString("by") + "|" + first.getLong("addedAt") + "|" + first.getJSONArray("pages").length() + "|" + first.has("id"),
        "Lifting plan|doc-1.jpg|photo|pages|Tanner|1000|0|true", "doc json keys");
    Models.DailyLog back = Models.DailyLog.fromJson(new org.json.JSONObject(o.toString()));
    java.util.List<String> got = new java.util.ArrayList<>();
    for (Models.DayDoc d : back.docs) got.add(d.title + "/" + d.report + "/" + d.kind);
    RichTest.eq(got, java.util.Arrays.asList("Lifting plan/pages/photo", "Permit/file/pdf", "Crane cert/name/docx", "Private notes/none/xlsx",
        "Drawing & <rev 2>/pages/pdf"), "docs round trip");
    RichTest.eq(back.docs.get(4).pages, java.util.Arrays.asList("doc-5a.png", "doc-5b.png"), "page pictures round trip");
    RichTest.eq(back.docs.get(0).id, plan.id, "id kept");
    Models.Project pb = Models.Project.fromJson(new org.json.JSONObject(p.toJson().toString()));
    RichTest.eq(pb.logs.get(0).docs.size(), 5, "docs kept when the project is saved and loaded");
    Models.DailyLog empty = new Models.DailyLog(); empty.date = "2026-12-27";
    RichTest.eq(empty.toJson().has("docs"), false, "a day with no documents writes nothing extra");
    // A document from the new app with only some keys.
    Models.DayDoc bare = Models.DayDoc.fromJson(new org.json.JSONObject("{\"title\":\"X\",\"file\":\"a.pdf\"}"));
    RichTest.eq(bare.report + "/" + bare.kind + "/" + bare.pages.size() + "/" + bare.id.isEmpty(), "name/other/0/false", "defaults");

    // Choices and what the report says.
    RichTest.eq(plan.canBePages() && drawing.canBePages() && !cert.canBePages() && !notes.canBePages(), true, "only photos and PDFs as pages");
    RichTest.eq(plan.reportNote(), "pages added at the end of this report", "note pages");
    RichTest.eq(permit.reportNote(), "sent as a separate file with this report", "note file");
    RichTest.eq(cert.reportNote(), "listed only", "note name");
    RichTest.eq(notes.inReport(), false, "none not in report");
    RichTest.eq(log.reportDocs().size(), 4, "four go with the report");
    RichTest.eq(plan.pagePictures(), java.util.Arrays.asList("doc-1.jpg"), "a photo is its own page");
    RichTest.eq(DayDocsPane.choiceLabel(Models.DayDoc.FILE), "Separate file", "label file");
    RichTest.eq(DayDocsPane.choiceLabel(Models.DayDoc.NONE), "Not in the report", "label none");
    RichTest.eq(DayDocsPane.choiceLabel("odd"), "Name only", "label unknown");
    RichTest.eq(DayDocsPane.CHOICES[2][2], "Its pages are added at the end of the PDF and Word report.", "pages explained");
    RichTest.eq(DayDocsPane.subLine(cert).startsWith("Word \u00B7 ") && DayDocsPane.subLine(cert).endsWith(" \u00B7 Tanner"), true, "sub line");

    // The day's Documents button.
    RichTest.eq(LogActivity.documentsLine(log), "5 documents \u00B7 4 in report", "button line");
    RichTest.eq(LogActivity.documentsLine(empty), "No documents yet", "button line none");
    Models.DailyLog one = new Models.DailyLog(); one.docs.add(doc("A", "a.pdf", Models.Document.PDF, Models.DayDoc.NONE));
    RichTest.eq(LogActivity.documentsLine(one), "1 document", "button line one, none in report");

    // Separate files are sent under their names.
    RichTest.eq(ExportHelper.docFileName(permit), "Permit.pdf", "file name");
    RichTest.eq(ExportHelper.docFileName(doc("Plan.pdf", "a1.pdf", Models.Document.PDF, Models.DayDoc.FILE)), "Plan.pdf", "extension not doubled");
    RichTest.eq(ExportHelper.docFileName(doc("  ", "a1.docx", Models.Document.DOCX, Models.DayDoc.FILE)), "Document.docx", "no name");
    RichTest.eq(ExportHelper.docFileName(doc("Rev 2/3", "a1", Models.Document.OTHER, Models.DayDoc.FILE)), "Rev 2-3", "file-safe, no extension");
    java.util.Set<String> used = new java.util.HashSet<>();
    RichTest.eq(ExportHelper.uniqueName("Permit.pdf", used) + "," + ExportHelper.uniqueName("permit.pdf", used) + "," + ExportHelper.uniqueName("Permit.pdf", used),
        "Permit.pdf,permit (2).pdf,Permit (3).pdf", "same names numbered");

    // Excel report: a Documents section.
    java.io.ByteArrayOutputStream xo = new java.io.ByteArrayOutputStream();
    ReportXlsx.write(p, log, "Tester", 0L, xo);
    String sheet = new String(unzip(xo.toByteArray()).get("xl/worksheets/sheet1.xml"), "UTF-8");
    xml(sheet);
    RichTest.eq(sheet.contains(ReportXlsxTest.t("Documents")) && sheet.contains(ReportXlsxTest.t("Document")) && sheet.contains(ReportXlsxTest.t("In the report")), true, "xlsx documents section");
    RichTest.eq(sheet.contains(ReportXlsxTest.t("Permit")) && sheet.contains(ReportXlsxTest.t("sent as a separate file with this report")), true, "xlsx permit row");
    RichTest.eq(sheet.contains(ReportXlsxTest.t("Drawing &amp; &lt;rev 2&gt;")), true, "xlsx name escaped");
    RichTest.eq(sheet.contains("Private notes"), false, "xlsx leaves out Not in the report");
    java.io.ByteArrayOutputStream xe = new java.io.ByteArrayOutputStream();
    ReportXlsx.write(p, empty, "Tester", 0L, xe);
    RichTest.eq(new String(unzip(xe.toByteArray()).get("xl/worksheets/sheet1.xml"), "UTF-8").contains(ReportXlsxTest.t("Documents")), false, "xlsx no section without documents");

    // Word report: the list, then each page picture on its own page.
    java.util.List<String> asked = new java.util.ArrayList<>();
    ReportDocx.ImageEncoder enc = new ReportDocx.ImageEncoder() {
      public ReportDocx.Encoded encode(java.io.File f) { return null; }
      public ReportDocx.Encoded encodePage(java.io.File f) {
        asked.add(f.getName());
        return f.getName().equals("doc-5b.png") ? null : new ReportDocx.Encoded(new byte[]{1, 2, 3}, 1000, 1400);
      }
    };
    java.io.ByteArrayOutputStream wo = new java.io.ByteArrayOutputStream();
    ReportDocx.write(p, log, "Tester", 0L, new java.io.File("."), enc, wo);
    java.util.Map<String, byte[]> parts = unzip(wo.toByteArray());
    String doc = new String(parts.get("word/document.xml"), "UTF-8");
    xml(doc);
    xml(new String(parts.get("word/_rels/document.xml.rels"), "UTF-8"));
    RichTest.eq(doc.contains(">Documents</w:t>"), true, "docx heading");
    RichTest.eq(doc.contains("Crane cert  (listed only)") && doc.contains("Lifting plan  (pages added at the end of this report)")
        && doc.contains("Permit  (sent as a separate file with this report)"), true, "docx list");
    RichTest.eq(doc.contains("Private notes"), false, "docx leaves out Not in the report");
    RichTest.eq(asked, java.util.Arrays.asList("doc-1.jpg", "doc-5a.png", "doc-5b.png"), "docx pictures asked for, in order");
    RichTest.eq(doc.split("w:pageBreakBefore", -1).length - 1, 3, "docx a page each");
    RichTest.eq(doc.contains("Drawing &amp; &lt;rev 2&gt; (page 1 of 2)") && doc.contains("Drawing &amp; &lt;rev 2&gt; (page 2 of 2)"), true, "docx page of n");
    RichTest.eq(doc.contains(">Lifting plan</w:t>"), true, "docx single page title alone");
    RichTest.eq(doc.contains("(Document page missing)"), true, "docx missing page");
    RichTest.eq(parts.containsKey("word/media/image1.jpeg") && parts.containsKey("word/media/image2.jpeg") && !parts.containsKey("word/media/image3.jpeg"), true, "docx media");
    // 1000x1400 px fitted in 500x620 pt: 442.86 x 620 pt.
    RichTest.eq(doc.contains("<wp:extent cx=\"" + Math.round(1000 * (620.0 / 1400) / 72.0 * 914400L) + "\" cy=\"" + Math.round(620 / 72.0 * 914400L) + "\"/>"), true, "docx page fitted");
    RichTest.eq(doc.indexOf(">Documents</w:t>") > doc.indexOf("Torque checks"), true, "docx documents at the end");
    // The default page encoder is the photo one (older callers keep working).
    ReportDocx.ImageEncoder plain = f -> new ReportDocx.Encoded(new byte[]{9}, 10, 10);
    RichTest.eq(plain.encodePage(new java.io.File("x")).width, 10, "default encodePage");
    System.out.println("DAY DOCS PASS");
  }
}
