#!/bin/bash
# Sandbox tests — ensure_name, validate, setup args, preconditions.

test_sandbox_usage_output() {
    echo "--- Sandbox usage in help ---"
    local output
    output=$("$RALPH_DIR/ralph" --help 2>&1)
    assert_contains "shows sandbox setup" "sandbox setup" "$output"
    assert_contains "shows sandbox up" "sandbox up" "$output"
    assert_contains "shows sandbox stop" "sandbox stop" "$output"
    assert_contains "shows sandbox reset" "sandbox reset" "$output"
    assert_contains "shows sandbox shell" "sandbox shell" "$output"
    assert_contains "shows sandbox status" "sandbox status" "$output"
    assert_contains "shows sandbox name" "sandbox name" "$output"
}

test_sandbox_no_subcommand_exits_nonzero() {
    echo "--- Sandbox with no subcommand ---"
    assert_exit_code "sandbox without subcommand exits 1" 1 "$RALPH_DIR/ralph" sandbox
}

test_sandbox_bad_subcommand_exits_nonzero() {
    echo "--- Sandbox with bad subcommand ---"
    assert_exit_code "sandbox bogus exits 1" 1 "$RALPH_DIR/ralph" sandbox bogus
}

test_sandbox_guard_inside_sandbox() {
    echo "--- Sandbox guard: SANDBOX=1 ---"
    local rc=0
    local output
    output=$(SANDBOX=1 "$RALPH_DIR/ralph" sandbox up 2>&1) || rc=$?
    assert_eq "SANDBOX=1 exits 1" "1" "$rc"
    assert_contains "error message mentions already inside" "already inside the sandbox" "$output"
}

