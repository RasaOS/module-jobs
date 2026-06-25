# Job Rules

The portable scheduled-job spine that `rasa.module.jobs` installs at
`.claude/job-rules.md`. It covers the job-definition format, the JOBS
registry, run-history discipline, the schedule field, and the principle
that jobs are dumb shell calls. **Read this file when defining, syncing,
or auditing a scheduled job.**

A **job** here is *recurring, time-triggered work* — a nightly build, a
scheduled sync, a periodic audit. It runs on a schedule, not on demand
and not in response to an event. This module is **not** for one-off
scripts (run them directly), agentic auto-loops (those are not scheduled
jobs), CI workflow definitions (that is the pipelines module), or human
process runbooks.

This file is **Element-owned** — it refreshes on upgrade. It deliberately
does **not** decide the one thing that varies per project:

- **How this project actually schedules** — the scheduler backend (cron /
  launchd / systemd timer / GitHub Actions schedule / k8s CronJob / cloud
  scheduler), how `/job sync` emits config for it, and where run output
  lands.

That lives in the project-owned **`.claude/job-runner.md`** (the jobs
analogue of the release module's release-gate and the task module's
done-gate). This file references the runner; it hardcodes neither.

## What this module is — and is NOT

This module **does not run a scheduling daemon.** It does not wake your
job at 02:00. It maintains a portable **job registry** + **definition
discipline**, and `/job sync` translates those definitions into whatever
scheduler your `job-runner.md` declares — then *that* backend (cron,
launchd, the cloud) does the actual time-triggering. Running the clock is
kernel-runtime / OS territory, not this module's.

So the division is:

- **This module owns:** the `job.toml` format, the `jobs/JOBS.md`
  registry, the `jobs/runs/` history discipline, and the `/job`,
  `/jobs`, `/schedule` skills.
- **The project owns (via `job-runner.md`):** which scheduler backend, how
  sync installs config into it, where stdout/stderr goes.
- **The OS/cloud scheduler owns:** firing the job at the scheduled time.

## Soft cross-references (degrade gracefully)

This module stands alone, but plays well with its siblings when they are
mounted. Every cross-reference below is **soft** — a convention, not a
hard dependency. A job is, at bottom, a shell command on a schedule; what
that command invokes is the project's business:

- **`rasa.module.pipelines`** — a job's `command` may run a pipeline stage
  or a build (`bash build/stages/20-build.sh`), and a job's `environment`
  may name a key from the pipelines env registry
  (`.claude/environments.json`). When the pipelines module isn't mounted,
  `command` is a raw shell call and `environment` is a freeform label.
- **`rasa.module.tests`** — a scheduled job may run a test suite (a
  nightly regression: `command = "bash tests/suites/regression.sh"`).
  Without the tests module, it's a raw test command.
- **`rasa.module.releases`** — a job could run a scheduled audit that the
  releases module also runs on ship (e.g. a weekly `npm audit`), or a
  nightly tag-hygiene check. The job and the release path are independent;
  neither requires the other.
