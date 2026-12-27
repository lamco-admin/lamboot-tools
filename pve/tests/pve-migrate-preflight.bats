#!/usr/bin/env bats
# lamboot-pve-migrate preflight (P6): the read-only host-side checks before
# anything is touched. A stopped SeaBIOS guest passes the host part; a UEFI
# guest exits 3; a blocker exits 4.

load support/pve-harness

setup() {
    pve_setup_env
    lbt_need jq
    cat > "$PVE_FAKE/storages.txt" <<'TXT'
Name             Type     Status           Total            Used       Available        %
local             dir     active        98497780        13457192        80091492   13.66%
local-lvm     lvmthin     active        98497780        13457192        80091492   13.66%
small         lvmthin     active         1000000          500000          500000   50.00%
TXT
    pve_vm_bios 9001 legacy "" "local-lvm:vm-9001-disk-0,size=32G"
}

fid() { printf '%s' "$output" | jq -r --arg id "$1" ".findings[] | select(.id == \$id) | $2" | head -1; }

@test "a stopped SeaBIOS guest passes the host part, and the output says so" {
    as_root "$PVE_MIGRATE" preflight 9001 --json
    [ "$status" -eq 0 ]
    [ "$(fid pve_migrate.preflight.firmware .status)" = pass ]
    [ "$(fid pve_migrate.preflight.snapshot_storage .status)" = pass ]
    [ "$(fid pve_migrate.preflight.esp_space .status)" = pass ]
    [ "$(fid pve_migrate.preflight.slot .context.slot)" = scsi7 ]
}

@test "a UEFI guest exits 3, which is nothing to do" {
    pve_vm 9001 "bios: ovmf" "name: uefi" "efidisk0: local-lvm:vm-9001-disk-1,size=528K" "scsi0: local-lvm:vm-9001-disk-0,size=32G"
    as_root "$PVE_MIGRATE" preflight 9001 --json
    [ "$status" -eq 3 ]
    [ "$(fid pve_migrate.preflight.firmware .context.bios)" = ovmf ]
}

@test "a VM that doesn't exist is a blocker" {
    as_root "$PVE_MIGRATE" preflight 4040 --json
    [ "$status" -ne 0 ]
}

@test "storage that can't snapshot blocks, and says which disk" {
    pve_vm_bios 9002 raw "" "local:9002/vm-9002-disk-0.raw,size=32G"
    as_root "$PVE_MIGRATE" preflight 9002 --json
    [ "$status" -eq 4 ]
    [ "$(fid pve_migrate.preflight.snapshot_storage .severity)" = error ]
    [[ "$(fid pve_migrate.preflight.snapshot_storage .title)" == *local* ]]
}

@test "a qcow2 file on directory storage can snapshot" {
    as_root "$PVE_MIGRATE" preflight 9001 --json
    pve_vm_bios 9003 q "" "local:9003/vm-9003-disk-0.qcow2,size=32G"
    as_root "$PVE_MIGRATE" preflight 9003 --json
    [ "$status" -eq 0 ]
}

@test "no room for the ESP disk blocks" {
    pve_vm_bios 9004 tight "" "small:vm-9004-disk-0,size=32G"
    as_root "$PVE_MIGRATE" preflight 9004 --json
    [ "$status" -eq 4 ]
    [ "$(fid pve_migrate.preflight.esp_space .severity)" = error ]
}

@test "a larger --esp-size needs more room, and a bad one is a usage error" {
    as_root "$PVE_MIGRATE" preflight 9001 --esp-size 99999999 --json
    [ "$status" -eq 1 ]
    as_root "$PVE_MIGRATE" preflight 9004 --esp-size 550 --json
    [ "$status" -ne 0 ]
}

@test "no free scsi slot blocks" {
    for i in $(seq 0 7); do [ "$i" = 0 ] && continue; printf 'scsi%d: local-lvm:vm-9001-disk-%d,size=1G\n' "$i" "$i" >> "$PVE_FAKE/vms/9001.cfg"; done
    as_root "$PVE_MIGRATE" preflight 9001 --json
    [ "$status" -eq 4 ]
    [ "$(fid pve_migrate.preflight.slot .severity)" = error ]
}

@test "a running guest with an answering agent also gets the guest's own preflight" {
    printf 'agent: 1\n' >> "$PVE_FAKE/vms/9001.cfg"
    pve_running 9001; pve_agent 9001
    printf '#!/bin/bash\necho "$*" >> "%s/g.log"\necho "{\\"exitcode\\":0,\\"exited\\":1,\\"out-data\\":\\"ok\\"}"\n' "$PVE_FAKE" > "$PVE_FAKE/guest-9001.sh"; chmod +x "$PVE_FAKE/guest-9001.sh"
    as_root "$PVE_MIGRATE" preflight 9001 --json
    [ "$status" -eq 0 ]
    [ "$(fid pve_migrate.preflight.guest .status)" = pass ]
    grep -q 'lamboot-migrate preflight --method C --json' "$PVE_FAKE/g.log"
}

@test "a running guest without an agent is informational, not a blocker" {
    pve_running 9001
    as_root "$PVE_MIGRATE" preflight 9001 --json
    [ "$status" -eq 0 ]
    [ "$(fid pve_migrate.preflight.agent .severity)" = info ]
}

@test "several VMs: the worst result is the exit code, and each has its findings" {
    pve_vm_bios 9002 raw "" "local:9002/vm-9002-disk-0.raw,size=32G"
    as_root "$PVE_MIGRATE" preflight 9001 9002 --json
    [ "$status" -eq 4 ]
    [ "$(printf '%s' "$output" | jq '[.findings[] | select(.id == "pve_migrate.preflight.firmware")] | length')" -eq 2 ]
}

