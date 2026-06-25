---
name: jobs
description: Read and render the scheduled-job registry from `jobs/JOBS.md` and recent run history from `jobs/runs/` — every defined job, its schedule, enabled state, last run, and status. Read-only; renders a clean view, never mutates the registry or schedules anything. Triggered when the user wants to see scheduled-work state — e.g. "/jobs", "what jobs are scheduled?", "show the job history", "did the nightly sync run?", "which jobs are failing?".
---

# /jobs — view the scheduled-job registry

Read + render `jobs/JOBS.md` and the recent records under `jobs/runs/`.
The read-side companion to `/job` (manage) and `/schedule` (cron helper).
This skill **never mutates** the registry, **never runs a job**, and
**never touches the scheduler** — it parses and presents.

The authoritative format is in `.claude/job-rules.md` → "The job
registry" and "Run-history discipline." If this skill and that file
disagree about the format, `job-rules.md` wins.

## Behavior contract

- **Read-only.** Never edit `jobs/JOBS.md`, never write a `jobs/runs/`
  record, never run `/job sync`. To define or run a job, hand off to
  `/job`; to check a cron expression, hand off to `/schedule`.
- **Read state first.** Always read the current `jobs/JOBS.md` and scan
  `jobs/runs/` before rendering. If `jobs/JOBS.md` doesn't exist, say so
  and point at `/job` (which seeds it) — don't fabricate a registry.
- **Default view: the registry + recent runs.** Render the full job table,
  then the most recent N run records (default 5) across all jobs.
- **Surface unhealth honestly.** A job whose last run failed or timed out
  is flagged, not buried. A job that has never run while enabled + synced
  is worth a note.

## Operations

### Operation 1 — Default render (no arg)

1. Parse `jobs/JOBS.md` — every job row (name, schedule, enabled, last
   run, status, description).
2. Scan `jobs/runs/` — collect the most recent records (by filename
   timestamp).
3. Render:

```
SCHEDULED JOBS  ·  3 defined  ·  2 enabled

  ✅ nightly-sync    0 2 * * *      last 2026-06-24 02:00   ✅ ok (4m12s)
     Pull upstream + re-index
  ✅ weekly-audit    0 4 * * 1      last 2026-06-23 04:00   ✅ ok (38s)
     npm audit, mail HIGH/CRIT
  ⏸️ stale-cleanup   30 3 * * *     last 2026-06-10 03:30   ✅ ok (2s)   [disabled]
     Purge temp older than 7d

────────────────────────────────────────────────
RECENT RUNS

  2026-06-24 02:00  nightly-sync   ✅ exit 0   4m12s   (scheduled)
  2026-06-23 04:00  weekly-audit   ✅ exit 0   38s     (scheduled)
  2026-06-23 02:00  nightly-sync   ❌ exit 1   1m03s   (scheduled)  ← retried, then ok
```

Close with a one-line summary: `3 jobs (2 enabled). Last run:
nightly-sync 2026-06-24 02:00 ✅. 1 recent failure (recovered).`

### Operation 2 — Single job (`/jobs <name>`)

Render that one job in full: its `job.toml` fields (schedule, command,
environment, enabled, timeout, retry, concurrency, hooks), plus its run
history (every `jobs/runs/` record for that job, newest first).

### Operation 3 — Recent failures (`/jobs --failures`)

Scan `jobs/runs/` for records with a non-zero `exit_code` or a timeout,
newest first. Render each with the job, time, exit code, and output ref.
The fast answer to "what scheduled work has been breaking?"

### Operation 4 — Health check (`/jobs --check`)

Light read-only sanity pass (does not fix anything — that's `/job`'s
job): for each row in `jobs/JOBS.md`, confirm a matching
`jobs/<name>/job.toml` exists and its `schedule` parses (via the
`/schedule` logic); flag enabled jobs that have never run; flag jobs whose
`JOBS.md` last-run/status is stale relative to the newest `jobs/runs/`
record. Report anomalies as a short list. For installing the schedule into
the backend, point at `/job sync`.

## When NOT to use this skill

- **Defining, enabling, running, or syncing a job** → `/job`.
- **Validating or explaining a cron expression** → `/schedule`.
- **Editing the registry by hand** → just edit `jobs/JOBS.md`; this skill
  is a viewer.

## What "done" looks like

A clean rendered view of the scheduled-job registry + recent run history
in chat, and an unchanged `jobs/JOBS.md` and `jobs/runs/` on disk.
