#!/bin/bash
# Ralph Wiggum Loop - Installer
#
# Installs Ralph into the current directory (which must be a git repository).
#
# TECH-DEBT: MANAGED_FILES and SOURCE_PATHS are duplicated in update.sh.
# Keep them in sync manually. See specs/tech-debt.md.
#
# Usage:
#   curl -sSL https://raw.githubusercontent.com/mjeffe/ralph-loop/main/install.sh | bash
#   # or, from within the ralph-loop repo:
#   ./install.sh

set -euo pipefail

RALPH_REPO="https://raw.githubusercontent.com/mjeffe/ralph-loop/main"
RALPH_DIR=".ralph"

# The ralph-loop checkout this script runs from, or empty when piped (curl ... | bash). A piped
# script has no source file; inside functions BASH_SOURCE[0] is "main", which would resolve to
# the current directory (the target project), so resolve it here, at top level, where it is empty.
SCRIPT_DIR=""
if [[ -f "${BASH_SOURCE[0]:-}" ]]; then
    SCRIPT_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
fi

# Files managed by the installer/updater (relative to .ralph/)
# Keep in sync with update.sh — validated by tests/test_ralph.sh
MANAGED_FILES=(
    ralph
    config
    dependencies
    sandbox-preferences.sh
    agents/amp.sh
    agents/claude.sh
    agents/cline.sh
    agents/codex.sh
    agents/pi.sh
    prompts/plan.md
    prompts/plan-process.md
    prompts/build.md
    prompts/build-process.md
    prompts/sandbox-analyze.md
    prompts/sandbox-render.md
    prompts/sandbox-repair.md
    prompts/align-specs.md
    prompts/adhoc-test-analysis.md
    prompts/adhoc-process-spec-review.md
    prompts/adhoc-retro-analyze.md
    prompts/adhoc-retro-feedback.md
    prompts/templates/Dockerfile.base
    prompts/templates/wait-for-db
    prompts/playbooks/php-laravel.md
    lib/plan-filter.sh
    lib/format_output.py
    lib/sandbox.sh
    lib/help/index.txt
    lib/help/overview.txt
    lib/help/specs.txt
    lib/help/plan.txt
    lib/help/build.txt
    lib/help/prompt.txt
    lib/help/sandbox.txt
    lib/help/align-specs.txt
    lib/help/retro.txt
    lib/help/update.txt
    README.md
    .gitignore
)

# Source paths in the ralph-loop repo for each managed file
declare -A SOURCE_PATHS=(
    [ralph]="ralph"
    [config]="config"
    [dependencies]="dependencies"
    [sandbox-preferences.sh]="sandbox-preferences.sh"
    [agents/amp.sh]="agents/amp.sh"
    [agents/claude.sh]="agents/claude.sh"
    [agents/cline.sh]="agents/cline.sh"
    [agents/codex.sh]="agents/codex.sh"
    [agents/pi.sh]="agents/pi.sh"
    [prompts/plan.md]="prompts/plan.md"
    [prompts/plan-process.md]="prompts/plan-process.md"
    [prompts/build.md]="prompts/build.md"
    [prompts/build-process.md]="prompts/build-process.md"
    [prompts/align-specs.md]="prompts/align-specs.md"
    [prompts/adhoc-test-analysis.md]="prompts/adhoc-test-analysis.md"
    [prompts/adhoc-process-spec-review.md]="prompts/adhoc-process-spec-review.md"
    [prompts/adhoc-retro-analyze.md]="prompts/adhoc-retro-analyze.md"
    [prompts/adhoc-retro-feedback.md]="prompts/adhoc-retro-feedback.md"
    [prompts/sandbox-analyze.md]="prompts/sandbox-analyze.md"
    [prompts/sandbox-render.md]="prompts/sandbox-render.md"
    [prompts/sandbox-repair.md]="prompts/sandbox-repair.md"
    [prompts/templates/Dockerfile.base]="prompts/templates/Dockerfile.base"
    [prompts/templates/wait-for-db]="prompts/templates/wait-for-db"
    [prompts/playbooks/php-laravel.md]="prompts/playbooks/php-laravel.md"
    [lib/plan-filter.sh]="lib/plan-filter.sh"
    [lib/format_output.py]="lib/format_output.py"
    [lib/sandbox.sh]="lib/sandbox.sh"
    [lib/help/index.txt]="lib/help/index.txt"
    [lib/help/overview.txt]="lib/help/overview.txt"
    [lib/help/specs.txt]="lib/help/specs.txt"
    [lib/help/plan.txt]="lib/help/plan.txt"
    [lib/help/build.txt]="lib/help/build.txt"
    [lib/help/prompt.txt]="lib/help/prompt.txt"
    [lib/help/sandbox.txt]="lib/help/sandbox.txt"
    [lib/help/align-specs.txt]="lib/help/align-specs.txt"
    [lib/help/retro.txt]="lib/help/retro.txt"
    [lib/help/update.txt]="lib/help/update.txt"
    [README.md]="specs/overview.md"
    [.gitignore]=".gitignore"
)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
info() {
    echo "$*"
}

