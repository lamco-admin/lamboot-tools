#!/usr/bin/env bats
# The tools never change a VM's power state (rows 18 and 38 of document 10):
# no start, stop, shutdown, reset, reboot, suspend or resume, from any
# subcommand, on any path (success, failure, dry-run, running VM). The one
# exception is `lamboot-pve-migrate run --manage-power`, whose tests are in
# pve-migrate-run.bats; the tests here prove that nothing else, and run
# without the flag, never gets there.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
}

POWER_VERBS='start|stop|shutdown|reset|reboot|suspend|resume|destroy|migrate|unlock|clone|template'

@test "every subcommand, in every state, leaves the power verbs uncalled (stub qm log)" {
    pve_vm 100 "bios: ovmf" "name: a" "args: -fw_cfg name=opt/lamboot/config,file=$PVE_TEST_STATE/100.json" \
        "hookscript: local:snippets/lamboot-hookscript.pl" "scsi0: nfs:100/vm-100-disk-1.raw,size=1G" "tags: a;b"
    pve_vm 101 "bios: seabios" "name: b" "scsi0: nfs:101/vm-101-disk-1.raw,size=1G"
    pve_vm 102 "bios: ovmf" "name: c" "scsi0: nfs:102/vm-102-disk-1.raw,size=1G" "efidisk0: nfs:102/vm-102-disk-0.raw,size=528K"
    pve_running 102
    local hs="$SNIPPETS/lamboot-hookscript.pl" vm
    for vm in 100 101 102; do
        as_root "$PVE_SETUP" setup "$vm" --hookscript "$hs"
        as_root "$PVE_SETUP" setup "$vm" --hookscript "$hs" --running-ok
        as_root "$PVE_SETUP" setup "$vm" --hookscript "$hs" --dry-run
        as_root "$PVE_SETUP" teardown "$vm"
        as_root "$PVE_SETUP" teardown "$vm" --running-ok
        as_root "$PVE_SETUP" check "$vm"
        as_root "$PVE_MIGRATE" snapshot "$vm"
        as_root "$PVE_MIGRATE" prep-uefi "$vm" --iso local:iso/x.iso --storage nfs
        as_root "$PVE_MIGRATE" prep-uefi "$vm" --method C --storage nfs --dry-run
        as_root "$PVE_MIGRATE" finalize-uefi "$vm"
        as_root_in "rollback" "$PVE_MIGRATE" rollback "$vm"
        as_root "$PVE_FLEET" verify "$vm"
        as_root "$PVE_FLEET" exec "$vm" -- lamboot-inspect summary
    done
    touch "$PVE_FAKE/fail_set"
    as_root "$PVE_SETUP" setup 100 --hookscript "$hs"
    as_root "$PVE_SETUP" teardown 100
    as_root "$PVE_FLEET" setup --all --hookscript "$hs"
    as_root "$PVE_FLEET" inventory
    as_root "$PVE_FLEET" status
    as_root "$PVE_FLEET" report
    [ -s "$PVE_FAKE/calls.log" ]
    ! grep -E "^qm \\[($POWER_VERBS)\\]" "$PVE_FAKE/calls.log"
    [ ! -e "$PVE_FAKE/power_called" ]
}

@test "pve_qm_write has no power verb: it refuses one, whoever asks" {
    pve_vm 100 "bios: ovmf" "name: a"
    local v
    for v in start stop shutdown reset reboot suspend resume destroy migrate; do
        run --separate-stderr bash -c 'source "$1"; require_root() { :; }; pve_qm_write 100 "$2"' _ "$PVE_SETUP" "$v"
        [ "$status" -ne 0 ]
        [[ "$stderr" == *"never run 'qm $v'"* ]]
    done
    [ ! -s "$PVE_FAKE/calls.log" ] || ! grep -qE "^qm \\[($POWER_VERBS)\\]" "$PVE_FAKE/calls.log"
}

@test "the only qm verbs the tools' source can run are the reading ones and set, snapshot, rollback, guest exec" {
    local tool
    for tool in "$PVE_SETUP" "$PVE_FLEET" "$PVE_MIGRATE"; do
        # Every `qm VERB` that is a command, not text in a message or a remediation.
        run grep -nE "^[[:space:]]*(.*[|;&(][[:space:]]*)?qm[[:space:]]+($POWER_VERBS)\\b" "$tool"
        # The only matches allowed are strings handed to remediation_json, warn, info or die.
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            [[ "$line" == *remediation_json* || "$line" == *warn* || "$line" == *info* || "$line" == *'"qm '* ]] \
                || { echo "$tool: a qm power command outside a message: $line" >&2; return 1; }
        done <<< "$output"
    done
}

@test "the tools call qm only through the wrappers: every qm set, snapshot or rollback in the source is text" {
    local tool line body pre quotes
    for tool in "$PVE_SETUP" "$PVE_FLEET" "$PVE_MIGRATE"; do
        # pve_qm_write holds the one real call, written as qm "$verb".
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            body="${line#*:}"
            [[ "$body" =~ ^[[:space:]]*# ]] && continue
            pre="${body%%qm [sr]*}"
            pre="${pre%%qm snapshot*}"
            quotes="$(printf '%s' "$pre" | tr -cd '"' | wc -c)"
            (( quotes % 2 == 1 )) || { echo "$tool: a qm change outside pve_qm_write: $line" >&2; return 1; }
        done < <(grep -nE '(^|[^_a-z-])qm (set|snapshot|rollback)\b' "$tool")
    done
}

@test "the commands added for the orchestration package leave the power verbs uncalled without --manage-power" {
    pve_vm_bios 100 legacy "prod" "local:100/vm-100-disk-0.qcow2,size=32G"
    printf 'agent: 1\n' >> "$PVE_FAKE/vms/100.cfg"
    pve_running 100; pve_agent 100
    printf '#!/bin/bash\necho "{\\"exitcode\\":0,\\"exited\\":1,\\"out-data\\":\\"ok\\"}"\n' > "$PVE_FAKE/guest-100.sh"; chmod +x "$PVE_FAKE/guest-100.sh"
    pve_vm 101 "bios: ovmf" "name: u" "scsi0: nfs:101/vm-101-disk-1.raw,size=1G" "efidisk0: nfs:101/vm-101-disk-0.raw,size=528K"
    printf 'Name Type Status Total Used Available %%\nlocal dir active 100000000 1000 99999000 1.0%%\n' > "$PVE_FAKE/storages.txt"
    as_root "$PVE_FLEET" audit --json
    as_root "$PVE_FLEET" audit --cluster --json
    as_root "$PVE_FLEET" report --format prom
    as_root "$PVE_FLEET" exec --all -- lamboot-doctor --dry-run
    as_root "$PVE_SETUP" status
    as_root "$PVE_SETUP" verify-ovmf
    as_root "$PVE_MIGRATE" preflight 100 101
    as_root "$PVE_MIGRATE" run 100 --yes
    as_root "$PVE_MIGRATE" run 100 --resume --yes
    as_root "$PVE_MIGRATE" run 100 --dry-run --manage-power
    as_root "$PVE_MIGRATE" run 100 --resume --yes --guest-done
    ! grep -E "^qm \\[($POWER_VERBS)\\]" "$PVE_FAKE/calls.log"
    [ ! -e "$PVE_FAKE/power_called" ]
    [ ! -e "$PVE_FAKE/pvesh_write" ]
}
