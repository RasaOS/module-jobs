---
name: job
description: The scheduled-job driver — define a new job, enable/disable it, run it once on demand, or sync the registry into the project's scheduler backend. Reads the project's .claude/job-runner.md to discover the scheduler backend (cron / launchd / systemd / GitHub Actions / k8s CronJob / cloud) and how to install config. A job is recurring, time-triggered work (nightly build, scheduled sync, periodic audit) — NOT an agentic loop, a CI workflow, or a runbook. Triggered when the user wants to manage scheduled work — e.g. "/job nightly-sync", "/job enable weekly-audit", "/job run-now nightly-sync", "/job sync", "schedule a nightly task".
---

# /job — manage a scheduled job

The driver for `rasa.module.jobs`. One skill, four operations on the job
registry: **define**, **enable/disable**, **run-now**, **sync**. Discover
the scheduler backend from `.claude/job-runner.md` rather than hardcoding,
and keep `jobs/JOBS.md` + `jobs/runs/` current.

This skill executes the contract in `.claude/job-rules.md`; it does not
redefine it. If the two disagree, `job-rules.md` wins.

A **job** is recurring, time-triggered work. If the request is a one-off
script, an agentic auto-loop, a CI workflow, or a human runbook, this is
the wrong skill — say so.

## The job-runner (the load-bearing adapter)

Everything that varies per project lives in `.claude/job-runner.md`:

- **Scheduler backend** — cron / launchd / systemd timer / GitHub Actions
  schedule / k8s CronJob / cloud scheduler.
- **Sync mechanics** — how `/job sync` emits and installs config for that
  backend.
- **Output location + timezone** — where stdout/stderr goes; which TZ the
  schedule is interpreted in.

Read it before `sync` or `run-now`. **Never invent a sync command or
assume a backend** — if the runner doesn't name one, hard-stop and ask the
user to fill it. This module never runs a scheduling daemon itself; it
only installs definitions into the backend the runner declares.

## Behavior contract

- **Operate on the registry, not the clock.** This skill defines,
  registers, and syncs. It does not keep time — the scheduler backend
  does. `run-now` is the one operation that actually executes a job, and
  only on explicit demand.
- **`jobs/JOBS.md` is the index; `jobs/<name>/` is the definition.** Every
  operation that changes a job updates both consistently.
