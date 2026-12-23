# Help System

## Purpose

Provide operational guidance for Ralph users directly from the CLI. When Ralph is
installed into a parent project, the detailed specs stay in the ralph-loop repo — the
help system makes key guidance discoverable without requiring users to find or read
those specs.

## CLI Interface

```bash
ralph help                  # Overview + list of help topics
ralph help <topic>          # Show detailed help for a topic
ralph help overview         # How Ralph works: core cycle, all modes, getting started
ralph help specs            # Writing specs: target-state vs process, best practices
ralph help plan             # Planning modes and when to use each
ralph help build            # Build mode behavior, signals, discoveries
ralph help prompt           # Ad-hoc prompts: custom loop workflows
ralph help sandbox          # Sandbox lifecycle: setup, daily workflow, troubleshooting
ralph help align-specs      # Updating target-state specs after process migrations
ralph help retro            # Post-cycle retrospective guidance
ralph help update           # Updating ralph: what changes, conflicts, next steps
```

`ralph --help` and `ralph -h` show the short CLI usage message with a pointer to
`ralph help` for the overview and guides. `ralph help` is a separate mode that shows
the overview followed by the topic index.

### Unknown Topic

```
ralph help foo
```

Prints: `Unknown help topic: foo` followed by the topic list (same as `ralph help`).

## Overview and Topic Index

`ralph help` with no arguments shows the overview (`lib/help/overview.txt`) followed by
the topic index (`lib/help/index.txt`). The overview covers the core cycle, all modes at
a glance, a "which mode do I use?" decision guide, key concepts, and getting started
instructions. The topic index lists all available help topics with one-line descriptions.

The overview does not contain a copy of the topic index — the dispatcher concatenates
the two files programmatically to avoid duplication.

`ralph help overview` also works as a standalone topic (shows the overview without the
appended index).

## Topic Content

Each topic is a condensed, operational summary — not a copy of the specs. It should
answer "how do I use this?" and "which option do I pick?" without requiring the user
to read the full specification.

### `ralph help overview`

Cover:
- What Ralph is (one sentence)
- The core cycle: specs → plan → build → test → retro → repeat
- All modes at a glance with one-line descriptions
- "Which mode do I use?" decision guide (situation → mode → command)
- Why plan and build are separate (context efficiency, durable memory, focus)
- Key concepts: specs, process specs, implementation plan, AGENTS.md, cross-cutting
  constraints
- Getting started walkthrough (install, configure, write spec, plan, build, commit,
  review)

### `ralph help specs`

Cover:
- **Target-state specs** — describe what the system should be (behavior, APIs,
  constraints). You write what you want; the planner figures out what's missing.
  This drives **gap-driven planning** (`ralph plan`), where the planner compares
  your spec to the current code and generates tasks to close the gaps.
- **Process specs** — describe how to get there (phased migrations, ordered
  refactors, incremental rollouts). You define the phases and their ordering; the
  planner decomposes each phase into tasks. This drives **sequence-constrained
  planning** (`ralph plan --process`), where the planner works within your
  human-defined structure.
- Decision table: phases with ordering → process spec; no sequencing → target-state
  spec; single coherent job → ad-hoc prompt
- Target-state specs live in `SPECS_DIR`, process specs live in `PROCESS_DIR`
- Process spec lifecycle: active specs in `PROCESS_DIR`, archive completed specs to
  a subdirectory (e.g., `archive/`). Only top-level `*.md` files are read.
- Brief spec-writing tips: be specific, one feature per spec, include test criteria,
  express actionable instructions as phases/steps (not decisions in orienting sections)

### `ralph help plan`

Cover:
- The three planning modes and when to use each
- `ralph plan` — gap-driven planning (compares target-state specs to code, infers tasks)
- `ralph plan --process` — sequence-constrained planning (decomposes human-defined phases into tasks)
- `ralph prompt <file>` — ad-hoc prompts (see `ralph help prompt`)
- How to regenerate: delete `implementation_plan.md` or re-run plan mode
- Discovery/investigation tasks are valid in either planning mode

### `ralph help build`

Cover:
- One task per iteration
- Task selection: highest-priority `planned` task
- Build mode is plan-type agnostic — it respects the plan's structure regardless of how it was created
- Exit signals: `COMPLETE` (all done), `REPLAN` (plan needs restructuring)
- Process-plan pre-iteration stops: all complete (0), only blocked tasks (3), no progress (6)
- Plan validation before every build iteration (exit 1 listing each problem)
- Mid-implementation discoveries: spec gaps, new work, blocked tasks

### `ralph help prompt`

Cover:
- `ralph prompt` runs a custom prompt through the iteration loop — no planner,
  no task selection, no implementation plan. The prompt file replaces the
  built-in plan/build prompts with a custom workflow while still leveraging the
  loop's iteration, logging, and exit-signal machinery.
