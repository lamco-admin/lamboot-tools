#!/usr/bin/env bats
# lamboot-pve-setup's write paths against a stateful stub qm (T3-09, T3-10,
# T3-11, T3-14, T3-19, T3-28 of the lamboot-tools audit). Nothing here needs a
# Proxmox host: qm and pvesm are stubs, "root" is support/as-root.sh, and every
# file lands in the test's scratch directory.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    HOOK_VOLID="local:snippets/lamboot-hookscript.pl"
}

# A VM as `qm config` prints it: tags separated by semicolons, a description
# with percent-encoded newlines (one of them dressed as settings), then a
# [PENDING] section and a snapshot with settings of its own.
web_vm() {
    pve_vm 100 \
        "agent: 1" \
        "args: -smbios type=1,serial=abc" \
        "bios: ovmf" \
        "boot: order=scsi0;net0" \
        "cores: 2" \
        "description: Web%20server%0Abios%3A%20seabios%0Aargs%3A%20-evil%0Atags%3A%20db" \
        "efidisk0: local-lvm:vm-100-disk-0,efitype=4m,pre-enrolled-keys=1,size=4M" \
        "memory: 4096" \
        "name: web1" \
        "net0: virtio=BC:24:11:AA:BB:CC,bridge=vmbr0" \
        "scsi0: local-lvm:vm-100-disk-1,iothread=1,size=32G" \
        "tags: web;prod"
    printf '\n[PENDING]\nmemory: 8192\n\n[before-upgrade]\nargs: -smbios type=1,serial=snap\nbios: seabios\nname: oldname\ntags: staging\nhookscript: local:snippets/other.pl\n' \
        > "$PVE_FAKE/vms/100.extra"
}

fleet_toml() {
    cat > "$BATS_TEST_TMPDIR/fleet.toml" <<'TOML'
schema_version = 1

[fleet]
id = "prod-eu"   # the production fleet

[roles]
"200" = "db"   # primary

[tags]
webserver = ["web", "frontend"]
database = ["db"]
TOML
}

setup_vm() { as_root "$PVE_SETUP" setup "$@" --hookscript "$SNIPPETS/lamboot-hookscript.pl" --json; }

@test "setup makes one qm set call with the args and the hookscript, and writes the JSON" {
    web_vm
    fleet_toml
    setup_vm 100 --config "$BATS_TEST_TMPDIR/fleet.toml"
    [ "$status" -eq 0 ]
    [ "$(pve_writes | wc -l)" -eq 1 ]
    pve_writes | grep -qF -- "[--args] [-smbios type=1,serial=abc -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/100.json] [--hookscript] [$HOOK_VOLID]"
    [ -f "$PVE_TEST_STATE/100.json" ]
    jq -e . "$PVE_TEST_STATE/100.json" >/dev/null
    [ "$(stat -c %a "$PVE_TEST_STATE/100.json")" = 644 ]
    [ "$(jq -r .vmid "$PVE_TEST_STATE/100.json")" = 100 ]
}

@test "tags separated by semicolons give the role and the tag list (T3-10)" {
    web_vm
    fleet_toml
    setup_vm 100 --config "$BATS_TEST_TMPDIR/fleet.toml"
    [ "$(jq -r .role "$PVE_TEST_STATE/100.json")" = webserver ]
    [ "$(jq -c .tags_at_setup "$PVE_TEST_STATE/100.json")" = '["web","prod"]' ]
}

@test "a fleet.toml with trailing comments gives clean values (T3-11)" {
    web_vm
    fleet_toml
    setup_vm 100 --config "$BATS_TEST_TMPDIR/fleet.toml"
    [ "$(jq -r .fleet_id "$PVE_TEST_STATE/100.json")" = prod-eu ]
    pve_vm 200 "bios: ovmf" "name: db1" "tags: web"
    setup_vm 200 --config "$BATS_TEST_TMPDIR/fleet.toml"
    [ "$(jq -r .role "$PVE_TEST_STATE/200.json")" = db ]
}

