#!/usr/bin/env bats
# lamboot-pve-setup status, verify-ovmf and --check (P3): the host summary the
# Proxmox page promises, the OVMF half of it alone, and the fleet.toml rules of
# SPEC-LAMBOOT-TOOLKIT-V1 Appendix C. Everything runs against the stub qm,
# pvesm and pvesh; nothing here changes a VM.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    OVMF="$BATS_TEST_TMPDIR/ovmf"
    mkdir -p "$OVMF"
    : > "$OVMF/OVMF_CODE_4M.fd"
    head -c 540672 /dev/zero > "$OVMF/OVMF_VARS_4M.fd"
    export PVE_TEST_OVMF="$OVMF"
    printf '#!/bin/bash\nexit 0\n' > "$PVE_FAKE/bin/virt-fw-vars"
    printf '#!/bin/bash\n[ -f "$PVE_FAKE/dpkg-version" ] && { printf "%%s" "$(cat "$PVE_FAKE/dpkg-version")"; exit 0; }\nexit 1\n' > "$PVE_FAKE/bin/dpkg-query"
    chmod +x "$PVE_FAKE/bin/virt-fw-vars" "$PVE_FAKE/bin/dpkg-query"
    echo 4.2025.05-2 > "$PVE_FAKE/dpkg-version"
    CONF="$BATS_TEST_TMPDIR/fleet.toml"
    cat > "$CONF" <<'T'
schema_version = 1
[fleet]
id = "prod-1"
[roles]
"100" = "web"
[tags]
web = ["web", "nginx"]
T
}

# finding ID FIELD: one field of the finding with that id in the last --json run.
finding() { printf '%s' "$output" | jq -r --arg id "$1" ".findings[] | select(.id == \$id) | $2"; }

integrated_vm() {
    pve_vm "$1" "bios: ovmf" "name: vm$1" "hookscript: local:snippets/lamboot-hookscript.pl" \
        "args: -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/$1.json" "efidisk0: local:$1/vm-$1-disk-0.raw,size=528K"
}

# ── --check ─────────────────────────────────────────────────────────────────

@test "--check: a valid fleet.toml exits 0 and says so" {
    as_root "$PVE_SETUP" --check --config "$CONF" --json
    [ "$status" -eq 0 ]
    [ "$(finding pve.config.valid .status)" = pass ]
}

@test "--check: schema_version 99 exits 4 and names the rule" {
    printf 'schema_version = 99\n[fleet]\nid = "x"\n' > "$CONF"
    as_root "$PVE_SETUP" --check --config "$CONF" --json
    [ "$status" -eq 4 ]
    [ "$(finding pve.config.violation '.context.rule')" = schema_version ]
}

@test "--check: setup refuses the same file before it changes anything" {
    printf 'schema_version = 99\n[fleet]\nid = "x"\n' > "$CONF"
    pve_vm 9001 "bios: ovmf" "name: a" "efidisk0: local:9001/vm-9001-disk-0.raw,size=528K"
    as_root "$PVE_SETUP" setup 9001 --config "$CONF"
    [ "$status" -ne 0 ]
    [ -z "$(pve_writes)" ]
}

@test "--check: every violation is listed, not just the first" {
    cat > "$CONF" <<'T'
[fleet]
cluster_name = 5
[roles]
"12" = "web"
"abc" = "db"
[tags]
"bad name" = ["x"]
[monitor]
poll_interval_seconds = 30
alert_webhook = "http://example.test/hook"
crash_threshold = 0
[hookscript]
config_dir = "/nonexistent/dir"
inject_role = "yes"
T
    as_root "$PVE_SETUP" --check --config "$CONF" --json
    [ "$status" -eq 4 ]
    rules="$(printf '%s' "$output" | jq -r '[.findings[] | select(.id == "pve.config.violation") | .context.rule] | sort | join(" ")')"
    [ "$rules" = "alert_webhook cluster_name config_dir crash_threshold fleet_id inject_role poll_interval roles_key roles_key schema_version tag_role_name" ]
}

@test "--check: a fleet id with a character the hookscript can't put in a file name is a violation" {
    printf 'schema_version = 1\n[fleet]\nid = "a b"\n' > "$CONF"
    as_root "$PVE_SETUP" --check --config "$CONF" --json
    [ "$status" -eq 4 ]
    [ "$(finding pve.config.violation .context.rule)" = fleet_id ]
}

@test "--check: a file that isn't TOML exits 4 as unreadable" {
    printf 'x = [\n' > "$CONF"
    as_root "$PVE_SETUP" --check --config "$CONF" --json
    [ "$status" -eq 4 ]
    [ "$(finding pve.config.unreadable .status)" = fail ]
}