- **Audit ledger** — significant scheduled-job events (a job repeatedly
  failing, a job disabled after an incident) can record to the project's
  audit ledger if it has one (`tasks/AUDIT.md` from the tasks module, or
  the project's own `AUDIT.md`); otherwise `jobs/runs/` is the sole
  record.

None of these are `requires.elements[]`. A job module that can't define a
job without the pipelines module mounted has failed its one purpose.

## The job definition — `jobs/<name>/job.toml`

Each job is a directory under `jobs/` holding a `job.toml` (the
definition) and a `run.sh` (the work). The definition is declarative,
backend-agnostic data; `/job sync` reads it and emits the scheduler's
native config.

### Shape

```toml
# jobs/nightly-sync/job.toml
name        = "nightly-sync"            # unique within the project; matches the dir
description = "Pull upstream data and re-index every night."
schedule    = "0 2 * * *"               # cron expression — see Schedule field below
command     = "bash jobs/nightly-sync/run.sh"   # the dumb shell call
environment = "prod"                    # soft-ref: a key in .claude/environments.json if pipelines is mounted; else a freeform label
enabled     = true                      # false = registered but not synced to the scheduler
timeout     = "30m"                      # hard kill after this; the runner enforces it
concurrency = "skip"                    # overlap policy: "skip" (skip if previous still running) | "queue" | "allow"

[retry]
max_attempts = 3                        # total attempts including the first
backoff      = "exponential"            # "none" | "fixed" | "exponential"
delay        = "1m"                     # base delay between attempts

[hooks]
on_success = ""                         # optional shell command run after exit 0
on_failure = "bash jobs/_lib/notify.sh nightly-sync"   # optional; run after final failure
```

Field notes:

- **`name`** — unique within the project, equals the directory name. The
  identity `/job`, `/jobs`, and the scheduler all key on.
- **`schedule`** — a standard 5-field cron expression (see the Schedule
  field section). The single source of "when." `/schedule` validates and
  explains it.
- **`command`** — the shell command the scheduler runs. By convention it
  calls the job's own `run.sh`, but it can be any command. **This is the
  whole "dumb shell call" idea:** the module defines, registers, and syncs;
  the actual work is a project-owned script.
- **`environment`** — which environment the job runs against. Soft-linked
  to the pipelines module's env registry when mounted; a freeform label
  otherwise.
- **`enabled`** — `false` keeps the job in the registry (documented,
  versioned) but excludes it from `/job sync` output, so it never fires.
  The clean way to pause a job without deleting it.
- **`timeout`** — the runner kills the job after this duration. A job with
  no timeout that hangs blocks the next run (under `concurrency = "skip"`)
  forever.
- **`concurrency`** — what happens when a run is still going at the next
  fire time. `skip` (default, safest), `queue` (run back-to-back), or
  `allow` (overlap). Most scheduled work wants `skip`.
- **`[retry]`** — attempt policy on failure. `max_attempts` counts the
  first try. Backoff `exponential` doubles `delay` each retry.
- **`[hooks]`** — optional `on_success` / `on_failure` shell commands. Use
  for notifications, cleanup, or chaining. Keep them dumb shell calls too.

### The "jobs are dumb shell calls" principle

A job, stripped down, is **a schedule + a shell command**. The module
adds structure (definition format, registry, history) and a sync step —
but at run time, the scheduler runs a plain command with **no agent
reasoning involved**. This is deliberate and load-bearing:

- Scheduled work fires unattended, often at night. It must be
  deterministic and debuggable from a shell, not dependent on an agent
  being in the loop.
- The work itself lives in a project-owned `run.sh` (or any command). The
  module never embeds the work — only points at it.
- Because the command is just a shell call, it can invoke a sibling
  module's entry point (`build/stages/20-build.sh`, a test suite) without
  this module knowing or caring. That is the soft cross-reference,
  expressed at the only place it needs to exist: the command string.

If you find yourself wanting the module to *do* the work (reach into a
build, parse test output, make a deploy decision), stop — that belongs in
the job's `run.sh` or a sibling module, not in the job definition.

## The job registry — `jobs/JOBS.md`

`jobs/JOBS.md` is the **live registry** (project-owned, seeded once): the
human-readable index of every defined job, its schedule, last run, and
status. It is the at-a-glance answer to "what scheduled work does this
project have, and is it healthy?"

`/job` keeps it current (registering on define, updating last-run on
`run-now`); `/jobs` renders it. The user does not maintain it by hand.

### Format

```markdown
# Jobs

Scheduled work for this project. `/job` maintains this table; `/jobs`
renders it. Schedule is a cron expression (see `.claude/job-rules.md`).

| Job | Schedule | Enabled | Last run | Status | Description |
|---|---|---|---|---|---|
| nightly-sync | `0 2 * * *` | ✅ | 2026-06-24 02:00 | ✅ ok (4m12s) | Pull upstream + re-index |
| weekly-audit | `0 4 * * 1` | ✅ | 2026-06-23 04:00 | ✅ ok (38s) | npm audit, mail HIGH/CRIT |
| stale-cleanup | `30 3 * * *` | ⏸️ | 2026-06-10 03:30 | ✅ ok (2s) | Purge temp older than 7d (paused) |
```

Column conventions:

- **Job** — the `name` (and directory). Links the row to
  `jobs/<name>/job.toml`.
- **Schedule** — the cron expression, in backticks.
- **Enabled** — `✅` enabled / `⏸️` disabled (registered but not synced).
- **Last run** — `YYYY-MM-DD HH:MM` of the most recent `jobs/runs/` record
  for this job, or `— never —`.
- **Status** — outcome of the last run: `✅ ok (<duration>)`,
  `❌ failed (exit <n>)`, `⏱️ timed out`, or `— never —`.
- **Description** — one line, from the job's `description` field.

## Run-history discipline — `jobs/runs/`

Every run appends a record to `jobs/runs/` — the audit trail for
scheduled work. Without it, a job that has been silently failing every
night for a week is invisible. With it, history is a directory you can
`ls`.

### Record format

One file per run, named `<YYYYMMDD-HHMMSS>-<job>.md` (UTC), so the
directory sorts chronologically:

```markdown
# nightly-sync — 2026-06-24 02:00:03 UTC

- job: nightly-sync
- started: 2026-06-24T02:00:03Z
- finished: 2026-06-24T02:04:15Z
- duration: 4m12s
- exit_code: 0
- attempt: 1 of 3
- trigger: scheduled        # "scheduled" | "run-now" | "retry"
- output: jobs/runs/logs/20260624-020003-nightly-sync.log
```

Discipline:

- **Append-only.** A run record is never edited after the run finishes.
  Re-runs write new records.
- **`exit_code` is the truth.** `0` is success; anything else is a
  failure, and the retry policy applies before the *final* record is
  written.
- **`output`** points at where stdout/stderr landed (a sibling log file, a
  cloud log URL — wherever `job-runner.md` says output goes). The record
  stays small; the log carries the bulk.
- **Last-run status flows up.** After a run, `/job` (or the runner)
  updates that job's **Last run** + **Status** cells in `jobs/JOBS.md`
  from the newest record. The registry table is a derived view of the run
  history.
- **History is project-owned and worth keeping.** Old records are the
  record of what ran and whether it worked. Prune on the project's own
  retention policy (e.g. a `stale-cleanup` job), not casually.

## The schedule field — cron expressions

`schedule` is a standard **5-field cron expression**:

```
┌──────── minute        (0-59)
│ ┌────── hour          (0-23)
│ │ ┌──── day-of-month  (1-31)
│ │ │ ┌── month         (1-12)
│ │ │ │ ┌ day-of-week   (0-6, Sun=0)
│ │ │ │ │
* * * * *
```

Common patterns:

| Expression | Meaning |
|---|---|
| `0 2 * * *` | every day at 02:00 |
| `0 * * * *` | every hour, on the hour |
| `*/15 * * * *` | every 15 minutes |
| `0 4 * * 1` | every Monday at 04:00 |
| `0 0 1 * *` | first of every month at 00:00 |
| `30 3 * * 1-5` | weekdays at 03:30 |

Rules:

- **The schedule is in the runner's timezone.** Cron, launchd, and the
  cloud each have their own TZ assumptions; `job-runner.md` declares which
  one this project uses (UTC is the safe default). State it — a job that
  fires at "2 AM" in an unstated timezone is a latent bug.
- **`/schedule` validates and explains.** Before committing a schedule,
  run `/schedule "<expr>"` — it parses the expression, explains it in
  English, and shows the next N fire times. It is lightweight and offline;
  it does not reach the network.
- **Backend dialect is the runner's problem.** GitHub Actions and k8s
  CronJob accept standard 5-field cron; launchd uses `StartCalendar
  Interval` plists; systemd uses `OnCalendar`. The `job.toml` always
  carries the **canonical cron expression**; `/job sync` translates it to
  the backend's dialect per `job-runner.md`. Author once, in cron.

## Syncing to the scheduler — `/job sync`

The registry is portable data; the scheduler is project-specific machinery.
`/job sync` is the bridge. It reads every **enabled** job's `job.toml` and
emits/installs the scheduler config per `.claude/job-runner.md`:

- **cron** → a crontab fragment (or a managed block in the user's
  crontab).
- **launchd** → a `.plist` per job in `~/Library/LaunchAgents/`.
- **systemd** → a `.service` + `.timer` unit pair per job.
- **GitHub Actions** → a workflow with `on: schedule: - cron: …`.
- **k8s CronJob** → a `CronJob` manifest per job.
- **cloud scheduler** → the provider's scheduled-task API call.

Disabled jobs are excluded from sync output (registered but never
scheduled). The exact emit + install commands live in `job-runner.md` —
this module owns *what* to sync (the enabled job set), the project owns
*how* to install it.

## Defining a new job (the happy path)

1. `/job <name>` — scaffolds `jobs/<name>/job.toml` (with a sane default
   schedule + the dumb-shell-call `command`) and a `run.sh` stub, then
   registers the job in `jobs/JOBS.md` as `⏸️` (disabled) until you flesh
   it out.
2. Fill `run.sh` with the actual work (or point `command` at an existing
   script / sibling-module entry point).
3. `/schedule "<expr>"` — sanity-check the cron expression and its next
   fire times.
4. Set `enabled = true` in `job.toml` when ready.
5. `/job sync` — install the schedule into the project's scheduler backend
   per `job-runner.md`.
6. Optionally `/job run-now <name>` — execute once on demand to confirm it
   works; this writes a `jobs/runs/` record like any scheduled run.
