#!/usr/bin/env bats
# A node without quorum has a read-only /etc/pve: setup, teardown and fleet
# setup say so, for a real run and for a dry run (LABT-03, LABT-04).

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    pve_vm 9001 "bios: ovmf" "name: lbt-1" "tags: prod"
    pve_vm 9002 "bios: ovmf" "name: lbt-2" "tags: prod"
    HOOK="$SNIPPETS/lamboot-hookscript.pl"
}

reason_of() { printf '%s' "$1" | jq -r --arg v "$2" '.actions_taken[] | select(.action == "fleet.vm.setup_failed" and .target == $v) | .details.reason'; }

@test "setup without quorum names the lack of quorum, with the qm line behind it as detail" {
    pve_no_quorum_node
    as_root "$PVE_SETUP" setup 9001 --hookscript "$HOOK"
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"has no quorum"* ]]
    [[ "$output$stderr" == *"qm said: cluster not ready - no quorum?"* ]]
    # Never a second error of its own.
    ! printf '%s\n%s\n' "$output" "$stderr" | grep -qE '^(cluster not ready|update VM)'
}

@test "a member whose corosync is stopped counts as a node without quorum" {
    pve_no_quorum_node stopped
    as_root "$PVE_SETUP" setup 9001 --hookscript "$HOOK" --json
    [ "$status" -eq 1 ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "pve.setup.qm_set_failed") | .message | test("has no quorum")'
}

@test "a failing qm set on a quorate node keeps the two possible causes" {
    touch "$PVE_FAKE/fail_set"
    as_root "$PVE_SETUP" setup 9001 --hookscript "$HOOK"
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"may be read-only (no quorum), or the config locked"* ]]
    ! printf '%s\n%s\n' "$output" "$stderr" | grep -qE '^(cluster not ready|update VM)'
}

@test "teardown without quorum says so and keeps the qm line as detail" {
    pve_vm 9001 "bios: ovmf" "name: t" "args: -fw_cfg name=opt/lamboot/config,file=/var/lib/lamboot/9001.json"
    pve_no_quorum_node
    as_root "$PVE_SETUP" teardown 9001
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"has no quorum"* ]]
    [[ "$output$stderr" == *"qm said: cluster not ready"* ]]
    ! printf '%s\n%s\n' "$output" "$stderr" | grep -qE '^(cluster not ready|update VM)'
}

@test "setup dry run without quorum prints the plan and exits as the real run would" {
    pve_no_quorum_node
    as_root "$PVE_SETUP" setup 9001 --hookscript "$HOOK" --dry-run --json
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"DRY-RUN: would run: qm set 9001 "* ]]
    finding_ids "$output" | grep -qx pve.setup.no_quorum
    [ "$(printf '%s' "$output" | jq -r .summary.status)" = error ]
    [ -z "$(pve_writes)" ]
}

@test "teardown dry run without quorum exits as the real run would" {
    pve_vm 9001 "bios: ovmf" "name: t" "args: -fw_cfg name=opt/lamboot/config,file=/var/lib/lamboot/9001.json"
    pve_no_quorum_node
    as_root "$PVE_SETUP" teardown 9001 --dry-run --json
    [ "$status" -eq 1 ]
    finding_ids "$output" | grep -qx pve.teardown.no_quorum
    [ -z "$(pve_writes)" ]
}

@test "fleet setup without quorum says it once and gives each VM the same reason" {
    pve_no_quorum_node
    as_root "$PVE_FLEET" setup --all --hookscript "$HOOK" --continue-on-error --json
    [ "$status" -eq 1 ]
    [ "$(finding_ids "$output" | grep -cx fleet.setup.no_quorum)" -eq 1 ]
    [[ "$(reason_of "$output" 9001)" == *"has no quorum"* ]]
    [[ "$(reason_of "$output" 9002)" == *"has no quorum"* ]]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "fleet.setup.summary") | .status == "fail" and .severity == "error"'
}

