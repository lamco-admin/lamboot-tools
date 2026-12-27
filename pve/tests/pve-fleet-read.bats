#!/usr/bin/env bats
# lamboot-pve-fleet: filters, status and report against stub qm output in the
# real format (tags sorted and separated by semicolons, as the nested lab
# showed), and guest-agent output that isn't to be trusted (T3-10, T3-11,
# T3-12, T3-19).

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    pve_vm 9001 "bios: ovmf" "name: lbt-nested-1" "tags: prod;web" \
        "args: -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/9001.json" "hookscript: local:snippets/lamboot-hookscript.pl"
    printf '{\n  "vmid": "9001",\n  "role": "webserver"\n}\n' > "$PVE_TEST_STATE/9001.json"
    pve_vm 9002 "bios: ovmf" "name: lbt-nested-2" "tags: db;prod"
    pve_vm 9003 "bios: seabios" "name: legacy" "tags: web"
}

@test "setup --tag prod and --tag web both find a guest tagged prod;web (T3-10)" {
    as_root "$PVE_FLEET" setup --tag prod --dry-run --json --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [[ "$stderr" != *"No VMs to process"* ]]
    as_root "$PVE_FLEET" setup --tag web --dry-run --json
    [[ "$stderr" != *"No VMs to process"* ]]
    as_root "$PVE_FLEET" setup --tag nothing --dry-run --json
    [ "$status" -eq 3 ]
}

@test "a tag filter matches whole tags, not parts of them" {
    as_root "$PVE_FLEET" setup --tag pro --dry-run --json
    [ "$status" -eq 3 ]
}

@test "fleet setup in dry-run runs the per-VM setup in dry-run and changes nothing" {
    as_root "$PVE_FLEET" setup --tag db --dry-run --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ -z "$(pve_writes)" ]
}

@test "fleet setup --dry-run shows each VM's planned qm set, labeled with the VM id (LABQ-05)" {
    pve_vm 9004 "bios: ovmf" "name: lbt-nested-4" "tags: prod"
    as_root "$PVE_FLEET" setup --tag prod --dry-run --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"VM 9002: DRY-RUN: would run: qm set 9002 "* ]]
    [[ "$stderr" == *"VM 9004: DRY-RUN: would run: qm set 9004 "* ]]
    # In the order the guests are set up.
    first="$(printf '%s\n' "$stderr" | grep -n 'VM 9002: DRY-RUN' | head -1 | cut -d: -f1)"
    second="$(printf '%s\n' "$stderr" | grep -n 'VM 9004: DRY-RUN' | head -1 | cut -d: -f1)"
    [ "$first" -lt "$second" ]
    [ -z "$(pve_writes)" ]
}

@test "fleet setup --dry-run --json carries the planned commands in the VM's record" {
    as_root "$PVE_FLEET" setup --vmid 9002 --dry-run --json --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq -r '[.actions_taken[] | select(.action == "fleet.vm.setup_ok")][0].details.planned | length')" -ge 1 ]
    printf '%s' "$output" | jq -e '[.actions_taken[] | select(.action == "fleet.vm.setup_ok")][0].details.planned | any(startswith("DRY-RUN: would run: qm set 9002 "))' >/dev/null
}

@test "a real fleet setup has no planned list in its records" {
    as_root "$PVE_FLEET" setup --vmid 9002 --json --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq -r '[.actions_taken[] | select(.action == "fleet.vm.setup_ok")][0].details | has("planned")')" = false ]
}

@test "fleet setup applies the per-VM setup with one qm set each, and skips BIOS guests" {
    as_root "$PVE_FLEET" setup --all --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [ ! -e "$PVE_FAKE/power_called" ]
    ! pve_writes | grep -q '^qm \[set\] \[9003\]'
}

@test "a failing per-VM setup is reported with its reason and the exit code says error" {
    touch "$PVE_FAKE/fail_set"
    as_root "$PVE_FLEET" setup --vmid 9002
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"FAILED"* ]]
}

@test "status counts the role from the JSON however it is spaced, and reads the fleet id from fleet.toml (T3-11)" {
    printf 'schema_version = 1\n[fleet]\nid = "prod-eu"   # comment\n' > "$BATS_TEST_TMPDIR/f.toml"
    as_root "$PVE_FLEET" status --config "$BATS_TEST_TMPDIR/f.toml"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Fleet: prod-eu"* ]]
    [[ "$output" == *"webserver:"* ]]
    [[ "$output" != *'prod"'* ]]
}

@test "report shows the role of a guest whose JSON was written with spaces after the colon" {
    as_root "$PVE_FLEET" report --json
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.context.vmid=="9001") | .context.role')" = webserver ]
}

@test "a clone that kept its template's fw_cfg is partial in the inventory (T3-19)" {
    pve_vm 9004 "bios: ovmf" "name: clone" "tags: prod;web" \
        "args: -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/9001.json" "hookscript: local:snippets/lamboot-hookscript.pl"
    printf '{}\n' > "$PVE_TEST_STATE/9004.json"
    as_root "$PVE_FLEET" inventory --json
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="fleet.vm.9004.integration") | .context.state')" = partial ]
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id=="fleet.vm.9001.integration") | .context.state')" = full ]
}