@test "schema_version 99 in fleet.toml is refused, nothing is written (T3-11)" {
    web_vm
    printf 'schema_version = 99\n[fleet]\nid = "x"\n' > "$BATS_TEST_TMPDIR/fleet.toml"
    setup_vm 100 --config "$BATS_TEST_TMPDIR/fleet.toml"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"schema_version must be 1"* ]]
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_TEST_STATE/100.json" ]
}

@test "a fleet.toml that isn't TOML is refused, and a named one that is missing too" {
    web_vm
    printf 'this is = not [valid\n' > "$BATS_TEST_TMPDIR/fleet.toml"
    setup_vm 100 --config "$BATS_TEST_TMPDIR/fleet.toml"
    [ "$status" -eq 7 ]
    setup_vm 100 --config "$BATS_TEST_TMPDIR/nope.toml"
    [ "$status" -eq 7 ]
    [ -z "$(pve_writes)" ]
}

@test "a description that spells out settings is not read as settings" {
    web_vm
    setup_vm 100
    [ "$status" -eq 0 ]
    # bios stayed ovmf (no "not OVMF" refusal) and args kept the real value
    pve_writes | grep -qF -- "-smbios type=1,serial=abc -fw_cfg"
    ! pve_writes | grep -q -- '-evil'
}

@test "a snapshot section's args and hookscript don't count for the VM" {
    web_vm
    setup_vm 100
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "[--hookscript]"
    ! pve_writes | grep -q 'serial=snap'
}

@test "role comes from the current tags, not a pending or snapshot value" {
    web_vm
    printf '[tags]\nstaging = ["staging"]\ndatabase = ["db"]\nwebserver = ["web"]\n' > "$BATS_TEST_TMPDIR/f.toml"
    setup_vm 100 --config "$BATS_TEST_TMPDIR/f.toml"
    [ "$(jq -r .role "$PVE_TEST_STATE/100.json")" = webserver ]
}

@test "setup twice is a no-op the second time: one qm set in all" {
    web_vm
    setup_vm 100
    [ "$status" -eq 0 ]
    setup_vm 100
    [ "$status" -eq 3 ]
    [ "$(pve_writes | wc -l)" -eq 1 ]
}

@test "args that carry our segment only in a pending change count as set up" {
    pve_vm 100 "bios: ovmf" "name: p" "args: -smbios type=1" "hookscript: $HOOK_VOLID"
    printf '\n[PENDING]\nargs: -smbios type=1 -fw_cfg name=opt/lamboot/config,file=%s/100.json\n' "$PVE_TEST_STATE" > "$PVE_FAKE/vms/100.extra"
    printf '{}\n' > "$PVE_TEST_STATE/100.json"
    pve_running 100
    as_root "$PVE_SETUP" setup 100 --running-ok --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 3 ]
    [ -z "$(pve_writes)" ]
}

@test "a clone that kept its template's fw_cfg gets the segment replaced, not skipped (T3-19)" {
    pve_vm 200 "bios: ovmf" "name: clone" "args: -smbios type=1 -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/100.json -device x" "hookscript: $HOOK_VOLID"
    printf '{}\n' > "$PVE_TEST_STATE/100.json"
    setup_vm 200
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "-smbios type=1 -device x -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/200.json"
    ! pve_writes | grep -q "file=$PVE_TEST_STATE/100.json"
}

@test "check says so when the fw_cfg names another VM's file (T3-19)" {
    pve_vm 200 "bios: ovmf" "name: clone" "args: -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/100.json"
    as_root "$PVE_SETUP" check 200 --json
    [ "$status" -eq 0 ]
    finding_ids "$output" | grep -q '^pve.integration.fw_cfg_foreign$'
}

@test "dry-run prints the exact qm command and changes nothing" {
    web_vm
    as_root "$PVE_SETUP" setup 100 --dry-run --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"DRY-RUN: would run: qm set 100 --args "* ]]
    [[ "$stderr" == *"-fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/100.json"* ]]
    [[ "$stderr" == *"--hookscript $HOOK_VOLID"* ]]
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_TEST_STATE/100.json" ]
    [ -z "$(find "$LAMBOOT_BACKUP_ROOT" -type f 2>/dev/null)" ]
}

