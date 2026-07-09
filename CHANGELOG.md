# CHANGELOG — `rasa.module.jobs`

Reverse-chronological. Each entry is a version bump.

---

## 0.1.3 — 2026-07-09

### Element identity layer (canon SA-025)

- Added `rasa.identity` ("the RasaOS module for scheduled jobs"); `bin/init` generates `.claude/rasa-identity.md` from it every install + stamps project-owned `.claude/rasa-deployment.md`; ships `/whoami`; CLAUDE.md "Who you are" header.

## 0.1.2 — 2026-07-09

### Added generic `/sync` + `/promote` + `/kit`-aware `bin/init` (canon SA-024)

- `bin/init` now clones the Element source into `<project>/kit/<element>/`; `/sync` smart-pulls upstream, `/promote` smart-pushes local edits back upstream (both directory-mirror → installed into consumers).

## 0.1.1 — 2026-07-09

### `parent_kind` → `[domain, tenant]` (canon SA-023)

- The `orchestrator` kind was folded into `tenant`; this module now mounts into a tenant or a domain (`requires.parent_kind: ["domain", "tenant"]`, was `["domain", "orchestrator"]`).

## 0.1.0 — 2026-06-24 — INITIAL

**Engineering-scoped scheduled-job module — one of four (releases,
pipelines, tests, jobs) authored together as siblings to the first module,
`rasa.module.tasks`.** A portable scheduled/cron-job capability that mounts
into any parent domain or orchestrator.

### Scope decision (the user's, explicit)

"Jobs" here means **scheduled/cron jobs** — recurring, time-triggered work:
nightly builds, scheduled syncs, periodic audits. It is **NOT**:

- agentic auto-`*` loops (those aren't scheduled jobs),
- CI workflow definitions (that's `rasa.module.pipelines`),
- human process runbooks (those are docs, not scheduled work).

The whole module stays tightly on time-triggered work with a **schedule +
run history**.

### Greenfield, but on the established module shape

Unlike its three siblings (releases, pipelines, tests), `domain-code` has
no direct scheduled-cron-jobs system to distill — so this is **greenfield**.
It nonetheless follows the identical `module` skeleton (copied verbatim from
`rasa.module.releases`: `bin/init`, `bin/check-manifest`, `LICENSE`,
`.gitignore`, `seed/rasa.lock.json.template`) and the same adapter-seam
discipline.

### What it is

- **Kind:** `module` (canon Spec §6) — opt-in, mountable into a parent
  `domain` or `orchestrator` via the parent's `requires.elements[]`.
  `requires.parent_kind: [domain, orchestrator]`.
- **Contract:** Element Contract v1.3.0. `bin/check-manifest` GREEN;
  conforms to `RasaOS/schema` v0.1.0.

### The portable job spine (Element-owned)

- **Job definition** — `jobs/<name>/job.toml`: `name`, `schedule` (cron),
  `command` (the dumb shell call), `environment`, `timeout`, `[retry]`
  (max_attempts / backoff / delay), `[hooks]` (on_success / on_failure),
  `enabled`, `concurrency` (skip / queue / allow).
- **Job registry** — `jobs/JOBS.md`: a table of defined jobs with schedule
  + enabled state + last-run + status. The at-a-glance "what scheduled work
  exists and is it healthy."
- **Run-history discipline** — `jobs/runs/`: one append-only record per run
  (timestamp, job, exit code, duration, attempt, output ref). The audit
  trail for unattended work.
- **The "jobs are dumb shell calls" principle** — the module defines,
  registers, and syncs; the actual work is a project-owned `run.sh`. No
  agent reasoning at run time.
- **Skills** — `/job` (the driver: define / enable / disable / run-now /
  sync), `/jobs` (read+render the registry + run history, read-only),
  `/schedule` (validate/explain a cron expression, next-N fire times,
  suggest common schedules — lightweight + offline).

### The job-runner (the load-bearing adapter)

Per the "engineering-scoped + seams" discipline, the module keeps the job
vocabulary but delegates the one genuinely per-project concern to a
project-owned adapter:

- `.claude/job-runner.md` (seeded `skip-if-exists`) declares **how this
  project actually schedules** — the scheduler backend (cron / launchd /
  systemd timer / GitHub Actions schedule / k8s CronJob / cloud scheduler),
  how `/job sync` emits + installs config for it, the timezone, and where
  run output goes. `/job sync` hard-stops if no backend is declared. Ships
  with a minimum-honest default + commented examples for cron, launchd,
  GitHub Actions schedule, k8s CronJob, systemd, and cloud. The jobs
  analogue of `module.releases`' release-gate and `module.tasks`' done-gate.

### NOT a runtime scheduler daemon

The module **does not run a scheduling daemon** and does not keep time. It
maintains a portable registry + definition discipline; `/job sync`
translates definitions into whatever scheduler the runner declares, and
*that* backend (cron, launchd, the cloud) does the actual time-triggering.
Running the clock is kernel-runtime / OS territory.

### Soft cross-references (siblings, not dependencies)

A job is a schedule + a shell command; what the command invokes is the
project's business:

- `module.pipelines` → a job's `command` can run a pipeline stage / build;
  `environment` can soft-link a key from the pipelines env registry.
- `module.tests` → a scheduled job can run a test suite (nightly
  regression).
- `module.releases` → a scheduled audit job can run the same audit the
  release path runs on ship.

All present-if-mounted, graceful-if-absent. No hard `requires.elements[]`.

### Install shape

- **Element-owned (`element.files[]`, refreshed on upgrade):**
  `job-rules.md`, `skills/{job,jobs,schedule}/`.
- **Project-owned (`seed.files[]`, `skip-if-exists`):** `job-runner.md`,
  `jobs/JOBS.md`, the example job (`jobs/example-nightly/job.toml` +
  `run.sh`), the `jobs/runs/.gitkeep` history dir, and the stamped
  `rasa.lock.json`. Each concrete seed file is registered individually
  (bin/init's seed loop is file-by-file, not directory-mirror).

### Provenance / decisions

- **Greenfield**, not distilled — but shape-identical to `module.releases`.
- **Boundary decision:** the module owns definitions + registry + sync; the
  scheduler backend is project-owned via `job-runner.md`; the actual
  time-triggering is the OS/cloud scheduler's. Deliberately NOT a daemon.
- **Scope guard:** scheduled/cron jobs only — no auto-loops, no CI workflow
  authoring, no runbooks.
