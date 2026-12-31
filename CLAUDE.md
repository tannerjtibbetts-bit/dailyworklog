# Daily Work Log

Tanner's app for logging daily field work (checklists of fields, crew, texts, reports, overtime,
notes, sea can movements). Tanner is not technical and works from his phone: explain things in
plain words and give exact steps.

## The two apps
- `classic-android/` — **the stand-alone Samsung master** ("Daily Work Log", Java, package
  `com.dailyworklog.app`). Tanner builds it on his phone in Termux: he unzips a `DailyWorkLog-vX.Y.zip` of
  this folder (as `DailyWorkLog/`) into `~` and runs `bash ~/DailyWorkLog/build-termux.sh`, then installs
  and taps Update. Bump `versionCode` / `versionName` in `app/build.gradle` for every zip. JVM tests of its
  logic are in `classic-android/tests/`. **Since 2026-12-28 it is left alone** (his master copy): no new
  features, no sharing, and its manual folder is no longer refreshed, unless Tanner asks.
- `mobile/` — **Daily Work Flow** (Flutter), the connected app for iPhone, Android (Samsung) and computers.
  Same `worklog.json` format, so Backup / Restore moves work between the two apps. Its own app IDs
  (`com.dailyworkflow.app` on Android, iPhone and Mac), so on a Samsung it sits next to the master instead of
  replacing it. Logo: `mobile/assets/brand/dwf_logo.png` (also the app icons). `flutter analyze` and
  `flutter test` must pass. CI (`.github/workflows/mobile.yml`) builds Android, iOS, Windows and Mac;
  `codemagic.yaml` makes signed iPhone builds for TestFlight / the App Store.
- Downloads for Samsung / Android, Windows and Mac: CI puts the newest builds on the "Daily Work Flow
  downloads" release (tag `daily-work-flow`):
  `https://github.com/tannerjtibbetts-bit/dailyworklog/releases/latest`. The iPhone app goes on the App Store.
- The computer builds (`mobile/windows/`, `mobile/macos/`) swap phone-only things (camera, texts, reading
  text in photos, speech, calendar) for computer ones where `isDesktop` (`lib/ui/platform.dart`) is true.
  Sign-in (since 6.1.0) and live sharing of projects (since 6.2.0) run on Supabase: `supabase/setup.sql`
  then `supabase/sharing.sql` (run in the SQL Editor); app code in `mobile/lib/account/` and
  `mobile/lib/share/`. Design notes in `ideas/live-sharing.md`. Backup / Restore still works.

New features go into Daily Work Flow (`mobile/`) only, unless Tanner says otherwise.

## The user manual — always update it
The in-app user manual (Support → User manual, on the opening screen, the sign-in screen and
profile → More…) is `mobile/assets/manual/manual.json`, with screenshots `mobile/assets/manual/*.png`.
(The classic app has its own frozen copy in `classic-android/app/src/main/assets/manual/`.)

**Whenever anything in the app changes, update the manual in the same change:** edit or add the
sections in `manual.json` (quote button labels exactly as the app shows them; mark features only
in the new app `"newAppOnly": true`, only in the classic app `"classicOnly": true`), re-take any
screenshot that no longer matches, and run
`flutter test test/manual_test.dart` (checks links, pictures and search).

## Parked ideas
Ideas Tanner asked to hold for later are in `ideas/`. When he mentions one by name, read its file first.
- "email report": `ideas/email-report.md` (report emailed automatically every day at a set time)
- "live sharing": `ideas/live-sharing.md` (phones and computers sharing the same projects live)