@test "the VM's config is saved before it is changed" {
    web_vm
    setup_vm 100
    [ "$status" -eq 0 ]
    local flag
    flag="$(find "$LAMBOOT_BACKUP_ROOT" -name SUCCESS.flag | head -1)"
    [ -n "$flag" ]
    saved="$(find "$LAMBOOT_BACKUP_ROOT" -name 100.conf | head -1)"
    cmp "$saved" "$PVE_TEST_CONF/100.conf"
}

@test "a failing qm set is an error, leaves no orphan JSON, and says what happened (T3-14)" {
    web_vm
    touch "$PVE_FAKE/fail_set"
    setup_vm 100
    [ "$status" -eq 1 ]
    [ ! -e "$PVE_TEST_STATE/100.json" ]
    finding_ids "$output" | grep -q '^pve.setup.qm_set_failed$'
    [[ "$stderr" != *"Setup complete"* ]]
}

@test "a failing qm set keeps a JSON file that was already there" {
    web_vm
    printf '{"keep":true}\n' > "$PVE_TEST_STATE/100.json"
    touch "$PVE_FAKE/fail_set"
    setup_vm 100
    [ "$status" -eq 1 ]
    [ "$(cat "$PVE_TEST_STATE/100.json")" = '{"keep":true}' ]
}

@test "teardown with a failing qm set exits 1 and doesn't say it is complete (T3-14)" {
    pve_vm 100 "bios: ovmf" "name: t" "args: -smbios type=1 -fw_cfg name=opt/lamboot/config,file=/var/lib/lamboot/100.json" "hookscript: $HOOK_VOLID"
    touch "$PVE_FAKE/fail_set"
    as_root "$PVE_SETUP" teardown 100 --json
    [ "$status" -eq 1 ]
    [[ "$output$stderr" != *"Teardown complete"* ]]
    finding_ids "$output" | grep -q '^pve.teardown.qm_set_failed$'
}

@test "teardown strips only our segment and the hookscript, in one qm set call" {
    pve_vm 100 "bios: ovmf" "name: t" "args: -smbios type=1 -fw_cfg name=opt/lamboot/config,file=/var/lib/lamboot/100.json -device x" "hookscript: $HOOK_VOLID"
    as_root "$PVE_SETUP" teardown 100
    [ "$status" -eq 0 ]
    [ "$(pve_writes | wc -l)" -eq 1 ]
    pve_writes | grep -qF -- "[--args] [-smbios type=1 -device x] [--delete] [hookscript]"
    ! grep -q '^hookscript' "$PVE_FAKE/vms/100.cfg"
}

@test "teardown of a VM whose args were only ours deletes args" {
    pve_vm 100 "bios: ovmf" "name: t" "args: -fw_cfg name=opt/lamboot/config,file=/var/lib/lamboot/100.json" "hookscript: $HOOK_VOLID"
    as_root "$PVE_SETUP" teardown 100
    pve_writes | grep -qF -- "[--delete] [args,hookscript]"
}

@test "teardown of a VM with no integration changes nothing" {
    pve_vm 100 "bios: ovmf" "name: t" "args: -smbios type=1"
    as_root "$PVE_SETUP" teardown 100
    [ "$status" -eq 3 ]
    [ -z "$(pve_writes)" ]
}

@test "a running VM is refused without --running-ok, and nothing is changed" {
    web_vm
    pve_running 100
    setup_vm 100
    [ "$status" -eq 4 ]
    [ -z "$(pve_writes)" ]
    as_root "$PVE_SETUP" teardown 100
    [ "$status" -eq 4 ]
}

@test "with --running-ok a running VM gets the config change and keeps running" {
    web_vm
    pve_running 100
    as_root "$PVE_SETUP" setup 100 --running-ok --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    [ "$(pve_writes | wc -l)" -eq 1 ]
    [ ! -e "$PVE_FAKE/power_called" ]
    [ "$(cat "$PVE_FAKE/vms/100.state")" = running ]
}

