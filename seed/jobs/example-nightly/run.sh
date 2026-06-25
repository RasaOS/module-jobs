#!/usr/bin/env bash
#
# jobs/example-nightly/run.sh — the work for the example-nightly job.
#
# This file is yours (project-owned). It is the "dumb shell call" the
# scheduler runs at the scheduled time — no agent reasoning at run time.
# Replace the body with the actual work (a sync, a build, an audit, …),
# or delete this whole jobs/example-nightly/ directory.
#
# A job is just a schedule + a shell command. This script IS the command.
# It may call a sibling module's entry point (a pipeline stage, a test
# suite) — that's just another shell call. Keep it deterministic and
# debuggable from a plain shell; exit non-zero on failure so the run
# record and retry policy work.

set -euo pipefail

echo "[example-nightly] running at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo "[example-nightly] replace this stub with real work."

exit 0