- **Hard blockers stop the run.** A hard blocker is a real failure, not a
  double-check:
  - `sync` with no backend named in `job-runner.md` (and none discoverable).
  - `run-now` on a job whose `command` / `run.sh` is missing.
  - An invalid `schedule` (cron expression that doesn't parse) at define
    time — surface it via `/schedule` and stop.
  - A `job.toml` that fails to parse.
- **Don't auto-commit.** Changes sit in the working tree; the user reviews
  `git diff` and commits.
- **Never overwrite project-owned work silently.** Defining a job whose
  directory already exists → stop and report; don't clobber an existing
  `job.toml` / `run.sh`.

## Operations

### Operation 1 — Define (`/job <name>`)

Scaffold a new job.

1. **Validate the name** — kebab-case, unique within `jobs/`. If
   `jobs/<name>/` already exists, **stop** ("job already defined").
2. **Create `jobs/<name>/job.toml`** from the shape in `job-rules.md`:
   `name`, a placeholder `description`, a sane default `schedule` (e.g.
   `0 2 * * *` nightly — state it as an assumption), `command = "bash
   jobs/<name>/run.sh"`, `environment` (freeform, or a pipelines-registry
   key if that module is mounted), `enabled = false`, a default `timeout`,
   `concurrency = "skip"`, a `[retry]` block, and an empty `[hooks]` block.
3. **Create `jobs/<name>/run.sh`** — an executable stub that echoes the
   job name + a timestamp and `exit 0`. The dumb shell call the project
   fills in.
4. **Validate the schedule** — run the `/schedule` logic on the chosen
   expression; if it doesn't parse, stop.
5. **Register in `jobs/JOBS.md`** — append a row with `⏸️` (disabled),
   `— never —` last-run, and the description. Defining does not enable.
6. **Report**: the created files, the default schedule (flagged as an
   assumption), and the next steps — fill `run.sh`, set `enabled = true`,
   `/job sync`.

### Operation 2 — Enable / disable (`/job enable <name>` / `/job disable <name>`)

Flip `enabled` in `jobs/<name>/job.toml` and the `✅`/`⏸️` cell in
`jobs/JOBS.md`. Enabling does **not** by itself schedule the job — remind
the user to run `/job sync` to install it into the backend. Disabling +
sync removes it from the backend (registered, not scheduled).

### Operation 3 — Run now (`/job run-now <name>`)

Execute the job once, on demand, out of schedule — to test it or to force
a run.

1. **Read `jobs/<name>/job.toml`.** Resolve `command`. If missing or the
   `run.sh` doesn't exist → hard-stop.
2. **Run `command` in the foreground**, honoring `timeout`. Capture
   stdout/stderr to where `job-runner.md` says output goes (default a log
   under `jobs/runs/logs/`). Apply the `[retry]` policy on non-zero exit.
3. **Write a `jobs/runs/` record** per `job-rules.md` (format
   `<YYYYMMDD-HHMMSS>-<job>.md`, UTC), with `trigger: run-now`, the exit
   code, duration, attempt count, and the output ref.
4. **Update `jobs/JOBS.md`** — set this job's **Last run** + **Status**
   from the new record.
5. **Report** the outcome: ok (duration) / failed (exit n) / timed out,
   and the run-record path.

`run-now` is the only operation that executes; it never touches the
scheduler backend.

### Operation 4 — Sync (`/job sync`)

Install the registry into the project's scheduler backend.

1. **Read `.claude/job-runner.md`** — resolve the backend + the emit/install
   commands. If none is named → **hard-stop** and ask the user to fill the
   runner.
2. **Collect the enabled job set** — every `jobs/*/job.toml` with `enabled
   = true`. Disabled jobs are excluded (registered, not scheduled).
3. **Translate each job's canonical cron `schedule`** into the backend's
   dialect per `job-runner.md` (crontab line / launchd plist / systemd
   timer / Actions workflow / CronJob manifest / cloud API call).
4. **Emit + install** per the runner's commands. Show the user the
   generated config (a diff against what's installed, when the backend
   allows reading it back) before installing.
5. **Report** which jobs were synced (and which were skipped because
   disabled), and where the backend config now lives.

`sync` writes scheduler config, not job definitions — it never edits
`job.toml` or `JOBS.md`.

## What you must NOT do

- **Don't run a scheduling daemon or fake a clock.** This module installs
  definitions into a real scheduler; it does not keep time. If asked to
  "just run it every night from here," explain that `sync` hands the
  schedule to the backend.
- **Don't invent a backend or sync command.** If `job-runner.md` names
  none, hard-stop. Guessing how a project schedules is the one inference
  this skill refuses.
- **Don't clobber an existing job.** Defining over an existing
  `jobs/<name>/` stops, doesn't overwrite.
- **Don't enable-and-forget.** Enabling a job without `/job sync` leaves
  it un-scheduled; always remind.
- **Don't embed the work in the definition.** The job's actual work is its
  `run.sh` (or a sibling-module entry point); `job.toml` only points at it.
- **Don't auto-commit.**

## When NOT to use this skill

- **Viewing the registry / run history** → `/jobs`.
- **Checking a cron expression** → `/schedule`.
- **A one-off script** → just run it; a job is *recurring* work.
- **CI workflow definitions** → the pipelines module.
- **A human process checklist** → a runbook, not a scheduled job.

## What "done" looks like

- **Define** — `jobs/<name>/job.toml` + `run.sh` created, registered `⏸️`
  in `JOBS.md`, schedule validated, uncommitted. A clear next-steps line.
- **Enable/disable** — `enabled` flipped in `job.toml` + the cell in
  `JOBS.md`, with a `/job sync` reminder.
- **Run-now** — the job executed once, a `jobs/runs/` record written, the
  registry's last-run/status updated, the outcome reported.
- **Sync** — the enabled job set installed into the backend per the
  runner, with a report of what synced and what was skipped.
