package com.dailyworklog.app;

import android.content.ActivityNotFoundException;
import android.os.Bundle;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.core.content.FileProvider;

import java.io.File;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * A daily log's own Overtime, Attendance or Training sheet. Each day keeps its own copy (made from the day before
 * when the day is started), so an old day's report shows what was entered on that day. Also the day's Documents.
 */
public class DaySheetActivity extends FormScreen {
    private Models.Project project;
    private Models.DailyLog log;
    private boolean overtime;
    /** The Training sheet instead (the "training" extra). */
    private boolean training;
    private ExportHelper exporter;
    /** Photos of the training list: taken with the camera, or picked from the gallery. */
    private androidx.activity.result.ActivityResultLauncher<android.net.Uri> trainCamera;
    private androidx.activity.result.ActivityResultLauncher<String> trainGallery;
    private String pendingPhoto;
    /** The day's Documents instead (the "documents" extra). */
    private boolean documents;
    /** Documents: a photo taken with the camera, a picture from the gallery, or any file. */
    private androidx.activity.result.ActivityResultLauncher<android.net.Uri> docCamera;
    private androidx.activity.result.ActivityResultLauncher<String> docPicture;
    private androidx.activity.result.ActivityResultLauncher<String[]> docFile;
    private String pendingDoc;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        exporter = new ExportHelper(this);
        if (savedInstanceState != null) {
            pendingPhoto = savedInstanceState.getString("pendingPhoto");
            pendingDoc = savedInstanceState.getString("pendingDoc");
        }
        trainCamera = registerForActivityResult(new androidx.activity.result.contract.ActivityResultContracts.TakePicture(), ok -> {
            if (pendingPhoto == null) return;
            File f = store.photoFile(pendingPhoto);
            pendingPhoto = null;
            if (!Boolean.TRUE.equals(ok)) {
                //noinspection ResultOfMethodCallIgnored
                f.delete();
                return;
            }
            readTrainingPhoto(f, true);
        });
        trainGallery = registerForActivityResult(new androidx.activity.result.contract.ActivityResultContracts.GetContent(), uri -> {
            if (uri == null) return;
            File f = PhotoUtil.newFile(store);
            PhotoUtil.BG.execute(() -> {
                boolean ok = PhotoUtil.copyFrom(this, uri, f);
                runOnUiThread(() -> {
                    if (ok) readTrainingPhoto(f, false);
                    else {
                        //noinspection ResultOfMethodCallIgnored
                        f.delete();
                        Toast.makeText(this, "Couldn't open that photo", Toast.LENGTH_LONG).show();
                    }
                });
            });
        });
        registerDocPickers();
        project = store.project(getIntent().getStringExtra("project"));
        log = project == null ? null : project.findLog(getIntent().getStringExtra("log"));
        if (log == null) {
            finish();
            return;
        }
        overtime = getIntent().getBooleanExtra("overtime", true);
        training = getIntent().getBooleanExtra("training", false);
        documents = getIntent().getBooleanExtra("documents", false);
        if (training || documents) overtime = false;
        if (documents) training = false;
        if (log.overtime == null || log.attendance == null || log.training == null) {
            project.ensureSheets(log);  // a day from before sheets moved into the day
            store.save();
        }
        setTitlesSmallFirst(log.displayTitle(), title());
        // Let the pane park focus on the scroller when it redraws (like the old tab).
        scroll.setDescendantFocusability(android.view.ViewGroup.FOCUS_BEFORE_DESCENDANTS);
        scroll.setFocusableInTouchMode(true);
        body.setPadding(Ui.dp(this, 16), Ui.dp(this, 10), Ui.dp(this, 16), Ui.dp(this, 120));
        render();
    }

    @Override
    protected void onSaveInstanceState(@NonNull Bundle out) {
        super.onSaveInstanceState(out);
        out.putString("pendingPhoto", pendingPhoto);
        out.putString("pendingDoc", pendingDoc);
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (log != null && project.findLog(log.id) == null) finish();
    }

    private String title() {
        return documents ? "Documents" : training ? "Training" : overtime ? "Overtime" : "Attendance";
    }

    private void render() {
        if (documents) DayDocsPane.render(this, store, log, body);
        else if (training) TrainingPane.render(this, store, project, log, body);
        else if (overtime) OvertimePane.render(this, store, project, log, body);
        else AttendancePane.render(this, store, project, log, body);
    }

    /** The pane's Export button: just this day's sheet, as PDF or Excel. */
    void export() {
        String what = title().toLowerCase(java.util.Locale.ROOT);
        List<Ui.SheetItem> items = new ArrayList<>();
        items.add(new Ui.SheetItem(R.drawable.ic_pdf, "Export " + what + " to PDF", () -> go(false)));
        items.add(new Ui.SheetItem(R.drawable.ic_template, "Export " + what + " to Excel", () -> go(true)));
        Ui.menu(this, "Send just this day’s " + what + " sheet. The day’s report still includes it when ticked.", items);
    }

    private void go(boolean excel) {
        if (training) exporter.exportTraining(project, log, excel);
        else if (overtime) exporter.exportOvertime(project, log, excel);
        else exporter.exportAttendance(project, log, excel);
    }

    /** Documents: the camera, gallery and file pickers. Must run in onCreate. */
    private void registerDocPickers() {
        docCamera = registerForActivityResult(new androidx.activity.result.contract.ActivityResultContracts.TakePicture(), ok -> {
            String name = pendingDoc;
            pendingDoc = null;
            if (name == null) return;
            File f = store.photoFile(name);
            if (!Boolean.TRUE.equals(ok) || !f.exists() || f.length() == 0) {
                //noinspection ResultOfMethodCallIgnored
                f.delete();
                return;
            }
            PhotoUtil.BG.execute(() -> {
                PhotoUtil.normalize(f);
                runOnUiThread(() -> CropView.show(this, f, () -> newDocument(name, "")));
            });
        });
        docPicture = registerForActivityResult(new androidx.activity.result.contract.ActivityResultContracts.GetContent(), uri -> {
            if (uri == null) return;
            String name = Store.newDocFile("jpg");
            File f = store.photoFile(name);
            PhotoUtil.BG.execute(() -> {
                boolean ok = PhotoUtil.copyFrom(this, uri, f);  // upright and a sensible size, like other photos
                runOnUiThread(() -> {
                    if (ok) newDocument(name, "");
                    else {
                        //noinspection ResultOfMethodCallIgnored
                        f.delete();
                        Toast.makeText(this, "Couldn't open that picture", Toast.LENGTH_LONG).show();
                    }
                });
            });
        });
        docFile = registerForActivityResult(new androidx.activity.result.contract.ActivityResultContracts.OpenDocument(), uri -> {
            if (uri == null) return;
            String original = Docs.displayName(this, uri);
            PhotoUtil.BG.execute(() -> {
                String name = Docs.copyIn(this, store, uri, original);
                runOnUiThread(() -> {
                    if (name == null) {
                        Toast.makeText(this, "Couldn't copy that file", Toast.LENGTH_LONG).show();
                        return;
                    }
                    newDocument(name, Docs.withoutExtension(original));
                });
            });
        });
    }

    private void newDocument(String file, String suggested) {
        if (isFinishing() || log == null) {
            Docs.deleteFiles(store, Collections.singletonList(file));
            return;
        }
        DayDocsPane.nameNew(this, store, log, file, suggested, this::render);
    }

    /** The Documents pane's "+  Add a document": take a photo, upload a picture or upload a file. */
    void addDocument() {
        List<Ui.SheetItem> items = new ArrayList<>();
        items.add(new Ui.SheetItem(R.drawable.ic_camera, "Take a photo of a document", () -> {
            pendingDoc = Store.newDocFile("jpg");
            try {
                docCamera.launch(FileProvider.getUriForFile(this, getPackageName() + ".files", store.photoFile(pendingDoc)));
            } catch (ActivityNotFoundException e) {
                pendingDoc = null;
                Toast.makeText(this, "No camera app on this phone", Toast.LENGTH_LONG).show();
            }
        }));
        items.add(new Ui.SheetItem(R.drawable.ic_gallery, "Upload a picture", () -> {
            try {
                docPicture.launch("image/*");
            } catch (ActivityNotFoundException e) {
                Toast.makeText(this, "No gallery app found", Toast.LENGTH_LONG).show();
            }
        }));
        items.add(new Ui.SheetItem(R.drawable.ic_folder, "Upload a file", () -> {
            try {
                docFile.launch(new String[]{"*/*"});
            } catch (ActivityNotFoundException e) {
                Toast.makeText(this, "No app on this phone can pick a file", Toast.LENGTH_LONG).show();
            }
        }));
        Ui.menu(this, null, items);
    }

    /** The Training sheet's "Read a photo of the list": take a photo or choose one, then read its rows. */
    void trainingPhoto() {
        List<Ui.SheetItem> items = new ArrayList<>();
        items.add(new Ui.SheetItem(R.drawable.ic_camera, "Take a photo", () -> {
            File f = PhotoUtil.newFile(store);
            pendingPhoto = f.getName();
            try {
                trainCamera.launch(FileProvider.getUriForFile(this, getPackageName() + ".files", f));
            } catch (ActivityNotFoundException e) {
                pendingPhoto = null;
                Toast.makeText(this, "No camera app found", Toast.LENGTH_LONG).show();
            }
        }));
        items.add(new Ui.SheetItem(R.drawable.ic_gallery, "Choose from gallery", () -> {
            try {
                trainGallery.launch("image/*");
            } catch (ActivityNotFoundException e) {
                Toast.makeText(this, "No gallery app found", Toast.LENGTH_LONG).show();
            }
        }));
        Ui.menu(this, "Read a photo of the training list", items);
    }

    /** Reads the photo's text into training rows. The photo was only for reading: it's deleted after. */
    private void readTrainingPhoto(File f, boolean camera) {
        androidx.appcompat.app.AlertDialog busy = new com.google.android.material.dialog.MaterialAlertDialogBuilder(this)
                .setMessage("Reading the photo\u2026").setCancelable(false).create();
        busy.show();
        PhotoUtil.BG.execute(() -> {
            if (camera) PhotoUtil.normalize(f);  // upright, like the other photos read
            runOnUiThread(() -> Docs.ocrBoxes(this, Collections.singletonList(f), (lines, error) -> {
                busy.dismiss();
                //noinspection ResultOfMethodCallIgnored
                f.delete();
                if (isFinishing()) return;
                TrainingImport.Paste read;
                try {
                    read = TrainingImport.fromLines(lines, project.crew, project.allCourses());
                } catch (RuntimeException e) {
                    read = new TrainingImport.Paste(new ArrayList<>(), new ArrayList<>());
                }
                String message = TrainingPane.addRead(project, log.training, read,
                        "No rows found in the photo. Hold the phone straight over the list, close up, in good light.");
                store.save();
                render();
                Toast.makeText(this, message, Toast.LENGTH_LONG).show();
            }));
        });
    }
}
