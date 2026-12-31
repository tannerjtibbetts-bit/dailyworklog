# "Live sharing" (built: sign-in in 6.1.0, shared projects in 6.2.0)

Tanner's name for it: **live sharing** (sharing between devices). Raised 2026-12-27; parked, then picked up again the same day.

## What he wants
Information entered on one device shows up on the others: iPhones, Android phones (Samsung included) and
the Windows and Mac computer versions, all on the same projects.

## What was proposed
- An online database every device signs in to; changes appear on the others within seconds.
- Use a service that fully works on iPhone, Android, Windows and Mac (e.g. Supabase; Firebase's Windows
  support is only meant for testing).
- Sign-in for everyone (email, or Apple / Google sign-in). Apple requires account deletion inside the app.
- Who sees what: undecided. Either shared projects (invite crew to a project; owner approval can carry
  over) or everything kept in step across one person's own devices. Ask him which.
- Works offline and catches up on reconnect; when two people change the same thing, the last change wins.
- Photos and documents stored online too: probably free to a few dollars a month for a crew.
- Crew names and attendance would be stored online: he should check his company is fine with that.
- Backup / Restore stays as a safety copy.
- The classic Android (Termux) app is separate code: it would need the sharing built again, or the crew
  moves to the new app for this.
- Size: the biggest change so far.

## Decided (2026-12-27)
- Shared projects: people work together on the same projects and share the data (logs, fields, notes,
  photos, attendance, overtime, training, documents, sea cans, yearly report).
- Contacts stay private on each person's own device (Contacts tab, crew phone numbers, Employee/BP/DISN
  numbers). The one exception: when a crew member is assigned to a field or task, others can see the
  assigned person's name on it.
- New app only (iPhone, Android, Windows, Mac), all exactly the same. The classic Termux app stays separate
  for now: it is Tanner's master copy, no sharing in it.
- Joining: every shared project has its own unique join code. Anyone given the code can join that project
  (and only that project). A person can join as many projects as they have codes for. Proposed: the person who shared it can make a new code (the old one stops
  working) and remove people.
- Sign-in (asked 2026-12-28): one account per person, signed in on phone, desktop and laptop at once.
  Proposed: email + password (works the same on all four), optional Apple / Google buttons later (Apple
  requires "Sign in with Apple" on iPhone if Google is offered). Proposed: everything of yours follows your
  account to your own devices, including private things (contacts, crew numbers, unshared projects),
  which still never show to anyone else. Waiting for him to confirm.
- Approval to use the app (asked 2026-12-28): one-time approval with a generic approval password that the
  app owner/administrator hands out. A new person signs up with it, and is then straight away asked to set
  their own account password. The administrator must change the generic password every year; the app
  reminds the administrator (proposed: 30 days and 7 days before, and on the day). Proposed details:
  - Checked on the online server, never stored in the app, so it can't be read out of the app.
  - The yearly change only affects new sign-ups: people already approved stay approved. If it runs out
    before it's changed, nobody new can join until the administrator sets a new one.
  - The administrator (Tanner, maybe more later) has an Admin screen: set the new approval password, see
    who is approved, and remove someone's approval.
  - Replaces the Android-only owner key in the new app (the classic app keeps its own).
  - Apple review needs a working test account (and the approval password) in the review notes.
- Renewal (asked 2026-12-28): replaces "approved for good". The administrator picks a renewal period of
  1 year or 2 years. When a person's approval runs out they are timed out (can't use the shared data) until
  they get the current approval password from the administrator, enter it, and set a new account password.
  Decided: each person's clock starts the day their membership starts (their own approval date). The
  approval password always lasts 1 year (whatever the renewal period), so there is a new one by the time
  renewals come due. Proposed: the person is warned in the app 30 and 7 days before; the Admin screen
  shows each person's renewal date.
- Starting and joining (asked 2026-12-28): anyone (phone or desktop) can start a new project. The person
  who starts it is the project's owner and the only one who gets its join code to hand out. There is a
  "Join a project" button: a pop-up asks for the code. When someone joins, the phone number and email from
  their own profile are added to that project's member directory (seen by the project's members).
  This is separate from the private Contacts tab and the crew numbers each person typed themselves.
  Proposed: a member can "Leave project"; the owner can remove members.
  Confirmed: a project's directory holds only that project's members (the owner and people who entered
  its code), each with their own profile phone and email. Nobody's own contacts list is ever added.

## Sign-in comes first (decided 2026-12-28)
- No copy of Daily Work Flow may be used without signing in: iPhone, Samsung / Android, Windows and Mac.
  Today the Daily Work Flow builds have no owner key, so they open straight in; the GitHub repo and its
  downloads page are public. Until sign-in ships: don't share the download link, and keep the iPhone app to
  TestFlight internal testing (no external beta review, no App Store submission).
- Tanner chose the approval-password design above (accounts with email + password, generic approval
  password from the admin, 1- or 2-year renewals), on Supabase. Build this sign-in part first, then sharing.


## Built (2026-12-31, version 6.2.0)
- `supabase/sharing.sql`: shared_projects (owner, 8-letter join code), project_members (name / phone / email from
  their profile), project_parts ('head' + one 'log:<id>' per day, version + seq), file storage bucket
  "project-files" (one folder per project, members only). Only approved people can share or join.
- App (`lib/share/`): every 10 s and 2 s after each save, fetch changed parts (since the last seq), merge
  three-way (base / mine / theirs, item by item by id; same field changed on both: this device's change wins),
  send changed parts with a version check, upload / download photos. Private keys (phones, emails, Employee /
  BP / DISN numbers, assignTexts) never leave the device.
- Not done yet: everything of yours following your account to your own devices (unshared projects, contacts);
  instant push (Supabase Realtime) instead of checking every 10 s.
- Changed 2026-12-31 (Tanner): the project's crew phone numbers and the report email list ARE shared with the
  project's members (sub-foremen join; most of the crew don't have the app). Only numbers of people on that
  project's crew go; the Contacts tab, Employee / BP / DISN numbers and who-gets-texts stay on the device.
- Changed again 2026-12-31 (Tanner): Employee / BP / DISN numbers are shared too (same rule: only people on that
  project's crew). Only who-gets-texts-when-assigned and the Contacts tab stay on the device.
- Changed again 2026-12-31 (Tanner): who gets a text when assigned (set per crew member in Manage Crew) is shared
  too, so the foreman's choice applies when sub-foremen assign. Most of the crew never has the app.
