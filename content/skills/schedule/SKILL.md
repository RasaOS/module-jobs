---
name: schedule
description: The schedule helper for scheduled jobs — validate and explain a cron expression in plain English, show the next N fire times, and suggest common schedules (nightly, hourly, weekly). Lightweight and fully offline — it never reaches the network and never installs anything. Triggered when the user is working out a job's `schedule` field — e.g. "/schedule 0 2 * * *", "explain this cron expression", "when does */15 * * * * fire next?", "what's the cron for every Monday at 4am?".
---

# /schedule — validate, explain, and suggest cron schedules

A small, offline helper for the `schedule` field of a `job.toml`. It does
three things: **validate + explain** a cron expression, **show the next N
fire times**, and **suggest** a common schedule from a plain-English ask.
It never reaches the network, never edits a job, and never installs
anything into a scheduler.

The authoritative format is in `.claude/job-rules.md` → "The schedule
field." Standard 5-field cron is the canonical form a `job.toml` carries;
backend dialect translation (launchd, systemd, etc.) is `/job sync`'s job,
not this skill's.

## The 5-field cron format

```
┌──────── minute        (0-59)
│ ┌────── hour          (0-23)
│ │ ┌──── day-of-month  (1-31)
│ │ │ ┌── month         (1-12)
│ │ │ │ ┌ day-of-week   (0-6, Sun=0)
│ │ │ │ │
* * * * *
```

Field syntax: `*` (any), `5` (exact), `1-5` (range), `*/15` (step),
`1,15` (list), and combinations (`0-30/10`). Day-of-week `0` and `7` both
mean Sunday in most cron dialects; prefer `0`.

## Behavior contract

- **Offline only.** No network calls. The next-fire-time computation is
  pure date arithmetic on a 5-field cron expression — do it locally (a
  short Python snippet is fine; do not import a package that isn't in the
  stdlib).
- **Read-only.** Never write a `job.toml`, never edit `jobs/JOBS.md`,
  never call `/job sync`. This skill only computes + explains.
- **Validate strictly, explain plainly.** Reject malformed expressions
  with a precise reason (which field, what's wrong). For valid ones, give
  a one-line English gloss anyone can check against intent.
- **Assume the job's timezone is the runner's.** State the timezone
  assumption when showing fire times (UTC unless the user says
  otherwise); a "2 AM" with no TZ is a latent bug — name it.

## Operations

### Operation 1 — Validate + explain (`/schedule "<expr>"`)

1. **Parse** the 5 fields. On any malformed field, **stop** with a precise
   error: which field, the bad token, and the valid range/syntax.
2. **Explain** in one English line: e.g. `0 2 * * *` → "every day at
   02:00"; `30 3 * * 1-5` → "at 03:30 on weekdays (Mon-Fri)"; `*/15 9-17 *
   * *` → "every 15 minutes between 09:00 and 17:59, every day."
3. **Render** the field breakdown:

```
0 2 * * *   →  every day at 02:00 (UTC assumed)

  minute       0
  hour         2
  day-of-month *  (any)
  month        *  (any)
  day-of-week  *  (any)
```

### Operation 2 — Next fire times (`/schedule "<expr>" --next N`)

Compute the next `N` times the expression fires (default 5), from now (or
from a `--from "<ISO timestamp>"` if given), in the assumed timezone:

```
0 2 * * *  →  next 5 fires (UTC):
  2026-06-25 02:00
  2026-06-26 02:00
  2026-06-27 02:00
  2026-06-28 02:00
  2026-06-29 02:00
```

Pure local date arithmetic — iterate forward minute-by-minute (or smarter)
matching the 5 fields. No external service.

### Operation 3 — Suggest (`/schedule suggest "<plain english>"`)

Map a plain-English cadence to a cron expression, and show it through
Operation 1 so the user can confirm:

| Ask | Suggested |
|---|---|
| "every night" / "nightly" | `0 2 * * *` (02:00) |
| "every hour" | `0 * * * *` |
| "every 15 minutes" | `*/15 * * * *` |
| "every weekday morning" | `0 9 * * 1-5` |
| "every Monday" | `0 4 * * 1` |
| "weekly" | `0 4 * * 0` (Sunday 04:00) |
| "first of the month" | `0 0 1 * *` |
| "every 6 hours" | `0 */6 * * *` |

Offer the closest match, explain it, and note the assumed time-of-day so
the user can adjust. When the ask is ambiguous ("a few times a day"),
present 2-3 options rather than guessing one.

## When NOT to use this skill

- **Defining / enabling / running / syncing a job** → `/job`.
- **Viewing the registry or run history** → `/jobs`.
- **Translating cron to a backend dialect** (launchd plist, systemd
  `OnCalendar`) → that's `/job sync`, driven by `job-runner.md`. This
  skill speaks canonical 5-field cron only.

## What "done" looks like

For validate/explain: a clear pass/fail with a one-line English gloss and
the field breakdown. For next-fires: a list of the next N timestamps with
the timezone stated. For suggest: a cron expression mapped from the ask,
explained, with the time-of-day assumption flagged. Nothing written to
disk; no network touched.