test_sandbox_ensure_name_from_env() {
    echo "--- sandbox_ensure_name: reads SANDBOX_NAME from .env ---"
    source <(sed -n '/^sandbox_ensure_name()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sdir="$TMP_DIR/project/.ralph/sandbox"
    mkdir -p "$sdir"
    echo "SANDBOX_NAME=my-sandbox" > "$sdir/.env"

    (
        unset SANDBOX_NAME
        RALPH_DIR="$TMP_DIR/project/.ralph"
        sandbox_ensure_name
        assert_eq "picks up name from .env" "my-sandbox" "$SANDBOX_NAME"
    )
}

test_sandbox_ensure_name_missing_from_env() {
    echo "--- sandbox_ensure_name: falls back when SANDBOX_NAME missing from .env ---"
    source <(sed -n '/^sandbox_ensure_name()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sdir="$TMP_DIR/project/.ralph/sandbox"
    mkdir -p "$sdir"
    echo "OTHER_VAR=hello" > "$sdir/.env"

    (
        unset SANDBOX_NAME
        RALPH_DIR="$TMP_DIR/project/.ralph"
        sandbox_ensure_name
        assert_eq "derives name (not empty)" "1" "$( [[ -n "$SANDBOX_NAME" ]] && echo 1 || echo 0 )"
        assert_contains "derived name has -sandbox-" "-sandbox-" "$SANDBOX_NAME"
    )
}

test_sandbox_ensure_name_no_env_file() {
    echo "--- sandbox_ensure_name: falls back when no .env file ---"
    source <(sed -n '/^sandbox_ensure_name()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sdir="$TMP_DIR/project/.ralph/sandbox"
    mkdir -p "$sdir"
    rm -f "$sdir/.env"

    (
        unset SANDBOX_NAME
        RALPH_DIR="$TMP_DIR/project/.ralph"
        sandbox_ensure_name
        assert_eq "derives name (not empty)" "1" "$( [[ -n "$SANDBOX_NAME" ]] && echo 1 || echo 0 )"
        assert_contains "derived name has -sandbox-" "-sandbox-" "$SANDBOX_NAME"
    )
}

test_sandbox_ensure_name_already_set() {
    echo "--- sandbox_ensure_name: no-op when SANDBOX_NAME already set ---"
    source <(sed -n '/^sandbox_ensure_name()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    (
        export SANDBOX_NAME="pre-existing"
        RALPH_DIR="$TMP_DIR/project/.ralph"
        sandbox_ensure_name
        assert_eq "preserves existing value" "pre-existing" "$SANDBOX_NAME"
    )
}

test_sandbox_ensure_name_writes_back_to_env() {
    echo "--- sandbox_ensure_name: appends derived name to .env ---"
    source <(sed -n '/^sandbox_ensure_name()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sdir="$TMP_DIR/project/.ralph/sandbox"
    mkdir -p "$sdir"
    echo "OTHER_VAR=hello" > "$sdir/.env"

    (
        unset SANDBOX_NAME
        RALPH_DIR="$TMP_DIR/project/.ralph"
        sandbox_ensure_name
        local written
        written=$(grep '^SANDBOX_NAME=' "$sdir/.env" || true)
        assert_eq "wrote name back to .env" "1" "$( [[ -n "$written" ]] && echo 1 || echo 0 )"
    )
}

test_sandbox_up_no_compose_file() {
    echo "--- sandbox_up: exits when no compose file ---"
    local output rc=0
    local sandbox_dir="$TMP_DIR/no_compose/.ralph/sandbox"
    mkdir -p "$sandbox_dir"
    # Create a .env so that check passes, but no docker-compose.yml
    echo "SANDBOX_NAME=test" > "$sandbox_dir/.env"
    output=$(SANDBOX_NAME=test RALPH_DIR="$TMP_DIR/no_compose/.ralph" \
        bash -c "source <(sed -n '/^sandbox_up()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
                 source <(sed -n '/^sandbox_ensure_name()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
                 sandbox_up" 2>&1) || rc=$?
    assert_eq "exits non-zero" "1" "$rc"
    assert_contains "mentions setup first" "sandbox setup" "$output"
}

test_sandbox_up_no_env_file() {
    echo "--- sandbox_up: exits when no .env file ---"
    local sandbox_dir="$TMP_DIR/no_env/.ralph/sandbox"
    mkdir -p "$sandbox_dir"
    # Create compose but no .env
    echo "services:" > "$sandbox_dir/docker-compose.yml"
    cat > "$sandbox_dir/Dockerfile" <<'DOCK'
FROM ralph-sandbox-base
DOCK
    local output rc=0
    output=$(SANDBOX_NAME=test RALPH_DIR="$TMP_DIR/no_env/.ralph" \
        bash -c "source <(sed -n '/^sandbox_up()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
                 source <(sed -n '/^sandbox_ensure_name()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
                 sandbox_up" 2>&1) || rc=$?
    assert_eq "exits non-zero" "1" "$rc"
    assert_contains "mentions .env" ".env" "$output"
}

test_sandbox_up_requires_base_mapping() {
    echo "--- sandbox_up: fails fast without the per-project base mapping (#40) ---"
    local ralph_dir="$TMP_DIR/up_mapping/.ralph"
    local calls="$TMP_DIR/up_mapping/calls"
    mkdir -p "$ralph_dir/sandbox"
    echo "SANDBOX_NAME=test" > "$ralph_dir/sandbox/.env"
    printf 'services:\n  app:\n    build:\n      context: .\n' > "$ralph_dir/sandbox/docker-compose.yml"
    run_up() {
        rm -f "$calls"
        SANDBOX_NAME=test RALPH_DIR="$ralph_dir" CALLS="$calls" bash -c "
            source <(sed -n '/^sandbox_up()/,/^}/p; /^sandbox_ensure_name()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
            source <(sed -n '/^sandbox_has_base_mapping()/,/^}/p; /^sandbox_require_base_mapping()/,/^}/p' \
                \"$RALPH_DIR/lib/sandbox.sh\")
            sandbox_check_ports() { :; }
            sandbox_build_base() { echo build_base >> \"\$CALLS\"; }
            docker() { echo \"docker \$*\" >> \"\$CALLS\"; }
            sandbox_up" 2>&1
    }

    local output rc=0
    output=$(run_up) || rc=$?
    assert_eq "exits non-zero" "1" "$rc"
    assert_contains "shows the lines to add" \
        'ralph-sandbox-base: docker-image://${SANDBOX_NAME:-project-sandbox}-base' "$output"
    assert_eq "builds nothing" "false" "$( [[ -f "$calls" ]] && echo true || echo false )"

    cat >> "$ralph_dir/sandbox/docker-compose.yml" <<'COMPOSE'
      additional_contexts:
        ralph-sandbox-base: docker-image://${SANDBOX_NAME:-project-sandbox}-base
COMPOSE
    rc=0
    output=$(run_up) || rc=$?
    assert_eq "with mapping exits 0" "0" "$rc"
    assert_eq "builds base, then app" "build_base|docker compose" \
        "$(cut -d' ' -f1-2 "$calls" | paste -sd'|')"
}

test_sandbox_check_ports() {
    echo "--- sandbox_check_ports: names the container and project holding a host port ---"
    # Stub docker: this sandbox (project "tpv-sb") publishes 80 and 5433. docker ps lists, as
    # name|project|working_dir|ports, the containers in $TMP_DIR/ps_lines.
    local ps_lines="$TMP_DIR/ps_lines"
    run_check() (
        source <(sed -n '/^sandbox_check_ports()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")
        docker() {
            case "$1" in
                compose) echo '{"name":"tpv-sb","services":{"app":{"ports":[{"published":"80"}]},
                    "db":{"ports":[{"published":"5433"}]},"mail":{}}}' ;;
                ps) cat "$ps_lines" ;;
            esac
        }
        sandbox_check_ports compose.yml
    )
    local output rc

    # Own containers already hold the ports (re-running up) and an unrelated 8080 is taken
    printf '%s|%s|%s|%s\n' \
        tpv-sb-app-1 tpv-sb /src/tpv/.ralph/sandbox "0.0.0.0:80->8000/tcp, [::]:80->8000/tcp" \
        tpv-sb-db-1 tpv-sb /src/tpv/.ralph/sandbox "0.0.0.0:5433->5432/tcp" \
        other-web-1 other /src/other "0.0.0.0:8080->80/tcp, 0.0.0.0:15433->5432/tcp" > "$ps_lines"
    rc=0; output=$(run_check 2>&1) || rc=$?
    assert_eq "own containers and other ports pass" "0" "$rc"
    assert_eq "no message when ports are free" "" "$output"

    # Another ralph sandbox holds 80 (on IPv4 and IPv6); a plain container holds 5433
    printf '%s|%s|%s|%s\n' \
        perkins-sb-app-1 perkins-sb /src/perkins-he/.ralph/sandbox "0.0.0.0:80->80/tcp, [::]:80->80/tcp" \
        stray-pg "" "" "0.0.0.0:5433->5432/tcp" > "$ps_lines"
    rc=0; output=$(run_check 2>&1) || rc=$?
    assert_eq "conflict exits 1" "1" "$rc"
    assert_contains "names container and project" \
        "port 80 is in use by container perkins-sb-app-1 (project /src/perkins-he)" "$output"
    assert_eq "reports each port once" "1" "$(grep -c 'port 80 ' <<< "$output")"
    assert_contains "names a non-Compose container" "port 5433 is in use by container stray-pg" "$output"
    assert_not_contains "no project for a non-Compose container" "stray-pg (project" "$output"
    assert_contains "says how to fix" "ralph sandbox stop" "$output"
}

test_sandbox_status_no_compose_file() {
    echo "--- sandbox_status: exits when no compose file ---"
    local sandbox_dir="$TMP_DIR/no_compose_status/.ralph/sandbox"
    mkdir -p "$sandbox_dir"
    local output rc=0
    output=$(SANDBOX_NAME=test RALPH_DIR="$TMP_DIR/no_compose_status/.ralph" \
        bash -c "source <(sed -n '/^sandbox_status()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
                 source <(sed -n '/^sandbox_ensure_name()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
                 sandbox_status" 2>&1) || rc=$?
    assert_eq "exits non-zero" "1" "$rc"
    assert_contains "mentions setup first" "sandbox setup" "$output"
}

test_sandbox_setup_unknown_flag() {
    echo "--- sandbox_setup: rejects unknown flags ---"
    local output rc=0
    output=$("$RALPH_DIR/ralph" sandbox setup --bogus 2>&1) || rc=$?
    assert_eq "exits non-zero" "1" "$rc"
    assert_contains "mentions unknown option" "unknown option" "$output"
}

test_sandbox_setup_render_only_without_profile() {
    echo "--- sandbox_setup: --render-only without profile exits 1 ---"
    # This tests flag parsing AND the render-only precondition in one shot.
    # No Docker or agent needed — fails before reaching either.
    local output rc=0
    output=$(cd "$TMP_DIR" && "$RALPH_DIR/ralph" sandbox setup --render-only 2>&1) || rc=$?
    assert_eq "exits non-zero" "1" "$rc"
    assert_contains "mentions missing profile" "project profile" "$output"
}

test_sandbox_validate_profile_valid() {
    echo "--- sandbox_validate_profile: valid profile ---"
    source <(sed -n '/^sandbox_validate_profile()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local profile="$TMP_DIR/valid-profile.json"
    cat > "$profile" <<'EOF'
{
    "schema_version": 1,
    "stack": "php-laravel",
    "runtimes": [{"name": "php", "version": "8.3", "evidence": ["composer.json"]}],
    "package_managers": [{"name": "composer", "install_command": "composer install"}],
    "services": [{"name": "postgres", "image": "postgres:16", "port": 5432, "reason": "DB_CONNECTION=pgsql"}],
    "system_packages": ["libpq-dev"],
    "git_provider": "github",
    "git_remote": "https://github.com/example/project.git",
    "workdir": "/var/www/html",
    "env_overrides": {"DB_HOST": "db"},
    "bootstrap": {"secret_generation": null, "migration": null, "seeder": null, "post_install": []},
    "supervisor_programs": [{"name": "web", "command": "php artisan serve"}],
    "compose_ports": {"http": 80},
    "assumptions": [],
    "notes": []
}
EOF

    local output
    output=$(sandbox_validate_profile "$profile")
    assert_eq "valid profile produces no errors" "" "$output"
}

test_sandbox_validate_profile_missing_fields() {
    echo "--- sandbox_validate_profile: missing required fields ---"
    source <(sed -n '/^sandbox_validate_profile()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local profile="$TMP_DIR/missing-fields.json"
    echo '{"schema_version": 1, "stack": "node"}' > "$profile"

    local output
    output=$(sandbox_validate_profile "$profile")
    assert_contains "catches missing runtimes" "missing required field: runtimes" "$output"
    assert_contains "catches missing services" "missing required field: services" "$output"
    assert_contains "catches missing supervisor_programs" "missing required field: supervisor_programs" "$output"
    assert_contains "catches missing workdir" "missing required field: workdir" "$output"
}

test_sandbox_validate_profile_bad_schema_version() {
    echo "--- sandbox_validate_profile: wrong schema_version ---"
    source <(sed -n '/^sandbox_validate_profile()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local profile="$TMP_DIR/bad-version.json"
    cat > "$profile" <<'EOF'
{
    "schema_version": 2,
    "stack": "node",
    "runtimes": [{"name": "node", "version": "20", "evidence": ["package.json"]}],
    "package_managers": [{"name": "npm", "install_command": "npm ci"}],
    "services": [],
    "system_packages": [],
    "git_provider": "github",
    "git_remote": "https://github.com/example/project.git",
    "workdir": "/app",
    "env_overrides": {},
    "bootstrap": {"secret_generation": null, "migration": null, "seeder": null, "post_install": []},
    "supervisor_programs": [{"name": "keepalive", "command": "sleep infinity"}],
    "compose_ports": {},
    "assumptions": [],
    "notes": []
}
EOF

    local output
    output=$(sandbox_validate_profile "$profile")
    assert_contains "catches bad schema_version" "schema_version must be 1" "$output"
}

test_sandbox_validate_profile_empty_runtimes() {
    echo "--- sandbox_validate_profile: empty runtimes ---"
    source <(sed -n '/^sandbox_validate_profile()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local profile="$TMP_DIR/empty-runtimes.json"
    cat > "$profile" <<'EOF'
{
    "schema_version": 1,
    "stack": "node",
    "runtimes": [],
    "package_managers": [],
    "services": [],
    "system_packages": [],
    "git_provider": "github",
    "git_remote": "https://github.com/example/project.git",
    "workdir": "/app",
    "env_overrides": {},
    "bootstrap": {"secret_generation": null, "migration": null, "seeder": null, "post_install": []},
    "supervisor_programs": [{"name": "keepalive", "command": "sleep infinity"}],
    "compose_ports": {},
    "assumptions": [],
    "notes": []
}
EOF

    local output
    output=$(sandbox_validate_profile "$profile")
    assert_contains "catches empty runtimes" "runtimes must have at least one entry" "$output"
}

test_sandbox_validate_profile_service_missing_fields() {
    echo "--- sandbox_validate_profile: service missing required fields ---"
    source <(sed -n '/^sandbox_validate_profile()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local profile="$TMP_DIR/bad-service.json"
    cat > "$profile" <<'EOF'
{
    "schema_version": 1,
    "stack": "node",
    "runtimes": [{"name": "node", "version": "20", "evidence": ["package.json"]}],
    "package_managers": [{"name": "npm", "install_command": "npm ci"}],
    "services": [{"name": "postgres"}],
    "system_packages": [],
    "git_provider": "github",
    "git_remote": "https://github.com/example/project.git",
    "workdir": "/app",
    "env_overrides": {},
    "bootstrap": {"secret_generation": null, "migration": null, "seeder": null, "post_install": []},
    "supervisor_programs": [{"name": "keepalive", "command": "sleep infinity"}],
    "compose_ports": {},
    "assumptions": [],
    "notes": []
}
EOF

    local output
    output=$(sandbox_validate_profile "$profile")
    assert_contains "catches missing image" "missing required field: image" "$output"
    assert_contains "catches missing port" "missing required field: port or ports" "$output"
    assert_contains "catches missing reason" "missing required field: reason" "$output"
}

test_sandbox_validate_profile_invalid_json() {
    echo "--- sandbox_validate_profile: invalid JSON ---"
    source <(sed -n '/^sandbox_validate_profile()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local profile="$TMP_DIR/bad.json"
    echo "not json at all" > "$profile"

    local output
    output=$(sandbox_validate_profile "$profile")
    assert_contains "catches invalid JSON" "not valid JSON" "$output"
}

test_sandbox_validate_structural() {
    echo "--- sandbox_validate: structural checks ---"
    source <(sed -n '/^sandbox_validate()/,/^}/p; /^sandbox_has_base_mapping()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sdir="$TMP_DIR/sandbox_validate_test"
    mkdir -p "$sdir"

    # Missing all files
    local output
    output=$(sandbox_validate "$sdir")
    assert_contains "catches missing entrypoint" "entrypoint.sh not found" "$output"
    assert_contains "catches missing Dockerfile" "Dockerfile not found" "$output"
    assert_contains "catches missing compose" "docker-compose.yml not found" "$output"

    # Create minimal valid entrypoint
    cat > "$sdir/entrypoint.sh" <<'ENTRY'
#!/usr/bin/env bash
set -euo pipefail
git credential approve <<< "host=github.com"
if [[ ! -f .git/HEAD ]]; then
    git clone "$REPO" .
fi
exec supervisord -n -c /etc/supervisor/supervisord.conf
ENTRY

    # Create minimal Dockerfile
    cat > "$sdir/Dockerfile" <<'DOCK'
FROM ralph-sandbox-base
COPY sandbox-preferences.sh /tmp/sandbox-preferences.sh
RUN bash /tmp/sandbox-preferences.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
WORKDIR /var/www/html
DOCK

    output=$(sandbox_validate "$sdir")
    # entrypoint and Dockerfile should pass structural checks; compose still missing
    assert_contains "still catches missing compose" "docker-compose.yml not found" "$output"

    rm -rf "$sdir"
}

test_sandbox_setup_render_only_requires_profile() {
    echo "--- sandbox setup --render-only requires existing profile ---"
    local sdir="$TMP_DIR/project/sandbox"
    mkdir -p "$sdir"
    rm -f "$sdir/project-profile.json"

    local output rc=0
    output=$("$RALPH_DIR/ralph" sandbox setup --render-only 2>&1) || rc=$?
    assert_eq "--render-only without profile exits 1" "1" "$rc"
    assert_contains "error mentions missing profile" "no project profile found" "$output"
    assert_contains "suggests running without --render-only" "without --render-only" "$output"

    rm -rf "$sdir"
}

test_sandbox_validate_entrypoint_structural() {
    echo "--- sandbox_validate: entrypoint structural checks ---"
    source <(sed -n '/^sandbox_validate()/,/^}/p; /^sandbox_has_base_mapping()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sdir="$TMP_DIR/sandbox_entrypoint_test"
    mkdir -p "$sdir"

    # Create Dockerfile to avoid those errors
    cat > "$sdir/Dockerfile" <<'DOCK'
FROM ralph-sandbox-base
COPY sandbox-preferences.sh /tmp/sandbox-preferences.sh
RUN bash /tmp/sandbox-preferences.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
WORKDIR /var/www/html
DOCK

    # Create a bad entrypoint missing required elements
    cat > "$sdir/entrypoint.sh" <<'ENTRY'
#!/bin/bash
echo "hello"
ENTRY

    local output
    output=$(sandbox_validate "$sdir")
    assert_contains "catches wrong shebang" "does not start with #!/usr/bin/env bash" "$output"
    assert_contains "catches missing set -euo" "missing set -euo pipefail" "$output"
    assert_contains "catches missing git credential" "missing git credential configuration" "$output"
    assert_contains "catches missing clone logic" "missing clone logic" "$output"
    assert_contains "catches missing exec supervisord" "does not end with exec supervisord" "$output"

    rm -rf "$sdir"
}

test_sandbox_validate_compose_structural() {
    echo "--- sandbox_validate: docker-compose.yml structural checks ---"
    source <(sed -n '/^sandbox_validate()/,/^}/p; /^sandbox_has_base_mapping()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sdir="$TMP_DIR/sandbox_compose_test"
    mkdir -p "$sdir"

    # Provide valid Dockerfile and entrypoint so we isolate compose checks
    cat > "$sdir/Dockerfile" <<'DOCK'
FROM ralph-sandbox-base
COPY sandbox-preferences.sh /tmp/sandbox-preferences.sh
RUN bash /tmp/sandbox-preferences.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
WORKDIR /var/www/html
DOCK
    cat > "$sdir/entrypoint.sh" <<'ENTRY'
#!/usr/bin/env bash
set -euo pipefail
git credential approve <<< "host=github.com"
if [[ ! -f .git/HEAD ]]; then
    git clone "$REPO" .
fi
exec supervisord -n -c /etc/supervisor/supervisord.conf
ENTRY

    # Create a compose file missing required elements
    cat > "$sdir/docker-compose.yml" <<'COMPOSE'
services:
  web:
    image: nginx
COMPOSE

    local output
    output=$(sandbox_validate "$sdir")
    assert_contains "catches missing app service" "missing app service" "$output"
    assert_contains "catches missing env_file" "missing env_file" "$output"
    assert_contains "catches missing tty" "missing tty: true" "$output"
    assert_contains "catches missing stdin_open" "missing stdin_open: true" "$output"
    assert_contains "catches missing base mapping" "missing additional_contexts mapping" "$output"

    # A mapping to a fixed tag would still share one base across projects (#40)
    cat > "$sdir/docker-compose.yml" <<'COMPOSE'
services:
  app:
    build:
      context: .
      additional_contexts:
        ralph-sandbox-base: docker-image://ralph-sandbox-base
COMPOSE
    output=$(sandbox_validate "$sdir")
    assert_contains "rejects mapping to a shared tag" "missing additional_contexts mapping" "$output"

    cat > "$sdir/docker-compose.yml" <<'COMPOSE'
services:
  app:
    build:
      context: .
      additional_contexts:
        ralph-sandbox-base: docker-image://${SANDBOX_NAME:-project-sandbox}-base
COMPOSE
    output=$(sandbox_validate "$sdir")
    assert_not_contains "accepts per-project mapping" "additional_contexts" "$output"

    rm -rf "$sdir"
}

test_sandbox_validate_cross_file_env_vars() {
    echo "--- sandbox_validate: cross-file env var checks ---"
    source <(sed -n '/^sandbox_validate()/,/^}/p; /^sandbox_has_base_mapping()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sdir="$TMP_DIR/sandbox_crossfile_test"
    mkdir -p "$sdir"

    # Minimal valid files
    cat > "$sdir/Dockerfile" <<'DOCK'
FROM ralph-sandbox-base
COPY sandbox-preferences.sh /tmp/sandbox-preferences.sh
RUN bash /tmp/sandbox-preferences.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
WORKDIR /app
DOCK
    cat > "$sdir/entrypoint.sh" <<'ENTRY'
#!/usr/bin/env bash
set -euo pipefail
git credential approve <<< "host=github.com"
if [[ ! -f .git/HEAD ]]; then
    git clone "$REPO" .
fi
exec supervisord -n -c /etc/supervisor/supervisord.conf
ENTRY
    cat > "$sdir/docker-compose.yml" <<'COMPOSE'
services:
  app:
    build: .
    env_file: .env
    tty: true
    stdin_open: true
    environment:
      - DB_HOST=${DB_HOST}
      - SECRET_KEY=${SECRET_KEY}
COMPOSE
    # .env.example only has DB_HOST, missing SECRET_KEY
    cat > "$sdir/.env.example" <<'ENV'
DB_HOST=localhost
ENV

    local output
    output=$(sandbox_validate "$sdir")
    assert_contains "catches undocumented env var" "SECRET_KEY not documented in .env.example" "$output"

    # Commented-out entries should count as documented
    cat > "$sdir/.env.example" <<'ENV'
DB_HOST=localhost
# SECRET_KEY=my-secret
ENV
    output=$(sandbox_validate "$sdir")
    assert_not_contains "accepts commented-out env var" "SECRET_KEY not documented" "$output"

    rm -rf "$sdir"
}

test_sandbox_name_no_compose_file() {
    echo "--- sandbox_name: exits when no compose file ---"
    source <(sed -n '/^sandbox_name()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")
    source <(sed -n '/^sandbox_ensure_name()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")
    source <(sed -n '/^sandbox_container_name()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sandbox_dir="$TMP_DIR/no_compose_name/.ralph/sandbox"
    mkdir -p "$sandbox_dir"

    local output rc=0
    output=$(SANDBOX_NAME=test RALPH_DIR="$TMP_DIR/no_compose_name/.ralph" \
        bash -c "source <(sed -n '/^sandbox_name()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
                 source <(sed -n '/^sandbox_ensure_name()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
                 source <(sed -n '/^sandbox_container_name()/,/^}/p' \"$RALPH_DIR/lib/sandbox.sh\")
                 sandbox_name" 2>&1) || rc=$?
    assert_eq "exits non-zero" "1" "$rc"
    assert_contains "error mentions container name" "could not determine container name" "$output"
}

test_sandbox_name_defaults_to_app() {
    echo "--- sandbox_name: defaults to app service ---"
    # Verify the function passes 'app' as default by checking the source
    local body
    body=$(sed -n '/^sandbox_name()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")
    assert_contains "defaults to app" 'app' "$body"
    assert_contains "calls sandbox_ensure_name" "sandbox_ensure_name" "$body"
    assert_contains "calls sandbox_container_name" "sandbox_container_name" "$body"
}

test_sandbox_reset_recreates_codebase_volume() {
    echo "--- sandbox_reset: rebuilds the base (#40), recreates the codebase volume (#36) ---"
    # Stub docker models the rule behind #36: a volume cannot be removed while any container
    # (running or stopped) references it. State is files in $state: app, holder, volume.
    local state="$TMP_DIR/reset_state"
    run_reset() (
        source <(sed -n '/^sandbox_reset()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")
        source <(sed -n '/^sandbox_has_base_mapping()/,/^}/p; /^sandbox_require_base_mapping()/,/^}/p' \
            "$RALPH_DIR/lib/sandbox.sh")
        RALPH_DIR="$state/ralph"
        sandbox_ensure_name() { :; }
        # The app image must build on this project's freshly built base (#40)
        sandbox_build_base() { touch "$state/base"; }
        docker() {
            case "$*" in
                *" config --format json") echo '{"name":"proj"}' ;;
                *" rm -sf app" | *" down -v") rm -f "$state/app" ;;
                *" up -d --build app")
                    if [[ ! -f "$state/base" ]]; then
                        echo "app built on a stale base" >&2
                        return 1
                    fi
                    [[ -f "$state/volume" ]] || echo fresh > "$state/volume"; touch "$state/app" ;;
                "volume inspect "*) [[ -f "$state/volume" ]] ;;
                "volume rm proj_sandbox-codebase")
                    if [[ -f "$state/app" || -f "$state/holder" ]]; then
                        echo "Error response from daemon: volume is in use" >&2
                        return 1
                    fi
                    rm -f "$state/volume" ;;
                *) ;;  # stop, etc.: containers keep their volumes
            esac
        }
        set -euo pipefail
        sandbox_reset <<< y
    )
    # Capture the exit code with set +e rather than `|| rc=$?`: bash ignores set -e inside
    # anything on the left of ||, which would hide the failure ralph relies on (it runs set -e).
    local output rc
    capture_reset() { rm -f "$state/base"; set +e; output=$(run_reset 2>&1); rc=$?; set -e; }

    mkdir -p "$state/ralph/sandbox" && touch "$state/app" && echo stale > "$state/volume"
    printf 'services:\n  app:\n    build:\n      context: .\n' > "$state/ralph/sandbox/docker-compose.yml"
    capture_reset
    assert_ne "reset without base mapping exits non-zero" "0" "$rc"
    assert_contains "reset without base mapping explains the fix" "additional_contexts" "$output"
    assert_eq "reset without base mapping keeps the volume" "stale" "$(cat "$state/volume")"

    cat >> "$state/ralph/sandbox/docker-compose.yml" <<'COMPOSE'
      additional_contexts:
        ralph-sandbox-base: docker-image://${SANDBOX_NAME:-project-sandbox}-base
COMPOSE
    capture_reset
    assert_eq "reset exits 0" "0" "$rc"
    assert_eq "codebase volume is recreated" "fresh" "$(cat "$state/volume")"
    assert_eq "app is running again" "true" "$( [[ -f "$state/app" ]] && echo true || echo false )"

    rm -f "$state/volume"
    capture_reset
    assert_eq "reset with no codebase volume exits 0" "0" "$rc"

    touch "$state/holder" && echo stale > "$state/volume"
    capture_reset
    assert_ne "volume in use exits non-zero" "0" "$rc"
    assert_contains "volume in use shows docker error" "volume is in use" "$output"
    assert_not_contains "volume in use does not claim success" "Sandbox reset complete" "$output"
}

test_sandbox_help_has_docker_tips() {
    echo "--- sandbox help: includes Docker Tips section ---"
    local output
    output=$(cat "$RALPH_DIR/lib/help/sandbox.txt")
    assert_contains "has Docker Tips section" "DOCKER TIPS" "$output"
    assert_contains "mentions sandbox name" "ralph sandbox name" "$output"
    assert_contains "shows docker cp recipe" "docker cp" "$output"
    assert_contains "shows docker logs recipe" "docker logs" "$output"
    assert_contains "shows docker exec recipe" "docker exec" "$output"
    assert_contains "shows docker stats recipe" "docker stats" "$output"
}

test_sandbox_validate_runtime_manager_refs() {
    echo "--- sandbox_validate: unprovisioned runtime manager checks ---"
    source <(sed -n '/^sandbox_validate()/,/^}/p; /^sandbox_has_base_mapping()/,/^}/p' "$RALPH_DIR/lib/sandbox.sh")

    local sdir="$TMP_DIR/sandbox_rtmgr_test"
    mkdir -p "$sdir"

    # Minimal valid files — entrypoint references nvm.sh but Dockerfile doesn't install it
    cat > "$sdir/Dockerfile" <<'DOCK'
FROM ralph-sandbox-base
COPY sandbox-preferences.sh /tmp/sandbox-preferences.sh
RUN bash /tmp/sandbox-preferences.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
WORKDIR /app
DOCK
    cat > "$sdir/entrypoint.sh" <<'ENTRY'
#!/usr/bin/env bash
set -euo pipefail
git credential approve <<< "host=github.com"
if [[ ! -f .git/HEAD ]]; then
    git clone "$REPO" .
fi
source /usr/local/nvm/nvm.sh
nvm use 12
npm ci
exec supervisord -n -c /etc/supervisor/supervisord.conf
ENTRY
    cat > "$sdir/docker-compose.yml" <<'COMPOSE'
services:
  app:
    build: .
    env_file: .env
    tty: true
    stdin_open: true
    environment:
      - SANDBOX=1
COMPOSE
    cat > "$sdir/.env.example" <<'ENV'
SANDBOX=1
ENV

    local output
    output=$(sandbox_validate "$sdir")
    assert_contains "catches unprovisioned nvm.sh" "nvm.sh" "$output"

    # Now add nvm install to Dockerfile — should pass
    cat > "$sdir/Dockerfile" <<'DOCK'
FROM ralph-sandbox-base
RUN curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.0/install.sh | bash && source /usr/local/nvm/nvm.sh && nvm install 12
COPY sandbox-preferences.sh /tmp/sandbox-preferences.sh
RUN bash /tmp/sandbox-preferences.sh
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
WORKDIR /app
DOCK
    output=$(sandbox_validate "$sdir")
    assert_not_contains "accepts provisioned nvm.sh" "nvm.sh" "$output"

    rm -rf "$sdir"
}

test_sandbox_agent_configurable_base_install() {
    echo "--- Base image: agent-configurable AGENT_INSTALL ---"

    local dockerfile="$RALPH_DIR/prompts/templates/Dockerfile.base"

    # Dockerfile.base declares the build arg with the Amp default and uses it
    assert_eq "Dockerfile.base declares ARG AGENT_INSTALL" "1" \
        "$(grep -qE '^ARG AGENT_INSTALL=' "$dockerfile" && echo 1 || echo 0)"
    assert_eq "Dockerfile.base default installs amp" "1" \
        "$(grep -qE '^ARG AGENT_INSTALL=.*@sourcegraph/amp' "$dockerfile" && echo 1 || echo 0)"
    assert_eq "Dockerfile.base RUNs the arg" "1" \
        "$(grep -qE '^RUN \$\{AGENT_INSTALL\}' "$dockerfile" && echo 1 || echo 0)"

    # sandbox_build_base helper exists and injects the build arg
    assert_eq "lib/sandbox.sh defines sandbox_build_base" "1" \
        "$(grep -qE '^sandbox_build_base\(\)' "$RALPH_DIR/lib/sandbox.sh" && echo 1 || echo 0)"
    assert_eq "sandbox_build_base passes AGENT_INSTALL build arg" "1" \
        "$(grep -qE -- '--build-arg "AGENT_INSTALL=\$AGENT_INSTALL"' "$RALPH_DIR/lib/sandbox.sh" && echo 1 || echo 0)"

    # Every build path (setup, up, reset) routes through the helper
    assert_eq "setup, up, and reset call sandbox_build_base" "3" \
        "$(grep -cE '^[[:space:]]*sandbox_build_base$' "$RALPH_DIR/lib/sandbox.sh")"
    # The only base-image docker build is the one inside the helper, tagged per project (#40)
    assert_eq "single per-project base docker build (in helper)" "1" \
        "$(grep -cE 'docker build -t "\$\{SANDBOX_NAME\}-base"' "$RALPH_DIR/lib/sandbox.sh")"
    assert_eq "no shared ralph-sandbox-base tag" "0" \
        "$(grep -cE 'docker build -t ralph-sandbox-base' "$RALPH_DIR/lib/sandbox.sh")"
}

test_sandbox_agent_configurable_auth() {
    echo "--- Sandbox: agent-configurable credential forwarding (AGENT_ENV_KEYS) ---"

    local sb="$RALPH_DIR/lib/sandbox.sh"
    local render="$RALPH_DIR/prompts/sandbox-render.md"

    # Helper to resolve the agent's credential env var(s) exists
    assert_eq "lib/sandbox.sh defines sandbox_agent_env_keys" "1" \
        "$(grep -qE '^sandbox_agent_env_keys\(\)' "$sb" && echo 1 || echo 0)"

    # setup exports AGENT_ENV_KEYS so the render prompt can substitute it
    assert_eq "sandbox_setup exports AGENT_ENV_KEYS for render" "1" \
        "$(grep -qE 'export AGENT_ENV_KEYS=' "$sb" && echo 1 || echo 0)"

    # Render prompt references AGENT_ENV_KEYS (not a hardcoded AMP_API_KEY line)
    assert_eq "render prompt references AGENT_ENV_KEYS" "1" \
        "$(grep -qF 'AGENT_ENV_KEYS' "$render" && echo 1 || echo 0)"
    assert_eq "render prompt has no bare hardcoded AMP_API_KEY env line" "0" \
        "$(grep -cE '^\s+- AMP_API_KEY\s*$' "$render")"
    assert_eq "render .env.example uses AGENT_ENV_KEYS substitution" "1" \
        "$(grep -qF '${AGENT_ENV_KEYS}=' "$render" && echo 1 || echo 0)"

    # Next-steps / warning messages no longer hardcode AMP_API_KEY
    assert_eq "sandbox.sh messages do not hardcode AMP_API_KEY" "0" \
        "$(grep -cF 'AMP_API_KEY' "$sb")"
}