error() {
    echo "Error: $*" >&2
}

die() {
    error "$*"
    exit 1
}

# ---------------------------------------------------------------------------
# Pre-installation checks
# ---------------------------------------------------------------------------
check_prerequisites() {
    # Refuse if already installed
    if [[ -d "$RALPH_DIR" ]]; then
        die "Ralph is already installed. Remove .ralph/ directory to reinstall."
    fi

    # Must be a git repository
    if [[ ! -d ".git" ]]; then
        die "Not a git repository. Please run this installer from the root of a git repository."
    fi

    # Check required tools
    local missing=()
    for tool in bash mkdir cp curl envsubst; do
        if ! command -v "$tool" &>/dev/null; then
            missing+=("$tool")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        die "Missing required tools: ${missing[*]}"
    fi
}

# ---------------------------------------------------------------------------
# Fetch a file from the ralph-loop repo (GitHub) or copy from local repo
# ---------------------------------------------------------------------------
fetch_file() {
    local src_path="$1"   # relative path within ralph-loop repo
    local dest="$2"

    # If running from within the ralph-loop repo, copy directly
    if [[ -n "$SCRIPT_DIR" && -f "$SCRIPT_DIR/$src_path" ]]; then
        cp "$SCRIPT_DIR/$src_path" "$dest"
    else
        curl -fsSL "$RALPH_REPO/$src_path" -o "$dest" || die "Failed to download $RALPH_REPO/$src_path

The install stopped partway. Only $RALPH_DIR/ was created; nothing else in your
project was changed. Files after the failed one were not fetched.

To retry, remove the partial install and rerun the installer:
  rm -rf $RALPH_DIR
  curl -sSL $RALPH_REPO/install.sh | bash

If it fails again, GitHub may be serving a stale copy (wait a few minutes),
or the file is missing upstream. Please report it at
https://github.com/mjeffe/ralph-loop/issues"
    fi
}

# ---------------------------------------------------------------------------
# Determine the upstream commit hash for version tracking
# ---------------------------------------------------------------------------
get_upstream_version() {
    if [[ -n "$SCRIPT_DIR" && -d "$SCRIPT_DIR/.git" ]]; then
        # Running locally from the ralph-loop repo
        git -C "$SCRIPT_DIR" rev-parse --short HEAD
    else
        # Running remotely via curl — query GitHub
        git ls-remote https://github.com/mjeffe/ralph-loop.git HEAD \
            | cut -c1-7
    fi
}

# ---------------------------------------------------------------------------
# Generate manifest with SHA256 checksums of managed files
# ---------------------------------------------------------------------------
generate_manifest() {
    for file in "${MANAGED_FILES[@]}"; do
        local filepath="$RALPH_DIR/$file"
        if [[ -f "$filepath" ]]; then
            sha256sum "$filepath" | awk -v f="$file" '{print $1 "  " f}'
        fi
    done > "$RALPH_DIR/.manifest"
}

