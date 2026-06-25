# `rasa.module.jobs` — content

This is what the module ships. It is the portable scheduled/cron-job
capability — the job-definition format, the JOBS registry, and run-history
discipline — with the one thing that varies per project — *how this
project actually schedules* — pulled out into a project-owned
`job-runner.md`.

A **job** here is *recurring, time-triggered work* (nightly builds,
scheduled syncs, periodic audits). It is **not** an agentic auto-loop, a
CI workflow definition, or a human runbook.

## What installs where

| Source | Installs to | Policy | Owner |
|---|---|---|---|
| `content/job-rules.md` | `.claude/job-rules.md` | file-replace | Element (refreshed on upgrade) |
| `content/skills/{job,jobs,schedule}/` | `.claude/skills/` | directory-mirror | Element |
| `seed/job-runner.md.template` | `.claude/job-runner.md` | skip-if-exists | **Project** (you fill it) |
| `seed/jobs/JOBS.md.template` | `jobs/JOBS.md` | skip-if-exists | Project |
| `seed/jobs/example-nightly/job.toml.template` | `jobs/example-nightly/job.toml` | skip-if-exists | Project |
| `seed/jobs/example-nightly/run.sh` | `jobs/example-nightly/run.sh` | skip-if-exists | Project |
| `seed/jobs/runs/.gitkeep` | `jobs/runs/.gitkeep` | skip-if-exists | Project |
| `seed/rasa.lock.json.template` | `.claude/rasa.lock.json` | init-only-with-sha | Project |

## The split that makes it portable

- **Element-owned (`content/`)** — the job-definition format (`job.toml`),
  the `jobs/JOBS.md` registry format, the `jobs/runs/` history discipline,
  the schedule-field rules, and the three skills. Identical for every
  project. Upgrades flow in.
- **Project-owned (`seed/`)** — the `job-runner.md` adapter (which
  scheduler backend, how `/job sync` installs config, where output goes),
  the live `jobs/JOBS.md` registry, the example job, and the `jobs/runs/`
  history dir. The project fills the runner; the registry + history
  accumulate. Never overwritten on upgrade.

The single varying concern — *how this project schedules* — lives in
`.claude/job-runner.md`, the jobs analogue of the release module's
release-gate and the task module's done-gate.

## Not a runtime daemon

This module does **not** run a scheduler. It maintains a portable registry
+ definition discipline, and `/job sync` translates definitions into the
project's scheduler backend (cron / launchd / systemd timer / GitHub
Actions schedule / k8s CronJob / cloud). That backend does the
time-triggering. Running the clock is kernel-runtime / OS territory.

## Soft cross-references (siblings, not dependencies)

A job is a schedule + a shell command; what the command invokes is the
project's business. Every cross-module reference degrades gracefully:

- **`rasa.module.pipelines`** — a job's `command` can run a pipeline
  stage or build; `environment` can name a key from the pipelines env
  registry. Without it, `command` is a raw shell call and `environment`
  is a freeform label.
- **`rasa.module.tests`** — a job can run a test suite (a nightly
  regression); without it, a raw test command.
- **`rasa.module.releases`** — a job can run a scheduled audit the
  releases module also runs on ship; the two are independent.

## Mounting into a parent

`rasa.module.jobs` is a `module` (canon Spec §6): a focused capability
mountable into a parent `domain` or `orchestrator`. A parent opts in via
its own `rasa.json`:

```json
"requires": {
  "elements": [
    { "name": "rasa.module.jobs", "version": ">=0.1.0" }
  ]
}
```

The kernel resolver pulls it in dependency order; `bin/init` installs its
`content/` + `seed/` per the table above.

## Skills

- **`/job`** — the driver: define a new job (`job.toml` + `run.sh` stub +
  register in `JOBS.md`), enable/disable, `run-now` (execute once on
  demand + record a run), and `sync` (regenerate the scheduler config from
  the registry per the runner).
- **`/jobs`** — read + render the JOBS registry + recent run history.
  Read-only.
- **`/schedule`** — validate/explain a cron expression, show the next N
  fire times, suggest common schedules. Lightweight + offline.

## See also

- `content/job-rules.md` — the job spine (the contract).
- `seed/job-runner.md.template` — the per-project scheduler adapter.
- `~/rAI/rasa-os/elements/module-releases/` — the sibling module this
  follows in shape; same adapter-seam discipline.
- `~/rAI/rasa-os/elements/module-tasks/` — the first module.
- Canon Spec §6 — the `module` kind definition.