- When to use: multi-iteration work that doesn't fit the planner's
  task-decomposition model (spec review, test analysis, document assembly,
  codebase audits), or quick one-shot jobs
- Writing multi-iteration prompts: durable-state mechanisms for memory
  across iterations, fresh-context reminders, iteration sizing guidance, clear
  modification rules
- Document the durable-state patterns demonstrated by the shipped ad-hoc
  prompts so users can pick the one that fits their work product (transient
  analysis report, pre-flight gate, explicit progress file, deliverable-as-state)
- Exit signal requirement: the prompt **must** instruct the agent to output
  `<promise>COMPLETE</promise>` when done — this is the only way the loop
  knows to stop. Without it, ralph iterates until `max_iterations` is reached.
- Point users to the built-in prompts in `.ralph/prompts/` as starting templates
- Document the `adhoc-` filename prefix convention for user-authored prompts
  (distinguishes them from ralph's system prompts like `plan.md` and `build.md`)
- List the shipped ad-hoc prompts and what each is for:
  - `adhoc-test-analysis.md` — study a project's test suite and enhance specs
    with rules, edge cases, and validation logic the specs are missing
  - `adhoc-process-spec-review.md` — study the codebase and target-state specs
    to find gaps, ordering problems, and missing dependencies in process specs
    before running `ralph plan --process`
  - `adhoc-retro-analyze.md` — produce a structured retro report from the most
    recent plan+build cycle (see `ralph help retro`)
  - `adhoc-retro-feedback.md` — produce a sanitized retro feedback report
    suitable for sharing as a ralph-loop GitHub issue (see `ralph help retro`)

### `ralph help sandbox`

Cover:
- Multi-container architecture: the app container runs the project code;
  service containers (database, cache, mail, etc.) run in their own
  containers using official Docker images
- Setup workflow: `ralph sandbox setup` runs a multi-pass pipeline —
  analysis → generation → validation — to produce the sandbox configuration
- `--render-only` flag: edit `project-profile.json` to fix wrong detections,
  then run `ralph sandbox setup --render-only --force` to regenerate the
  sandbox from the corrected profile without re-analyzing
- `sandbox-preferences.sh`: how to customize the sandbox environment — edit
  the script with extra packages or configuration, then rebuild with
  `ralph sandbox up`
- Multi-checkout port collisions: when running multiple checkouts of the
  same project, remap exposed ports in each checkout's `.env` to avoid
  conflicts
- Resetting vs regenerating: `setup` regenerates configuration files
  (Dockerfile, docker-compose.yml, entrypoint.sh); `reset` wipes runtime
  data (Docker volumes) but leaves configuration files untouched
- `sandbox-setup.md`: a user-owned file for documenting sandbox fixes and
  bootstrap steps. Created by `sandbox setup`, never overwritten. Reference
  it from `AGENTS.md` if you want agents to act on the notes.
- `ralph sandbox name [service]`: prints the resolved container name for
  use with standard docker commands. Include a "Docker Tips" section
  showing common recipes using `$(ralph sandbox name)` — copy files into
  the container, tail logs, exec commands, inspect stats.
- Troubleshooting: the base image is auto-refreshed on `ralph sandbox up`,
  so changes from `ralph update` take effect automatically — no manual
  image rebuild needed. `ralph update` never changes generated sandbox files
  (point to `ralph help update`)
- Troubleshooting: the "does not map ralph-sandbox-base" error from sandboxes
  generated before per-project base images (#40): run `ralph update` first, then
  add the two `additional_contexts` lines to `.ralph/sandbox/docker-compose.yml`
  by hand rather than regenerating; remove the old shared `ralph-sandbox-base`
  image once every project is migrated
- Troubleshooting: port conflicts. `ralph sandbox up` checks host ports before
  building and names the container and project holding one; either stop the
  other sandbox first (keeping every project on the same ports) or set alternate
  ports in `.ralph/sandbox/.env`

The troubleshooting section should include an entry like:

```
  Multiple checkouts of the same project?
    SANDBOX_NAME is auto-derived from the checkout path to avoid collisions.
    Override it in .ralph/sandbox/.env if the auto-generated name is not suitable.
```

### `ralph help update`

Cover:
- What `ralph update` does (fetch the latest upstream, keep customizations) and
  `ralph version` to see the installed commit; every commit to main is a release,
  with the GitHub commit log as the change history
- When to update; each project updates separately; needs network and a git repo
- What it changes: managed files updated, user-edited ones three-way merged;
  `implementation_plan.md`, `logs/`, generated sandbox files, and everything
  outside `.ralph/` untouched (see `updater.md` File Classification)
- The per-file status lines (`done`, `done (merged)`, `done (new file)`,
  `CONFLICT`, `SKIPPED`) and what to do about `.upstream` files
- After updating: resolve conflicts, commit `.ralph/` including `.originals/`, run
  `ralph sandbox up` to rebuild the base image
- Update ralph before following migration steps written for a newer version

`ralph help overview` lists `ralph update` in its modes and mentions it in getting
started, and the `ralph help sandbox` troubleshooting section points to
`ralph help update`.

### `ralph help retro`

Cover:
- When to do a retro: after every significant plan+build cycle, especially
  when builds struggled, blocked frequently, or triggered REPLAN
- The three-stage workflow:
  1. **Analyze (automated)** — `ralph prompt .ralph/prompts/adhoc-retro-analyze.md`
     produces a structured report at `.ralph/retro-report.md` ranking the top
     issues by wasted effort and proposing fixes categorized as AGENTS.md /
     spec / prompt. The agent does not apply fixes.
  2. **Discuss (interactive)** — the user opens an interactive session with a
     ready-to-paste prompt that points the agent at `.ralph/retro-report.md`
     and drives a dialog to pressure-test rankings, decide where to apply
     fixes, and draft the actual edits. The discussion prompt presupposes
     analysis is done — it is for review and decision-making, not redoing
     the work.
  3. **Share (optional, automated)** — `ralph prompt .ralph/prompts/adhoc-retro-feedback.md`
     reads `.ralph/retro-report.md`, sanitizes it (strips paths, domain names,
     code, team names, etc.), and writes `.ralph/retro-feedback.md` ready to
     paste as a GitHub issue body. The feedback prompt does **not** re-analyze
     the cycle — it requires an existing complete retro report and exits with
     a clear error message if the report is missing or incomplete.
- Both `.ralph/retro-report.md` and `.ralph/retro-feedback.md` are transient
  artifacts: they are gitignored, never committed, and overwritten by the
  next retro run. Document this in the help text so users do not expect the
  files to persist across runs.
- What the analysis covers (the five dimensions the analyze prompt examines):
  iteration economics, plan quality, git history, AGENTS.md effectiveness,
  spec quality
- Common failure patterns and where to fix them: wrong test commands →
  AGENTS.md, unclear done state → spec Verify blocks, agent scope creep →
  spec constraints, repeated mistakes → AGENTS.md pitfalls section
- Where to apply fixes: AGENTS.md (operational), specs (behavioral),
  prompts (structural — change rarely)
- A retro checklist that walks through the three-stage workflow
- The interactive discussion prompt copy-paste block (used in stage 2)

## Implementation

Help topic content lives in plain text files under `lib/help/`. The `ralph_help()`
dispatcher stays in the `ralph` script and uses file-based dispatch — no sourcing
needed.

### Directory structure

```
lib/
└── help/
    ├── index.txt        # Topic list (appended after overview by dispatcher)
    ├── overview.txt     # Overview (shown by `ralph help` and `ralph help overview`)
    ├── specs.txt
    ├── plan.txt
    ├── build.txt
    ├── prompt.txt
    ├── sandbox.txt
    ├── align-specs.txt
    └── retro.txt
```

### Dispatcher in `ralph`

```bash
ralph_help() {
    local topic="${1:-}"
    local help_dir="$RALPH_DIR/lib/help"
    if [[ -z "$topic" ]]; then
        cat "$help_dir/overview.txt"
        echo
        cat "$help_dir/index.txt"
    elif [[ -f "$help_dir/${topic}.txt" ]]; then
        cat "$help_dir/${topic}.txt"
    else
        echo "Unknown help topic: $topic" >&2; echo
        cat "$help_dir/index.txt"
    fi
}
```

`ralph help` with no arguments shows the overview followed by the topic index
(concatenated programmatically — no duplication). `ralph help overview` shows the
overview alone via the standard file-based dispatch.

Adding a new help topic requires only dropping a new `.txt` file into `lib/help/`
and updating `index.txt` — no code changes to the dispatcher.

### CLI usage message

The short `usage()` function (shown by `ralph --help`, `ralph -h`, or bare `ralph`)
is CLI synopsis, not help content. It ends with a pointer to the help system:
`Run 'ralph help' for an overview and guides.` followed by the project URL.

## Changes to Existing Specs and Files

### `ralph` script

1. Add `help` as a recognized mode
2. Add `ralph_help` dispatcher (file-based, ~10 lines) — concatenates overview + index
   for bare `ralph help`
3. Remove all `help_*()` heredoc functions — content moves to `lib/help/*.txt`
4. Remove `ralph sandbox help` — sandbox help is now `ralph help sandbox`
5. Update `usage()` to include `help [topic]` in the modes list, add pointer to
   `ralph help` and project URL at the bottom

### `specs/loop-behavior.md`

Add `help [topic]` to the CLI interface modes section.

### Installer and Updater

Add all `lib/help/*.txt` files (including `overview.txt`) to `MANAGED_FILES` and
`SOURCE_PATHS` in both `install.sh` and `update.sh`. These are core (upstream-managed)
files — users are not expected to customize help content.
