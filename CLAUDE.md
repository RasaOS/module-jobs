# CLAUDE.md — `rasa.module.jobs`

> **Who you are (SA-025).** `rasa.module.jobs` — the RasaOS module for scheduled jobs. Substrate: **RasaOS**; role: **module**. On install `bin/init` renders this into `.claude/rasa-identity.md`; `/whoami` composes the full identity with the project's deployment layer.


Per-repo working contract for Claude sessions opened inside this folder.
Extends `~/.claude/CLAUDE.md` and the workspace `~/rAI/rasa-os/CLAUDE.md`
(the `rasa.tenant.rasaos` tenant's contract); does not override them.

## What you are when you're in this folder

You are working on **`rasa.module.jobs`** — an engineering-scoped
`module`-kind Element: portable **scheduled/cron-job** management,
reshaped to mount into any parent domain or orchestrator. It is one of
four engineering modules authored together (releases, pipelines, tests,
jobs), siblings to the first module, `rasa.module.tasks`.

A `module` (canon Spec §6) is "a focused capability that extends a domain
or orchestrator, mountable into one or more parents." Parents pull it in
via their own `requires.elements[]`.

## The scope guard (read this first)

"Jobs" here means **scheduled/cron jobs** — recurring, time-triggered
work: nightly builds, scheduled syncs, periodic audits. Work that runs on
a **schedule** and keeps a **run history**. This was the user's explicit
choice. It is **NOT**:

- agentic auto-`*` loops,
- CI workflow definitions (that's `rasa.module.pipelines`),
- human process runbooks.

If you find yourself drifting toward any of those, stop — they belong in a
different module (or aren't a module at all).

## The load-bearing idea: this module is NOT a scheduler daemon

This module **does not run a scheduling daemon** and does not keep time. It
maintains a portable **job registry** + **definition discipline**, and
`/job sync` translates definitions into whatever scheduler the project's
`.claude/job-runner.md` declares. *That* backend (cron, launchd, the
cloud) does the actual time-triggering. Running the clock is
kernel-runtime / OS territory.

So the one genuinely per-project concern — **how this project actually
schedules** (the backend, how sync installs config, where output goes) —
lives in the project-owned `.claude/job-runner.md` (seeded
`skip-if-exists`), the jobs analogue of `module.releases`' release-gate and
`module.tasks`' done-gate. `content/` references the runner; it hardcodes
neither a backend nor a sync command.

If you're about to bake `crontab` / `launchctl` / a specific `.plist` /
GitHub Actions YAML / `kubectl apply` into `content/`, **stop** — that
belongs in the job-runner.

## Soft cross-references — keep them soft

A job is, at bottom, a schedule + a shell command; what the command
invokes is the project's business. This module names its siblings
(`module.pipelines` for a build/stage command + the env registry,
`module.tests` for a suite, `module.releases` for a shared audit). Every
such reference is a **convention that degrades gracefully** — present-if-
mounted, freeform-if-absent. Do **not** turn a soft reference into a hard
`requires.elements[]` dependency: a job module that can't define a job
without the pipelines module mounted has failed its one purpose.

## Source of truth

- **`~/rAI/rasa-os/canon/`** — authoritative. Spec §6 defines the
  `module` kind; ELEMENT_CONTRACT.md §7 defines the install policies; the
  schema enforces that only `module` may declare `requires.parent_kind`.
- **`content/job-rules.md`** — the job spine. The contract for every
  scheduled job in any consuming project.
- **`content/README.md`** — what installs where, Element- vs project-owned.
- **`rasa.json`** — the formal declaration + install manifest.

## Don'ts

- **Don't make this a runtime scheduler daemon.** This module registers +
  syncs job definitions; it is NOT a runtime scheduler. The actual
  scheduling is the project's backend per `job-runner.md`. No daemon, no
  fake clock, no "just run it every night from here."
- **Don't re-couple the spine to one project's scheduler.** No
  `crontab`/`launchctl`/`kubectl`/specific-plist/Actions-YAML assumptions
  in `content/`. They go in the job-runner.
- **Don't drift out of scope.** Scheduled/cron jobs only — no auto-`*`
  loops, no CI workflow authoring, no human runbooks.
- **Don't harden a soft reference into a hard dependency.** Siblings are
  conveniences, not requirements.
- **Don't claim paths a parent owns.** A module mounts under a parent that
  already has its own `CLAUDE.md`, output styles, etc. This Element seeds
  only what is job-specific (`job-runner.md`, the `jobs/` registry + run
  history).
- **Don't `bin/init` this Element into itself.** `content/` is the source;
  copying it into this repo's `.claude/` would duplicate it.
- **Don't push from the Cowork sandbox.** Local commit + tag only; the
  user pushes from their machine (workspace rule).

## How a version bump works

- **Patch (0.1.0 → 0.1.1)** — wording fix, template clarification,
  `bin/*` bug fix. No structural change.
- **Minor (0.1.x → 0.2.0)** — new skill, new seed file, a new backend
  example, a new capability. Parents may adopt; not breaking.
- **Major (0.x.x → 1.0.0)** — first stable lock-down, or a breaking change
  to the job.toml format / registry / install shape after 1.0. Parents
  REQUIRED to migrate.

Each bump: edit `VERSION` + `rasa.json#version`, write a CHANGELOG entry,
run `bin/check-manifest`, commit + tag. Add a row to
`~/rAI/rasa-os/elements/CHANGELOG.md` (track #2) and update
`~/rAI/rasa-os/elements/REGISTRY.md`.

## What success looks like

- An engineering project can mount this module, fill one `job-runner.md`,
  define jobs with `/job`, and have `/job sync` install them into its real
  scheduler — with no edits to `content/`.
- A scheduled job's run history is a directory you can `ls`, and `/jobs`
  surfaces a failing nightly job before it's been silently broken for a
  week.
