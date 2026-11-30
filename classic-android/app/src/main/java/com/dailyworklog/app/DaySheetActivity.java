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
 * when the day is started), so an old day's report shows what was entered on that day.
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

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        exporter = new ExportHelper(this);
        if (savedInstanceState != null) pendingPhoto = savedInstanceState.getString("pendingPhoto");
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
        project = store.project(getIntent().getStringExtra("project"));
        log = project == null ? null : project.findLog(getIntent().getStringExtra("log"));
        if (log == null) {
            finish();
            return;
        }
        overtime = getIntent().getBooleanExtra("overtime", true);
        training = getIntent().getBooleanExtra("training", false);
        if (training) overtime = false;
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
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (log != null && project.findLog(log.id) == null) finish();
    }

    private String title() {
        return training ? "Training" : overtime ? "Overtime" : "Attendance";
    }

    private void render() {
        if (training) TrainingPane.render(this, store, project, log, body);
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