@test "fleet setup without quorum: the human output gives the reason, not the raw qm line" {
    pve_no_quorum_node
    as_root "$PVE_FLEET" setup --all --hookscript "$HOOK"
    [ "$status" -eq 1 ]
    printf '%s\n' "$stderr" | grep -q 'VM 9001: FAILED (exit 1): qm set failed on VM 9001: This node has no quorum'
    [[ "$output$stderr" == *"status: fail"* ]]
    [[ "$output$stderr" != *"status: pass"* ]]
}

@test "a fleet setup with one failed VM of two doesn't summarize as pass" {
    pve_vm 9002 "bios: ovmf" "name: lbt-2" "tags: prod" "hookscript: local:snippets/other.pl"
    as_root "$PVE_FLEET" setup --all --hookscript "$HOOK" --continue-on-error
    [ "$status" -eq 2 ]
    [[ "$output$stderr" == *"status: fail"* ]]
    [[ "$output$stderr" == *"VM 9002: FAILED (exit 4): VM 9002 has another hookscript"* ]]
}

@test "fleet setup dry run without quorum warns, plans every VM and exits as the real run would" {
    pve_no_quorum_node
    as_root "$PVE_FLEET" setup --all --hookscript "$HOOK" --dry-run
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"has no quorum"* ]]
    [[ "$output$stderr" == *"VM 9001: DRY-RUN: would run: qm set 9001 "* ]]
    [[ "$output$stderr" == *"VM 9002: DRY-RUN: would run: qm set 9002 "* ]]
    [[ "$output$stderr" != *"1 succeeded"* ]]
    [[ "$output$stderr" == *"0 succeeded, 2 failed"* ]]
    [ -z "$(pve_writes)" ]
}

@test "with quorum nothing mentions it" {
    as_root "$PVE_FLEET" setup --all --hookscript "$HOOK" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output$stderr" != *"quorum"* ]]
}

# ── lamboot-pve-migrate ──────────────────────────────────────────────────────

# A stopped SeaBIOS guest (9100) with a root disk, on storage that can snapshot,
# and a snapshot of the default name when $1 is "snap".
migrate_guest() {
    printf 'Name Type Status Total Used Available %%\nlocal-lvm lvmthin active 98497780 13457192 80091492 13.66%%\n' > "$PVE_FAKE/storages.txt"
    pve_vm_bios 9100 legacy "" "local-lvm:vm-9100-disk-0,size=32G"
    [ "${1:-}" != snap ] || printf '`-> pre_uefi_migration           2026-12-25 03:53:14     earlier\n' > "$PVE_FAKE/vms/9100.snaps"
}

# refused_for_quorum ARGS...: the real run stops with exit 1 and the finding,
# before any qm write and any backup.
refused_for_quorum() {
    pve_no_quorum_node
    as_root "$PVE_MIGRATE" "$@" --json
    [ "$status" -eq 1 ]
    finding_ids "$output" | grep -qx pve_migrate.cluster.no_quorum
    [[ "$output$stderr" == *"has no quorum"* ]]
    [ -z "$(pve_writes)" ]
    [ -z "$(find "$LAMBOOT_BACKUP_ROOT" -type f)" ]
}

# dry_run_fails_for_quorum ARGS...: the plan is printed, and the exit is the real run's.
dry_run_fails_for_quorum() {
    pve_no_quorum_node
    as_root "$PVE_MIGRATE" "$@" --dry-run --json
    [ "$status" -eq 1 ]
    finding_ids "$output" | grep -qx pve_migrate.cluster.no_quorum
    [[ "$stderr" == *"DRY-RUN: would run: qm "* ]]
    [ "$(printf '%s' "$output" | jq -r .summary.status)" = error ]
    [ -z "$(pve_writes)" ]
}

@test "prep-uefi without quorum is refused before anything changes" {
    migrate_guest
    refused_for_quorum prep-uefi 9100 --method C
}

# On a real node one qm config takes most of a second, and prep-uefi called it
# once for each of 46 disk names and more before it looked at the quorum.
config_reads() { grep -c '^qm \[config\]' "$PVE_FAKE/calls.log" || true; }