@test "preflight changes nothing: no qm write, no power, no state file, no backup" {
    as_root "$PVE_MIGRATE" preflight 9001 9002
    [ -z "$(pve_writes)" ]
    [ ! -e "$PVE_FAKE/power_called" ]
    [ -z "$(ls -A "$PVE_TEST_MSTATE")" ]
}

@test "preflight needs no root: it reads only" {
    run "$PVE_MIGRATE" preflight 9001
    [ "$status" -eq 0 ]
}

@test "a guest with a lamboot-migrate older than run needs is a blocker that says to update it" {
    printf 'agent: 1\n' >> "$PVE_FAKE/vms/9001.cfg"
    pve_running 9001; pve_agent 9001
    printf '#!/bin/bash\necho "{\\"exitcode\\":1,\\"exited\\":1,\\"out-data\\":\\"unknown subcommand\\"}"\n' > "$PVE_FAKE/guest-9001.sh"; chmod +x "$PVE_FAKE/guest-9001.sh"
    echo 0.9.2 > "$PVE_FAKE/tools-9001"
    as_root "$PVE_MIGRATE" preflight 9001 --json
    [ "$status" -eq 4 ]
    [[ "$(fid pve_migrate.preflight.guest .title)" == *"update it there to 0.10.0"* ]]
}

# LABQ-12: a guest on the other node of a cluster isn't "not found".
other_node_fixture() {
    cat > "$PVE_FAKE/pvesh/cluster_resources.json" <<'J'
[
 {"id":"qemu/9003","type":"qemu","vmid":9003,"name":"far-guest","node":"pve-b","status":"stopped","template":0},
 {"id":"node/pve-b","type":"node","node":"pve-b"}
]
J
}

@test "a guest on another node is reported with that node, and the command says to run it there (LABQ-12)" {
    other_node_fixture
    as_root "$PVE_MIGRATE" preflight 9003 --json
    [ "$status" -eq 6 ]
    [ "$(fid pve_migrate.preflight.vm .status)" = fail ]
    [[ "$(fid pve_migrate.preflight.vm .title)" == *"9003"*"node pve-b"* ]]
    [[ "$(fid pve_migrate.preflight.vm .message)" == *"on pve-b"* ]]
    [[ "$(fid pve_migrate.preflight.vm .message)" != *"not found"* ]]
    [ "$(fid pve_migrate.preflight.vm .context.node)" = pve-b ]
}

@test "a guest on another node exits 6 even next to a guest that passes here, and 4 wins over 6" {
    other_node_fixture
    as_root "$PVE_MIGRATE" preflight 9001 9003 --json
    [ "$status" -eq 6 ]
    pve_vm_bios 9004 legacy2 "" "raw-store:vm-9004-disk-0,size=32G"
    as_root "$PVE_MIGRATE" preflight 9003 9004 --json
    [ "$status" -ne 0 ]
}

@test "a guest that exists nowhere is still not found, with exit 4" {
    other_node_fixture
    as_root "$PVE_MIGRATE" preflight 9777 --json
    [ "$status" -eq 4 ]
    [[ "$(fid pve_migrate.preflight.vm .title)" == *"not found"* ]]
}

@test "with no cluster to ask, a guest qm doesn't know is not found, as before" {
    as_root "$PVE_MIGRATE" preflight 9003 --json
    [ "$status" -eq 4 ]
    [[ "$(fid pve_migrate.preflight.vm .title)" == *"not found"* ]]
}

@test "run on a guest of another node stops with the same message and changes nothing" {
    other_node_fixture
    as_root "$PVE_MIGRATE" run 9003 --yes
    [ "$status" -ne 0 ]
    [ -z "$(pve_writes)" ]
    [[ "$stderr" == *"pve-b"* ]]
}

# Proxmox's answer as a real node gives it (Proxmox VE 9.3.1: a raw file on a
# directory storage answers hasFeature 0).
pve_says_no_snapshot() { printf '{"hasFeature":0,"nodes":["n"]}\n' > "$PVE_FAKE/pvesh/feature-$(hostname -s)-9001.json"; }

@test "a second disk that can't be snapshotted blocks preflight, prep-uefi --dry-run and run --dry-run, by name" {
    pve_vm_bios 9001 legacy "" "local-lvm:vm-9001-disk-0,size=32G"
    printf 'scsi1: local:9001/vm-9001-disk-1.raw,size=1G\n' >> "$PVE_FAKE/vms/9001.cfg"
    printf 'Name Type Status Total Used Available %%\nlocal-lvm lvmthin active 100000000 1000 99999000 1.0%%\nlocal dir active 100000000 1000 99999000 1.0%%\n' > "$PVE_FAKE/storages.txt"
    mkdir -p "$PVE_FAKE/pvesh"
    pve_says_no_snapshot
    for args in "preflight 9001" "prep-uefi 9001 --method C --dry-run" "run 9001 --dry-run" "snapshot 9001 --dry-run"; do
        as_root "$PVE_MIGRATE" $args
        [ "$status" -eq 4 ] || { echo "$args: $status $output $stderr" >&2; return 1; }
        [[ "$output$stderr" == *"scsi1 on storage local (dir)"* ]] || { echo "$args: $output $stderr" >&2; return 1; }
    done
    as_root "$PVE_MIGRATE" prep-uefi 9001 --method C --dry-run --no-snapshot
    [ "$status" -eq 0 ]
}
