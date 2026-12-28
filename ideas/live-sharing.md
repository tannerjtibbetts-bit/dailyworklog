# "Live sharing" (parked idea, not built yet)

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