@test "a node without quorum is refused before the disks are read, and the disks are read once" {
    pve_no_quorum_node
    migrate_guest
    for sub in "prep-uefi 9001 --method C --storage local-lvm" "finalize-uefi 9001 --method C --carrier scsi7" "finalize-uefi 9001 --method B"; do
        : > "$PVE_FAKE/calls.log"
        # shellcheck disable=SC2086
        as_root "$PVE_MIGRATE" $sub
        [ "$status" -eq 1 ] || { echo "$sub: $status $output$stderr" >&2; return 1; }
        [ "$(config_reads)" -le 1 ] || { echo "$sub: $(config_reads) reads" >&2; return 1; }
    done
    : > "$PVE_FAKE/calls.log"
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --storage local-lvm --dry-run
    [ "$(config_reads)" -le 6 ] || { echo "dry run: $(config_reads) reads" >&2; return 1; }
}

@test "prep-uefi dry run without quorum prints the plan and exits as the real run would" {
    migrate_guest
    dry_run_fails_for_quorum prep-uefi 9100 --method C
}

@test "finalize-uefi without quorum is refused before anything changes, Method B and C" {
    migrate_guest
    refused_for_quorum finalize-uefi 9100 --seed-fallback never
    printf 'scsi7: local-lvm:vm-9100-disk-1,size=1G\n' >> "$PVE_FAKE/vms/9100.cfg"
    refused_for_quorum finalize-uefi 9100 --method C --carrier scsi7 --seed-fallback never
}

@test "finalize-uefi dry run without quorum prints the plan and exits as the real run would" {
    migrate_guest
    dry_run_fails_for_quorum finalize-uefi 9100 --seed-fallback never
    printf 'scsi7: local-lvm:vm-9100-disk-1,size=1G\n' >> "$PVE_FAKE/vms/9100.cfg"
    dry_run_fails_for_quorum finalize-uefi 9100 --method C --carrier scsi7 --seed-fallback never
}

@test "run without quorum is refused before it asks or changes anything" {
    migrate_guest
    refused_for_quorum run 9100 --yes
    [ ! -e "$PVE_TEST_MSTATE/9100.json" ]
    [[ "$stderr" != *"confirmed:"* ]]
}

@test "run --resume without quorum is refused at a step that needs a write, and the step is kept" {
    migrate_guest
    printf 'scsi7: local-lvm:vm-9100-disk-1,size=1G\n' >> "$PVE_FAKE/vms/9100.cfg"
    printf '{"version":1,"vmid":"9100","method":"C","carrier":"scsi7","root":"scsi0","step":"finalize"}\n' > "$PVE_TEST_MSTATE/9100.json"
    chmod 0600 "$PVE_TEST_MSTATE/9100.json"
    refused_for_quorum run 9100 --resume
    [ "$(jq -r .step "$PVE_TEST_MSTATE/9100.json")" = finalize ]
}

@test "run --resume at the verify step needs no quorum" {
    migrate_guest
    printf '{"version":1,"vmid":"9100","method":"C","carrier":"scsi7","root":"scsi0","step":"verify"}\n' > "$PVE_TEST_MSTATE/9100.json"
    chmod 0600 "$PVE_TEST_MSTATE/9100.json"
    pve_running 9100
    pve_agent 9100
    printf '{"exitcode":0,"exited":1,"out-data":"{}"}\n' > "$PVE_FAKE/guest-9100.json"
    pve_no_quorum_node
    as_root "$PVE_MIGRATE" run 9100 --resume --json
    [ "$status" -eq 0 ]
    ! finding_ids "$output" | grep -qx pve_migrate.cluster.no_quorum
}

@test "run dry run without quorum prints the plan and exits as the real run would" {
    migrate_guest
    dry_run_fails_for_quorum run 9100
}

@test "snapshot and rollback without quorum are refused too, and their dry runs say so" {
    migrate_guest
    refused_for_quorum snapshot 9100
    dry_run_fails_for_quorum snapshot 9100
    migrate_guest snap
    refused_for_quorum rollback 9100 --yes
    [[ "$stderr" != *"confirmed:"* ]]
    dry_run_fails_for_quorum rollback 9100
}