# ---------------------------------------------------------------------------
# Populate .originals/ with copies of managed files for future update merges
# ---------------------------------------------------------------------------
populate_originals() {
    for file in "${MANAGED_FILES[@]}"; do
        local filepath="$RALPH_DIR/$file"
        if [[ -f "$filepath" ]]; then
            local dest_dir
            dest_dir="$(dirname "$RALPH_DIR/.originals/$file")"
            mkdir -p "$dest_dir"
            cp "$filepath" "$RALPH_DIR/.originals/$file"
        fi
    done
}

# ---------------------------------------------------------------------------
# Create .ralph/ directory structure
# ---------------------------------------------------------------------------
install_ralph_dir() {
    info "Creating .ralph/ directory structure..."

    mkdir -p "$RALPH_DIR/agents"
    mkdir -p "$RALPH_DIR/prompts/templates"
    mkdir -p "$RALPH_DIR/lib/help"
    mkdir -p "$RALPH_DIR/logs"
    mkdir -p "$RALPH_DIR/sandbox"
    mkdir -p "$RALPH_DIR/.originals"

    # Copy all managed files using SOURCE_PATHS for repo-to-install mapping
    for file in "${MANAGED_FILES[@]}"; do
        local src_path="${SOURCE_PATHS[$file]}"
        local dest_dir
        dest_dir="$(dirname "$RALPH_DIR/$file")"
        mkdir -p "$dest_dir"
        fetch_file "$src_path" "$RALPH_DIR/$file"
    done
    chmod +x "$RALPH_DIR/ralph"
    chmod +x "$RALPH_DIR/sandbox-preferences.sh"

    # Create implementation_plan.md template
    cat > "$RALPH_DIR/implementation_plan.md" <<'EOF'
# Implementation Plan
EOF

    # Generate version and manifest for update tracking
    info "Writing version and manifest..."
    get_upstream_version > "$RALPH_DIR/.version"
    generate_manifest

    info "Populating originals for future update merges..."
    populate_originals
}

# ---------------------------------------------------------------------------
# Create specs/ directory and README (additive only)
# ---------------------------------------------------------------------------
install_specs_dir() {
    if [[ ! -d "specs" ]]; then
        info "Creating specs/ directory..."
        mkdir -p "specs"
    fi

    if [[ ! -f "specs/README.md" ]]; then
        info "Creating specs/README.md template..."
        cat > "specs/README.md" <<'EOF'
# Specs Index

This directory contains the specifications that define this project's desired behavior.
Specs are the source of truth. When adding or removing a spec, update this index.

| Spec | Description |
|------|-------------|
| [example.md](example.md) | Brief description of this spec |
EOF
    fi
}

# ---------------------------------------------------------------------------
# Create AGENTS.md (additive only)
# ---------------------------------------------------------------------------
install_agents_md() {
    if [[ ! -f "AGENTS.md" ]]; then
        info "Creating AGENTS.md template..."
        cat > "AGENTS.md" <<'EOF'
# Agent Configuration

## Project Overview

Brief description of this project and its structure.

## Build & Test

Describe how to run tests and verify the project builds correctly.
For example:
- Run `npm test` to execute the test suite
- Run `npm run lint` to check code style
- Run `npm run build` to verify the project compiles

## Project-Specific Guidelines

- Any project-specific rules agents should follow
- e.g., "Always run migrations after modifying schema files"
- e.g., "Keep docs/ in sync with API changes"
EOF
    fi
}

# ---------------------------------------------------------------------------
# Display post-install success message
# ---------------------------------------------------------------------------
show_success() {
    cat <<'EOF'

Ralph installed successfully!

Ralph is installed in .ralph/ (a hidden directory).

Next steps:
1. Review and customize .ralph/config
2. Review and customize .ralph/prompts/*.md  (optional)
3. Create your specs in specs/
4. Fill in AGENTS.md with project-specific configuration
5. Optionally create a convenience symlink:
   ln -s .ralph/ralph ralph
6. Commit Ralph files:
   git add .ralph/ specs/ AGENTS.md && git commit -m "Add Ralph"
7. Run Ralph:
   .ralph/ralph plan   (or: ./ralph plan  if you created the symlink)
EOF
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
    check_prerequisites
    install_ralph_dir
    install_specs_dir
    install_agents_md
    show_success
}

main "$@"