@test "a hookscript that isn't on a snippets storage is refused with the way to fix it (T3-28)" {
    web_vm
    mkdir "$BATS_TEST_TMPDIR/elsewhere"
    cp "$SNIPPETS/lamboot-hookscript.pl" "$BATS_TEST_TMPDIR/elsewhere/"
    as_root "$PVE_SETUP" setup 100 --hookscript "$BATS_TEST_TMPDIR/elsewhere/lamboot-hookscript.pl"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"snippets"* ]]
    [[ "$stderr" == *"pvesm status --content snippets"* ]]
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_TEST_STATE/100.json" ]
}

@test "a snippets volume id is accepted as the hookscript" {
    web_vm
    as_root "$PVE_SETUP" setup 100 --hookscript "$HOOK_VOLID"
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "[--hookscript] [$HOOK_VOLID]"
}

@test "the hookscript's volume id comes from asking pvesm which storage holds the file" {
    web_vm
    printf '%s\n' "$SNIPPETS/lamboot-hookscript.pl" > "$PVE_FAKE/volumes/nfs-fleet_snippets_lamboot-hookscript.pl"
    cat > "$PVE_FAKE/storages.txt" <<'TXT'
Name             Type     Status           Total            Used       Available        %
nfs-fleet         nfs     active        98497780        13457192        80091492   13.66%
TXT
    rm "$PVE_FAKE/volumes/local_snippets_lamboot-hookscript.pl"
    as_root "$PVE_SETUP" setup 100 --hookscript "$SNIPPETS/lamboot-hookscript.pl"
    [ "$status" -eq 0 ]
    pve_writes | grep -qF -- "[--hookscript] [nfs-fleet:snippets/lamboot-hookscript.pl]"
}

@test "a VMID that isn't 3 to 9 digits never reaches a path or qm" {
    web_vm
    local bad
    for bad in '../../etc/cron.d/x' '100;touch' '0100' '99' '1000000000' '1 0' ''; do
        as_root "$PVE_SETUP" setup "$bad" --hookscript "$SNIPPETS/lamboot-hookscript.pl"
        [ "$status" -ne 0 ]
    done
    [ -z "$(pve_writes)" ]
    [ -z "$(find "$PVE_TEST_STATE" -type f)" ]
    ! grep -q 'etc/cron' "$PVE_FAKE/calls.log"
}

@test "a state directory the hookscript would refuse is refused first, before any qm change" {
    web_vm
    chmod 0777 "$PVE_TEST_STATE"
    setup_vm 100
    [ "$status" -eq 4 ]
    [ -z "$(pve_writes)" ]
}

@test "a role or fleet id with control characters gives valid JSON and a clean terminal" {
    web_vm
    as_root "$PVE_SETUP" setup 100 --role $'a\x1b[2J\nb"c' --fleet-id $'f\x07' --hookscript "$SNIPPETS/lamboot-hookscript.pl" --json
    [ "$status" -eq 0 ]
    jq -e . "$PVE_TEST_STATE/100.json" >/dev/null
    printf '%s' "$output" | jq -e . >/dev/null
    ! printf '%s%s' "$output" "$stderr" | grep -q "$(printf '\033')"
}

@test "as a non-root user, qm's refusal is reported as such, not as a missing VM" {
    cat > "$PVE_FAKE/bin/qm" <<'STUB'
#!/bin/bash
echo "ipcc_send_rec[1] failed: Permission denied" >&2
exit 1
STUB
    run --separate-stderr "$PVE_SETUP" check 100
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"qm can't read VM 100"* ]]
    [[ "$stderr" == *"needs root"* ]]
    [[ "$output$stderr" != *"not found"* ]]
}

@test "a VM that really doesn't exist is still reported as such" {
    as_root "$PVE_SETUP" check 123 --json
    [ "$status" -eq 6 ]
    finding_ids "$output" | grep -q '^pve.vm.not_found$'
}