@test "--check: no fleet.toml at the default place is exit 3, not an error" {
    [ ! -e /etc/lamboot/fleet.toml ] || skip "this machine has a /etc/lamboot/fleet.toml"
    as_root "$PVE_SETUP" --check --json
    [ "$status" -eq 3 ]
    [ "$(finding pve.config.absent .status)" = pass ]
}

@test "--check: a file named with --config that isn't there exits 7" {
    as_root "$PVE_SETUP" --check --config "$BATS_TEST_TMPDIR/none.toml"
    [ "$status" -eq 7 ]
}

@test "--check changes nothing and never touches qm" {
    as_root "$PVE_SETUP" --check --config "$CONF"
    [ -z "$(pve_calls | grep '^qm')" ]
}

@test "the sample fleet.toml that ships with the package passes --check" {
    as_root "$PVE_SETUP" --check --config "$PVE_REPO/pve/samples/fleet.toml.example" --json
    [ "$status" -eq 0 ]
}

# ── status ──────────────────────────────────────────────────────────────────

@test "status: a host with everything in place exits 0 and reports each part" {
    integrated_vm 100
    integrated_vm 101
    pve_vm 102 "bios: seabios" "name: legacy"
    as_root "$PVE_SETUP" status --config "$CONF" --json
    [ "$status" -eq 0 ]
    [ "$(finding pve.status.hookscript .status)" = pass ]
    [ "$(finding pve.status.fleet_config .status)" = pass ]
    [ "$(finding pve.status.snippets_storage .status)" = pass ]
    [ "$(finding pve.status.ovmf .status)" = pass ]
    [ "$(finding pve.status.virt_fw_vars .status)" = pass ]
    [ "$(finding pve.status.integrated_vms .context.count)" = 2 ]
    [ "$(printf '%s' "$output" | jq -r '.host.hookscript.version')" = 0.8.5 ]
    [ "$(printf '%s' "$output" | jq -r '.host.ovmf.package')" = 4.2025.05-2 ]
    [ "$(printf '%s' "$output" | jq -r '.host.integrated_vms')" = 2 ]
}

@test "status: no hookscript on any snippets storage is a warning with the way to install it" {
    rm "$PVE_FAKE/volumes/local_snippets_lamboot-hookscript.pl"
    as_root "$PVE_SETUP" status --config "$CONF" --json
    [ "$status" -eq 2 ]
    [ "$(finding pve.status.hookscript .severity)" = warning ]
    [ -n "$(finding pve.status.hookscript '.remediation.action // .remediation.summary // empty')" ]
}

@test "status: a hookscript older than the minimum is a warning" {
    printf '#!/usr/bin/perl\n# version: 0.8.1\n' > "$SNIPPETS/lamboot-hookscript.pl"
    as_root "$PVE_SETUP" status --config "$CONF" --json
    [ "$status" -eq 2 ]
    [ "$(finding pve.status.hookscript .severity)" = warning ]
    [[ "$(finding pve.status.hookscript .title)" == *0.8.1* ]]
}

@test "status: a fleet.toml with schema 99 is a warning, and says which rule" {
    printf 'schema_version = 99\n[fleet]\nid = "x"\n' > "$CONF"
    as_root "$PVE_SETUP" status --config "$CONF" --json
    [ "$status" -eq 2 ]
    [ "$(finding pve.status.fleet_config .severity)" = warning ]
    [ "$(printf '%s' "$output" | jq -r '.host.fleet_config.valid')" = false ]
}

@test "status: a missing fleet.toml is fine, since the file is optional" {
    as_root "$PVE_SETUP" status --config "$BATS_TEST_TMPDIR/none.toml" --json
    [ "$status" -eq 0 ]
    [ "$(finding pve.status.fleet_config .severity)" = info ]
}

@test "status: no storage with snippets content is a warning" {
    printf 'Name Type Status\n' > "$PVE_FAKE/storages.txt"
    as_root "$PVE_SETUP" status --config "$CONF" --json
    [ "$(finding pve.status.snippets_storage .severity)" = warning ]
}

@test "status: missing OVMF files is a warning" {
    rm "$OVMF/OVMF_CODE_4M.fd"
    as_root "$PVE_SETUP" status --config "$CONF" --json
    [ "$status" -eq 2 ]
    [ "$(finding pve.status.ovmf .severity)" = warning ]
}

@test "status: no virt-fw-vars is a warning that names the package" {
    PVE_TEST_NO_VFV=1 as_root "$PVE_SETUP" status --config "$CONF" --json
    [ "$(finding pve.status.virt_fw_vars .severity)" = warning ]
    [[ "$(finding pve.status.virt_fw_vars .message)" == *python3-virt-firmware* ]]
}