guest_says() {
    printf '%s\n' "$1" > "$PVE_FAKE/guest-9001.json"
}

@test "exec shows guest output with escape sequences replaced (T3-12)" {
    pve_running 9001
    guest_says '{"exitcode":0,"exited":1,"out-data":"title\u001b]0;pwned\u0007 \u001b[2J clear\u009b31m end\nline2\n"}'
    as_root "$PVE_FLEET" exec 9001 -- lamboot-inspect summary
    [ "$status" -eq 0 ]
    ! printf '%s' "$output" | grep -q "$(printf '\033')"
    ! printf '%s' "$output" | grep -q "$(printf '\007')"
    [[ "$output" == *"line2"* ]]
}

@test "exec passes the guest's exit code and tolerates output that isn't JSON" {
    guest_says '{"exitcode":3,"exited":1,"out-data":"bad\n"}'
    as_root "$PVE_FLEET" exec 9001 -- lamboot-inspect summary
    [ "$status" -eq 3 ]
    guest_says "$(printf 'not json at all \033[31m')"
    as_root "$PVE_FLEET" exec 9001 -- lamboot-inspect summary
    [ "$status" -eq 70 ]
    ! printf '%s' "$output" | grep -q "$(printf '\033')"
}

@test "verify --json stays valid JSON when the guest prints control characters (T3-12)" {
    pve_running 9001
    guest_says '{"exitcode":1,"exited":1,"out-data":"FAIL \u001b[31mred\u001b[0m \u0007 \"quoted\" \\\\ back\nsecond\n"}'
    as_root "$PVE_FLEET" verify 9001 --json
    [ "$status" -eq 2 ]
    printf '%s' "$output" | jq -e . >/dev/null
    ! printf '%s%s' "$output" "$stderr" | grep -q "$(printf '\033')"
}

@test "exec accepts only a bare lamboot-<name> as the tool" {
    guest_says '{"exitcode":0,"out-data":"ok\n"}'
    local bad
    for bad in 'rm' '/bin/sh' 'lamboot-/../bin/sh' 'lamboot-x/y' 'lamboot-' 'lamboot-A' 'lamboot-x;id' '../lamboot-x'; do
        as_root "$PVE_FLEET" exec 9001 -- "$bad" a
        [ "$status" -eq 1 ]
    done
    ! grep -q 'guest' "$PVE_FAKE/calls.log"
    as_root "$PVE_FLEET" exec 9001 -- lamboot-migrate status --json
    [ "$status" -eq 0 ]
    grep -qF 'qm [guest] [exec] [9001] [--timeout] [60] [--] [lamboot-migrate] [status] [--json]' "$PVE_FAKE/calls.log"
}

@test "exec needs a VMID that is a number, and a tool" {
    as_root "$PVE_FLEET" exec '9001;id' -- lamboot-inspect
    [ "$status" -eq 1 ]
    as_root "$PVE_FLEET" exec 9001
    [ "$status" -eq 1 ]
}

@test "a word after -- on another subcommand is refused" {
    as_root "$PVE_FLEET" inventory -- lamboot-x
    [ "$status" -eq 1 ]
}

@test "a trailing value flag is a usage error" {
    run --separate-stderr timeout 5 "$PVE_FLEET" setup --tag
    [ "$status" -eq 1 ]
    run --separate-stderr timeout 5 "$PVE_FLEET" setup --vmid
    [ "$status" -eq 1 ]
}

@test "--vmid takes a number only" {
    run --separate-stderr "$PVE_FLEET" setup --vmid '../x'
    [ "$status" -eq 1 ]
}

@test "inventory --offline is refused" {
    run --separate-stderr "$PVE_FLEET" inventory --offline /dev/null
    [ "$status" -eq 6 ]
}

@test "fleet setup refuses a --hookscript that doesn't exist before it saves or sets anything (LABQ-03)" {
    as_root "$PVE_FLEET" setup --all --hookscript "$SNIPPETS/no-such-hookscript.pl"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"no-such-hookscript.pl"*"doesn't exist"* ]]
    [ -z "$(pve_writes)" ]
    [ ! -d "${LAMBOOT_BACKUP_DIR:-$BATS_TEST_TMPDIR/none}/lamboot-pve-fleet" ]
}

@test "fleet setup holds the run lock for the whole fleet and its per-VM setups inherit it" {
    # Another run holds the lock: the fleet is refused (8), nothing is written.
    run --separate-stderr bash -c 'exec 9>"$LAMBOOT_LOCK_FILE"; flock -n 9 || exit 99; timeout 60 bash "$1" "$2" setup --vmid 9002 --hookscript "$3" </dev/null' _ "$PVE_AS_ROOT" "$PVE_FLEET" "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 8 ]
    [ -z "$(pve_writes)" ]
    # With the lock free the fleet takes it, and the child setup, which asks for
    # the same lock, runs under the parent's hold instead of being refused.
    as_root "$PVE_FLEET" setup --vmid 9002 --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [[ "$stderr" != *"FAILED"* ]]
    pve_writes | grep -q '^qm \[set\] \[9002\]'
}
