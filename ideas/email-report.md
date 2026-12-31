# "Email report" (parked idea, not built yet)

Tanner's name for it: **email report**. Raised 2026-11-30; he said hold it and he'll come back to it.

## What he wants
Pre-set one or more email addresses that get a copy of the day's report automatically at a set time
every day, so it goes out even if he forgets.

## What was proposed
- **Android (both apps on Android):** fully automatic. A scheduled background job at the chosen time builds
  that day's report (PDF, optionally Word/Excel) and sends it through his own email account (e.g. Gmail with
  a one-time "app password", stored only on the phone). Needs the phone on with signal; sends when it is back
  if not. Battery saver can delay a few minutes. If there is no log that day: skip it, or send a
  "no log today" note (his choice).
- **iPhone:** Apple doesn't allow silent background email or reliable timed wake-ups. Closest: a notification
  at the set time ("Daily report ready - tap to send") that opens the email already filled in (recipients,
  subject, report attached), one tap on Send. Fully automatic on iPhone would need an online server
  (ongoing cost, reports stored on it): not recommended unless really needed.
- Size: similar to the calendar link reminders feature (4.56).

## Questions still to ask him when he comes back to it
1. Which address sends it (Gmail, or something else such as a work Outlook)?
2. Same recipient list for every project, or a list per project?
3. What time, and which days (e.g. Monday to Friday)?
4. Attachments: PDF only, or PDF plus Word/Excel?
5. No log that day: skip, or send a "no log today" email?
