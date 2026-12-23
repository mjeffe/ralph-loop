# Proposal: `ralph sandbox destroy`

## Status
Proposed - not yet committed.

## Summary

Add `ralph sandbox destroy`, which removes every Docker resource that belongs to this project's
sandbox (containers, volumes, network, app image, and base image) and keeps the sandbox
definition files in `.ralph/sandbox/`. A later `ralph sandbox up` rebuilds the sandbox from
scratch. Before deleting anything, it checks the codebase volume for work that exists nowhere
else and asks for confirmation.

## Problem

Each project's sandbox images take 2 to 3 GB (an app image of 2.0 to 2.8 GB built on a base of
about 680 MB, measured on one machine with four sandboxes). Since #40 every project has its own
base image, `<SANDBOX_NAME>-base`, so a project's Docker resources are fully identifiable by
name. When a user parks or archives a project, removing them takes several commands:

```bash
docker compose -f .ralph/sandbox/docker-compose.yml down -v --rmi local
docker rmi <SANDBOX_NAME>-base
```

The user has to know `SANDBOX_NAME`, know that the base image is not part of the compose
project, and remember to look inside the codebase volume first. That volume holds the
sandbox's git clone, the only copy of anything the agent committed but did not push, changed
but did not commit, or wrote to ignored paths such as `.ralph/logs/`.

Existing commands do not cover this. `sandbox stop` keeps everything. `sandbox reset --all`
removes containers and volumes but keeps the images, so it frees little disk space.

## Design

### Name

`destroy`, because no Docker command uses that verb, so it cannot be mistaken for a narrower
Docker operation:

| Docker command | Removes |
|---|---|
| `docker rm`, `docker compose rm` | Containers only |
| `docker compose down` | Containers and networks |
| `docker compose down -v --rmi local` | Containers, networks, volumes, and images built by the project |
| `ralph sandbox destroy` | All of the above, plus `<SANDBOX_NAME>-base` |

`remove` would read as `docker compose rm`, which leaves volumes and images alone. `down`
already has a meaning in Docker (containers and networks only, by default), and
`sandbox-cli.md` deliberately avoids it ("Why `stop` instead of `down`"). `destroy` matches
`vagrant destroy` and `terraform destroy`: the runtime resources go, the definition stays, and
`up` recreates them.

### Usage

```
ralph sandbox destroy          Remove this sandbox's containers, volumes, network, and images
```

Host-only like every sandbox command. Requires `.ralph/sandbox/docker-compose.yml`, with the
same "Sandbox not configured" error as `sandbox up`. Calls `sandbox_ensure_name` first.

### What it removes and keeps

Removes, scoped to this project's compose project name (`SANDBOX_NAME`):

- All containers of the compose project, running or stopped
- All named volumes of the compose project (codebase, database, cache, mail, ...)
- The compose project's default network
- The app image built by compose
- The base image `${SANDBOX_NAME}-base`

Keeps:

- Everything in `.ralph/sandbox/`: `Dockerfile`, `docker-compose.yml`, `entrypoint.sh`,
  `.env` (with its tokens), `.env.example`, `project-profile.json`, and the copied build
  context files
- Images other projects use, such as service images (`postgres:18-alpine`, `axllent/mailpit`).
  `--rmi local` only removes images without a custom tag, which excludes pulled images
- Other projects' sandboxes, and Docker-wide state such as the BuildKit cache

Implementation sketch:

```bash
docker compose -f "$compose_file" down -v --rmi local --remove-orphans
if docker image inspect "${SANDBOX_NAME}-base" >/dev/null 2>&1; then
    docker rmi "${SANDBOX_NAME}-base"
fi
```

Compose may also report removing dangling images. Destroy must not rely on that behavior or
promise anything about images outside this project.

### Unsaved-work check

Before the confirmation prompt, inspect the codebase volume (`${project}_sandbox-codebase`) and
report what would be lost:

- Uncommitted changes and untracked files (`git status --porcelain`)
- Commits on local branches that are on no remote-tracking branch
  (`git log --oneline --branches --not --remotes`)
- Stashes (`git stash list`)
- Session logs under `.ralph/logs/` (ignored by git, so `git status` does not show them)

The sandbox is often stopped when it is destroyed (for example, a project not used for weeks),
so the check must not require a running container. Run git in a throwaway container from the
project's own app image, which always has git and is still present at this point, with the
volume mounted:

```bash
docker run --rm -v "${project}_sandbox-codebase:/repo" -w /repo --entrypoint sh "$app_image" \
    -c 'git config --global --add safe.directory /repo; git status --porcelain; ...'
```

When the codebase volume does not exist (the sandbox never started), skip the check. When the
check cannot run (no app image, or the volume holds no git repository), say so in the prompt
instead of reporting "nothing to lose".

This is the same check `proposals/sandbox-reset-warnings.md` proposes for `sandbox reset`.
Build it once as a shared helper and use it in both commands.

### Confirmation and output

```
This will delete all Docker resources for this sandbox (lamp-sandbox-19a74a2e):
  containers, volumes (codebase, database, cache, ...), network, app image, base image.
.ralph/sandbox/ is kept; 'ralph sandbox up' rebuilds everything.

The codebase volume has work that exists nowhere else:
  ?? resume.md
  2 session logs in .ralph/logs/

Continue? [y/N]
```

On `y`, run the removals and finish with `Sandbox destroyed. Run 'ralph sandbox up' to rebuild.`
Any other answer exits 0 without changes, like `sandbox reset`.

A failure partway through (for example, a container that cannot be removed) exits non-zero with
Docker's error and does not print the success line. Rerunning `destroy` completes the rest,
since each step tolerates resources that are already gone.

### Out of scope

- **Machine-wide orphan cleanup.** Sandboxes whose checkout no longer exists (found by the
  `com.docker.compose.project.working_dir` label pointing at a missing directory) could be
  listed by a future `ralph sandbox list --orphans`. That would be the first ralph command that
  acts on other projects, so it is left for a separate proposal. `ralph help sandbox` can show
  the manual `docker` commands meanwhile.
- **Docker-wide reclaimable space.** Dangling images and the BuildKit cache belong to Docker,
  not to one project. `ralph help sandbox` should point to `docker image prune` and
  `docker builder prune`.
- **A `--yes` flag** for scripted use. `sandbox reset` has none either; add both together if
  needed (see `proposals/sandbox-reset-warnings.md`).

## Spec Changes on Adoption

- `specs/sandbox-cli.md`: add `destroy` to the CLI command list and a `ralph sandbox destroy`
  section; amend point 4 of "Why `stop` instead of `down`", which says no separate destructive
  command is needed, to explain that `destroy` exists to free disk space while keeping the
  project ready to rebuild
- `specs/overview.md`: add `destroy` to the lifecycle command list
- `specs/help-system.md` and `lib/help/sandbox.txt`: describe `destroy`, when to use it versus
  `stop` and `reset`, and the Docker-wide prune commands
- `ralph`: add `destroy` to the sandbox dispatcher and `usage()`

## Acceptance Criteria

- `ralph sandbox destroy` removes the project's containers, volumes, network, app image, and
  `<SANDBOX_NAME>-base`, and nothing that belongs to another project or that Docker pulled
- `.ralph/sandbox/` is unchanged afterwards, and `ralph sandbox up` rebuilds a working sandbox
- The prompt lists uncommitted changes, untracked files, unpushed commits, stashes, and session
  logs found in the codebase volume, also when the sandbox is stopped
- Answering anything but `y` changes nothing
- Rerunning after a partial failure completes the removal
- Tests in `tests/test_sandbox.sh` cover the removal commands and the unsaved-work report with a
  stubbed `docker`, including the never-started case (no volume)