@test "status: the text form prints a line per part" {
    as_root "$PVE_SETUP" status --config "$CONF"
    [ "$status" -eq 0 ]
    [[ "$output$stderr" == *Hookscript* ]]
    [[ "$output$stderr" == *OVMF* ]]
}

@test "status reads only: no qm write, no pvesh write, no power verb" {
    integrated_vm 100
    as_root "$PVE_SETUP" status --config "$CONF"
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_FAKE/power_called" ]
    [ ! -e "$PVE_FAKE/pvesh_write" ]
}

@test "status takes no VMID" {
    as_root "$PVE_SETUP" status 100
    [ "$status" -eq 1 ]
}

# ── verify-ovmf ─────────────────────────────────────────────────────────────

@test "verify-ovmf: the 4M code and vars files and the package version" {
    as_root "$PVE_SETUP" verify-ovmf --json
    [ "$status" -eq 0 ]
    [ "$(finding pve.ovmf.code .status)" = pass ]
    [ "$(finding pve.ovmf.vars .status)" = pass ]
    [ "$(finding pve.ovmf.package .context.version)" = 4.2025.05-2 ]
}

@test "verify-ovmf: a missing code file is an error and exits 2" {
    rm "$OVMF/OVMF_CODE_4M.fd"
    as_root "$PVE_SETUP" verify-ovmf --json
    [ "$status" -eq 2 ]
    [ "$(finding pve.ovmf.code .severity)" = error ]
}

@test "verify-ovmf: a vars template of the wrong size is a warning" {
    head -c 1000 /dev/zero > "$OVMF/OVMF_VARS_4M.fd"
    as_root "$PVE_SETUP" verify-ovmf --json
    [ "$(finding pve.ovmf.vars .severity)" = warning ]
}

@test "verify-ovmf: only the 2M files is said in so many words" {
    rm "$OVMF/OVMF_CODE_4M.fd" "$OVMF/OVMF_VARS_4M.fd"
    : > "$OVMF/OVMF_CODE.fd"; : > "$OVMF/OVMF_VARS.fd"
    as_root "$PVE_SETUP" verify-ovmf --json
    [[ "$(finding pve.ovmf.code .title)" == *2M* ]]
}

@test "verify-ovmf: an unknown package version is info, not a failure" {
    rm "$PVE_FAKE/dpkg-version"
    as_root "$PVE_SETUP" verify-ovmf --json
    [ "$status" -eq 0 ]
    [ "$(finding pve.ovmf.package .severity)" = info ]
}

@test "doctor-hookscript: a hookscript that runs lamboot-pve-monitor says so when it isn't installed" {
    printf '#!/usr/bin/perl\n# version: 0.8.6\nmy $M = "/usr/bin/lamboot-pve-monitor";\n' > "$SNIPPETS/lamboot-hookscript.pl"
    as_root "$PVE_SETUP" doctor-hookscript --json
    [ "$(finding pve.hookscript.monitor_missing .context.expected)" = /usr/bin/lamboot-pve-monitor ]
}

@test "doctor-hookscript: 0.8.4 is refused, with the command that replaces it" {
    printf '#!/usr/bin/perl\n# version: 0.8.4\n' > "$SNIPPETS/lamboot-hookscript.pl"
    as_root "$PVE_SETUP" doctor-hookscript --json
    [ "$status" -eq 7 ]
    [ "$(finding pve.hookscript.outdated .context.required)" = 0.8.5 ]
    [[ "$output" == *"install -m 0755 "*"pve/share/lamboot-hookscript.pl "* ]]
}

@test "setup: a hookscript with no readable version line is refused, with what to run" {
    printf '#!/usr/bin/perl\n' > "$SNIPPETS/lamboot-hookscript.pl"
    pve_vm 100 "bios: ovmf" "name: vm100"
    as_root "$PVE_SETUP" setup 100
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"no readable version line"*"Run: install -m 0755 "*"pve/share/lamboot-hookscript.pl "* ]]
    [ -z "$(pve_writes)" ]
}

@test "setup: 0.8.4 is refused before anything is written, and the message says what to run" {
    printf '#!/usr/bin/perl\n# version: 0.8.4\n' > "$SNIPPETS/lamboot-hookscript.pl"
    pve_vm 100 "bios: ovmf" "name: vm100"
    as_root "$PVE_SETUP" setup 100
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"0.8.4"*"older than 0.8.5"*"Run: install -m 0755 "* ]]
    [ -z "$(pve_writes)" ]
}
