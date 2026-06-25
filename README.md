# RasaOS Module · Jobs

**Canonical name:** `rasa.module.jobs`
**Repo / folder:** `module-jobs`
**Kind:** `module` (canon Spec §6 — *a focused capability that extends a domain or orchestrator, mountable into one or more parents*)
**Contract:** Element Contract v1.3.0
**Version:** 0.1.0
**Status:** Live. Engineering-scoped scheduled-job module; sibling to `rasa.module.releases` / `pipelines` / `tests`.

## What this is

A portable **scheduled/cron-job** capability that mounts into **any**
domain or orchestrator. A job here is *recurring, time-triggered work* — a
nightly build, a scheduled sync, a periodic audit. The module owns the
job-definition format (`job.toml`), the `jobs/JOBS.md` registry, and
run-history discipline (`jobs/runs/`), with the one genuinely per-project
concern — *how this project actually schedules* — pulled out into a
project-defined **job-runner**.

```
jobs/<name>/job.toml  →  /job sync  →  scheduler backend (cron/launchd/Actions/k8s/…)  →  fires on schedule
       (definition)        (install)         (the project's, per job-runner.md)            →  jobs/runs/ record
```

## Scope — scheduled work, nothing else

This module is **scheduled/cron jobs only**. It is **not**:

- agentic auto-`*` loops,
- CI workflow definitions (that's `rasa.module.pipelines`),
- human process runbooks.

Time-triggered work with a schedule + run history. That's the whole job.

## Not a runtime daemon

The module does **not** run a scheduler. It maintains a portable registry +
definition discipline, and `/job sync` translates definitions into the
project's scheduler backend. That backend does the time-triggering.
Running the clock is kernel-runtime / OS territory — this module hands off
the schedule and gets out of the way.

## Engineering-scoped, with a seam

Like its siblings, this module is frankly engineering-shaped — it speaks
cron, exit codes, retries, and shell commands, because scheduled work *is*
that. What it refuses to hardcode is the one slice that genuinely varies
between projects:

- **How this project schedules** — the backend (cron / launchd / systemd
  timer / GitHub Actions schedule / k8s CronJob / cloud scheduler), how
  `/job sync` installs config, and where output goes.

That lives in the project-owned **`.claude/job-runner.md`** (seeded
`skip-if-exists`), the jobs analogue of the release module's release-gate
and the task module's done-gate.

## Greenfield (and that's noted)

Unlike releases / pipelines / tests, `rasa.domain.code` has no direct
scheduled-cron-jobs system to distill, so this module is **greenfield** —
but it follows the identical module skeleton and adapter-seam discipline as
`rasa.module.releases`.

## The job-runner — how it adapts per project

`/job sync` reads `.claude/job-runner.md`. It declares:

- **cron** → a managed crontab block.
- **launchd** → a `.plist` per job in `~/Library/LaunchAgents/`.
- **GitHub Actions** → a workflow with `on: schedule: - cron: …`.
- **k8s CronJob** → a `CronJob` manifest per job.

`job-rules.md` references the runner; the definition format, registry, run
history, and version discipline stay identical everywhere.

## Plays well with its siblings (soft references)

A job is a schedule + a shell command; what the command runs is the
project's business.

- **`rasa.module.pipelines`** — a job's `command` can run a pipeline stage
  / build; `environment` soft-links the pipelines env registry.
- **`rasa.module.tests`** — a nightly job can run a test suite for
  scheduled regression.
- **`rasa.module.releases`** — a scheduled audit job can run the same audit
  the release path runs on ship.

Every cross-reference degrades gracefully — no hard dependency.

## Install / mount

A parent domain or orchestrator opts in via its own `rasa.json`:

```json
"requires": {
  "elements": [
    { "name": "rasa.module.jobs", "version": ">=0.1.0" }
  ]
}
```

The kernel resolver pulls it in dependency order; the declarative install
applies `element.files[]` + `seed.files[]`. For local install testing,
`bin/init <target-dir>` copies the content per the manifest. See
[`content/README.md`](content/README.md) for the full file-by-file map.

## Layout

- `content/job-rules.md` — the job spine (Element-owned).
- `content/skills/` — `/job`, `/jobs`, `/schedule`.
- `seed/job-runner.md.template` — the per-project scheduler adapter.
- `seed/jobs/JOBS.md.template` — the live job registry (project-owned).
- `seed/jobs/example-nightly/` — an example job (`job.toml` + `run.sh`).
- `seed/jobs/runs/.gitkeep` — the run-history dir.
- `bin/init`, `bin/check-manifest` — the canonical installer + manifest checker.

## See also

- `~/rAI/rasa-os/elements/module-releases/` — the sibling module this follows in shape.
- `~/rAI/rasa-os/elements/module-tasks/` — the first module; the shape this lineage follows.
- `~/rAI/rasa-os/elements/domain-code/content/pipeline-rules.md` — the "structure+vocab Element-owned, commands project-owned, dumb shell calls at run time" philosophy this mirrors.
- Canon Spec §6 — the `module` kind.
- `~/rAI/rasa-os/elements/REGISTRY.md` — live Element registry.