@test "--offline is refused by every subcommand (none has an offline form)" {
    web_vm
    run --separate-stderr "$PVE_SETUP" check 100 --offline /dev/null
    [ "$status" -eq 6 ]
    run --separate-stderr "$PVE_SETUP" doctor-hookscript --offline /dev/null
    [ "$status" -eq 6 ]
}

@test "a bare -- ends the options, and a word after it isn't a VMID" {
    run --separate-stderr "$PVE_SETUP" check -- 100
    [ "$status" -eq 1 ]
}

@test "a trailing value flag is a usage error, not a hang" {
    run --separate-stderr timeout 5 "$PVE_SETUP" setup 100 --role
    [ "$status" -eq 1 ]
    run --separate-stderr timeout 5 "$PVE_SETUP" setup 100 --hookscript
    [ "$status" -eq 1 ]
}

@test "doctor-hookscript warns when the monitor the hookscript runs isn't installed (T3-06)" {
    printf '#!/usr/bin/perl\n# version: 0.8.5\nmy $MONITOR = "/usr/local/bin/lamboot-monitor.py";\n' > "$SNIPPETS/lamboot-hookscript.pl"
    as_root "$PVE_SETUP" doctor-hookscript --hookscript "$SNIPPETS/lamboot-hookscript.pl" --json
    [ "$status" -eq 0 ]
    finding_ids "$output" | grep -q '^pve.hookscript.monitor_missing$'
    [[ "$output" == *"ln -s"* ]]
}

@test "setup refuses a --hookscript path that doesn't exist, with exit 7 and no change (LABQ-03)" {
    web_vm
    as_root "$PVE_SETUP" setup 100 --hookscript "$SNIPPETS/no-such-hookscript.pl"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"--hookscript"*"no-such-hookscript.pl"*"doesn't exist"* ]]
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_TEST_STATE/100.json" ]
}

@test "setup refuses a --hookscript volume id that doesn't exist, even with other hookscripts on the node" {
    web_vm
    as_root "$PVE_SETUP" setup 100 --hookscript "local:snippets/nothing-here.pl"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"nothing-here.pl"* ]]
    [ -z "$(pve_writes)" ]
}

@test "setup --dry-run refuses the same missing --hookscript" {
    web_vm
    as_root "$PVE_SETUP" setup 100 --dry-run --hookscript "$SNIPPETS/no-such-hookscript.pl"
    [ "$status" -eq 7 ]
}

@test "setup --json prints the refusal as a finding" {
    web_vm
    as_root "$PVE_SETUP" setup 100 --json --hookscript "$SNIPPETS/no-such-hookscript.pl"
    [ "$status" -eq 7 ]
    printf '%s' "$output" | jq -e '.findings | length >= 1' >/dev/null
}

@test "setup records --role and --fleet-id beside the JSON, drops them when not given again, and teardown removes them" {
    web_vm
    as_root "$PVE_SETUP" setup 100 --role db --fleet-id prod-01
    [ "$status" -eq 0 ] || { echo "$output$stderr" >&2; return 1; }
    local given="$PVE_TEST_STATE/100.given"
    [ "$(jq -r '.role + " " + .fleet_id' "$given")" = "db prod-01" ]
    [ "$(stat -c %a "$given")" = 600 ]
    # Set up already, but another value: not a no-op.
    as_root "$PVE_SETUP" setup 100 --role cache
    [ "$status" -eq 0 ]
    [ "$(jq -r .role "$PVE_TEST_STATE/100.json")" = cache ]
    [ "$(jq -c . "$given")" = '{"role":"cache"}' ]
    as_root "$PVE_SETUP" setup 100 --role cache
    [ "$status" -eq 3 ]
    as_root "$PVE_SETUP" setup 100 --dry-run
    [ -f "$given" ]
    as_root "$PVE_SETUP" setup 100
    [ "$status" -eq 0 ]
    [ ! -e "$given" ]
    as_root "$PVE_SETUP" setup 100 --role db
    as_root "$PVE_SETUP" teardown 100
    [ "$status" -eq 0 ]
    [ ! -e "$given" ]
    [ -f "$PVE_TEST_STATE/100.json" ]
}
